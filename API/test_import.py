import sys
sys.path.insert(0, ".")
try:
    import app.main
    print("OK - app.main imported")
except Exception as e:
    print(f"ERROR: {e}")