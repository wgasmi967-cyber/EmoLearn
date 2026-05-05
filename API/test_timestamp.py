import sys
sys.path.insert(0, ".")
try:
    import app.services.session_manager
    import app.services.knowledge_state_service
    import app.schemas.Knowledge_state
    print("OK - imports work")
except Exception as e:
    print(f"ERROR: {e}")