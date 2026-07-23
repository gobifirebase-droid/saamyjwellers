import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sammy_jewellers/data/models/user_model.dart';
import 'package:sammy_jewellers/data/services/auth_service.dart';

/// Holds the signed-in user and admin/user-mode toggle for the whole app.
class AuthController extends ChangeNotifier {
  AuthController({AuthService? authService}) : _auth = authService ?? AuthService();

  final AuthService _auth;
  UserModel? _user;
  bool _loading = true;
  /// When true, an admin is browsing the customer catalog experience.
  bool _adminUserMode = false;

  static const _prefsAdminUserMode = 'admin_user_mode';

  UserModel? get user => _user;
  bool get isLoggedIn => _user != null;
  bool get isAdmin => _user?.isAdmin == true;
  bool get loading => _loading;

  /// Admin currently using the shop as a normal user.
  bool get isAdminInUserMode => isAdmin && _adminUserMode;

  /// Admin should land on / stay in the admin panel.
  bool get shouldShowAdminShell => isAdmin && !_adminUserMode;

  Future<void> restoreSession() async {
    _user = await _auth.getCurrentUser();
    final prefs = await SharedPreferences.getInstance();
    _adminUserMode = prefs.getBool(_prefsAdminUserMode) ?? false;
    if (_user?.isAdmin != true) _adminUserMode = false;
    _loading = false;
    notifyListeners();
  }

  Future<void> login(String username, String password) async {
    _user = await _auth.login(username: username, password: password);
    // A fresh admin login opens the admin panel by default.
    if (_user?.isAdmin == true) {
      await _setAdminUserMode(false);
    } else {
      _adminUserMode = false;
    }
    notifyListeners();
  }

  Future<void> signUp({
    required String name,
    required String dob,
    required String username,
    required String password,
    required String contact,
  }) async {
    _user = await _auth.signUp(name: name, dob: dob, username: username, password: password, contact: contact);
    _adminUserMode = false;
    notifyListeners();
  }

  Future<void> logout() async {
    await _auth.logout();
    _user = null;
    await _setAdminUserMode(false);
    notifyListeners();
  }

  Future<void> switchToUserMode() async {
    if (!isAdmin) return;
    await _setAdminUserMode(true);
    notifyListeners();
  }

  Future<void> switchToAdminMode() async {
    if (!isAdmin) return;
    await _setAdminUserMode(false);
    notifyListeners();
  }

  Future<void> _setAdminUserMode(bool value) async {
    _adminUserMode = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsAdminUserMode, value);
  }
}
