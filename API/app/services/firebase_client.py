import firebase_admin
from firebase_admin import credentials, firestore
import os

_db = None

def get_db():
    global _db

    if _db is not None:
        return _db

    if not firebase_admin._apps:
        # Path relative to project root (API/)
        key_path = os.path.join(
            os.path.dirname(__file__),   # app/services/
            "..",                         # app/
            "..",                         # API/
            "secrets",
            "emolearn-d5826-firebase-admins.json"  # your exact filename hnr 
        )
        cred = credentials.Certificate(os.path.abspath(key_path))
        firebase_admin.initialize_app(cred)

    _db = firestore.client()
    return _db