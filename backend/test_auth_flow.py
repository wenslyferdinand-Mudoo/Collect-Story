"""
Collect Story - Authentication Flow Test Script
Tests the Firebase Auth → Backend JWT flow
"""

import requests
import json
import sys

BASE_URL = "http://localhost:8000"


def check_health_check():
    """Test if server is running"""
    print("\n=== Testing Health Check ===")
    try:
        response = requests.get(f"{BASE_URL}/health", timeout=5)
        print(f"Status: {response.status_code}")
        print(f"Response: {response.json()}")
        return response.status_code == 200
    except Exception as e:
        print(f"ERROR: {e}")
        print("Make sure the server is running: uvicorn main:app --reload")
        return False


def check_unauthorized_access():
    """Test that protected endpoints require auth"""
    print("\n=== Testing Unauthorized Access ===")
    try:
        response = requests.get(f"{BASE_URL}/api/v1/auth/me", timeout=5)
        print(f"Status: {response.status_code} (Expected: 401)")
        return response.status_code == 401
    except Exception as e:
        print(f"ERROR: {e}")
        return False


def check_swagger_docs():
    """Test Swagger docs endpoint"""
    print("\n=== Testing Swagger Docs ===")
    try:
        response = requests.get(f"{BASE_URL}/docs", timeout=5)
        print(f"Status: {response.status_code}")
        print(f"Swagger UI: {'Available' if response.status_code == 200 else 'Not Available'}")
        return response.status_code == 200
    except Exception as e:
        print(f"ERROR: {e}")
        return False


def check_auth_endpoints_structure():
    """Test that auth endpoints exist"""
    print("\n=== Testing Auth Endpoints Structure ===")
    try:
        response = requests.get(f"{BASE_URL}/openapi.json", timeout=5)
        spec = response.json()

        # Check for auth endpoints
        paths = spec.get("paths", {})
        auth_endpoints = [
            "/api/v1/auth/firebase",
            "/api/v1/auth/refresh",
            "/api/v1/auth/logout",
            "/api/v1/auth/me"
        ]

        found = []
        missing = []
        for endpoint in auth_endpoints:
            if endpoint in paths:
                found.append(endpoint)
            else:
                missing.append(endpoint)

        print(f"Found endpoints: {found}")
        if missing:
            print(f"Missing endpoints: {missing}")

        return len(missing) == 0
    except Exception as e:
        print(f"ERROR: {e}")
        return False



# Pytest must assert actual results. The manual CLI checks above return bool
# deliberately, but pytest would otherwise treat False as a passing test.
def _local_test_client():
    from fastapi.testclient import TestClient
    from main import app
    return TestClient(app, raise_server_exceptions=True)


def test_health_check():
    client = _local_test_client()
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json()["status"] == "healthy"


def test_unauthorized_access():
    client = _local_test_client()
    response = client.get("/api/v1/auth/me")
    assert response.status_code == 401
    assert response.headers["WWW-Authenticate"] == "Bearer"


def test_swagger_docs():
    from app.core.config import settings
    client = _local_test_client()
    assert client.get("/docs").status_code == (200 if settings.is_development else 404)


def test_auth_endpoints_structure():
    from app.core.config import settings
    from main import app
    client = _local_test_client()
    if settings.is_development:
        response = client.get("/openapi.json")
        assert response.status_code == 200
        paths = response.json()["paths"]
    else:
        assert client.get("/openapi.json").status_code == 404
        paths = app.openapi()["paths"]
    assert {
        "/api/v1/auth/firebase", "/api/v1/auth/refresh",
        "/api/v1/auth/logout", "/api/v1/auth/me",
    }.issubset(paths)


def print_test_instructions():
    """Print instructions for manual auth testing"""
    print("\n" + "="*50)
    print("MANUAL AUTH FLOW TEST INSTRUCTIONS")
    print("="*50)
    print("""
To test the complete Firebase Auth flow:

1. Start the Flutter app and sign up a user
   - This creates a Firebase Auth user
   - Firebase returns an ID token

2. Get the Firebase ID token:
   - In Flutter: await FirebaseAuth.instance.currentUser?.getIdToken()
   - Or use Firebase Auth REST API

3. Exchange for backend JWT:
   curl -X POST http://localhost:8000/api/v1/auth/firebase \\
     -H "Content-Type: application/json" \\
     -d '{"firebase_token": "YOUR_FIREBASE_ID_TOKEN"}'

4. Use the returned access_token for API calls:
   curl -X GET http://localhost:8000/api/v1/auth/me \\
     -H "Authorization: Bearer YOUR_ACCESS_TOKEN"

5. Test protected endpoints:
   curl -X GET http://localhost:8000/api/v1/collections/ \\
     -H "Authorization: Bearer YOUR_ACCESS_TOKEN"
""")


def main():
    """Run all tests"""
    print("="*50)
    print("Collect Story Backend Auth Flow Test")
    print("="*50)

    results = []

    # Run tests
    results.append(("Health Check", check_health_check()))
    results.append(("Unauthorized Access", check_unauthorized_access()))
    results.append(("Swagger Docs", check_swagger_docs()))
    results.append(("Auth Endpoints Structure", check_auth_endpoints_structure()))

    # Print summary
    print("\n" + "="*50)
    print("TEST SUMMARY")
    print("="*50)

    for name, passed in results:
        status = "✅ PASS" if passed else "❌ FAIL"
        print(f"{status}: {name}")

    all_passed = all(r[1] for r in results)

    if all_passed:
        print("\n✅ All tests passed!")
        print_test_instructions()
        return 0
    else:
        print("\n❌ Some tests failed!")
        print("\nTroubleshooting:")
        print("1. Make sure the server is running: start_server.bat")
        print("2. Check .env configuration")
        print("3. Verify all dependencies are installed")
        return 1


if __name__ == "__main__":
    sys.exit(main())
