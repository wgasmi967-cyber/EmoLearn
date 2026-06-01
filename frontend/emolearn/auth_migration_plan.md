# Plan: Move authentication from the Flutter frontend into the FastAPI backend
Context
Today the Flutter app talks to Firebase Auth directly from the device. The screens LoginPage.dart and RegisterScreen.dart call FirebaseAuth.instance.signInWithEmailAndPassword, createUserWithEmailAndPassword, signInWithCredential (Google), and sendPasswordResetEmail, and they write the users/{uid} Firestore document themselves.

The goal is to relocate the credential logic to the backend (a new service + routes + tests) and have the app reach it over HTTP — without changing how the app behaves.

The hard constraint: the rest of the app is built on the Firebase client session. AuthGate.dart routes off FirebaseAuth.instance.authStateChanges(), and home_service.dart authenticates every backend request with FirebaseAuth.instance.currentUser.getIdToken(). So we must keep that client session alive.

Chosen approach (confirmed): Firebase custom token. The backend verifies credentials, then mints a Firebase custom token with the Admin SDK. The app calls signInWithCustomToken() to establish the same Firebase session it has today — so authStateChanges(), getIdToken(), AuthGate, and all client-side Firestore reads keep working untouched. Only credential verification and account creation move server-side.

Scope (confirmed): all four flows — email login, registration, Google sign-in, password reset. The Google account picker still runs on-device (OAuth consent cannot be headless); only the token verification + "must register first" check move to the backend.

No new dependencies: firebase-admin (has create_custom_token, create_user, get_user_by_email) and httpx are already in API/requirements.

Backend changes
1. New service: API/app/services/auth_service.py
Holds all auth business logic (mirrors the service-layer style of learning_progress_service.py / gamification_service.py). Reuse ensure_firebase_app, get_db from firebase_client.py and the Identity Toolkit REST pattern already proven in profile_routes.py _verify_current_password.

Functions:

async def register(email, password, full_name, age) -> dict

auth.create_user(email=email, password=password, display_name=full_name).
Write users/{uid} with exactly the fields the frontend writes today (_saveUserToFirestore, RegisterScreen.dart:101-120): fullName, age, email, uid, provider="email", fcmTokens=[], createdAt=firestore.SERVER_TIMESTAMP, onboarding_completed=False.
Return {"uid": uid}. (No token — current UX signs the user out after register and makes them log in manually; we preserve that.)
Map auth.EmailAlreadyExistsError → 409 "An account already exists with this email."; ValueError (invalid email / weak password) → 400 with the matching friendly message from RegisterScreen _friendlyError.
async def login(email, password) -> dict

Verify the password via Identity Toolkit signInWithPassword (same helper shape as _verify_current_password), reading FIREBASE_WEB_API_KEY. The 200 response body's localId is the uid.
custom_token = auth.create_custom_token(uid).decode().
Return {"uid": uid, "customToken": custom_token}.
Map errors to the same friendly text the app shows today (LoginPage _friendlyError): INVALID_PASSWORD / EMAIL_NOT_FOUND / INVALID_LOGIN_CREDENTIALS → 401 "Incorrect email or password."; USER_DISABLED → 403; TOO_MANY_ATTEMPTS_TRY_LATER → 429; network error → 503 "Network error. Check your connection."
async def google_sign_in(google_id_token) -> dict

Verify the Google ID token via Google's tokeninfo endpoint (https://oauth2.googleapis.com/tokeninfo?id_token=...) using httpx; extract email. (Optionally check aud against an allowlist env GOOGLE_OAUTH_CLIENT_IDS — note as a hardening follow-up, not required for parity.)
auth.get_user_by_email(email) → uid. Confirm users/{uid} doc exists.
If the Firebase user or the Firestore doc is missing → 404 "No account found for this Google email. Please register first." (the exact message used at LoginPage.dart:173-174).
Else create_custom_token(uid) → return {"uid", "customToken"}.
async def send_password_reset(email) -> dict

Identity Toolkit sendOobCode with requestType=PASSWORD_RESET and FIREBASE_WEB_API_KEY. Return {"status": "ok"}. Map INVALID_EMAIL → 400; treat EMAIL_NOT_FOUND as success (avoid leaking which emails exist; the app already only shows a generic "email sent" dialog).
def get_auth_service() getter (for Depends), matching the codebase pattern.

2. New routes: API/app/api/auth_routes.py
Thin router over the service, following the profile_routes.py / home_routes Pydantic-with-camelCase style (Field(alias=...), Config.populate_by_name = True):

router = APIRouter(prefix="/auth", tags=["Auth"])
Request models: RegisterRequest{email, password, fullName, age}, LoginRequest{email, password}, GoogleSignInRequest{idToken}, PasswordResetRequest{email}.
Endpoints: POST /auth/register, POST /auth/login, POST /auth/google, POST /auth/password-reset, each calling the service via Depends(get_auth_service) and returning the service dict. Let the service raise HTTPException with friendly detail.
(Optional) POST /auth/logout taking a Bearer token, calling auth.revoke_refresh_tokens(uid). Low priority — current client-side logout already works; include only if quick.
3. Wire the router in API/app/main.py
Add alongside the existing imports/includes (main.py:32-39 and 200-208): from app.api.auth_routes import router as auth_router and app.include_router(auth_router).

4. Config / env
FIREBASE_WEB_API_KEY must be set (already required by the existing password-change flow). No code change beyond reading it as profile_routes does. Document it in .env.

Frontend changes
1. New service: frontend/emolearn/lib/services/auth_service.dart
Mirror the structure of home_service.dart: a singleton, an AuthServiceException, BackendConfig.baseUrl, http, a _timeout, and a _messageFromResponse/_decodeObject that surfaces the backend's detail string (so the existing error banners show identical text). Methods:

Future<void> register({email, password, fullName, age}) → POST /auth/register.
Future<void> login({email, password}) → POST /auth/login, then await FirebaseAuth.instance.signInWithCustomToken(json['customToken']). This re-arms the Firebase session exactly as signInWithEmailAndPassword did.
Future<void> signInWithGoogle() → keep the device-side Google picker code currently in LoginPage _signInWithGoogle to obtain the Google idToken; send it to POST /auth/google; on success signInWithCustomToken; on 404 set pendingAuthError and sign out (preserving the exact current "register first" behavior).
Future<void> sendPasswordReset(String email) → POST /auth/password-reset.
2. Update the screens to call the service
LoginPage.dart: replace the direct FirebaseAuth.instance.signInWithEmailAndPassword in _signInWithEmail, the Firebase/Firestore logic in _signInWithGoogle, and sendPasswordResetEmail in _forgotPassword with AuthService calls. Keep all UI, validation, loading state, and error-banner handling unchanged — on AuthServiceException set _errorMessage = e.message (which now carries the same friendly text from the backend).
RegisterScreen.dart: replace createUserWithEmailAndPassword + _saveUserToFirestore in _registerWithEmail with AuthService.register(...). Keep the success dialog and the FCMTokenService().removeTokenOnLogout() + signOut() on "Go to Sign In" exactly as is.
No change to AuthGate.dart, home_service.dart, or any Firestore read — they keep working because the Firebase session is still established client-side.

Tests
New file API/tests/test_auth_routes.py, mirroring test_profile_routes.py (pytest + @pytest.mark.asyncio, monkeypatch fakes for Firestore via FakeDocRef/FakeCollection/FakeDb, calling the route functions directly). Patch ensure_firebase_app, get_db, auth.create_user, auth.create_custom_token, auth.get_user_by_email, and the REST verify/tokeninfo helpers. Cases:

test_register_writes_expected_user_fields — asserts users/{uid} write contains fullName/age/email/uid/provider="email"/fcmTokens=[]/onboarding_completed=False and createdAt present; returns the uid.
test_register_existing_email_returns_conflict — EmailAlreadyExistsError → 409.
test_login_returns_custom_token — mocked verify + create_custom_token → response has customToken and uid.
test_login_wrong_password_returns_401_friendly — detail == "Incorrect email or password."
test_google_no_account_returns_404_register_first — detail contains "register first".
test_google_existing_user_returns_custom_token.
test_password_reset_returns_ok.
Run: cd API; pytest tests/test_auth_routes.py -v (config: [API/pytest.ini]).

Verification (end-to-end)
Unit tests: cd API; pytest tests/test_auth_routes.py -v — all green. Then full suite pytest -v to confirm no regressions.
Backend up: run the API (uvicorn) and check the new routes appear in /docs. Smoke-test with curl/Swagger: POST /auth/register, /auth/login (returns customToken), /auth/password-reset.
App, against the backend (flutter run, ensuring BACKEND_URL points at the API — 10.0.2.2:8000 on the Android emulator per backend_config.dart):
Register a new account → success dialog → forced to Sign In (unchanged UX).
Log in with that account → lands on the app; confirm Home loads (proves getIdToken()/Firestore still work via the custom-token session).
Wrong password → identical "Incorrect email or password." banner.
Google sign-in with a registered Google email → app; with an unregistered one → "No account found... Please register first."
Forgot password → reset email arrives.
Kill & reopen the app → goes straight to the app (AuthGate session persistence intact).
Notes / risks
FIREBASE_WEB_API_KEY is required for /auth/login and /auth/password-reset (same key the password-change flow already uses). If unset, those endpoints return 500 by design.
Custom-token clock skew: create_custom_token tokens are short-lived; the client exchanges them immediately via signInWithCustomToken, so this is a non-issue in practice.
Google aud verification via tokeninfo is the parity-minimum; adding a client-ID allowlist is a recommended hardening follow-up but not needed to match current behavior.
This is a behavior-preserving relocation: no schema changes, no new Firestore fields, and AuthGate/home/profile/Firestore-read paths are deliberately left untouched.
Add Comment