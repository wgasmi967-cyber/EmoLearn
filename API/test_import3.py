import sys
sys.path.insert(0, ".")
try:
    import app.api.routes
    import app.services.session_manager
    import app.services.gamification_service
    import app.schemas.Knowledge_state
    print("OK - all imports work")
except Exception as e:
    print(f"ERROR: {e}")