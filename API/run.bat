cd /d "%~dp0\.."
.venv\Scripts\python.exe -m uvicorn app.main:app --app-dir API --host 0.0.0.0 --port 8000 --reload --reload-dir API