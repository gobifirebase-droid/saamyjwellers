import 'dart:convert';

import 'package:crypto/crypto.dart';

class PasswordHasher {
  static String hash(String password, String username) {
    final bytes = utf8.encode('$username::$password::sammy_jewellers');
    return sha256.convert(bytes).toString();
  }
}
