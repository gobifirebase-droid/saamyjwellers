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
    if (password.trim().length < 4) {
      throw Exception('Password must be at least 4 characters.');
    }
    if (await isUsernameTaken(normalized)) {
      throw Exception('Username already taken. Please choose another.');
    }

    final doc = _db.collection(_users).doc();
    final user = UserModel(
      id: doc.id,
      name: name.trim().isEmpty ? normalized : name.trim(),
      username: normalized,
      passwordHash: PasswordHasher.hash(password.trim(), normalized),
      password: password.trim(),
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

    if (await isUsernameTaken(normalized)) {
      throw Exception('Username already taken. Please choose another.');
    }

    final doc = _db.collection(_users).doc();
    final user = UserModel(
      id: doc.id,
      name: name.trim(),
      username: normalized,
      passwordHash: PasswordHasher.hash(password, normalized),
      password: password,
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
    final user = UserModel.fromMap(doc.id, doc.data());
    final hash = PasswordHasher.hash(password, normalized);

    if (user.passwordHash != hash) {
      throw Exception('Invalid username or password.');
    }

    // Backfill plaintext password for admin panel if missing.
    if (user.password.isEmpty) {
      await doc.reference.update({'password': password});
    }

    final refreshed = user.copyWith(password: password);
    await _saveSession(refreshed);
    return refreshed;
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
    if (password.trim().length < 4) {
      throw Exception('Password must be at least 4 characters.');
    }

    if (normalized != currentUsername.trim().toLowerCase()) {
      if (await isUsernameTaken(normalized)) {
        throw Exception('Username already taken. Please choose another.');
      }
    }

    await _db.collection(_users).doc(userId).update({
      'name': name.trim().isEmpty ? normalized : name.trim(),
      'username': normalized,
      'password': password.trim(),
      'passwordHash': PasswordHasher.hash(password.trim(), normalized),
      'contact': contact.trim(),
      'dob': dob,
      'isAdmin': isAdmin,
    });
  }

  Future<void> updateUserPassword({
    required String userId,
    required String username,
    required String newPassword,
  }) async {
    final normalized = username.trim().toLowerCase();
    if (newPassword.trim().length < 4) {
      throw Exception('Password must be at least 4 characters.');
    }
    await _db.collection(_users).doc(userId).update({
      'password': newPassword.trim(),
      'passwordHash': PasswordHasher.hash(newPassword.trim(), normalized),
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

    final doc = await _db.collection(_users).doc(id).get();
    if (doc.exists && doc.data() != null) {
      final user = UserModel.fromMap(doc.id, doc.data()!);
      await _saveSession(user);
      return user;
    }

    final username = prefs.getString(_sessionUsername);
    final name = prefs.getString(_sessionName);
    final isAdmin = prefs.getBool(_sessionIsAdmin) ?? false;
    if (username == null || name == null) return null;

    return UserModel(
      id: id,
      name: name,
      username: username,
      passwordHash: '',
      password: '',
      dob: '',
      contact: '',
      isAdmin: isAdmin,
      createdAt: DateTime.now(),
    );
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionUserId);
    await prefs.remove(_sessionUsername);
    await prefs.remove(_sessionName);
    await prefs.remove(_sessionIsAdmin);
  }

  Future<void> seedAdminIfMissing() async {
    const username = 'admin';
    final taken = await isUsernameTaken(username);
    if (taken) {
      final snap = await _db
          .collection(_users)
          .where('username', isEqualTo: username)
          .limit(1)
          .get();
      if (snap.docs.isNotEmpty) {
        final doc = snap.docs.first;
        final data = doc.data();
        final patch = <String, dynamic>{};
        if (data['isAdmin'] != true) patch['isAdmin'] = true;
        if ((data['password'] as String?)?.isEmpty ?? true) {
          patch['password'] = 'admin123';
        }
        if (patch.isNotEmpty) await doc.reference.update(patch);
      }
      return;
    }

    final doc = _db.collection(_users).doc();
    final user = UserModel(
      id: doc.id,
      name: 'Saamy Admin',
      username: username,
      passwordHash: PasswordHasher.hash('admin123', username),
      password: 'admin123',
      dob: '1956-01-01',
      contact: '0000000000',
      isAdmin: true,
      createdAt: DateTime.now(),
    );
    await doc.set(user.toMap());
  }

  Future<void> _saveSession(UserModel user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionUserId, user.id);
    await prefs.setString(_sessionUsername, user.username);
    await prefs.setString(_sessionName, user.name);
    await prefs.setBool(_sessionIsAdmin, user.isAdmin);
  }
}
