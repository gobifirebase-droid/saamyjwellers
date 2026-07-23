import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sammy_jewellers/features/auth/login_screen.dart';
import 'package:sammy_jewellers/state/auth_controller.dart';

/// Ensures the user is logged in. Opens login if not.
/// Returns true when authenticated and ready to place an order.
Future<bool> ensureLoggedInForOrder(BuildContext context) async {
  final auth = context.read<AuthController>();
  if (auth.isLoggedIn) return true;

  final loggedIn = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => const LoginScreen(popOnSuccess: true),
    ),
  );

  if (!context.mounted) return false;
  return loggedIn == true || context.read<AuthController>().isLoggedIn;
}
