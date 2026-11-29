class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    required this.displayName,
    required this.locale,
    required this.role,
  });

  final String id;
  final String email;
  final String displayName;
  final String locale;
  final String role;

  bool get isAdmin => role == 'Admin';

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id'] as String,
        email: json['email'] as String,
        displayName: json['displayName'] as String,
        locale: json['locale'] as String,
        role: json['role'] as String,
      );

  Map<String, dynamic> toJson() => {'id': id, 'email': email, 'displayName': displayName, 'locale': locale, 'role': role};
}

class AuthSession {
  const AuthSession({required this.accessToken, required this.user, this.refreshToken});

  final String accessToken;

  /// Assente sul web: il refresh token è in un cookie HttpOnly.
  final String? refreshToken;
  final AppUser user;

  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
        accessToken: json['accessToken'] as String,
        refreshToken: json['refreshToken'] as String?,
        user: AppUser.fromJson(json['user'] as Map<String, dynamic>),
      );
}
