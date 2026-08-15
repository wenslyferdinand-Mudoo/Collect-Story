#!/usr/bin/env python3
"""Quick check: query Firestore Admin API for database status."""
import os, json, urllib.request, urllib.error
from dotenv import load_dotenv
from pathlib import Path
from google.oauth2 import service_account
from google.auth.transport.requests import Request

load_dotenv(Path(__file__).resolve().parent.parent / ".env")

PROJECT_ID = os.getenv("FIREBASE_PROJECT_ID", "")
PRIVATE_KEY = os.getenv("FIREBASE_PRIVATE_KEY", "").replace("\\n", "\n")
CLIENT_EMAIL = os.getenv("FIREBASE_CLIENT_EMAIL", "")

print(f"Project ID: {PROJECT_ID}")
print(f"Client email: {CLIENT_EMAIL}")
print(f"Private key starts with: {PRIVATE_KEY[:40]}...")
print()

creds = service_account.Credentials.from_service_account_info(
    {
        "type": "service_account",
        "project_id": PROJECT_ID,
        "private_key": PRIVATE_KEY,
        "client_email": CLIENT_EMAIL,
        "token_uri": "https://oauth2.googleapis.com/token",
    },
    scopes=["https://www.googleapis.com/auth/cloud-platform"],
)
creds.refresh(Request())

# List all databases
url = f"https://firestore.googleapis.com/v1/projects/{PROJECT_ID}/databases"
req = urllib.request.Request(url, headers={"Authorization": f"Bearer {creds.token}"})

try:
    with urllib.request.urlopen(req, timeout=15) as resp:
        data = json.loads(resp.read().decode())
        print(f"GET databases response: {json.dumps(data, indent=2)}")
except urllib.error.HTTPError as e:
    body = e.read().decode()
    print(f"GET databases error: {e.code}")
    print(f"Body: {body}")

# Also try the specific (default) database
url2 = f"https://firestore.googleapis.com/v1/projects/{PROJECT_ID}/databases/(default)"
req2 = urllib.request.Request(url2, headers={"Authorization": f"Bearer {creds.token}"})

try:
    with urllib.request.urlopen(req2, timeout=15) as resp:
        data = json.loads(resp.read().decode())
        print(f"\nGET (default) database: {json.dumps(data, indent=2)}")
except urllib.error.HTTPError as e:
    body = e.read().decode()
    print(f"\nGET (default) error: {e.code}")
    print(f"Body: {body}")

# Also try listing via gcloud resource manager to verify project access
url3 = f"https://cloudresourcemanager.googleapis.com/v1/projects/{PROJECT_ID}"
req3 = urllib.request.Request(url3, headers={"Authorization": f"Bearer {creds.token}"})

try:
    with urllib.request.urlopen(req3, timeout=15) as resp:
        data = json.loads(resp.read().decode())
        print(f"\nProject info: {json.dumps(data, indent=2)}")
except urllib.error.HTTPError as e:
    body = e.read().decode()
    print(f"\nProject info error: {e.code}")
    print(f"Body: {body}")
