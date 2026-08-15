#!/usr/bin/env python3
"""
Collect Story — Firebase Firestore Diagnostic Script
=====================================================
Tests real read/write operations against Firestore using the Admin SDK.

Usage:
    cd backend
    python scripts/diagnose_firestore.py

Each test prints PASS or FAIL with details.
"""

import os
import sys
import time
import uuid
from pathlib import Path

# ── Load .env ──────────────────────────────────────────────────────────────
from dotenv import load_dotenv

BACKEND_DIR = Path(__file__).resolve().parent.parent
load_dotenv(BACKEND_DIR / ".env")

# ── Firebase Admin SDK ─────────────────────────────────────────────────────
import firebase_admin
from firebase_admin import credentials as fb_credentials, firestore
from google.oauth2 import service_account

FIREBASE_PROJECT_ID = os.getenv("FIREBASE_PROJECT_ID", "")
FIREBASE_PRIVATE_KEY = os.getenv("FIREBASE_PRIVATE_KEY", "").replace("\\n", "\n")
FIREBASE_CLIENT_EMAIL = os.getenv("FIREBASE_CLIENT_EMAIL", "")

if not FIREBASE_PROJECT_ID or not FIREBASE_PRIVATE_KEY or not FIREBASE_CLIENT_EMAIL:
    print("FAIL: Missing Firebase Admin SDK credentials in .env")
    print(f"  FIREBASE_PROJECT_ID = {'set' if FIREBASE_PROJECT_ID else 'MISSING'}")
    print(f"  FIREBASE_PRIVATE_KEY = {'set' if FIREBASE_PRIVATE_KEY else 'MISSING'}")
    print(f"  FIREBASE_CLIENT_EMAIL = {'set' if FIREBASE_CLIENT_EMAIL else 'MISSING'}")
    sys.exit(1)

# ── Colors ─────────────────────────────────────────────────────────────────
GREEN = "\033[92m"
RED = "\033[91m"
YELLOW = "\033[93m"
RESET = "\033[0m"
BOLD = "\033[1m"


def pass_msg(test_name: str, detail: str = ""):
    print(f"  {GREEN}PASS{RESET} — {test_name}" + (f" ({detail})" if detail else ""))


def fail_msg(test_name: str, error: str):
    print(f"  {RED}FAIL{RESET} — {test_name}: {error}")


def section(title: str):
    print(f"\n{BOLD}{YELLOW}{'─' * 60}{RESET}")
    print(f"{BOLD}{YELLOW}  {title}{RESET}")
    print(f"{BOLD}{YELLOW}{'─' * 60}{RESET}")


# ── Initialize Firebase ────────────────────────────────────────────────────
section("FIREBASE INITIALIZATION")

try:
    firebase_admin.get_app()
    pass_msg("Firebase already initialized")
except ValueError:
    try:
        service_account_info = {
            "type": "service_account",
            "project_id": FIREBASE_PROJECT_ID,
            "private_key": FIREBASE_PRIVATE_KEY,
            "client_email": FIREBASE_CLIENT_EMAIL,
            "token_uri": "https://oauth2.googleapis.com/token",
        }
        cred = fb_credentials.Certificate(service_account_info)
        firebase_admin.initialize_app(cred, {"projectId": FIREBASE_PROJECT_ID})
        pass_msg("Firebase Admin SDK initialized", f"project={FIREBASE_PROJECT_ID}")
    except Exception as e:
        fail_msg("Firebase Admin SDK initialization", str(e))
        sys.exit(1)

# Create Firestore client with correct database ID ('default' not '(default)')
_gcp_creds = service_account.Credentials.from_service_account_info(
    {
        "type": "service_account",
        "project_id": FIREBASE_PROJECT_ID,
        "private_key": FIREBASE_PRIVATE_KEY,
        "client_email": FIREBASE_CLIENT_EMAIL,
        "token_uri": "https://oauth2.googleapis.com/token",
    },
    scopes=["https://www.googleapis.com/auth/datastore"],
)
db = firestore.Client(
    project=FIREBASE_PROJECT_ID,
    credentials=_gcp_creds,
    database="default",
)

# ── Test 1: Firestore Read ─────────────────────────────────────────────────
section("TEST 1: FIRESTORE READ")

test_read_ok = False
try:
    # Try to read from a collection that should exist
    docs = list(db.collection("users").limit(1).stream())
    pass_msg("Firestore read", f"users collection returned {len(docs)} doc(s)")
    test_read_ok = True
except Exception as e:
    fail_msg("Firestore read", str(e))
    if "database (default) does not exist" in str(e).lower() or "NOT_FOUND" in str(e):
        print(f"\n  {RED}>> Firestore Database is NOT created in Firebase Console!{RESET}")
        print(f"  {YELLOW}>> Go to: https://console.firebase.google.com/project/{FIREBASE_PROJECT_ID}/firestore{RESET}")
        print(f"  {YELLOW}>> Click 'Create database' → Start in production mode or test mode{RESET}")

# ── Test 2: Firestore Write ────────────────────────────────────────────────
section("TEST 2: FIRESTORE WRITE")

test_write_ok = False
test_doc_id = f"diag_test_{uuid.uuid4().hex[:8]}"
try:
    # Write a test document
    test_data = {
        "testId": test_doc_id,
        "message": "Diagnostic test write",
        "timestamp": firestore.SERVER_TIMESTAMP,
        "createdAt": firestore.SERVER_TIMESTAMP,
    }
    db.collection("_diagnostics").document(test_doc_id).set(test_data)

    # Verify it was written
    doc = db.collection("_diagnostics").document(test_doc_id).get()
    if doc.exists:
        pass_msg("Firestore write + readback", f"docId={test_doc_id}")
        test_write_ok = True
    else:
        fail_msg("Firestore write readback", "Document does not exist after set()")

    # Cleanup
    db.collection("_diagnostics").document(test_doc_id).delete()
except Exception as e:
    fail_msg("Firestore write", str(e))
    if "database (default) does not exist" in str(e).lower() or "NOT_FOUND" in str(e):
        print(f"\n  {RED}>> Firestore Database is NOT created in Firebase Console!{RESET}")
        print(f"  {YELLOW}>> Go to: https://console.firebase.google.com/project/{FIREBASE_PROJECT_ID}/firestore{RESET}")
        print(f"  {YELLOW}>> Click 'Create database' → Start in production mode or test mode{RESET}")

# ── Test 3: Firestore Delete ───────────────────────────────────────────────
section("TEST 3: FIRESTORE DELETE")

test_delete_ok = False
if test_write_ok:
    try:
        # Write then delete
        del_id = f"diag_del_{uuid.uuid4().hex[:8]}"
        db.collection("_diagnostics").document(del_id).set({"temp": True})
        db.collection("_diagnostics").document(del_id).delete()
        doc = db.collection("_diagnostics").document(del_id).get()
        if not doc.exists:
            pass_msg("Firestore delete", f"docId={del_id} confirmed deleted")
            test_delete_ok = True
        else:
            fail_msg("Firestore delete", "Document still exists after delete()")
    except Exception as e:
        fail_msg("Firestore delete", str(e))
else:
    print(f"  {YELLOW}SKIP{RESET} — Firestore write failed, cannot test delete")

# ── Test 4: Badges Retrieval ───────────────────────────────────────────────
section("TEST 4: BADGES RETRIEVAL")

test_badges_ok = False
try:
    # Try reading from badges collection
    badges_docs = list(db.collection("badges").limit(10).stream())
    pass_msg("Badges collection read", f"{len(badges_docs)} badge definition(s) found")
    test_badges_ok = True

    # Also try userStats for a test user
    stats_doc = db.collection("userStats").document("diag_test_user").get()
    if stats_doc.exists:
        badges = stats_doc.to_dict().get("badges", [])
        pass_msg("User badges read", f"{len(badges)} badge(s) for test user")
    else:
        pass_msg("User badges read", "No userStats doc for test user (expected)")
except Exception as e:
    fail_msg("Badges retrieval", str(e))

# ── Test 5: XP / Gamification Stats ────────────────────────────────────────
section("TEST 5: XP / GAMIFICATION STATS")

test_xp_ok = False
try:
    # Read userStats collection
    stats_doc = db.collection("userStats").document("diag_test_user").get()
    if stats_doc.exists:
        data = stats_doc.to_dict()
        xp = data.get("totalXp", 0)
        level = data.get("currentLevel", 1)
        pass_msg("XP stats read", f"XP={xp}, Level={level}")
    else:
        # Try writing initial stats
        db.collection("userStats").document("diag_test_user").set({
            "totalXp": 0,
            "currentLevel": 1,
            "badges": [],
            "createdAt": firestore.SERVER_TIMESTAMP,
        })
        pass_msg("XP stats write", "Created initial userStats doc for test user")
    test_xp_ok = True
except Exception as e:
    fail_msg("XP / gamification stats", str(e))

# ── Test 6: Viewing History ────────────────────────────────────────────────
section("TEST 6: VIEWING HISTORY")

test_history_ok = False
try:
    # Read viewingHistory collection
    history_docs = list(
        db.collection("viewingHistory")
        .where("userId", "==", "diag_test_user")
        .limit(10)
        .stream()
    )
    pass_msg("Viewing history read", f"{len(history_docs)} entr(ies) for test user")

    # Try writing a test entry
    test_entry = {
        "userId": "diag_test_user",
        "contentId": "diag_test_content",
        "contentType": "movie",
        "title": "Diagnostic Test Movie",
        "viewedAt": firestore.SERVER_TIMESTAMP,
        "createdAt": firestore.SERVER_TIMESTAMP,
    }
    doc_ref = db.collection("viewingHistory").document()
    doc_ref.set(test_entry)
    pass_msg("Viewing history write", f"entryId={doc_ref.id}")

    # Cleanup
    doc_ref.delete()
    pass_msg("Viewing history cleanup", "Test entry deleted")
    test_history_ok = True
except Exception as e:
    fail_msg("Viewing history", str(e))

# ── Test 7: Collections ────────────────────────────────────────────────────
section("TEST 7: COLLECTIONS")

test_collections_ok = False
try:
    coll_docs = list(
        db.collection("collections")
        .where("userId", "==", "diag_test_user")
        .limit(10)
        .stream()
    )
    pass_msg("Collections read", f"{len(coll_docs)} item(s) for test user")

    # Write test
    test_item = {
        "userId": "diag_test_user",
        "contentId": "diag_test_content",
        "contentType": "movie",
        "title": "Diagnostic Test Movie",
        "createdAt": firestore.SERVER_TIMESTAMP,
    }
    coll_ref = db.collection("collections").document()
    coll_ref.set(test_item)
    pass_msg("Collections write", f"itemId={coll_ref.id}")
    coll_ref.delete()
    pass_msg("Collections cleanup", "Test item deleted")
    test_collections_ok = True
except Exception as e:
    fail_msg("Collections", str(e))

# ── Test 8: Quiz Persistence ───────────────────────────────────────────────
section("TEST 8: QUIZ PERSISTENCE")

test_quiz_ok = False
try:
    # Read quizzes collection
    quiz_docs = list(db.collection("quizzes").limit(10).stream())
    pass_msg("Quizzes read", f"{len(quiz_docs)} quiz definition(s) found")

    # Write a test quiz result
    test_result = {
        "userId": "diag_test_user",
        "quizId": "diag_test_quiz",
        "score": 100,
        "correctAnswers": 5,
        "totalQuestions": 5,
        "createdAt": firestore.SERVER_TIMESTAMP,
    }
    result_ref = db.collection("userQuizResults").document()
    result_ref.set(test_result)
    pass_msg("Quiz result write", f"resultId={result_ref.id}")

    # Read it back
    read_back = result_ref.get()
    if read_back.exists:
        data = read_back.to_dict()
        pass_msg("Quiz result readback", f"score={data.get('score')}")
    else:
        fail_msg("Quiz result readback", "Document not found after write")

    # Cleanup
    result_ref.delete()
    pass_msg("Quiz result cleanup", "Test result deleted")
    test_quiz_ok = True
except Exception as e:
    fail_msg("Quiz persistence", str(e))

# ── Cleanup test data ──────────────────────────────────────────────────────
section("CLEANUP")

try:
    # Delete the test userStats doc if we created it
    db.collection("userStats").document("diag_test_user").delete()
    pass_msg("Cleanup userStats", "test user doc deleted")
except Exception:
    pass

# ── Summary ────────────────────────────────────────────────────────────────
section("SUMMARY")

results = {
    "Firestore Read": test_read_ok,
    "Firestore Write": test_write_ok,
    "Firestore Delete": test_delete_ok,
    "Badges Retrieval": test_badges_ok,
    "XP / Gamification Stats": test_xp_ok,
    "Viewing History": test_history_ok,
    "Collections": test_collections_ok,
    "Quiz Persistence": test_quiz_ok,
}

all_pass = True
for test_name, ok in results.items():
    status = f"{GREEN}PASS{RESET}" if ok else f"{RED}FAIL{RESET}"
    print(f"  {status} — {test_name}")
    if not ok:
        all_pass = False

print()
if all_pass:
    print(f"{GREEN}{BOLD}✓ ALL TESTS PASSED — Firestore is fully operational!{RESET}")
    sys.exit(0)
else:
    failed = [name for name, ok in results.items() if not ok]
    print(f"{RED}{BOLD}✗ {len(failed)} TEST(S) FAILED:{RESET}")
    for name in failed:
        print(f"  {RED}  - {name}{RESET}")

    if not test_read_ok and not test_write_ok:
        print(f"\n{YELLOW}{BOLD}ROOT CAUSE: Firestore Database is not created in Firebase Console.{RESET}")
        print(f"{YELLOW}Fix: https://console.firebase.google.com/project/{FIREBASE_PROJECT_ID}/firestore{RESET}")
        print(f"{YELLOW}     Click 'Create database' → choose mode → done.{RESET}")

    sys.exit(1)
