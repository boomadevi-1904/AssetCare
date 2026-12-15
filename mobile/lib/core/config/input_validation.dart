import 'dart:convert';

String? validateEmail(String? value) {
  final email = value?.trim() ?? '';
  if (email.length > 254 ||
      !RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$')
          .hasMatch(email) ||
      email.contains('..')) {
    return 'Enter a valid email address.';
  }
  return null;
}

String? validatePassword(String? value) {
  if (value == null || value.isEmpty) return 'Enter your password.';
  if (utf8.encode(value).length > 72 || value.contains('\u0000')) {
    return 'Password must be at most 72 UTF-8 bytes.';
  }
  return null;
}

String? requiredText(String? value, String label, int max) =>
    value == null || value.trim().isEmpty
    ? '$label is required.'
    : value.trim().length > max
    ? '$label is too long.'
    : null;
