import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:verifier_app/api/cognito_auth_client.dart';

void main() {
  test(
    'signIn POSTs the expected InitiateAuth shape and returns both tokens',
    () async {
      http.Request? captured;
      final client = CognitoAuthClient(
        region: 'us-east-1',
        appClientId: 'client-123',
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({
              'AuthenticationResult': {
                'IdToken': 'the-id-token',
                'RefreshToken': 'the-refresh-token',
              },
            }),
            200,
          );
        }),
      );

      final tokens = await client.signIn(
        username: 'demo@tapid.test',
        password: 'secret',
      );

      expect(tokens.idToken, 'the-id-token');
      expect(tokens.refreshToken, 'the-refresh-token');
      expect(captured, isNotNull);
      expect(captured!.method, 'POST');
      expect(
        captured!.url,
        Uri.parse('https://cognito-idp.us-east-1.amazonaws.com/'),
      );
      expect(
        captured!.headers['x-amz-target'],
        'AWSCognitoIdentityProviderService.InitiateAuth',
      );

      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['AuthFlow'], 'USER_PASSWORD_AUTH');
      expect(body['ClientId'], 'client-123');
      expect(body['AuthParameters'], {
        'USERNAME': 'demo@tapid.test',
        'PASSWORD': 'secret',
      });
    },
  );

  test('a non-200 response throws with Cognito\'s message', () async {
    final client = CognitoAuthClient(
      region: 'us-east-1',
      appClientId: 'client-123',
      httpClient: MockClient(
        (request) async => http.Response(
          jsonEncode({'message': 'Incorrect username or password.'}),
          400,
        ),
      ),
    );

    await expectLater(
      client.signIn(username: 'demo@tapid.test', password: 'wrong'),
      throwsA(
        isA<CognitoAuthException>().having(
          (e) => e.message,
          'message',
          'Incorrect username or password.',
        ),
      ),
    );
  });

  test('an unhandled challenge (e.g. NEW_PASSWORD_REQUIRED) throws', () async {
    final client = CognitoAuthClient(
      region: 'us-east-1',
      appClientId: 'client-123',
      httpClient: MockClient(
        (request) async => http.Response(
          jsonEncode({'ChallengeName': 'NEW_PASSWORD_REQUIRED'}),
          200,
        ),
      ),
    );

    await expectLater(
      client.signIn(username: 'demo@tapid.test', password: 'temp'),
      throwsA(isA<CognitoAuthException>()),
    );
  });

  test('a response with no token at all throws', () async {
    final client = CognitoAuthClient(
      region: 'us-east-1',
      appClientId: 'client-123',
      httpClient: MockClient((request) async => http.Response('{}', 200)),
    );

    await expectLater(
      client.signIn(username: 'demo@tapid.test', password: 'secret'),
      throwsA(isA<CognitoAuthException>()),
    );
  });

  test('a response missing only the refresh token throws', () async {
    final client = CognitoAuthClient(
      region: 'us-east-1',
      appClientId: 'client-123',
      httpClient: MockClient(
        (request) async => http.Response(
          jsonEncode({
            'AuthenticationResult': {'IdToken': 'the-id-token'},
          }),
          200,
        ),
      ),
    );

    await expectLater(
      client.signIn(username: 'demo@tapid.test', password: 'secret'),
      throwsA(isA<CognitoAuthException>()),
    );
  });

  test('a thrown network error is wrapped in CognitoAuthException', () async {
    final client = CognitoAuthClient(
      region: 'us-east-1',
      appClientId: 'client-123',
      httpClient: MockClient((request) async {
        throw Exception('no connection');
      }),
    );

    await expectLater(
      client.signIn(username: 'demo@tapid.test', password: 'secret'),
      throwsA(isA<CognitoAuthException>()),
    );
  });

  group('refresh', () {
    test('POSTs REFRESH_TOKEN_AUTH and returns the new ID token', () async {
      http.Request? captured;
      final client = CognitoAuthClient(
        region: 'us-east-1',
        appClientId: 'client-123',
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({
              'AuthenticationResult': {'IdToken': 'fresh-id-token'},
            }),
            200,
          );
        }),
      );

      final idToken = await client.refresh(refreshToken: 'the-refresh-token');

      expect(idToken, 'fresh-id-token');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['AuthFlow'], 'REFRESH_TOKEN_AUTH');
      expect(body['ClientId'], 'client-123');
      expect(body['AuthParameters'], {'REFRESH_TOKEN': 'the-refresh-token'});
    });

    test('a non-200 response throws', () async {
      final client = CognitoAuthClient(
        region: 'us-east-1',
        appClientId: 'client-123',
        httpClient: MockClient(
          (request) async => http.Response(
            jsonEncode({'message': 'Refresh token has expired.'}),
            400,
          ),
        ),
      );

      await expectLater(
        client.refresh(refreshToken: 'expired'),
        throwsA(
          isA<CognitoAuthException>().having(
            (e) => e.message,
            'message',
            'Refresh token has expired.',
          ),
        ),
      );
    });

    test('a response with no token throws', () async {
      final client = CognitoAuthClient(
        region: 'us-east-1',
        appClientId: 'client-123',
        httpClient: MockClient((request) async => http.Response('{}', 200)),
      );

      await expectLater(
        client.refresh(refreshToken: 'the-refresh-token'),
        throwsA(isA<CognitoAuthException>()),
      );
    });
  });

  group('signUp', () {
    test('POSTs the expected SignUp shape', () async {
      http.Request? captured;
      final client = CognitoAuthClient(
        region: 'us-east-1',
        appClientId: 'client-123',
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({'UserConfirmed': false, 'UserSub': 'abc-123'}),
            200,
          );
        }),
      );

      await client.signUp(
        email: 'new@bounced.test',
        password: 'secret123',
        venueId: 'joes_bar',
      );

      expect(captured, isNotNull);
      expect(
        captured!.headers['x-amz-target'],
        'AWSCognitoIdentityProviderService.SignUp',
      );
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['ClientId'], 'client-123');
      expect(body['Username'], 'new@bounced.test');
      expect(body['Password'], 'secret123');
      expect(body['UserAttributes'], [
        {'Name': 'email', 'Value': 'new@bounced.test'},
        {'Name': 'custom:venueId', 'Value': 'joes_bar'},
      ]);
    });

    test('a non-200 response throws with Cognito\'s message', () async {
      final client = CognitoAuthClient(
        region: 'us-east-1',
        appClientId: 'client-123',
        httpClient: MockClient(
          (request) async => http.Response(
            jsonEncode({'message': 'An account with this email exists.'}),
            400,
          ),
        ),
      );

      await expectLater(
        client.signUp(
          email: 'new@bounced.test',
          password: 'secret123',
          venueId: 'joes_bar',
        ),
        throwsA(
          isA<CognitoAuthException>().having(
            (e) => e.message,
            'message',
            'An account with this email exists.',
          ),
        ),
      );
    });
  });

  group('confirmSignUp', () {
    test('POSTs the expected ConfirmSignUp shape', () async {
      http.Request? captured;
      final client = CognitoAuthClient(
        region: 'us-east-1',
        appClientId: 'client-123',
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response('{}', 200);
        }),
      );

      await client.confirmSignUp(
        email: 'new@bounced.test',
        confirmationCode: '123456',
      );

      expect(captured, isNotNull);
      expect(
        captured!.headers['x-amz-target'],
        'AWSCognitoIdentityProviderService.ConfirmSignUp',
      );
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['ClientId'], 'client-123');
      expect(body['Username'], 'new@bounced.test');
      expect(body['ConfirmationCode'], '123456');
    });

    test('a non-200 response throws with Cognito\'s message', () async {
      final client = CognitoAuthClient(
        region: 'us-east-1',
        appClientId: 'client-123',
        httpClient: MockClient(
          (request) async => http.Response(
            jsonEncode({'message': 'Invalid verification code.'}),
            400,
          ),
        ),
      );

      await expectLater(
        client.confirmSignUp(
          email: 'new@bounced.test',
          confirmationCode: 'wrong',
        ),
        throwsA(
          isA<CognitoAuthException>().having(
            (e) => e.message,
            'message',
            'Invalid verification code.',
          ),
        ),
      );
    });
  });
}
