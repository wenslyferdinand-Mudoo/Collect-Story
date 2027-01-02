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

test('unauthenticated users cannot read or write user data', async () => {
  const db = env.unauthenticatedContext().firestore();
  await assertFails(getDoc(doc(db, 'users/alice')));
  await assertFails(setDoc(doc(db, 'users/alice'), userDoc()));
  await assertFails(getDocs(collection(db, 'users/alice/collection')));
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

test('profile updates are limited to safe profile fields and auth email', async () => {
  const alice = env.authenticatedContext('alice', { email: 'alice@example.test' }).firestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'users/alice'), userDoc());
  });
  await assertSucceeds(updateDoc(doc(alice, 'users/alice'), {
    displayName: 'New name', photoUrl: 'https://example.test/avatar.png',
    lastLoginAt: serverTimestamp(), favoriteGenres: ['drama'], preferences: { theme: 'dark' },
  }));
  await assertFails(updateDoc(doc(alice, 'users/alice'), { email: 'attacker@example.test' }));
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
    await assertFails(updateDoc(doc(alice, 'users/alice'), { [field]: value }), `field ${field}`);
  }
  await assertFails(deleteDoc(doc(alice, 'users/alice')));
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
