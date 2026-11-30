/// Derives a stable `custom:venueId` from a human-typed venue name at
/// signup — deterministic, so two people signing up with the exact same
/// venue name land in the same venue (shared door staff at one bar),
/// rather than each getting an isolated, empty venue of their own.
///
/// Lowercases, collapses runs of non-`[a-z0-9]` characters to a single
/// underscore, strips leading/trailing underscores, and clamps to 64
/// characters — the Cognito schema's `custom:venueId` max length. Falls
/// back to the literal `'venue'` if nothing alphanumeric survives.
///
/// Known demo-scope limitation: two distinct names that differ only past
/// character 64 collide. Not handled — out of scope for a personal demo.
String venueSlugFor(String venueName) {
  final lower = venueName.trim().toLowerCase();
  final collapsed = lower.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
  final trimmed = collapsed.replaceAll(RegExp(r'^_+|_+$'), '');
  final nonEmpty = trimmed.isEmpty ? 'venue' : trimmed;
  return nonEmpty.length > 64 ? nonEmpty.substring(0, 64) : nonEmpty;
}
