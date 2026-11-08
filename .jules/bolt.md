## 2025-05-18 - Single-Pass Lazy Filtering and String Lowercasing in State Getters
**Learning:** Chaining `.where().toList()` multiple times in Flutter/Riverpod state getters triggers redundant intermediate `List` allocations and re-evaluates repeated operations like `searchQuery.toLowerCase()` on each element for every predicate pass.
**Action:** In computed getters, hoist unchanging string normalizations outside the iteration loop, use an early fast-path return when no filters are set, and combine filter criteria into a single-pass `.where(...)` to minimize allocations and GC pressure.
