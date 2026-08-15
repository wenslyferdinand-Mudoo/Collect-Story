#!/usr/bin/env python3
"""Deploy Firestore security rules via REST API."""
import os, json, urllib.request
from dotenv import load_dotenv
from pathlib import Path
from google.oauth2 import service_account
from google.auth.transport.requests import Request

BACKEND_DIR = Path(__file__).resolve().parent.parent
load_dotenv(BACKEND_DIR / ".env")

FIREBASE_PROJECT_ID = os.getenv("FIREBASE_PROJECT_ID", "")
FIREBASE_PRIVATE_KEY = os.getenv("FIREBASE_PRIVATE_KEY", "").replace("\\n", "\n")
FIREBASE_CLIENT_EMAIL = os.getenv("FIREBASE_CLIENT_EMAIL", "")

# Read firestore.rules
rules_file = BACKEND_DIR.parent / "firestore.rules"
with open(rules_file, "r") as f:
    rules_content = f.read()

# Get credentials
service_account_info = {
    "type": "service_account",
    "project_id": FIREBASE_PROJECT_ID,
    "private_key": FIREBASE_PRIVATE_KEY,
    "client_email": FIREBASE_CLIENT_EMAIL,
    "token_uri": "https://oauth2.googleapis.com/token",
}
creds = service_account.Credentials.from_service_account_info(
    service_account_info,
    scopes=["https://www.googleapis.com/auth/cloud-platform"],
)
creds.refresh(Request())

# Check if rules endpoint exists first, then deploy
for db_id in ["(default)", "default"]:
    # First try GET to see if endpoint exists
    get_url = f"https://firestore.googleapis.com/v1/projects/{FIREBASE_PROJECT_ID}/databases/{db_id}/rules"
    get_req = urllib.request.Request(
        get_url,
        headers={"Authorization": f"Bearer {creds.token}"},
        method="GET",
    )
    
    try:
        with urllib.request.urlopen(get_req, timeout=10) as resp:
            current_rules = json.loads(resp.read().decode())
            print(f"✓ Current rules found for database {db_id}")
            print(f"  Update time: {current_rules.get('updateTime')}")
    except urllib.error.HTTPError as e:
        if e.code == 404:
            print(f"✗ Rules endpoint not found for {db_id}: 404")
            continue
        else:
            print(f"✗ GET error for {db_id}: {e.code}")
            continue
    
    # Rules endpoint exists, try to deploy
    url = f"https://firestore.googleapis.com/v1/projects/{FIREBASE_PROJECT_ID}/databases/{db_id}/rules"
    body = json.dumps({"source": rules_content}).encode("utf-8")
    req = urllib.request.Request(
        url,
        data=body,
        headers={
            "Authorization": f"Bearer {creds.token}",
            "Content-Type": "application/json",
        },
        method="PUT",
    )

    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            result = json.loads(resp.read().decode())
            print(f"✓ Firestore rules deployed successfully!")
            print(f"  Database ID: {db_id}")
            print(f"  Name: {result.get('name')}")
            print(f"  Update time: {result.get('updateTime')}")
            break
    except urllib.error.HTTPError as e:
        print(f"✗ Failed to deploy rules for {db_id}: {e.code}")
        print(f"  Body: {e.read().decode()}")
    except Exception as e:
        print(f"✗ Error: {e}")
        break
