import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sj_app/data/models/user_model.dart';
import 'package:sj_app/data/services/auth_service.dart';

/// Holds the signed-in user and admin/user-mode toggle for the whole app.
class AuthController extends ChangeNotifier {
  AuthController({AuthService? authService}) : _auth = authService ?? AuthService();

  final AuthService _auth;
  final Future<SharedPreferences> _prefs = SharedPreferences.getInstance();
  UserModel? _user;
  bool _loading = true;
  /// When true, an admin/sales user is browsing the customer catalog experience.
  bool _adminUserMode = false;

  static const _prefsAdminUserMode = 'admin_user_mode';

  UserModel? get user => _user;
  bool get isLoggedIn => _user != null;
  /// Full admin only (not sales).
  bool get isAdmin => _user?.isAdmin == true;
  bool get isSales => _user?.role == UserRole.sales;
  /// Admin or sales — can open the admin panel.
  bool get canAccessAdmin => _user?.canAccessAdmin == true;
  bool get canManageUsers => _user?.canManageUsers == true;
  bool get canViewAccounting => _user?.canViewAccounting == true;
  bool get loading => _loading;

  /// Staff currently using the shop as a normal customer.
  bool get isAdminInUserMode => canAccessAdmin && _adminUserMode;

  /// Staff should land on / stay in the admin panel.
  bool get shouldShowAdminShell => canAccessAdmin && !_adminUserMode;

  Future<void> restoreSession() async {
    _user = await _auth.getCurrentUser();
    final prefs = await _prefs;
    _adminUserMode = prefs.getBool(_prefsAdminUserMode) ?? false;
    if (_user?.canAccessAdmin != true) _adminUserMode = false;
    _loading = false;
    notifyListeners();
  }

  Future<void> login(String username, String password) async {
    _user = await _auth.login(username: username, password: password);
    // Fresh staff login opens the admin panel by default.
    if (_user?.canAccessAdmin == true) {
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
    if (!canAccessAdmin) return;
    await _setAdminUserMode(true);
    notifyListeners();
  }

  Future<void> switchToAdminMode() async {
    if (!canAccessAdmin) return;
    await _setAdminUserMode(false);
    notifyListeners();
  }

  Future<void> _setAdminUserMode(bool value) async {
    if (_adminUserMode == value) return;
    _adminUserMode = value;
    final prefs = await _prefs;
    await prefs.setBool(_prefsAdminUserMode, value);
  }
}
