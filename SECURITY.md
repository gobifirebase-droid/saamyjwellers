# Store security checklist — Saamy Jewellers

This app is being prepared for **Google Play** and the **Apple App Store**. Follow this checklist before submission.

## Already implemented in code

- [x] No plaintext passwords stored (hash + per-user salt, PBKDF2-SHA256)
- [x] Legacy hashes auto-upgrade on successful login; `password` field deleted
- [x] Admin UI cannot reveal passwords
- [x] Strong password policy (8+ chars, letter + number)
- [x] Autofill hints on login / signup
- [x] Session no longer trusts offline `isAdmin` spoofing
- [x] Android: `allowBackup=false`, cleartext traffic disabled, R8 minify for release
- [x] iOS: camera / photo library usage descriptions
- [x] Firestore / Storage rule templates for Firebase Auth + admin claims

## Required before store approval (you must do these)

### 1. Firebase Auth (critical)

Custom username/password **cannot** secure Firestore by itself. Hackers can still call the API directly while rules are open.

1. Add Firebase Auth (email or phone) **or** Cloud Functions that verify passwords server-side.
2. Set custom claim `admin: true` for shop owners.
3. Deploy `firebase/firestore.rules` and `firebase/storage.rules`.
4. Restrict Firebase API keys (Android package + SHA-1, iOS bundle id).

### 2. Release signing (Play Store)

Do **not** ship with the debug keystore.

```bash
keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Configure `android/key.properties` + `signingConfigs.release` in `android/app/build.gradle.kts`.

### 3. Privacy / Data safety forms

Declare collection of:

- Account credentials (hashed — not plaintext)
- Contact / delivery details for orders
- Photos (admin product uploads)

Provide a Privacy Policy URL.

### 4. Rotate any known default passwords

If `admin` / `admin123` was ever used, change it immediately in Admin → Users (set a strong password).

### 5. Email (EmailJS)

Shop notifications use **EmailJS** (configured in Admin → Store control):

- Template parameters: `{{email}}`, `{{subject}}`, `{{content}}`.
- Multi-email notify lists are supported (comma / semicolon / newline).
- Optional **private key** (`accessToken`) is required when EmailJS “Use Private Key” is ON.
- The app sends with `Origin: http://localhost` for mobile clients.
- Prefer restricting the public key / account security settings carefully. For higher security later, move sending to Cloud Functions.
- Order/enquiry data is always saved in Firestore first; failed sends appear under Admin → Pending emails.

## How passwords are stored now

| Field | Purpose |
|-------|---------|
| `passwordHash` | Base64 PBKDF2 digest |
| `passwordSalt` | Per-user random salt |
| `passwordAlgo` | e.g. `pbkdf2-sha256-12000` |
| `password` | **Removed** — never stored |

## Endpoints

- Outbound email uses **HTTPS** (`api.emailjs.com`).
- Product images should be **HTTPS** Firebase Storage URLs only.
- Do not enable Android cleartext HTTP.

## App Check (recommended)

Enable Firebase App Check (Play Integrity / DeviceCheck) to reduce API abuse from non-app clients.
