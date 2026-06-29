# Collection Screen (production data flow)

## Entrypoints
- UI: `lib/features/collection/presentation/screens/collection_screen.dart`
- State: `lib/presentation/providers/collection_provider.dart`
- Backend API client: `lib/data/datasources/remote/backend_api_service.dart`

## Runtime flow
1. `CollectionScreen.initState()` calls `collectionProvider.notifier.initialize()`.
2. `initialize()` hydrates local cache (Hive box `collection_cache`, key `items_v1`).
3. Fresh backend load runs via `getUserCollections()`.
4. Response parsing supports both:
   - root list payload
   - object payload with `collections` list
5. Items are deduplicated by `id` fallbacking to `contentType_contentId`.
6. Data is sorted by `addedAt` descending.
7. State updates + cache persistence happen on every successful mutation.
8. A periodic sync refresh runs every 25s (`silent` mode to avoid disruptive loaders).

## Offline-first behavior
- If cache exists, the screen renders immediately.
- Network failures do not clear cached content.
- Error is shown only when there is no local content to display.

## UI sections (all real-data backed)
- Header actions (search/filter/more placeholders)
- Category tabs with dynamic counts
- KPI overview cards with animated counters
- Collection progression bars
- Smart collections (derived from ratings/recency/rewatches)
- Recently added horizontal carousel + favorite toggle
- Top genres analytics cards

## User interactions
- Pull-to-refresh calls `collectionProvider.notifier.refresh()`.
- Favorite toggles are optimistic and persisted to cache.
- Type tab selection maps directly to provider filtering.

## Notes for extension
- Replace header action placeholders with dedicated routes once search/filter screens are ready.
- If backend introduces native analytics endpoints, wire those values to replace local derived calculations.
