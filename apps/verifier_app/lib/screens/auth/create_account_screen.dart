import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/auth_session.dart';
import '../../api/cognito_auth_client.dart';
import '../../api/venue_slug.dart';
import '../../widgets/brand_wordmark.dart';

/// Self-service signup: email/password/venue-name, then the confirmation
/// code Cognito emails. Two local steps, not two routes — there's nothing
/// else useful to navigate to mid-signup, and this keeps the back button's
/// behavior obvious.
///
/// The venue name is turned into a `custom:venueId` via [venueSlugFor]
/// rather than asking for an ID directly — two people signing up with the
/// identical venue name land in the same venue, which is what "shared
/// door staff at one bar" actually needs.
///
/// Deliberately no "resend code" — a genuine omission for this demo, not
/// an oversight.
class CreateAccountScreen extends StatefulWidget {
  const CreateAccountScreen({super.key});

  @override
  State<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends State<CreateAccountScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _venueNameController = TextEditingController();
  final _codeController = TextEditingController();

  bool _awaitingCode = false;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _venueNameController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submitSignUp() async {
    final authClient = context.read<CognitoAuthClient?>();
    if (authClient == null) {
      setState(() => _error = 'No backend configured for this build.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await authClient.signUp(
        email: _emailController.text.trim(),
        password: _passwordController.text,
        venueId: venueSlugFor(_venueNameController.text),
      );
      if (!mounted) return;
      setState(() => _awaitingCode = true);
    } on CognitoAuthException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _submitConfirmation() async {
    final authClient = context.read<CognitoAuthClient?>();
    if (authClient == null) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    final email = _emailController.text.trim();
    try {
      await authClient.confirmSignUp(
        email: email,
        confirmationCode: _codeController.text.trim(),
      );
      final tokens = await authClient.signIn(
        username: email,
        password: _passwordController.text,
      );
      if (!mounted) return;
      await context.read<AuthSession?>()!.signIn(
        idToken: tokens.idToken,
        refreshToken: tokens.refreshToken,
      );
    } on CognitoAuthException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create account')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BrandWordmark(),
                const SizedBox(height: 24),
                ...(_awaitingCode ? _confirmFields() : _signUpFields()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _signUpFields() {
    return [
      TextField(
        controller: _emailController,
        decoration: const InputDecoration(labelText: 'Email'),
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _passwordController,
        decoration: const InputDecoration(labelText: 'Password'),
        obscureText: true,
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _venueNameController,
        decoration: const InputDecoration(labelText: 'Venue name'),
        onSubmitted: (_) => _submitSignUp(),
      ),
      const SizedBox(height: 24),
      ..._errorAndButton(label: 'Create account', onPressed: _submitSignUp),
    ];
  }

  List<Widget> _confirmFields() {
    return [
      Text(
        'We emailed a confirmation code to ${_emailController.text.trim()}.',
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _codeController,
        decoration: const InputDecoration(labelText: 'Confirmation code'),
        keyboardType: TextInputType.number,
        onSubmitted: (_) => _submitConfirmation(),
      ),
      const SizedBox(height: 24),
      ..._errorAndButton(label: 'Confirm', onPressed: _submitConfirmation),
    ];
  }

  List<Widget> _errorAndButton({
    required String label,
    required VoidCallback onPressed,
  }) {
    return [
      if (_error != null) ...[
        Text(
          _error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
      ],
      _submitting
          ? const CircularProgressIndicator()
          : ElevatedButton(onPressed: onPressed, child: Text(label)),
    ];
  }
}
