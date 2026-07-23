/// A customer or admin account. Passwords are always stored as a salted
/// PBKDF2 hash — see `PasswordHasher` — never in plaintext.
class UserModel {
  final String id;
  final String name;
  final String username;
  final String passwordHash;
  /// Per-user salt for PBKDF2 (empty for legacy hashes).
  final String passwordSalt;
  /// e.g. pbkdf2-sha256-12000 (empty for legacy).
  final String passwordAlgo;
  final String dob;
  final String contact;
  final bool isAdmin;
  final DateTime createdAt;

  const UserModel({
    required this.id,
    required this.name,
    required this.username,
    required this.passwordHash,
    this.passwordSalt = '',
    this.passwordAlgo = '',
    required this.dob,
    required this.contact,
    this.isAdmin = false,
    required this.createdAt,
  });

  String get roleLabel => isAdmin ? 'Admin' : 'User';

  /// Never includes the plaintext password.
  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'username': username,
      'passwordHash': passwordHash,
      'passwordSalt': passwordSalt,
      'passwordAlgo': passwordAlgo,
      'dob': dob,
      'contact': contact,
      'isAdmin': isAdmin,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory UserModel.fromMap(String id, Map<String, dynamic> map) {
    return UserModel(
      id: id,
      name: map['name'] as String? ?? '',
      username: map['username'] as String? ?? '',
      passwordHash: map['passwordHash'] as String? ?? '',
      passwordSalt: map['passwordSalt'] as String? ?? '',
      passwordAlgo: map['passwordAlgo'] as String? ?? '',
      dob: map['dob'] as String? ?? '',
      contact: map['contact'] as String? ?? '',
      isAdmin: map['isAdmin'] as bool? ?? false,
      createdAt:
          DateTime.tryParse(map['createdAt'] as String? ?? '') ?? DateTime.now(),
    );
  }

  UserModel copyWith({
    bool? isAdmin,
    String? name,
    String? passwordHash,
    String? passwordSalt,
    String? passwordAlgo,
    String? contact,
    String? dob,
  }) {
    return UserModel(
      id: id,
      name: name ?? this.name,
      username: username,
      passwordHash: passwordHash ?? this.passwordHash,
      passwordSalt: passwordSalt ?? this.passwordSalt,
      passwordAlgo: passwordAlgo ?? this.passwordAlgo,
      dob: dob ?? this.dob,
      contact: contact ?? this.contact,
      isAdmin: isAdmin ?? this.isAdmin,
      createdAt: createdAt,
    );
  }
}
