# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Users

Students at Badji Mokhtar University, Annaba (UBMA). They need to complete administrative procedures (school certificate, grade transcript, re-registration, national scholarship, housing, appeals) and usually do not know which documents, offices and deadlines apply. They use the app on their own phones, often low-end Android devices on unstable mobile networks.

Other Algerian universities are not a confirmed audience yet.

## Product Purpose

Dalili.dz is a guide to student procedures. A student asks a question and gets an answer drawn from official university and ministry documents, with the source shown. The app also tracks the student's procedures, events and reminders with their deadlines, and keeps their personal documents with validity dates.

Success: a student knows what to do next, by when, and which documents are missing, without visiting an office to ask.

## Positioning

The assistant answers only from indexed official documents and cites them on every answer. When the documents do not cover a question, it says so instead of guessing. It never invents dates, fees or rules.

## Operating Context

- Flutter app in `mobile/`, shipped on Android today. The design language follows iOS conventions on every phone, Android included (decided by the owner).
- A single-file HTML demo (`index.html`) is the design reference for the app: Home, Discover, Ask, Tracker, Profile, My Documents.
- A FastAPI backend (`backend/`) retrieves passages from Postgres/pgvector on Supabase and generates answers with Gemini. A demo mode in Profile answers from bundled sample data without the backend.
- Real procedures involve the student portal, the faculty notice board and the student office.

## Capabilities and Constraints

- Ask: streamed answers with sources; a "not found" state when retrieval is weak.
- Tracker: procedures, events and reminders, each with a countdown, missing documents and steps.
- My Documents: uploaded personal documents with issue and expiration dates, used to flag missing or expired items on procedures.
- Assistant settings: answer length, list required documents, suggest adding to tracker. Sources cannot be turned off.
- Three languages: Arabic, French, English. Arabic needs real mirrored right-to-left layouts.
- Must run well on low-end Android phones and slow networks: no blur stacked on scrolling content, animate transform and opacity only, touch targets of at least 44 pt.
- The app has no sign-in screen yet.
- Undecided: offline reading of the library, deadlines and FAQ. `AGENTS.md` asks for it; the owner did not confirm it as a binding rule.

## Brand Commitments

- Name: Dalili.dz (also written DaliliDZ in the demo). Tagline: "Your guide to student procedures".
- Primary colour is teal (`#0B7F86` in the app theme).
- The app bundles Lexend for Latin text and Noto Sans Arabic for Arabic.
- Copy is plain and specific. No claims the documents do not support.

## Evidence on Hand

- `knowledge_base/corpus_audit.csv` lists collected documents by hash. None are reviewed and approved for indexing yet.
- All procedures, notices, events, deadlines and documents shown in the app and the demo are sample data, labelled as such. Do not present them as official.
- No testimonials, usage numbers or partner endorsements exist. Do not fabricate any.

## Product Principles

1. Every answer shows where it came from.
2. Say "not found" rather than guess.
3. Show the next step and the deadline first; details on request.
4. Arabic, French and English are equal; none is a translation afterthought.
5. If it is slow on a cheap phone, it is not done.

## Accessibility & Inclusion

Contrast of at least 4.5:1, screen-reader labels, visible focus states, no meaning carried by colour alone, respect reduced-motion, and layouts tested with real Arabic text and 200% font scale (from `AGENTS.md`).
