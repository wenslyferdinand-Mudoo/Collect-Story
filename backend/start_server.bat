@echo off
REM Collect Story - FastAPI Backend Startup Script (Windows)
REM Usage: start_server.bat [port]

echo ==========================================
echo   Collect Story API - Starting Server
echo ==========================================

REM Check if virtual environment exists
IF NOT EXIST "venv\Scripts\activate.bat" (
    echo Creating virtual environment...
    python -m venv venv
)

REM Activate virtual environment
call venv\Scripts\activate.bat

REM Install dependencies
echo Installing dependencies...
pip install -q -r requirements.txt

REM Set default port
IF "%~1"=="" (
    SET PORT=8000
) ELSE (
    SET PORT=%~1
)

REM Check if .env exists
IF NOT EXIST ".env" (
    echo ERROR: .env file not found!
    echo Please copy .env.example to .env and configure your environment variables.
    exit /b 1
)

REM Start server
echo.
echo Starting server on port %PORT%...
echo API docs will be available at: http://localhost:%PORT%/docs
echo.

uvicorn main:app --host 0.0.0.0 --port %PORT% --reload

REM Deactivate on exit
call venv\Scripts\deactivate.bat
