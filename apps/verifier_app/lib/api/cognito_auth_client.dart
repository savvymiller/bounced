import 'dart:convert';

import 'package:http/http.dart' as http;

/// Thrown on any sign-in failure — bad credentials, an unhandled Cognito
/// challenge, or a network error. [message] is safe to show the user.
class CognitoAuthException implements Exception {
  const CognitoAuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// The two tokens a fresh sign-in needs: [idToken] identifies the caller to
/// the backend API; [refreshToken] lets [CognitoAuthClient.refresh] mint a
/// new [idToken] later without the user re-entering a password.
class CognitoTokens {
  const CognitoTokens({required this.idToken, required this.refreshToken});
  final String idToken;
  final String refreshToken;
}

/// Signs in against a Cognito User Pool's public `InitiateAuth` endpoint —
/// a plain, unsigned HTTPS POST, callable with nothing more than the
/// `http` package already in this project. No AWS SDK or Amplify needed;
/// Cognito User Pools are designed to be called directly like this from a
/// mobile/browser client.
///
/// Deliberately narrow: only the `USER_PASSWORD_AUTH` happy path.
/// `NEW_PASSWORD_REQUIRED` (Cognito's forced first-login password-change
/// challenge) is surfaced as a plain error rather than handled — demo
/// users get a permanent password set via the AWS CLI at creation time
/// instead (see README). The real forgot/first-login-password flow is a
/// dashboard-era concern, not this one.
class CognitoAuthClient {
  CognitoAuthClient({
    required String region,
    required this.appClientId,
    http.Client? httpClient,
  }) : _endpoint = Uri.parse('https://cognito-idp.$region.amazonaws.com/'),
       _client = httpClient ?? http.Client();

  final String appClientId;
  final Uri _endpoint;
  final http.Client _client;

  /// Returns the ID and refresh tokens on success.
  Future<CognitoTokens> signIn({
    required String username,
    required String password,
  }) async {
    final decoded = await _initiateAuth({
      'AuthFlow': 'USER_PASSWORD_AUTH',
      'ClientId': appClientId,
      'AuthParameters': {'USERNAME': username, 'PASSWORD': password},
    });

    if (decoded['ChallengeName'] != null) {
      throw const CognitoAuthException(
        'This account needs a password reset before it can sign in — '
        'contact whoever set it up.',
      );
    }

    final result = decoded['AuthenticationResult'] as Map<String, dynamic>?;
    final idToken = result?['IdToken'] as String?;
    final refreshToken = result?['RefreshToken'] as String?;
    if (idToken == null || refreshToken == null) {
      throw const CognitoAuthException('Sign-in response was missing a token.');
    }
    return CognitoTokens(idToken: idToken, refreshToken: refreshToken);
  }

  /// Mints a fresh ID token from a previously-issued [refreshToken] —
  /// Cognito does not reissue a new refresh token on this flow; the
  /// original keeps being reused until its own (30-day default) expiry.
  /// Throws [CognitoAuthException] if the refresh token is expired,
  /// revoked, or the request otherwise fails — callers should treat that
  /// as "the stored session is no longer good," not retry blindly.
  Future<String> refresh({required String refreshToken}) async {
    final decoded = await _initiateAuth({
      'AuthFlow': 'REFRESH_TOKEN_AUTH',
      'ClientId': appClientId,
      'AuthParameters': {'REFRESH_TOKEN': refreshToken},
    });

    final idToken =
        (decoded['AuthenticationResult'] as Map<String, dynamic>?)?['IdToken']
            as String?;
    if (idToken == null) {
      throw const CognitoAuthException('Refresh response was missing a token.');
    }
    return idToken;
  }

  Future<Map<String, dynamic>> _initiateAuth(Map<String, dynamic> body) async {
    final http.Response response;
    try {
      response = await _client.post(
        _endpoint,
        headers: {
          'content-type': 'application/x-amz-json-1.1',
          'x-amz-target': 'AWSCognitoIdentityProviderService.InitiateAuth',
        },
        body: jsonEncode(body),
      );
    } catch (error) {
      throw CognitoAuthException('Could not reach the sign-in service: $error');
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;

    if (response.statusCode != 200) {
      final message = decoded['message'] as String? ?? 'Sign-in failed.';
      throw CognitoAuthException(message);
    }
    return decoded;
  }
}
