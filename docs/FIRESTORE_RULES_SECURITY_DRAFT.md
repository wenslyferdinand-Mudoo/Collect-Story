# Firestore rules security draft

## Scope and deployment status

`firestore.rules` is the proposed repository policy for the Firestore Emulator
and a future reviewed deployment. It is not evidence of the rules currently
deployed to Firebase. The active rules inspected in Firebase Console for
project `collect-story`, database `default`, did not match this file or
`backend/firestore.rules`. This repository has no verified root Firebase
deployment configuration or workflow. Identify and reconcile the deployed
source before any production rollout.

Do not deploy this policy until the compatibility gates below are completed.
No deployment is performed by this draft.

## Proposed access model

- Users can read only their own `users/{uid}` profile.
- A user can create their profile with the app's initial bootstrap values. The
  bootstrap schema rejects elevated premium, XP, streak, level, and counter
  values. Updates are limited to profile and preference fields. Client root
  deletion is denied so account deletion can use a trusted cascade.
- A user can read and maintain collection items only below their own
  `users/{uid}/collection/{itemId}` path. Item creation must name the path
  owner; updates cannot change ownership, content identity, earned XP, or quiz
  metadata.
- `userStats`, `streaks`, quiz results, cache, badge definitions, leaderboard,
  and quiz definitions are server-managed for writes. Admin SDK writes bypass
  Firestore Security Rules; server authorization must therefore be enforced in
  backend endpoints and service credentials must stay private.
- Unmatched paths are denied.

## Required compatibility work before deployment

Current Flutter code still writes privileged fields directly to
`users/{uid}`. `lib/data/datasources/remote/firestore_user_service.dart`
updates XP, level, streak, badge, and content counters; creates their initial
values in the profile; and deletes the root profile during account deletion.
`lib/data/services/gamification_engine.dart` calls those client methods even
though `backend/app/api/v1/endpoints/gamification.py` already exposes server
operations for XP and streak. The new policy intentionally rejects those
client mutations. A later change must move all privileged mutations and
account deletion to authenticated, validated backend operations and update
the Flutter callers before rollout.

The proposed user update policy includes `favoriteGenres` and `preferences`
for compatibility with profile settings. Review each field's product need
and constrain nested values before deployment if these are used to store
security-sensitive state.

Collection documents are currently written directly by
`lib/data/repositories/collection_repository_impl.dart`. Their nested `content`
map is intentionally not deeply schema-validated in this draft, so it must
not be treated as trusted input by backend code. `xpEarned` and quiz fields
are frozen after creation; confirm existing app flows do not need client-side
updates to those fields before rollout.

## Emulator checks

`tests/firestore.rules.test.js` exercises the policy with authenticated and
unauthenticated users, owner and cross-user access, bootstrap defaults,
profile allowlists, protected gamification fields, root deletion, collection
ownership, and server-managed writes. The `firestore-rules` CI job is blocking
and runs the suite with the Firestore Emulator using the root `firebase.json`.

Run locally with `npm ci` followed by
`npx firebase emulators:exec --project collect-story-rules-test --only firestore
"npm run test:rules"`.
