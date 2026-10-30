## 2024-10-30 - ProgressionInsights calculation & badge lookup optimization
**Learning:** In Dart/Flutter models computing statistics over list collections (like `ProgressionInsights.from`), creating `DateTime` threshold instances per loop iteration and performing nested linear scans (`list.any(...)`) inside item maps creates unnecessary allocation and O(N*M) CPU overhead.
**Action:** Extract loop-invariant date objects outside loops, accumulate metrics (counts, sums) in a single pass, and pre-compute `Set<String>` lookups for O(1) membership checks.
