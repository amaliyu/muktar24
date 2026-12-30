# b36 — Installable app on staff phones (step 1 of the mobile plan)

**Path:** light (AGENTS.md §5): screens and static files only. No data calls, no money, role, stock or login logic, no database change.  
**Writer:** Codex · **Reviewer:** Claude · **Second review:** n/a (light)  
**Branch:** `task/b36-installable-app` → implementation on `codex/b36-installable-app`  
**Version 1 (30 Dec 2026).**

## Goal (MD's words)

> "My staff are still complaining they want a mobile app." (MD, 30 Dec)

Decided earlier: an installable web app first, with a home-screen icon and no Play Store. Capacitor on the same repo comes later, only if needed. All staff use Android phones. (MD, 5 Dec, project memory; confirmed 30 Dec.)

**This task is step 1 only.** APCL Manager can be installed from Chrome on Android. It opens full-screen from its own icon, with no browser bar, and always runs the latest version.
- Step 2 (phone-friendly versions of the most-used screens, starting with material receiving) is separate.
- Step 3 (a Play Store app through Capacitor) is later.

**Not reusable:** the October branch `claude/pwa-installable-shell-ylrplu` shares no history with `main`. Its `vite-plugin-pwa` setup also pre-caches the app shell, which can show staff an old version after an update. Its icons are a plain "APCL" text placeholder. Build fresh, as below.

## What to build

1. **Icons.** Copy the five files in `docs/tasks/b36-icons/` into `public/` unchanged. They are made from `public/logo-icon.png` on white:
   - `pwa-192x192.png`;
   - `pwa-512x512.png`;
   - `pwa-512x512-maskable.png` (logo inside the safe zone);
   - `apple-touch-icon.png` (180×180);
   - `favicon-48x48.png`.
2. **`public/manifest.webmanifest`:**
   - `name` "APCL Manager"; `short_name` "APCL";
   - `description` "Abuja Precast Concrete Limited — operations";
   - `start_url` "/", `scope` "/", `display` "standalone", `orientation` "any";
   - `background_color` and `theme_color` both equal to `theme.bg` in `src/App.jsx` (currently `#0f1117`). This is the one place a colour value is copied outside the theme object; add a comment in the PR naming its source;
   - `icons`: 192 (`any`), 512 (`any`), 512 maskable (`maskable`).
3. **`index.html`:**
   - `<link rel="manifest" href="/manifest.webmanifest">`;
   - `<meta name="theme-color" content="#0f1117">` (same source);
   - `<link rel="icon" href="/favicon-48x48.png">`;
   - `<link rel="apple-touch-icon" href="/apple-touch-icon.png">`;
   - `<meta name="mobile-web-app-capable" content="yes">`;
   - title "APCL Manager — Abuja Precast Concrete Limited".
4. **`public/sw.js`: a minimal service worker that stores nothing.**
   - `install`: `self.skipWaiting()`.
   - `activate`: delete every Cache Storage cache (`caches.keys()` then `caches.delete`), then `self.clients.claim()`.
   - `fetch`: for **navigation requests only**, use `event.respondWith(fetch(event.request))`, network only. If that fetch fails (offline), respond with a small HTML page built in code: "No connection. Check your internet and try again." plus a "Try again" link to the same URL. It uses the theme's dark background and is not cached.
   - For every other request, do nothing (no `respondWith`), so the browser handles it normally. **Never** touch Supabase, API, auth or storage requests, and never cache anything.
   - A `const SW_VERSION = 'b36-1'` at the top.
5. **Registration: `src/lib/registerServiceWorker.js`,** called once from `src/main.jsx` after `window` `load`. It registers `/sw.js` with scope `/` only when **all** of these hold:
   - `'serviceWorker' in navigator`;
   - `import.meta.env.PROD`;
   - `location.protocol === 'https:'`.

   Errors are caught and logged with `console.warn`, never thrown; the app must work without a service worker. It also unregisters any existing registration whose script is not `/sw.js`.
6. **Fresh versions: `vercel.json` headers,** keeping the existing rewrite. Add `Cache-Control: no-cache` for `/`, `/index.html`, `/sw.js` and `/manifest.webmanifest`. Leave the hashed `/assets/*` files as they are.
   - **Verify on the preview** that `/sw.js` and `/manifest.webmanifest` return their own content, with JavaScript and manifest/JSON content types, and are **not** rewritten to `index.html`.
7. **"Install app" button.**
   - **Where:** in the existing top bar or user menu, wherever the user's name or sign-out sits. Pick the spot that works at 360px.
   - **When it shows:** only after the browser fires `beforeinstallprompt` (Android Chrome), and never when the app is already running installed (`matchMedia('(display-mode: standalone)')`).
   - **What it does:** tapping calls the saved event's `prompt()`. It hides after `appinstalled` or once the prompt is answered.
   - **Look:** a `lucide-react` icon (for example `Download`) with the word "Install app"; at least 44px tall; theme colours only.
   - **No native dialogs**, and no nagging pop-up.
   - Put it in a small hook (`src/hooks/useInstallPrompt.js`) so it can be tested.

## Must not

- Cache or store any data on the phone: no Cache Storage entries, no IndexedDB, no change to how Supabase stores the session.
- Add `vite-plugin-pwa`, Workbox or any new dependency.
- Change role masks, data calls or any screen's behaviour beyond the button.
- Register the service worker in tests or `npm run dev`.

## Edge cases

- **Preview deployments:** registering there is harmless (network-only, nothing stored), and lets the reviewer test on a phone.
- **A deploy while the app is open:** the next navigation or reopen loads the new `index.html` (no-cache) and its new hashed files, and the new `sw.js` takes over at once. The acceptance test below covers this.
- **Offline:** the app shows the "No connection" page instead of the browser's error, and nothing is queued or saved.
- **iPhone (Safari):** no install button, because Safari has no `beforeinstallprompt`. Safari's own "Add to Home Screen" works with the icon. All staff are on Android.
- **Rollback, if the service worker ever misbehaves:**
  - replace `public/sw.js` with one whose `activate` deletes all caches and calls `self.registration.unregister()`;
  - or remove the registration call.

  Say in the PR which one to use.

## Tests

- **vitest:**
  - `registerServiceWorker` does nothing when not PROD, not https, or with no `serviceWorker` support;
  - it registers `/sw.js` otherwise (mock `navigator.serviceWorker`);
  - `useInstallPrompt` is hidden until `beforeinstallprompt`, hidden in standalone mode, calls `prompt()` once, and hides after `appinstalled`.
- **Playwright,** on a production build served over https or localhost, with mocked Supabase data:
  - `/manifest.webmanifest` parses and has the fields above;
  - the service worker is active and controls the page after one reload;
  - `caches.keys()` is empty after browsing three screens;
  - offline navigation shows the "No connection" page;
  - the install button appears after a synthetic `beforeinstallprompt` and is gone in standalone emulation.
- **Layout (AGENTS §9):** 360px and 1280px checks of the screens with the button: no sideways scroll, controls at least 44px, nothing covered.
- `npx vitest run`, `npm run build`, and a merge test against current `main`.

## Acceptance (the quick check after merge)

1. On an Android phone, open the production app in Chrome. "Install app" shows; tap it, and APCL Manager appears on the home screen with the APCL logo.
2. Open it from the icon: full-screen with no browser bar. You are still signed in (or sign in once), and the screens work as in Chrome.
3. After the next deploy, the installed app shows the new version when reopened, with no stale screen.
4. Airplane mode, then open the app: the "No connection" page shows; turn data back on and "Try again" works.

The MD does checks 1–2 on his phone and one staff phone. Claude checks 3–4 on the preview and after the next deploy.

## Out of scope

- Step 2: phone-friendly receiving, rosters and payment requests.
- Step 3: Play Store and Capacitor.
- Push notifications. The parked bell plan puts phone push with this mobile track; it needs its own task.
- Working offline.

## Gates

Light path:
1. Acceptance criteria are in the PR (this spec).
2. Codex builds on `codex/b36-installable-app`.
3. Claude reviews.
4. The MD merges.
5. The quick check above.

## Done when

The production app installs from Chrome on Android with the APCL icon, opens full-screen, always shows the latest version, stores no data on the phone, and has passed the MD's check on his phone and one staff phone.
