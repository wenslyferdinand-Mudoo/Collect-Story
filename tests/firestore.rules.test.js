// Ces tests valident la logique de firestore.rules sur l'émulateur. RulesTestContext.firestore() ne sélectionne pas de base nommée ; le ciblage de la base 'default' est vérifié par la validation de firebase.json en CI et par la console Firebase, pas par ces tests.
import fs from 'node:fs';
import { after, before, beforeEach, test } from 'node:test';
import assert from 'node:assert/strict';
import {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} from '@firebase/rules-unit-testing';
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
} from 'firebase/firestore';

const projectId = 'demo-collect-story-rules';
let env;

const userDoc = (uid = 'alice', overrides = {}) => ({
  id: uid,
  email: `${uid}@example.test`,
  displayName: 'Alice',
  photoUrl: null,
  createdAt: serverTimestamp(),
  lastLoginAt: serverTimestamp(),
  totalXp: 0,
  currentLevel: 1,
  levelTitle: 'Beginner Watcher',
  currentStreak: 0,
  longestStreak: 0,
  totalMovies: 0,
  totalSeries: 0,
  totalAnime: 0,
  totalManga: 0,
  totalComics: 0,
  totalWatchTimeMinutes: 0,
  favoriteGenres: [],
  isPremium: false,
  preferences: {},
  ...overrides,
});

const collectionItem = (uid = 'alice', overrides = {}) => ({
  id: 'movie_42',
  userId: uid,
  contentId: '42',
  contentType: 'movie',
  title: 'Test movie',
  posterPath: null,
  content: null,
  watchedDate: null,
  memoryTag: null,
  rating: null,
  recommendations: [],
  review: null,
  isFavorite: false,
  watchlist: false,
  isRewatched: false,
  rewatchCount: 0,
  addedAt: null,
  updatedAt: null,
  ...overrides,
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId,
    firestore: { rules: fs.readFileSync('firestore.rules', 'utf8') },
  });
});

beforeEach(async () => env.clearFirestore());
after(async () => env.cleanup());

test('default database denies an authoritative-field profile write', async () => {
  const alice = env.authenticatedContext('alice', { email: 'alice@example.test' }).firestore();
  await assertFails(setDoc(doc(alice, 'users/alice'), userDoc('alice', { xp: 5000 })));
});

test('default database accepts a compliant profile write', async () => {
  const alice = env.authenticatedContext('alice', { email: 'alice@example.test' }).firestore();
  await assertSucceeds(setDoc(doc(alice, 'users/alice'), userDoc()));
});

async function seedProfile() {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/alice'), userDoc());
  });
}

test('unauthenticated users cannot read or write user data', async () => {
  const db = env.unauthenticatedContext().firestore();
  await assertFails(getDoc(doc(db, 'users/alice')));
  await assertFails(setDoc(doc(db, 'users/alice'), userDoc()));
  await assertFails(getDocs(collection(db, 'users/alice/collection')));
});

test('Flutter bootstrap profile payload is accepted exactly, including nullable displayName and timezone map', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  // Mirrors FirestoreUserService.ensureUserDoc: Firebase values or empty/null
  // fallbacks, server timestamps, safe authority defaults, empty genres and UTC.
  const flutterPayload = userDoc('alice', {
    email: '',
    displayName: null,
    photoUrl: null,
    favoriteGenres: [],
    preferences: { timezone: 'UTC' },
  });
  await assertSucceeds(setDoc(doc(alice, 'users/alice'), flutterPayload));
});

test('owners can bootstrap and read their own profile; other users cannot read it', async () => {
  const alice = env.authenticatedContext('alice', { email: 'alice@example.test' }).firestore();
  const bob = env.authenticatedContext('bob', { email: 'bob@example.test' }).firestore();
  await assertSucceeds(setDoc(doc(alice, 'users/alice'), userDoc()));
  await assertSucceeds(getDoc(doc(alice, 'users/alice')));
  await assertFails(getDoc(doc(bob, 'users/alice')));
});

test('profile bootstrap rejects mismatched identity and unsafe initial privilege values', async () => {
  const alice = env.authenticatedContext('alice', { email: 'alice@example.test' }).firestore();
  await assertFails(setDoc(doc(alice, 'users/bob'), userDoc('bob')));
  await assertFails(setDoc(doc(alice, 'users/alice'), userDoc('alice', { isPremium: true })));
  await assertFails(setDoc(doc(alice, 'users/alice'), userDoc('alice', { totalXp: 5000 })));
  await assertFails(setDoc(doc(alice, 'users/alice'), userDoc('alice', { xp: 5000 })));
  await assertFails(setDoc(doc(alice, 'users/alice'), userDoc('alice', { role: 'admin' })));
});

test('displayName accepts null and bounded strings, rejects wrong types and overlength', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  await seedProfile();
  const ref = doc(alice, 'users/alice');
  await assertSucceeds(updateDoc(ref, { displayName: null }));
  await assertSucceeds(updateDoc(ref, { displayName: 'A' }));
  await assertFails(updateDoc(ref, { displayName: 42 }));
  await assertFails(updateDoc(ref, { displayName: 'x'.repeat(257) }));
});

test('email accepts empty and bounded strings, rejects wrong types and overlength', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  await seedProfile();
  const ref = doc(alice, 'users/alice');
  await assertSucceeds(updateDoc(ref, { email: '' }));
  await assertSucceeds(updateDoc(ref, { email: 'a'.repeat(320) }));
  await assertFails(updateDoc(ref, { email: 42 }));
  await assertFails(updateDoc(ref, { email: 'a'.repeat(321) }));
});

test('photoUrl accepts null and HTTPS, rejects wrong types, HTTP, javascript and overlength', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  await seedProfile();
  const ref = doc(alice, 'users/alice');
  await assertSucceeds(updateDoc(ref, { photoUrl: null }));
  await assertSucceeds(updateDoc(ref, { photoUrl: 'https://example.test/avatar.png' }));
  await assertFails(updateDoc(ref, { photoUrl: 42 }));
  await assertFails(updateDoc(ref, { photoUrl: `https://${'a'.repeat(2042)}` }));
  await assertFails(updateDoc(ref, { photoUrl: 'http://example.test/avatar.png' }));
  await assertFails(updateDoc(ref, { photoUrl: 'javascript:alert(1)' }));
});

test('legacy HTTP photoUrl does not block an unrelated profile-field update', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/alice'), userDoc('alice', {
      photoUrl: 'http://legacy.example.test/avatar.png',
    }));
  });
  await assertSucceeds(updateDoc(doc(alice, 'users/alice'), { displayName: 'Updated' }));
});

test('favoriteGenres allows only an empty list on client create and update', async () => {
  const alice = env.authenticatedContext('alice').firestore();

  await assertSucceeds(setDoc(doc(alice, 'users/alice'), userDoc('alice', {
    favoriteGenres: [],
  })));

  await assertFails(setDoc(doc(alice, 'users/bob'), userDoc('bob', {
    favoriteGenres: ['drama'],
  })));
  await assertFails(setDoc(doc(alice, 'users/charlie'), userDoc('charlie', {
    favoriteGenres: 'drama',
  })));

  const ref = doc(alice, 'users/alice');
  await assertFails(updateDoc(ref, { favoriteGenres: ['drama'] }));
  await assertFails(updateDoc(ref, { favoriteGenres: 'drama' }));
});

test('legacy favoriteGenres does not block unrelated owner updates; other UIDs remain isolated', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  const legacy = env.authenticatedContext('legacy').firestore();

  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/legacy'), userDoc('legacy', {
      favoriteGenres: ['Action'],
    }));
  });

  await assertFails(updateDoc(doc(alice, 'users/legacy'), {
    displayName: 'Unauthorized update',
  }));
  await assertSucceeds(updateDoc(doc(legacy, 'users/legacy'), {
    displayName: 'Legacy profile updated',
  }));
});

test('legacy profile owner can purge favoriteGenres to an empty list', async () => {
  const legacy = env.authenticatedContext('legacy').firestore();

  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/legacy'), userDoc('legacy', {
      favoriteGenres: ['Action'],
    }));
  });

  await assertSucceeds(updateDoc(doc(legacy, 'users/legacy'), {
    favoriteGenres: [],
  }));
});

test('legacy profile owner cannot replace favoriteGenres with a non-empty list', async () => {
  const legacy = env.authenticatedContext('legacy').firestore();

  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/legacy'), userDoc('legacy', {
      favoriteGenres: ['Action'],
    }));
  });

  await assertFails(updateDoc(doc(legacy, 'users/legacy'), {
    favoriteGenres: ['Action', 'Drame'],
  }));
});

test('legacy favoriteGenres can transition to empty in a multi-field owner update', async () => {
  const owner = env.authenticatedContext('legacy-transition').firestore();

  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/legacy-transition'), userDoc('legacy-transition', {
      favoriteGenres: ['Action'],
    }));
  });

  await assertSucceeds(updateDoc(doc(owner, 'users/legacy-transition'), {
    favoriteGenres: [],
    displayName: 'Legacy genres purged',
  }));
});

test('preferences accepts empty map or timezone only and rejects wrong types, extra keys and overlength', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  await seedProfile();
  const ref = doc(alice, 'users/alice');
  await assertSucceeds(updateDoc(ref, { preferences: {} }));
  await assertSucceeds(updateDoc(ref, { preferences: { timezone: 'UTC' } }));
  await assertFails(updateDoc(ref, { preferences: [] }));
  await assertFails(updateDoc(ref, { preferences: { timezone: 42 } }));
  await assertFails(updateDoc(ref, { preferences: { timezone: 'x'.repeat(65) } }));
  await assertFails(updateDoc(ref, { preferences: { timezone: 'UTC', theme: 'dark' } }));
});

test('lastLoginAt accepts timestamps and rejects non-timestamp values', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  await seedProfile();
  const ref = doc(alice, 'users/alice');
  await assertSucceeds(updateDoc(ref, { lastLoginAt: serverTimestamp() }));
  await assertFails(updateDoc(ref, { lastLoginAt: '2026-12-15T00:00:00Z' }));
});

test('profile updates validate only affected fields and preserve allowlist and authoritative fields', async () => {
  const alice = env.authenticatedContext('alice', { email: 'alice@example.test' }).firestore();
  await seedProfile();
  const ref = doc(alice, 'users/alice');
  await assertSucceeds(updateDoc(ref, {
    displayName: 'New name',
    photoUrl: 'https://example.test/avatar.png',
    lastLoginAt: serverTimestamp(),
    favoriteGenres: [],
    preferences: { timezone: 'America/Port-au-Prince' },
  }));
  await assertFails(updateDoc(ref, { email: 'attacker@example.test' }));
  for (const [field, value] of Object.entries({
    totalXp: 999999, xp: 999999, level: 99, currentLevel: 99,
    levelTitle: 'Admin', currentStreak: 999, streak: 999,
    longestStreak: 999, totalMovies: 1000, totalSeries: 1000, totalAnime: 1000,
    totalManga: 1000, totalComics: 1000, totalWatchTimeMinutes: 100000,
    isPremium: true, premium: true, badges: [{ id: 'admin' }],
    dailyXpDate: '2026-12-12', dailyXpAwarded: 500,
    perfectQuizCount: 100, totalReviews: 100, totalMemoryTags: 100,
    role: 'admin',
  })) {
    await assertFails(updateDoc(ref, { [field]: value }), `field ${field}`);
  }
  await assertFails(deleteDoc(ref));
});

test('collection items are readable by owner but all client mutations are denied', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  const bob = env.authenticatedContext('bob').firestore();
  const aliceItem = doc(alice, 'users/alice/collection/movie_42');
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/alice/collection/movie_42'), collectionItem());
  });
  await assertSucceeds(getDoc(aliceItem));
  await assertSucceeds(getDocs(query(collection(alice, 'users/alice/collection'))));
  await assertFails(setDoc(doc(alice, 'users/alice/collection/forged'), collectionItem()));
  await assertFails(updateDoc(aliceItem, { review: 'Great' }));
  await assertFails(updateDoc(aliceItem, { isFavorite: true }));
  await assertFails(updateDoc(aliceItem, { xpEarned: 999999, quizCompleted: true, quizScore: 100 }));
  await assertFails(deleteDoc(aliceItem));
  await assertFails(getDoc(doc(bob, 'users/alice/collection/movie_42')));
  await assertFails(deleteDoc(doc(bob, 'users/alice/collection/movie_42')));
});

test('server-managed collections reject all client writes', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  await assertFails(getDoc(doc(alice, 'quizzes/test')));
  for (const path of ['userStats/alice', 'streaks/alice', 'badges/test', 'contentCache/test', 'leaderboards/test', 'quizzes/test', 'userQuizResults/alice', 'userQuizResults/alice/results/result', 'users/alice/xpHistory/event-1']) {
    await assertFails(setDoc(doc(alice, path), { userId: 'alice', totalXp: 1 }));
  }
});

test('XP history is readable only by its owner and cannot be client-written', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  const bob = env.authenticatedContext('bob').firestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/alice/xpHistory/server-event'), {
      eventId: 'server-event', source: 'collection_item', awardedXp: 25,
    });
  });
  await assertSucceeds(getDoc(doc(alice, 'users/alice/xpHistory/server-event')));
  await assertFails(getDoc(doc(bob, 'users/alice/xpHistory/server-event')));
  await assertFails(setDoc(doc(alice, 'users/alice/xpHistory/forged'), {
    eventId: 'forged', source: 'client', awardedXp: 100000,
  }));
  await assertFails(updateDoc(doc(alice, 'users/alice/xpHistory/server-event'), {
    awardedXp: 100000,
  }));
});

test('server session records cannot be read or mutated by any client', async () => {
  const path = 'users/alice/authSessions/synthetic-session';
  await env.withSecurityRulesDisabled(async context => {
    await setDoc(doc(context.firestore(), path), { refresh_hash: 'synthetic', revoked: false });
  });
  for (const db of [
    env.authenticatedContext('alice', { email: 'alice@example.test' }).firestore(),
    env.authenticatedContext('bob', { email: 'bob@example.test' }).firestore(),
    env.unauthenticatedContext().firestore(),
  ]) {
    await assertFails(getDoc(doc(db, path)));
    await assertFails(getDocs(collection(db, 'users/alice/authSessions')));
    await assertFails(setDoc(doc(db, 'users/alice/authSessions/new'), { revoked: false }));
    await assertFails(updateDoc(doc(db, path), { revoked: false }));
    await assertFails(deleteDoc(doc(db, path)));
  }
});

test('viewing history request markers are server-only, even after deletion', async () => {
  const path = 'users/alice/viewingHistoryRequests/synthetic-request';
  await env.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), path), { entryId: 'opaque-synthetic' });
  });
  for (const db of [
    env.authenticatedContext('alice', { email: 'alice@example.test' }).firestore(),
    env.authenticatedContext('bob', { email: 'bob@example.test' }).firestore(),
    env.unauthenticatedContext().firestore(),
  ]) {
    await assertFails(getDoc(doc(db, path)));
    await assertFails(getDocs(collection(db, 'users/alice/viewingHistoryRequests')));
    await assertFails(setDoc(doc(db, 'users/alice/viewingHistoryRequests/new'), { entryId: 'fake' }));
    await assertFails(updateDoc(doc(db, path), { entryId: 'fake' }));
    await assertFails(deleteDoc(doc(db, path)));
  }
});

test('account deletion lock denies stale profile writes, including re-bootstrap', async () => {
  const alice = env.authenticatedContext('alice', { email: 'alice@example.test' }).firestore();
  const bob = env.authenticatedContext('bob', { email: 'bob@example.test' }).firestore();
  await env.withSecurityRulesDisabled(async ctx => {
    await setDoc(doc(ctx.firestore(), 'accountDeletionLocks/alice'), { status: 'pending' });
  });
  await assertFails(setDoc(doc(alice, 'users/alice'), userDoc('alice')));
  await env.withSecurityRulesDisabled(async ctx => {
    await setDoc(doc(ctx.firestore(), 'users/alice'), userDoc('alice'));
  });
  await assertFails(updateDoc(doc(alice, 'users/alice'), { displayName: 'Late write' }));
  await assertSucceeds(setDoc(doc(bob, 'users/bob'), userDoc('bob')));
});

test('deletion lock is invisible and immutable to direct clients', async () => {
  await env.withSecurityRulesDisabled(async ctx => {
    await setDoc(doc(ctx.firestore(), 'accountDeletionLocks/alice'), { status: 'completed' });
  });
  for (const db of [env.authenticatedContext('alice').firestore(), env.authenticatedContext('bob').firestore(), env.unauthenticatedContext().firestore()]) {
    await assertFails(getDoc(doc(db, 'accountDeletionLocks/alice')));
    await assertFails(setDoc(doc(db, 'accountDeletionLocks/alice'), {status: 'fake'}));
    await assertFails(deleteDoc(doc(db, 'accountDeletionLocks/alice')));
  }
});
