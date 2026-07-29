import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sj_app/core/firestore/firestore_client.dart';
import 'package:sj_app/core/firestore/firestore_paths.dart';
import 'package:sj_app/core/firestore/resilient_snapshots.dart';
import 'package:sj_app/data/models/user_model.dart';
import 'package:sj_app/data/services/password_hasher.dart';

/// Firestore-backed accounts (`users` collection) plus the locally
/// persisted session (device-only "who is signed in" pointer).
///
/// Passwords are always stored as a salted PBKDF2 hash. Every session is
/// re-validated against the live Firestore user document so a deleted
/// account, or a role downgrade, takes effect immediately.
class AuthService {
  AuthService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirestoreClient.instance.db;

  final FirebaseFirestore _db;

  static const _sessionUserId = 'session_user_id';

  CollectionReference<Map<String, dynamic>> get _users => _db.collection(FirestorePaths.users);

  Stream<List<UserModel>> watchUsers() {
    return resilientQuerySnapshots(_users).map((snap) {
      final list = snap.docs.map((d) => UserModel.fromMap(d.id, d.data())).toList()
        ..sort((a, b) {
          final rank = a.role.index.compareTo(b.role.index);
          if (rank != 0) return rank;
          return a.username.compareTo(b.username);
        });
      return list;
    });
  }

  Future<bool> isUsernameTaken(String username) async {
    final snap = await _users.where('username', isEqualTo: username.trim().toLowerCase()).limit(1).get();
    return snap.docs.isNotEmpty;
  }

  void _requireStrongPassword(String password) {
    if (!PasswordHasher.isStrongEnough(password)) {
      throw Exception(PasswordHasher.strengthMessage());
    }
  }

  Future<UserModel> createUserAsAdmin({
    required String name,
    required String username,
    required String password,
    required String contact,
    String dob = '',
    UserRole role = UserRole.user,
  }) async {
    final normalized = username.trim().toLowerCase();
    if (normalized.isEmpty) throw Exception('Username is required.');
    _requireStrongPassword(password);
    if (await isUsernameTaken(normalized)) {
      throw Exception('Username already taken. Please choose another.');
    }

    final record = PasswordHasher.hashNew(password.trim());
    final doc = _users.doc();
    final user = UserModel(
      id: doc.id,
      name: name.trim().isEmpty ? normalized : name.trim(),
      username: normalized,
      passwordHash: record.hash,
      passwordSalt: record.salt,
      passwordAlgo: record.algo,
      dob: dob,
      contact: contact.trim(),
      role: role,
      createdAt: DateTime.now(),
    );
    await doc.set(user.toMap());
    return user;
  }

  Future<UserModel> signUp({
    required String name,
    required String dob,
    required String username,
    required String password,
    required String contact,
  }) async {
    final normalized = username.trim().toLowerCase();
    _requireStrongPassword(password);
    if (await isUsernameTaken(normalized)) {
      throw Exception('Username already taken. Please choose another.');
    }

    final record = PasswordHasher.hashNew(password.trim());
    final doc = _users.doc();
    final user = UserModel(
      id: doc.id,
      name: name.trim(),
      username: normalized,
      passwordHash: record.hash,
      passwordSalt: record.salt,
      passwordAlgo: record.algo,
      dob: dob,
      contact: contact.trim(),
      role: UserRole.user,
      createdAt: DateTime.now(),
    );

    await doc.set(user.toMap());
    await _saveSession(user);
    return user;
  }

  Future<UserModel> login({required String username, required String password}) async {
    final normalized = username.trim().toLowerCase();

    final snap = await _users.where('username', isEqualTo: normalized).limit(1).get();
    if (snap.docs.isEmpty) {
      throw Exception('Invalid username or password.');
    }

    final id = snap.docs.first.id;
    final data = snap.docs.first.data();
    final user = UserModel.fromMap(id, data);

    final ok = PasswordHasher.verify(
      password: password,
      username: normalized,
      storedHash: user.passwordHash,
      salt: user.passwordSalt,
      algo: user.passwordAlgo,
    );
    if (!ok) throw Exception('Invalid username or password.');

    // Upgrade a legacy hash to salted PBKDF2 and drop any plaintext leftover.
    var next = user;
    if (user.passwordSalt.isEmpty || !user.passwordAlgo.startsWith('pbkdf2')) {
      final record = PasswordHasher.hashNew(password);
      next = user.copyWith(passwordHash: record.hash, passwordSalt: record.salt, passwordAlgo: record.algo);
      try {
        await _users.doc(id).update({
          'passwordHash': record.hash,
          'passwordSalt': record.salt,
          'passwordAlgo': record.algo,
          'password': FieldValue.delete(),
        });
      } catch (_) {
        // Housekeeping upgrade only — don't block a successful login on it.
      }
    }
    await _saveSession(next);
    return next;
  }

  Future<void> updateUser({
    required String userId,
    required String currentUsername,
    required String name,
    required String username,
    required String password,
    required String contact,
    String dob = '',
    required UserRole role,
  }) async {
    final normalized = username.trim().toLowerCase();
    if (normalized.isEmpty) throw Exception('Username is required.');

    if (normalized != currentUsername.trim().toLowerCase() && await isUsernameTaken(normalized)) {
      throw Exception('Username already taken. Please choose another.');
    }

    final patch = <String, dynamic>{
      'name': name.trim().isEmpty ? normalized : name.trim(),
      'username': normalized,
      'contact': contact.trim(),
      'dob': dob,
      'role': role.code,
      'isAdmin': role == UserRole.admin,
      'password': FieldValue.delete(),
    };

    final trimmed = password.trim();
    if (trimmed.isNotEmpty) {
      _requireStrongPassword(trimmed);
      final record = PasswordHasher.hashNew(trimmed);
      patch['passwordHash'] = record.hash;
      patch['passwordSalt'] = record.salt;
      patch['passwordAlgo'] = record.algo;
    }

    await _users.doc(userId).update(patch);
  }

  Future<void> updateUserPassword({
    required String userId,
    required String username,
    required String newPassword,
  }) async {
    _requireStrongPassword(newPassword);
    final record = PasswordHasher.hashNew(newPassword.trim());
    await _users.doc(userId).update({
      'passwordHash': record.hash,
      'passwordSalt': record.salt,
      'passwordAlgo': record.algo,
      'password': FieldValue.delete(),
    });
  }

  Future<void> updateUserRole({
    required String userId,
    required UserRole role,
  }) async {
    await _users.doc(userId).update({
      'role': role.code,
      'isAdmin': role == UserRole.admin,
    });
  }

  Future<void> deleteUser(String userId) async {
    await _users.doc(userId).delete();
  }

  Future<UserModel?> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_sessionUserId);
    if (id == null) return null;

    final doc = await _users.doc(id).get();
    if (doc.exists && doc.data() != null) {
      final user = UserModel.fromMap(id, doc.data()!);
      await _saveSession(user);
      return user;
    }

    // Session without a live user document is invalid (prevents isAdmin spoofing).
    await logout();
    return null;
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionUserId);
  }

  Future<void> _saveSession(UserModel user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionUserId, user.id);
  }
}
