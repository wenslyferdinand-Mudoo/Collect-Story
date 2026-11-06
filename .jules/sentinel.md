## 2026-11-06 - Path Traversal and SSRF in Internal TMDb Proxy
**Vulnerability:** The internal proxy endpoint `/api/v1/content/internal/tmdb-proxy` concatenated user-controlled `endpoint` parameter directly onto `settings.TMDB_BASE_URL` without validating against directory traversal sequences (`..`), URL schemes (`://`), or unallowable characters.
**Learning:** Proxy endpoints designed to protect upstream third-party API keys (like TMDb) from frontend extraction must still strictly constrain and whitelist allowed endpoint URL structures, otherwise attackers can traverse paths or cause unintended requests.
**Prevention:** Always sanitize proxy endpoint paths by rejecting `..`, `://`, and restricting the path characters to an alphanumeric and slash whitelist (`^[a-zA-Z0-9_\-\/]+$`).
