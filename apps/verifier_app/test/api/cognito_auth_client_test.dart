import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:verifier_app/api/cognito_auth_client.dart';

void main() {
  test(
    'signIn POSTs the expected InitiateAuth shape and returns the ID token',
    () async {
      http.Request? captured;
      final client = CognitoAuthClient(
        region: 'us-east-1',
        appClientId: 'client-123',
        httpClient: MockClient((request) async {
          captured = request;
          return http.Response(
            jsonEncode({
              'AuthenticationResult': {'IdToken': 'the-id-token'},
            }),
            200,
          );
        }),
      );

      final idToken = await client.signIn(
        username: 'demo@tapid.test',
        password: 'secret',
      );

      expect(idToken, 'the-id-token');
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
}
