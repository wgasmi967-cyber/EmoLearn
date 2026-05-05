cd /d "%~dp0"
set PYTHONPATH=%cd%
.venv\Scripts\uvicorn.exe app.main:app --host 0.0.0.0 --port 8000 --reload