import 'package:flutter/foundation.dart';

import 'app_user.dart';

@immutable
class AuthSession {
  const AuthSession({
    required this.user,
    required this.accessToken,
    this.refreshToken,
    this.isNewUser = false,
  });

  final AppUser user;
  final String accessToken;
  final String? refreshToken;

  /// True when `POST /auth/google` had to create the account.
  final bool isNewUser;
}
