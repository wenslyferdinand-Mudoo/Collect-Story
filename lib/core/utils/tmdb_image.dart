import '../constants/app_constants.dart';

/// Helpers to build full TMDB image URLs from a `poster_path` / `backdrop_path`.
///
/// TMDB returns paths like `/abc123.jpg` which must be combined with the CDN
/// base URL and a size. Anything else (full URL, null, empty) is passed through
/// or returns null so the UI can show a fallback.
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
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    final normalized = path.startsWith('/') ? path : '/$path';
    return '${AppConstants.tmdbImageBaseUrl}/$size$normalized';
  }
}
