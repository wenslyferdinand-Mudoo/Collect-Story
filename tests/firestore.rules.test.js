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

const projectId = 'collect-story-rules-test';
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
  xpEarned: 0,
  addedAt: null,
  updatedAt: null,
  quizCompleted: false,
  quizScore: null,
  source: null,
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
  await assertFails(setDoc(doc(alice, 'users/alice'), userDoc('alice', { displayName: 42 })));
  await assertFails(setDoc(doc(alice, 'users/alice'), userDoc('alice', { photoUrl: 42 })));
  await assertFails(setDoc(doc(alice, 'users/alice'), userDoc('alice', { createdAt: 'not-a-timestamp' })));
  await assertFails(setDoc(doc(alice, 'users/alice'), userDoc('alice', { favoriteGenres: 'drama' })));
  await assertFails(setDoc(doc(alice, 'users/alice'), userDoc('alice', { preferences: [] })));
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
  await assertFails(updateDoc(doc(alice, 'users/alice'), { displayName: 42 }));
  await assertFails(updateDoc(doc(alice, 'users/alice'), { photoUrl: 42 }));
  await assertFails(updateDoc(doc(alice, 'users/alice'), { lastLoginAt: 'not-a-timestamp' }));
  await assertFails(updateDoc(doc(alice, 'users/alice'), { favoriteGenres: 'drama' }));
  await assertFails(updateDoc(doc(alice, 'users/alice'), { preferences: [] }));
  for (const [field, value] of Object.entries({
    totalXp: 999999, xp: 999999, currentLevel: 99, levelTitle: 'Admin', currentStreak: 999,
    longestStreak: 999, totalMovies: 1000, totalSeries: 1000, totalAnime: 1000,
    totalManga: 1000, totalComics: 1000, totalWatchTimeMinutes: 100000,
    isPremium: true, badges: [{ id: 'admin' }], role: 'admin',
  })) {
    await assertFails(updateDoc(doc(alice, 'users/alice'), { [field]: value }), `field ${field}`);
  }
  await assertFails(deleteDoc(doc(alice, 'users/alice')));
});

test('collection creation validates the document schema and pins privileged fields to neutral defaults', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  let sequence = 0;

  const expectCreateFails = async (overrides) => {
    sequence += 1;
    const id = `movie_invalid_${sequence}`;
    await assertFails(setDoc(
      doc(alice, `users/alice/collection/${id}`),
      collectionItem('alice', { id, ...overrides }),
    ));
  };

  await assertSucceeds(setDoc(
    doc(alice, 'users/alice/collection/movie_valid_nested'),
    collectionItem('alice', {
      id: 'movie_valid_nested',
      content: {
        id: '42',
        title: 'Test movie',
        type: 'movie',
        genres: [],
        isAdult: false,
        popularity: 0,
        originalTitle: null,
        overview: null,
        posterPath: null,
        backdropPath: null,
        rating: null,
        releaseYear: null,
        releaseDate: null,
        runtime: null,
        status: null,
        originalLanguage: null,
        productionCountries: null,
        studio: null,
        episodeCount: null,
        seasonCount: null,
        platforms: null,
        voteCount: null,
      },
    }),
  ));

  await expectCreateFails({ xpEarned: 25 });
  await expectCreateFails({ xpEarned: '0' });
  await expectCreateFails({ quizCompleted: true });
  await expectCreateFails({ quizCompleted: 1 });
  await expectCreateFails({ quizScore: 100 });
  await expectCreateFails({ contentId: '' });
  await expectCreateFails({ contentId: 'x'.repeat(101) });
  await expectCreateFails({ contentType: 'unknown' });
  await expectCreateFails({ rating: 'unknown' });
  await expectCreateFails({ review: 'x'.repeat(501) });
  await expectCreateFails({ rewatchCount: -1 });
  await expectCreateFails({ recommendations: 'not-a-list' });
  await expectCreateFails({ isFavorite: 'true' });
  await expectCreateFails({
    content: {
      id: '42',
      title: 'Test movie',
      type: 'movie',
      genres: [],
      isAdult: false,
      popularity: 0,
      unexpectedPrivilege: true,
    },
  });
  await expectCreateFails({
    content: {
      id: 'different-id',
      title: 'Test movie',
      type: 'movie',
      genres: [],
      isAdult: false,
      popularity: 0,
    },
  });
  await expectCreateFails({
    content: {
      id: '42',
      title: 'Test movie',
      type: 'movie',
      genres: [],
      isAdult: false,
      popularity: 0,
      rating: 'not-numeric',
    },
  });
});

test('collection items allow owner CRUD while preserving ownership and protected fields', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  const bob = env.authenticatedContext('bob').firestore();
  const aliceItem = doc(alice, 'users/alice/collection/movie_42');
  await assertSucceeds(setDoc(aliceItem, collectionItem()));
  await assertSucceeds(getDoc(aliceItem));
  await assertSucceeds(getDocs(query(collection(alice, 'users/alice/collection'))));
  await assertSucceeds(updateDoc(aliceItem, { review: 'Great', isFavorite: true, updatedAt: 'now' }));
  await assertFails(setDoc(doc(alice, 'users/alice/collection/forged'), collectionItem('bob')));
  await assertFails(updateDoc(aliceItem, { userId: 'bob' }));
  await assertFails(updateDoc(aliceItem, { xpEarned: 999999, quizCompleted: true }));
  await assertFails(updateDoc(aliceItem, { rating: 'unknown' }));
  await assertFails(updateDoc(aliceItem, { review: 'x'.repeat(501) }));
  await assertFails(updateDoc(aliceItem, { rewatchCount: -1 }));
  await assertFails(updateDoc(aliceItem, { recommendations: 'not-a-list' }));
  await assertFails(updateDoc(aliceItem, { isFavorite: 'yes' }));
  await assertFails(getDoc(doc(bob, 'users/alice/collection/movie_42')));
  await assertFails(deleteDoc(doc(bob, 'users/alice/collection/movie_42')));
  await assertSucceeds(deleteDoc(aliceItem));
});

test('userQuizResults allow owner reads only and reject client writes on declared and undeclared paths', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  const bob = env.authenticatedContext('bob').firestore();

  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'userQuizResults/alice/result-1'), {
      userId: 'alice',
      score: 100,
    });
  });

  await assertSucceeds(getDoc(doc(alice, 'userQuizResults/alice/result-1')));
  await assertFails(getDoc(doc(bob, 'userQuizResults/alice/result-1')));
  await assertFails(setDoc(doc(alice, 'userQuizResults/alice/result-2'), {
    userId: 'alice',
    score: 100,
  }));
  // This deeper path is not declared by the rules and must remain denied.
  await assertFails(setDoc(doc(alice, 'userQuizResults/alice/results/result'), {
    userId: 'alice',
    score: 100,
  }));
});

test('server-managed collections reject all client writes', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  for (const path of ['userStats/alice', 'streaks/alice', 'badges/test', 'contentCache/test', 'leaderboards/test', 'quizzes/test']) {
    await assertFails(setDoc(doc(alice, path), { userId: 'alice', totalXp: 1 }));
  }
});
