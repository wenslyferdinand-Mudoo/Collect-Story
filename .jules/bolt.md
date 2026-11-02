# Bolt's Performance Journal

## 2025-05-18 - Single-Pass Collection Filtering and Stats Aggregation
**Learning:** In state holders managing in-memory collections (such as `CollectionState` and `CollectionNotifier`), chaining multiple `.where().toList()` filter stages and invoking 7+ independent `.where().length` and `.fold()` traversals causes quadratic-like heap allocation thrashing and redundant full traversals of the list on state updates or search keystrokes.
**Action:** When filtering or calculating collection stats, consolidate filter predicates into a single pass with early exit and fast-path returns, and compute multiple summary metrics simultaneously in one O(N) loop.
