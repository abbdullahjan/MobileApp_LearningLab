/// In-memory profile of the current user.
/// Persistent storage will be added in a later sprint.
class UserProfile {
  static String displayName = '';
  static String? validateName(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return 'Please enter a display name.';
    if (name.length > 100 ||
        RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]').hasMatch(name)) {
      return 'Use up to 100 characters without control characters.';
    }
    return null;
  }

  static String get initials {
    if (displayName.isEmpty) return '?';
    return displayName[0].toUpperCase();
  }
}
