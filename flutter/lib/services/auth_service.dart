import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_model.dart';
import 'password_hasher.dart';

class AuthService {
  AuthService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;
  static const _users = 'users';
  static const _sessionUserId = 'session_user_id';
  static const _sessionUsername = 'session_username';
  static const _sessionName = 'session_name';
  static const _sessionIsAdmin = 'session_is_admin';

  Stream<List<UserModel>> watchUsers() {
    return _db.collection(_users).snapshots().map((snap) {
      final list = snap.docs
          .map((d) => UserModel.fromMap(d.id, d.data()))
          .toList()
        ..sort((a, b) {
          if (a.isAdmin != b.isAdmin) return a.isAdmin ? -1 : 1;
          return a.username.compareTo(b.username);
        });
      return list;
    });
  }

  Future<bool> isUsernameTaken(String username) async {
    final snap = await _db
        .collection(_users)
        .where('username', isEqualTo: username.trim().toLowerCase())
        .limit(1)
        .get();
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
    bool isAdmin = false,
  }) async {
    final normalized = username.trim().toLowerCase();
    if (normalized.isEmpty) {
      throw Exception('Username is required.');
    }
    _requireStrongPassword(password);
    if (await isUsernameTaken(normalized)) {
      throw Exception('Username already taken. Please choose another.');
    }

    final record = PasswordHasher.hashNew(password.trim());
    final doc = _db.collection(_users).doc();
    final user = UserModel(
      id: doc.id,
      name: name.trim().isEmpty ? normalized : name.trim(),
      username: normalized,
      passwordHash: record.hash,
      passwordSalt: record.salt,
      passwordAlgo: record.algo,
      dob: dob,
      contact: contact.trim(),
      isAdmin: isAdmin,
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
    final doc = _db.collection(_users).doc();
    final user = UserModel(
      id: doc.id,
      name: name.trim(),
      username: normalized,
      passwordHash: record.hash,
      passwordSalt: record.salt,
      passwordAlgo: record.algo,
      dob: dob,
      contact: contact.trim(),
      isAdmin: false,
      createdAt: DateTime.now(),
    );

    await doc.set(user.toMap());
    await _saveSession(user);
    return user;
  }

  Future<UserModel> login({
    required String username,
    required String password,
  }) async {
    final normalized = username.trim().toLowerCase();
    final snap = await _db
        .collection(_users)
        .where('username', isEqualTo: normalized)
        .limit(1)
        .get();

    if (snap.docs.isEmpty) {
      throw Exception('Invalid username or password.');
    }

    final doc = snap.docs.first;
    final data = Map<String, dynamic>.from(doc.data());
    final user = UserModel.fromMap(doc.id, data);

    final ok = PasswordHasher.verify(
      password: password,
      username: normalized,
      storedHash: user.passwordHash,
      salt: user.passwordSalt,
      algo: user.passwordAlgo,
    );
    if (!ok) {
      throw Exception('Invalid username or password.');
    }

    // Upgrade legacy hash → salted PBKDF2 and remove plaintext if any.
    final upgrades = <String, dynamic>{
      'password': FieldValue.delete(),
    };
    var next = user;
    if (user.passwordSalt.isEmpty || !user.passwordAlgo.startsWith('pbkdf2')) {
      final record = PasswordHasher.hashNew(password);
      upgrades['passwordHash'] = record.hash;
      upgrades['passwordSalt'] = record.salt;
      upgrades['passwordAlgo'] = record.algo;
      next = user.copyWith(
        passwordHash: record.hash,
        passwordSalt: record.salt,
        passwordAlgo: record.algo,
      );
    }
    await doc.reference.update(upgrades);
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
    required bool isAdmin,
  }) async {
    final normalized = username.trim().toLowerCase();
    if (normalized.isEmpty) {
      throw Exception('Username is required.');
    }

    if (normalized != currentUsername.trim().toLowerCase()) {
      if (await isUsernameTaken(normalized)) {
        throw Exception('Username already taken. Please choose another.');
      }
    }

    final patch = <String, dynamic>{
      'name': name.trim().isEmpty ? normalized : name.trim(),
      'username': normalized,
      'contact': contact.trim(),
      'dob': dob,
      'isAdmin': isAdmin,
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

    await _db.collection(_users).doc(userId).update(patch);
  }

  Future<void> updateUserPassword({
    required String userId,
    required String username,
    required String newPassword,
  }) async {
    _requireStrongPassword(newPassword);
    final record = PasswordHasher.hashNew(newPassword.trim());
    await _db.collection(_users).doc(userId).update({
      'passwordHash': record.hash,
      'passwordSalt': record.salt,
      'passwordAlgo': record.algo,
      'password': FieldValue.delete(),
    });
  }

  Future<void> updateUserRole({
    required String userId,
    required bool isAdmin,
  }) async {
    await _db.collection(_users).doc(userId).update({'isAdmin': isAdmin});
  }

  Future<void> deleteUser(String userId) async {
    await _db.collection(_users).doc(userId).delete();
  }

  Future<UserModel?> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_sessionUserId);
    if (id == null) return null;

    try {
      final doc = await _db.collection(_users).doc(id).get();
      if (doc.exists && doc.data() != null) {
        final user = UserModel.fromMap(doc.id, doc.data()!);
        await _saveSession(user);
        return user;
      }
    } catch (_) {
      // Network / permission errors: do not trust offline admin elevation.
    }

    // Session without a live user document is invalid (prevents isAdmin spoofing).
    await logout();
    return null;
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionUserId);
    await prefs.remove(_sessionUsername);
    await prefs.remove(_sessionName);
    await prefs.remove(_sessionIsAdmin);
  }

  /// Ensures existing admin docs do not keep plaintext passwords.
  /// Does **not** create a default `admin` / `admin123` account (store policy).
  /// Runs at most once per device to avoid a 200-user scan on every cold start.
  Future<void> seedAdminIfMissing() async {
    final prefs = await SharedPreferences.getInstance();
    const flag = 'plaintext_password_cleanup_v1';
    if (prefs.getBool(flag) == true) return;

    final snap = await _db.collection(_users).limit(200).get();
    for (final doc in snap.docs) {
      final data = doc.data();
      if (data.containsKey('password')) {
        await doc.reference.update({'password': FieldValue.delete()});
      }
    }
    await prefs.setBool(flag, true);
  }

  Future<void> _saveSession(UserModel user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionUserId, user.id);
    await prefs.setString(_sessionUsername, user.username);
    await prefs.setString(_sessionName, user.name);
    // Kept for UI hints only — getCurrentUser always re-validates from Firestore.
    await prefs.setBool(_sessionIsAdmin, user.isAdmin);
  }
}
