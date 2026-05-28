import os
from pathlib import Path

import firebase_admin
from firebase_admin import credentials, firestore

_db = None


def _resolve_key_path() -> Path:
    configured_key_path = os.getenv("FIREBASE_ADMIN_CREDENTIALS", "").strip()
    if not configured_key_path:
        configured_key_path = os.getenv("GOOGLE_APPLICATION_CREDENTIALS", "").strip()
    if configured_key_path:
        return Path(configured_key_path).expanduser().resolve()

    secrets_dir = Path(__file__).resolve().parents[2] / "secrets"
    expected = secrets_dir / "emolearn-d5826-firebase-admins.json"
    if expected.exists():
        return expected

    json_keys = sorted(secrets_dir.glob("*.json"))
    if len(json_keys) == 1:
        return json_keys[0]

    if not json_keys:
        raise FileNotFoundError(
            "Firebase admin credential JSON not found. Put the service-account "
            f"JSON in {secrets_dir} or set FIREBASE_ADMIN_CREDENTIALS."
        )

    raise FileNotFoundError(
        "Multiple Firebase admin JSON files found. Set FIREBASE_ADMIN_CREDENTIALS "
        "to the exact service-account file."
    )

def ensure_firebase_app():
    if not firebase_admin._apps:
        cred = credentials.Certificate(str(_resolve_key_path()))
        firebase_admin.initialize_app(cred)
    return firebase_admin.get_app()


def get_db():
    global _db

    if _db is not None:
        return _db

    ensure_firebase_app()

    _db = firestore.client()
    return _db
