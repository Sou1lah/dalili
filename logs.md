# Development log

## 2026-11-28

- Reworked the Flutter tab interfaces to follow the current `index.html` demo:
  Home, Discover, Ask, Tracker, Profile, and shared navigation. Preserved the
  app's localization, appearance settings, tracked procedures, and streaming
  RAG Ask flow.
- Added Discover event/source actions and tracker integration, procedure
  checklists and deadlines, editable profile fields, document controls, and
  localized labels. Document/event entries shown in the demo remain sample
  data; they are not verified official university notices or ingested PDFs.
- File upload controls explain that file selection is unavailable; no personal
  documents are selected or stored by these controls.
- Fixed tab-state handling with `IndexedStack` and verified navigation across
  locales/themes. The focused shell navigation suite passes (4 tests).
- Investigation: the Discover-to-Tracker test initially could not find a
  tracked event because the Tracker's `ListView` lazily builds off-screen
  content. The event was in state; scrolling it into view made the test pass.
- Built and installed the latest debug APK, then cold-launched it on
  `AMANE_Pixel_6_API_36` (`emulator-5554`); the installed app is running.
  Shareable APK: `mobile/build/app/outputs/flutter-apk/app-debug.apk`.
  This is a debug/sideload build, not a Play Store release.
- Corpus audit found 166 PDFs and 12 DOCX files (432,190,251 bytes). Their
  provenance and authority remain unverified, so none were approved or
  ingested. Dry-run ingestion did not write to the database, embedding service,
  or storage.
- Backend work includes the Supabase/Postgres pgvector schema and FastAPI/Gemini
  grounded streaming API with citations, quotas, and abstention. Backend tests
  passed (11 tests), and migration/retrieval/quota checks passed against a
  temporary pgvector/Postgres database.
- No live Google AI or Supabase credentials are configured. Production
  authentication remains deferred; keep the API development-only until an
  authentication method is selected and implemented.
- Rebuilt the optimized Android APK for phone sideloading at
  `mobile/build/app/outputs/flutter-apk/app-release.apk` (51.8 MB,
  `dz.dalili.dalili_app` 1.0.0). APK structure and v2 signature verified.
  It is signed with the local debug key for testing, not Play Store publishing.
  No production API URL is configured, so the app UI can be tested but live RAG
  questions will not connect to a backend.

