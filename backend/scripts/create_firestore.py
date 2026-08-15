#!/usr/bin/env python3
"""
Create Firestore Database for project collect-story using the Admin SDK
service account credentials.

This uses the Firestore Admin API (v1) to create a (default) Firestore
database in NATIVE mode.

Usage:
    cd backend
    python scripts/create_firestore.py
"""

import os
import sys
import json
import time
from pathlib import Path
from google.oauth2 import service_account
from google.auth.transport.requests import Request
import urllib.request
import urllib.error

# ── Load .env ──────────────────────────────────────────────────────────────
from dotenv import load_dotenv

BACKEND_DIR = Path(__file__).resolve().parent.parent
load_dotenv(BACKEND_DIR / ".env")

FIREBASE_PROJECT_ID = os.getenv("FIREBASE_PROJECT_ID", "")
FIREBASE_PRIVATE_KEY = os.getenv("FIREBASE_PRIVATE_KEY", "").replace("\\n", "\n")
FIREBASE_CLIENT_EMAIL = os.getenv("FIREBASE_CLIENT_EMAIL", "")

if not all([FIREBASE_PROJECT_ID, FIREBASE_PRIVATE_KEY, FIREBASE_CLIENT_EMAIL]):
    print("FAIL: Missing Firebase credentials in .env")
    sys.exit(1)

# ── Build service account credentials ──────────────────────────────────────
service_account_info = {
    "type": "service_account",
    "project_id": FIREBASE_PROJECT_ID,
    "private_key": FIREBASE_PRIVATE_KEY,
    "client_email": FIREBASE_CLIENT_EMAIL,
    "token_uri": "https://oauth2.googleapis.com/token",
}

creds = service_account.Credentials.from_service_account_info(
    service_account_info,
    scopes=[
        "https://www.googleapis.com/auth/datastore",
        "https://www.googleapis.com/auth/cloud-platform",
    ],
)

creds.refresh(Request())
access_token = creds.token

print(f"Project: {FIREBASE_PROJECT_ID}")
print(f"Service account: {FIREBASE_CLIENT_EMAIL}")
print(f"Access token: {access_token[:20]}...")
print()

# ── Check if database already exists ───────────────────────────────────────
print("Checking if Firestore database exists...")

check_url = f"https://firestore.googleapis.com/v1/projects/{FIREBASE_PROJECT_ID}/databases/(default)"
check_req = urllib.request.Request(check_url, method="GET")
check_req.add_header("Authorization", f"Bearer {access_token}")

try:
    with urllib.request.urlopen(check_req, timeout=15) as resp:
        data = json.loads(resp.read().decode())
        state = data.get("state", "UNKNOWN")
        print(f"Database already exists! State: {state}")
        if state == "READY":
            print("PASS — Firestore database is READY")
            sys.exit(0)
        else:
            print(f"Database exists but state is {state}. Waiting...")
except urllib.error.HTTPError as e:
    if e.code == 404:
        print("Database does not exist. Creating...")
    else:
        body = e.read().decode()
        print(f"Error checking database: {e.code} {body}")
        sys.exit(1)

# ── Create the database ────────────────────────────────────────────────────
# Use the Firestore Admin API to create a native mode database
create_url = f"https://firestore.googleapis.com/v1/projects/{FIREBASE_PROJECT_ID}/databases"

payload = json.dumps({
    "name": f"projects/{FIREBASE_PROJECT_ID}/databases/(default)",
    "locationId": "nam5",  # US multi-region
    "type": "FIRESTORE_NATIVE",
}).encode()

create_req = urllib.request.Request(create_url, data=payload, method="POST")
create_req.add_header("Authorization", f"Bearer {access_token}")
create_req.add_header("Content-Type", "application/json")

try:
    with urllib.request.urlopen(create_req, timeout=30) as resp:
        result = json.loads(resp.read().decode())
        print(f"Create operation started: {json.dumps(result, indent=2)}")
        operation_name = result.get("name", "")
        print(f"Operation: {operation_name}")
except urllib.error.HTTPError as e:
    body = e.read().decode()
    print(f"Error creating database: {e.code}")
    print(f"Response: {body}")

    # Check if it's because it already exists or a permission issue
    if "already exists" in body.lower():
        print("Database already exists (concurrent creation). Continuing...")
    elif "permission" in body.lower() or "403" in str(e.code):
        print("\n>> The service account doesn't have permission to create databases.")
        print(">> You need to create it manually in the Firebase Console:")
        print(f">> https://console.firebase.google.com/project/{FIREBASE_PROJECT_ID}/firestore")
    sys.exit(1)
except Exception as e:
    print(f"Unexpected error: {e}")
    sys.exit(1)

# ── Poll for completion ────────────────────────────────────────────────────
if operation_name:
    print("\nWaiting for database creation to complete...")
    for i in range(12):
        time.sleep(5)
        poll_url = f"https://firestore.googleapis.com/v1/{operation_name}"
        poll_req = urllib.request.Request(poll_url, method="GET")
        poll_req.add_header("Authorization", f"Bearer {access_token}")

        try:
            with urllib.request.urlopen(poll_req, timeout=10) as resp:
                op_data = json.loads(resp.read().decode())
                done = op_data.get("done", False)
                print(f"  [{i+1}/12] done={done}")

                if done:
                    if "error" in op_data:
                        print(f"  Operation failed: {op_data['error']}")
                        sys.exit(1)
                    else:
                        print("  PASS — Firestore database created successfully!")
                        sys.exit(0)
        except urllib.error.HTTPError as e:
            print(f"  [{i+1}/12] Poll error: {e.code}")
            continue

    print("  Timeout — operation may still be in progress. Check Firebase Console.")
    sys.exit(0)
