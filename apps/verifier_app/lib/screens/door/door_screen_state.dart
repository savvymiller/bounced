import '../../rails/verification_outcome.dart';
import 'human_decision.dart';

sealed class DoorScreenState {
  const DoorScreenState();
}

/// The camera is live and waiting for the next barcode — there's no
/// user-triggered start anymore, so the old `Idle`/`Verifying` split
/// (button-not-yet-tapped vs. a scan in flight) is meaningless; scanning
/// is always either happening or about to.
final class Scanning extends DoorScreenState {
  const Scanning();
}

final class OutcomeReady extends DoorScreenState {
  const OutcomeReady(this.outcome);
  final VerificationOutcome outcome;
}

final class DecisionCaptured extends DoorScreenState {
  const DecisionCaptured({
    required this.outcome,
    required this.decision,
    this.refusalReason,
  });
  final VerificationOutcome outcome;
  final HumanDecision decision;
  final RefusalReason? refusalReason;
}

/// Covers a thrown exception from `beginVerification()` itself — not a
/// scripted outcome (readFailed/cancelled are real RailResult cases, not
/// errors). MockRail only throws on a test-setup mistake, but a future
/// real rail could throw for a genuine hardware/permission failure, so the
/// screen handles it rather than crashing.
final class VerificationFailed extends DoorScreenState {
  const VerificationFailed(this.error);
  final Object error;
}
