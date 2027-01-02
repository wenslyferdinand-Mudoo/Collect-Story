import '../constants/app_constants.dart';

/// Helpers to build full TMDB image URLs from a `poster_path` / `backdrop_path`.
///
/// TMDB returns paths like `/abc123.jpg` which must be combined with the CDN
/// base URL and a size. Valid HTTPS absolute paths (e.g. AniList covers) are
/// kept intact; malformed, insecure or non-network paths return a fallback.
class TmdbImage {
  const TmdbImage._();

  static String? poster(
    String? path, {
    String size = AppConstants.posterSizeW342,
  }) =>
      _build(path, size);

  static String? backdrop(
    String? path, {
    String size = AppConstants.backdropSizeW780,
  }) =>
      _build(path, size);

  static String? original(String? path) =>
      _build(path, AppConstants.posterSizeOriginal);

  static String? _build(String? path, String size) {
    final value = path?.trim();
    if (value == null || value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    if (uri == null) return null;
    if (uri.hasScheme) {
      if (uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          (uri.hasPort && uri.port != 443)) {
        return null;
      }
      return uri.toString();
    }
    if (uri.hasAuthority ||
        uri.hasQuery ||
        uri.hasFragment ||
        value.contains('\\') ||
        uri.pathSegments.any((p) => p == '..' || p == '.')) {
      return null;
    }
    if (!RegExp(r'^/?[A-Za-z0-9_./-]+$').hasMatch(value)) return null;
    final normalized = value.startsWith('/') ? value : '/$value';
    return '${AppConstants.tmdbImageBaseUrl}/$size$normalized';
  }
}
