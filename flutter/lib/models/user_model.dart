class UserModel {
  final String id;
  final String name;
  final String username;
  final String passwordHash;
  /// Plain password for admin panel display (also kept hashed for login).
  final String password;
  final String dob;
  final String contact;
  final bool isAdmin;
  final DateTime createdAt;

  const UserModel({
    required this.id,
    required this.name,
    required this.username,
    required this.passwordHash,
    this.password = '',
    required this.dob,
    required this.contact,
    this.isAdmin = false,
    required this.createdAt,
  });

  String get roleLabel => isAdmin ? 'Admin' : 'User';

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'username': username,
      'passwordHash': passwordHash,
      'password': password,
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
      password: map['password'] as String? ?? '',
      dob: map['dob'] as String? ?? '',
      contact: map['contact'] as String? ?? '',
      isAdmin: map['isAdmin'] as bool? ?? false,
      createdAt: DateTime.tryParse(map['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  UserModel copyWith({
    bool? isAdmin,
    String? name,
    String? password,
    String? passwordHash,
  }) {
    return UserModel(
      id: id,
      name: name ?? this.name,
      username: username,
      passwordHash: passwordHash ?? this.passwordHash,
      password: password ?? this.password,
      dob: dob,
      contact: contact,
      isAdmin: isAdmin ?? this.isAdmin,
      createdAt: createdAt,
    );
  }
}
