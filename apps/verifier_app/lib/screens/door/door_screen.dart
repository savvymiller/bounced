import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../../api/auth_session.dart';
import '../../api/tapid_api_client.dart';
import '../../common/app_logger.dart';
import '../../rails/verification_outcome.dart';
import '../../rails/verification_rail.dart';
import 'decision_controls.dart';
import 'door_screen_state.dart';
import 'human_decision.dart';
import 'outcome_card.dart';

/// Stand-in for a real shift-claim flow — there's no staff-login screen yet
/// (`POST /v1/shifts` exists on the backend but nothing in the app calls
/// it), so every event is attributed to this fixed placeholder.
const _placeholderShiftId = 'sft_demo';

/// The camera is live the instant this screen mounts — no button to start
/// it, backed by whatever [VerificationRail] the app shell injected
/// (`Pdf417Rail` in production, `MockRail` in tests). The live camera
/// preview (via a [MobileScannerController] the rail itself consumes, see
/// `Pdf417Rail.live`) is rendered as a permanent base layer; the
/// outcome/decision UI floats over it as an overlay rather than replacing
/// it, so the screen always reads as "one door, one camera." "Next
/// patron" and "Retry" both re-arm scanning on their own — nothing
/// anywhere restarts the camera manually.
class DoorScreen extends StatefulWidget {
  const DoorScreen({super.key});

  @override
  State<DoorScreen> createState() => _DoorScreenState();
}

class _DoorScreenState extends State<DoorScreen> {
  static const _log = AppLogger('door_screen');

  DoorScreenState _state = const Scanning();

  @override
  void initState() {
    super.initState();
    _armScanning();
  }

  Future<void> _armScanning() async {
    setState(() => _state = const Scanning());
    final rail = context.read<VerificationRail>();

    try {
      final outcome = await rail.beginVerification();
      if (!mounted) return;
      setState(() => _state = OutcomeReady(outcome));
    } catch (error) {
      if (!mounted) return;
      setState(() => _state = VerificationFailed(error));
    }
  }

  void _captureDecision(
    VerificationOutcome outcome,
    HumanDecision decision,
    RefusalReason? reason,
  ) {
    setState(
      () => _state = DecisionCaptured(
        outcome: outcome,
        decision: decision,
        refusalReason: reason,
      ),
    );
    _reportDecision(outcome, decision, reason);
  }

  /// Best-effort: a dropped connection or backend error never blocks the
  /// door screen, which has already moved on by the time this resolves.
  /// Not the real offline-outbox story — just enough to prove outcomes
  /// reach the backend in a demo. No-ops entirely if no [TapidApiClient]
  /// was configured (see `main.dart`).
  Future<void> _reportDecision(
    VerificationOutcome outcome,
    HumanDecision decision,
    RefusalReason? reason,
  ) async {
    final client = context.read<TapidApiClient?>();
    if (client == null) return;

    final accepted = await client.submitEvent(
      outcome,
      decision: decision,
      reason: reason,
      shiftId: _placeholderShiftId,
    );
    if (!accepted) {
      _log.warn(
        'event submission failed',
        fields: {'eventId': outcome.eventId},
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // The dashboard only exists when a backend is configured — same
    // condition that gates whether submitEvent has anywhere to report to.
    final hasBackend = context.watch<TapidApiClient?>() != null;
    // The account screen only exists when auth exists at all.
    final hasAccount = context.watch<AuthSession?>() != null;
    final scannerController = context.watch<MobileScannerController?>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Door'),
        actions: [
          if (hasBackend)
            IconButton(
              icon: const Icon(Icons.bar_chart),
              tooltip: 'Venue summary',
              onPressed: () => context.push('/dashboard'),
            ),
          if (hasAccount)
            IconButton(
              icon: const Icon(Icons.account_circle),
              tooltip: 'Account',
              onPressed: () => context.push('/account'),
            ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          _buildCameraLayer(scannerController),
          switch (_state) {
            Scanning() => _buildScanningHint(),
            OutcomeReady(outcome: final outcome) => _buildOverlay(
              _buildOutcomeReady(outcome),
            ),
            DecisionCaptured(
              outcome: final outcome,
              decision: final decision,
              refusalReason: final reason,
            ) =>
              _buildOverlay(_buildDecisionCaptured(outcome, decision, reason)),
            VerificationFailed(error: final error) => _buildOverlay(
              _buildFailed(error),
            ),
          },
        ],
      ),
    );
  }

  /// A real camera preview when a controller is available (every build
  /// outside widget tests), or a plain placeholder otherwise — keeps
  /// tests from ever touching `mobile_scanner`'s platform channels.
  Widget _buildCameraLayer(MobileScannerController? controller) {
    if (controller == null) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: Icon(Icons.videocam_off, color: Colors.white54, size: 64),
        ),
      );
    }
    return MobileScanner(controller: controller);
  }

  Widget _buildScanningHint() {
    return const Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.only(bottom: 48),
        child: Text(
          'Point the camera at the ID barcode',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            shadows: [Shadow(blurRadius: 6)],
          ),
        ),
      ),
    );
  }

  /// The outcome/decision/error UI floats over the still-live camera
  /// feed, dimmed behind it, rather than replacing it — the camera never
  /// stops just because a result is being reviewed.
  Widget _buildOverlay(Widget child) {
    return Container(
      color: Colors.black54,
      child: Center(
        child: Card(
          margin: const EdgeInsets.all(24),
          child: Padding(padding: const EdgeInsets.all(24), child: child),
        ),
      ),
    );
  }

  Widget _buildOutcomeReady(VerificationOutcome outcome) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        OutcomeCard(outcome: outcome),
        const SizedBox(height: 24),
        DecisionControls(
          onDecision: (decision, reason) =>
              _captureDecision(outcome, decision, reason),
        ),
      ],
    );
  }

  Widget _buildDecisionCaptured(
    VerificationOutcome outcome,
    HumanDecision decision,
    RefusalReason? reason,
  ) {
    final label = switch (decision) {
      HumanDecision.allowed => 'Allowed entry',
      HumanDecision.refused =>
        'Refused entry${reason != null ? ' — ${reason.label}' : ''}',
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        OutcomeCard(outcome: outcome),
        const SizedBox(height: 16),
        Text(
          label,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: _armScanning,
          child: const Text('Next patron'),
        ),
      ],
    );
  }

  Widget _buildFailed(Object error) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.error_outline, color: Colors.red, size: 48),
        const SizedBox(height: 16),
        Text('Verification failed: $error', textAlign: TextAlign.center),
        const SizedBox(height: 24),
        ElevatedButton(onPressed: _armScanning, child: const Text('Retry')),
      ],
    );
  }
}
