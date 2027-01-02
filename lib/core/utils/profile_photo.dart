/// A user-selected profile image may be loaded only over HTTPS. Legacy stored
/// invalid URLs remain editable, but are not requested by the UI.
String? safeProfilePhotoUrl(String? value) {
  final text = value?.trim();
  if (text == null ||
      text.isEmpty ||
      text.length > 2048 ||
      text.contains(RegExp(r'[\r\n]'))) {
    return null;
  }
  try {
    final uri = Uri.tryParse(text);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.authority.contains('@') ||
        uri.port < 1 ||
        uri.port > 65535) {
      return null;
    }
    return text;
  } catch (_) {
    return null;
  }
}
