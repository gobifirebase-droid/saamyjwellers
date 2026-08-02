# Play Store listing pack – Sammy Jewellers

Use these files in Google Play Console → Grow → Store presence → Main store listing.

## Ready files

| File | Play field |
|------|------------|
| `play-icon-512.png` | App icon (512 × 512) |
| `play-feature-1024x500.png` | Feature graphic (1024 × 500) |
| `short-description.txt` | Short description (≤ 80 chars) |
| `full-description.txt` | Full description |
| `contact.txt` | Email / phone / privacy URL |
| `privacy-policy.html` | Local HTML copy |
| `PRIVACY-FOR-GOOGLE-SITES.txt` | Paste into Google Sites |
| `../docs/privacy-policy/index.html` | GitHub Pages source |

## Privacy policy URL (do one)

### A) Google Sites (your existing site)
1. Edit https://sites.google.com → **sammy-jewellers-privacy**
2. Select all on the page → delete empty “SAAMY JWELLERS” only content
3. Paste everything from `PRIVACY-FOR-GOOGLE-SITES.txt`
4. **Publish**
5. Play Console URL (no `?authuser=`):
   `https://sites.google.com/view/sammy-jewellers-privacy/home`

### B) GitHub Pages (from this repo)
After `docs/privacy-policy/` is on GitHub (`v1` or `main`):
1. Repo → **Settings** → **Pages**
2. Source: **Deploy from a branch**
3. Branch: `v1` (or `main`) → folder **`/docs`** → Save
4. Wait 1–2 minutes, then open:
   `https://gobifirebase-droid.github.io/saamyjwellers/privacy-policy/`
5. Use that URL in Play Console

## Screenshots (you still take these)

1. Install `build/app/outputs/flutter-apk/app-release.apk`
2. Capture 2+ screens → save here as `screenshot-01.png`, `screenshot-02.png`, …

## Contact defaults

- Email: gobifirebase@gmail.com
- Phone: 0452 2415267

## Remaining Play / Firebase (manual)

1. Play developer account → create app
2. Upload listing assets from this folder
3. Data safety + content rating
4. Upload AAB: `build/app/outputs/bundle/release/app-release.aab`
5. After first upload: Play App signing SHA-1/SHA-256 → Firebase Project settings → Android app fingerprints
6. Review Firestore Rules before wide public release
