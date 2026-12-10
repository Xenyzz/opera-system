class User {
  const User({required this.id, required this.username, required this.role,
    required this.isActive, required this.createdAt});

  final int id;
  final String username;
  final String role;
  final bool isActive;
  final DateTime createdAt;

  String get roleName => switch (role) {
        'admin' => '\u{0410}\u{0434}\u{043C}\u{0438}\u{043D}\u{0438}\u{0441}\u{0442}\u{0440}\u{0430}\u{0442}\u{043E}\u{0440}',
        'waiter' => '\u{041E}\u{0444}\u{0438}\u{0446}\u{0438}\u{0430}\u{043D}\u{0442}',
        'kitchen' => '\u{041A}\u{0443}\u{0445}\u{043D}\u{044F}',
        'bar' => '\u{0411}\u{0430}\u{0440}',
        _ => role,
      };

  factory User.fromJson(Map<String, dynamic> json) => User(
        id: (json['id'] as num).toInt(),
        username: json['username'] as String,
        role: json['role'] as String,
        isActive: json['is_active'] as bool,
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}
