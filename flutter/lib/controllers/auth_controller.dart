import 'package:flutter/foundation.dart';

import '../models/user_model.dart';
import '../services/auth_service.dart';

class AuthController extends ChangeNotifier {
  AuthController({AuthService? authService})
      : _auth = authService ?? AuthService();

  final AuthService _auth;
  UserModel? _user;
  bool _loading = true;

  UserModel? get user => _user;
  bool get isLoggedIn => _user != null;
  bool get isAdmin => _user?.isAdmin == true;
  bool get loading => _loading;

  Future<void> restoreSession() async {
    await _auth.seedAdminIfMissing();
    _user = await _auth.getCurrentUser();
    _loading = false;
    notifyListeners();
  }

  Future<void> login(String username, String password) async {
    _user = await _auth.login(username: username, password: password);
    notifyListeners();
  }

  Future<void> signUp({
    required String name,
    required String dob,
    required String username,
    required String password,
    required String contact,
  }) async {
    _user = await _auth.signUp(
      name: name,
      dob: dob,
      username: username,
      password: password,
      contact: contact,
    );
    notifyListeners();
  }

  Future<void> logout() async {
    await _auth.logout();
    _user = null;
    notifyListeners();
  }
}
