/// Short, user-facing messages for Firestore / delete failures.
String firestoreUserMessage(
  Object error, {
  String action = 'That action',
}) {
  final raw = error.toString();
  final lower = raw.toLowerCase();

  if (lower.contains('permission-denied') ||
      lower.contains('permission_denied') ||
      lower.contains('missing or insufficient permissions')) {
    return '$action failed: missing Firestore permission. '
        'Update security rules to allow delete/update on this collection.';
  }
  if (lower.contains('failed-precondition') ||
      lower.contains('requires an index') ||
      lower.contains('failed_precondition')) {
    return '$action failed: a Firestore index may be required. '
        'Check the Firebase console for an index link.';
  }
  if (lower.contains('unavailable') || lower.contains('network')) {
    return '$action failed: network unavailable. Check connection and try again.';
  }
  if (lower.contains('resource-exhausted') || lower.contains('quota')) {
    return '$action failed: Firestore quota or rate limit reached. Try again shortly.';
  }
  if (lower.contains('not-found') || lower.contains('not_found')) {
    return '$action failed: record was already removed.';
  }
  if (lower.contains('deadline-exceeded') || lower.contains('timeout')) {
    return '$action failed: request timed out. Try again.';
  }

  // Strip noisy Exception: / FirebaseException prefixes for a cleaner snackbar.
  var cleaned = raw
      .replaceFirst(RegExp(r'^Exception:\s*'), '')
      .replaceFirst(RegExp(r'^\[cloud_firestore/[^\]]+\]\s*'), '')
      .trim();
  if (cleaned.length > 160) {
    cleaned = '${cleaned.substring(0, 157)}…';
  }
  if (cleaned.isEmpty) {
    return '$action failed. Please try again.';
  }
  return '$action failed: $cleaned';
}
