---
description: Launch FastAPI backend server with virtual environment
tags: [backend, fastapi, uvicorn, server]
---

# Launch FastAPI Backend Server

## Prerequisites
- Python 3.x installed
- Virtual environment created at `backend/venv/`
- Dependencies installed

## Steps

### 1. Activate Virtual Environment
```powershell
cd backend
venv\Scripts\Activate
```

### 2. Launch Server
```powershell
venv\Scripts\python.exe -m uvicorn main:app --host 0.0.0.0 --port 8000 --reload
```

### 3. Verify Server is Running
```powershell
# Health check
curl -s http://localhost:8000/health
# Expected: {"status":"healthy",...}

# API Key test
curl -s -H "X-API-Key: <key>" http://localhost:8000/test/api-key
# Expected: {"message":"API key valid"}
```

## Common Issues

### Port already in use
Change port: `--port 8001` or `--port 8002`

### Module not found
Install missing packages:
```powershell
venv\Scripts\pip.exe install <package_name>
```

Required packages:
- fastapi==0.104.1
- uvicorn==0.24.0
- python-dotenv==1.0.0
- pydantic==2.5.2
- pydantic-settings==2.1.0
- sentry-sdk==1.38.0
- PyJWT==2.8.0
- passlib==1.7.4
- firebase-admin==6.2.0
- httpx
- python-jose
- python-multipart
- structlog==23.2.0

## Environment Variables
Ensure `backend/.env` contains:
- JWT_SECRET (64+ chars)
- INTERNAL_API_KEY (64+ chars)
- FIREBASE_* credentials
- TMDB_API_KEY

## Success Indicators
```
INFO:     Uvicorn running on http://0.0.0.0:8000
INFO:     Application startup complete.
```
