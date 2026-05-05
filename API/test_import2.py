import sys
sys.path.insert(0, ".")
try:
    import app.api.routes
    import app.services.quiz_generator
    print("OK - imports work")
except Exception as e:
    print(f"ERROR: {e}")