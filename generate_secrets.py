#!/usr/bin/env python3
"""Generate production-grade secure secrets for Collect Story."""

import secrets
import string

def generate_secure_secret(length=64):
    """Generate a cryptographically secure random secret."""
    alphabet = string.ascii_letters + string.digits + "_-"
    return ''.join(secrets.choice(alphabet) for _ in range(length))

def main():
    print("=" * 70)
    print(" COLLECT STORY - PRODUCTION SECRET GENERATOR")
    print("=" * 70)
    print()

    # JWT_SECRET - For access tokens (short-lived)
    jwt_secret = generate_secure_secret(64)
    print("JWT_SECRET (Access Token - 64 chars):")
    print("-" * 70)
    print(jwt_secret)
    print()

    # REFRESH_TOKEN_SECRET - For refresh tokens (long-lived, more critical)
    refresh_secret = generate_secure_secret(64)
    print("REFRESH_TOKEN_SECRET (Refresh Token - 64 chars):")
    print("-" * 70)
    print(refresh_secret)
    print()

    # INTERNAL_API_KEY - For Flutter-Backend communication
    api_key = secrets.token_hex(32)  # 64 hex characters
    print("INTERNAL_API_KEY (Flutter-Backend - 64 hex chars):")
    print("-" * 70)
    print(api_key)
    print()

    print("=" * 70)
    print(" INSTRUCTIONS:")
    print("=" * 70)
    print()
    print("1. Copy these values to your backend/.env file:")
    print("   JWT_SECRET=<jwt_secret above>")
    print("   REFRESH_TOKEN_SECRET=<refresh_secret above>")
    print("   INTERNAL_API_KEY=<api_key above>")
    print()
    print("2. INTERNAL_API_KEY reste exclusivement côté backend.")
    print("   Ne jamais le copier dans Flutter, même dans un fichier --dart-define.")
    print()
    print("3. NEVER commit these values to Git!")
    print("4. Store them securely in your deployment environment")
    print("5. Rotate these keys every 90 days in production")
    print()
    print("=" * 70)

if __name__ == "__main__":
    main()
