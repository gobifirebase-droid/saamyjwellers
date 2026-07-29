/// App account role. Stored as `role` on the user document; legacy `isAdmin`
/// bool is still written/read for backward compatibility.
enum UserRole {
  admin('admin', 'Admin'),
  sales('sales', 'Sales'),
  user('user', 'User');

  const UserRole(this.code, this.label);
  final String code;
  final String label;

  bool get canAccessAdmin => this == admin || this == sales;
  bool get canManageUsers => this == admin;
  bool get canViewAccounting => this == admin;
  bool get isFullAdmin => this == admin;

  static UserRole fromCode(String? raw) {
    final key = (raw ?? '').trim().toLowerCase();
    return UserRole.values.firstWhere(
      (e) => e.code == key || e.name == key,
      orElse: () => UserRole.user,
    );
  }

  /// Resolve role from Firestore map (prefers `role`, falls back to `isAdmin`).
  static UserRole fromMap(Map<String, dynamic> map) {
    final roleRaw = (map['role'] as String?)?.trim();
    if (roleRaw != null && roleRaw.isNotEmpty) {
      return fromCode(roleRaw);
    }
    final legacyAdmin = map['isAdmin'] as bool? ?? false;
    return legacyAdmin ? UserRole.admin : UserRole.user;
  }
}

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
  final UserRole role;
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
    this.role = UserRole.user,
    required this.createdAt,
  });

  /// Legacy helper — true only for full admin (not sales).
  bool get isAdmin => role == UserRole.admin;

  bool get canAccessAdmin => role.canAccessAdmin;
  bool get canManageUsers => role.canManageUsers;
  bool get canViewAccounting => role.canViewAccounting;

  String get roleLabel => role.label;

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
      'role': role.code,
      // Keep legacy flag in sync for older clients / queries.
      'isAdmin': role == UserRole.admin,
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
      role: UserRole.fromMap(map),
      createdAt:
          DateTime.tryParse(map['createdAt'] as String? ?? '') ?? DateTime.now(),
    );
  }

  UserModel copyWith({
    UserRole? role,
    bool? isAdmin,
    String? name,
    String? passwordHash,
    String? passwordSalt,
    String? passwordAlgo,
    String? contact,
    String? dob,
  }) {
    var nextRole = role ?? this.role;
    if (isAdmin != null) {
      nextRole = isAdmin ? UserRole.admin : UserRole.user;
    }
    return UserModel(
      id: id,
      name: name ?? this.name,
      username: username,
      passwordHash: passwordHash ?? this.passwordHash,
      passwordSalt: passwordSalt ?? this.passwordSalt,
      passwordAlgo: passwordAlgo ?? this.passwordAlgo,
      dob: dob ?? this.dob,
      contact: contact ?? this.contact,
      role: nextRole,
      createdAt: createdAt,
    );
  }
}
