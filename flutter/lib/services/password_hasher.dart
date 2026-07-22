import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Password hashing for store-ready credential storage.
///
/// - Never store plaintext passwords.
/// - New hashes: PBKDF2-HMAC-SHA256 with per-user salt.
/// - Legacy: older `sha256(username::password::pepper)` still verified, then upgraded.
class PasswordHasher {
  static const minLength = 8;
  static const _iterations = 12000;
  static const _keyLength = 32;
  static const _algo = 'pbkdf2-sha256';
  static const _legacyPepper = 'sammy_jewellers';

  /// Creates a new salted hash. Returns fields to store on the user document.
  static PasswordRecord hashNew(String password) {
    final salt = _randomSalt();
    final digest = _pbkdf2(
      password: password,
      salt: salt,
      iterations: _iterations,
      keyLength: _keyLength,
    );
    return PasswordRecord(
      hash: base64Encode(digest),
      salt: base64Encode(salt),
      algo: '$_algo-$_iterations',
    );
  }

  /// Verifies [password] against stored hash fields.
  /// Supports legacy unsalted SHA-256 hashes (empty salt / empty algo).
  static bool verify({
    required String password,
    required String username,
    required String storedHash,
    String salt = '',
    String algo = '',
  }) {
    if (storedHash.isEmpty) return false;

    if (salt.isNotEmpty && algo.startsWith(_algo)) {
      final iterations = int.tryParse(algo.split('-').last) ?? _iterations;
      final saltBytes = base64Decode(salt);
      final digest = _pbkdf2(
        password: password,
        salt: saltBytes,
        iterations: iterations,
        keyLength: _keyLength,
      );
      return _constantTimeEquals(base64Encode(digest), storedHash);
    }

    // Legacy format (pre–store hardening).
    final legacy = _legacyHash(password, username);
    return _constantTimeEquals(legacy, storedHash);
  }

  static bool isStrongEnough(String password) {
    final p = password.trim();
    if (p.length < minLength) return false;
    final hasLetter = RegExp(r'[A-Za-z]').hasMatch(p);
    final hasDigit = RegExp(r'\d').hasMatch(p);
    return hasLetter && hasDigit;
  }

  static String strengthMessage() =>
      'Password must be at least $minLength characters and include a letter and a number.';

  static String _legacyHash(String password, String username) {
    final bytes = utf8.encode('$username::$password::$_legacyPepper');
    return sha256.convert(bytes).toString();
  }

  static Uint8List _randomSalt([int length = 16]) {
    final rnd = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => rnd.nextInt(256)),
    );
  }

  /// PBKDF2-HMAC-SHA256
  static Uint8List _pbkdf2({
    required String password,
    required List<int> salt,
    required int iterations,
    required int keyLength,
  }) {
    final passwordBytes = utf8.encode(password);
    final hmacLength = sha256.convert([]).bytes.length;
    final blocks = (keyLength / hmacLength).ceil();
    final out = BytesBuilder();

    for (var block = 1; block <= blocks; block++) {
      final blockBytes = ByteData(4)..setUint32(0, block, Endian.big);
      var u = Hmac(sha256, passwordBytes)
          .convert([...salt, ...blockBytes.buffer.asUint8List()])
          .bytes;
      final t = List<int>.from(u);
      for (var i = 1; i < iterations; i++) {
        u = Hmac(sha256, passwordBytes).convert(u).bytes;
        for (var j = 0; j < t.length; j++) {
          t[j] ^= u[j];
        }
      }
      out.add(t);
    }

    return Uint8List.fromList(out.toBytes().sublist(0, keyLength));
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}

class PasswordRecord {
  const PasswordRecord({
    required this.hash,
    required this.salt,
    required this.algo,
  });

  final String hash;
  final String salt;
  final String algo;
}
