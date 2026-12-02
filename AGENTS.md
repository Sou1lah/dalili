# Mobile App Development Rules

## Do not

### Performance
- Do not re-render the whole screen on every state change or keystroke. Update only what changed.
- Do not put heavy work on the main/UI thread (parsing, filtering large lists, crypto, JSON of large size).
- Do not render long lists without virtualization (RecyclerView/LazyColumn, FlatList/FlashList, ListView.builder).
- Do not use large blur, backdrop-filter, shadows or gradients stacked on scrolling content. They are costly on low-end Android.
- Do not animate layout properties (width, height, top, left). Animate transform and opacity only.
- Do not use unbounded `setInterval`, polling loops or timers that are never cleared.
- Do not load full-resolution images. Never ship PNGs where WebP/AVIF or SVG will do.
- Do not add a library for something a few lines of code can do. Every dependency adds size and startup cost.
- Do not block first render on network calls, external fonts or remote config.

### Network and data
- Do not assume a fast, stable connection. Algerian mobile networks vary a lot.
- Do not fetch the same data repeatedly. Never skip caching, pagination or debouncing on search inputs.
- Do not send large JSON payloads when a small one will do. Enable compression.
- Do not store large or sensitive data in unencrypted local storage.

### Architecture and code quality
- Do not use global mutable state or put business logic inside UI components.
- Do not leave memory leaks: unremoved listeners, observers, subscriptions or closures holding screens.
- Do not hardcode strings, colors, sizes or API URLs. Use tokens, i18n files and environment config.
- Do not swallow errors silently or use empty `catch` blocks.
- Do not rewrite working code "to improve it" without being asked. Never change unrelated files.
- Do not invent APIs, package names or versions. Verify them in the official docs first.

### Security
- Do not put API keys, tokens or secrets in the client code or the repo.
- Do not trust user input. Never inject unsanitized content with `innerHTML`.
- Do not log personal data (student IDs, names, queries) or disable HTTPS and certificate checks.

### UX and accessibility
- Do not use touch targets under about 44x44 pt (iOS) or 48x48 dp (Android).
- Do not rely on color alone to convey meaning, or use low-contrast text.
- Do not lock the layout to one device size (for example a fixed 390x812 frame) in the real app.
- Do not ignore RTL. Arabic needs real mirrored layouts, not only `dir="rtl"`.

## Do

### Performance
- Set a budget and measure against it: cold start under about 2 seconds, 60 fps scroll and a small bundle. Profile on a low-end physical Android device, not only the emulator.
- Lazy-load screens, routes, images and heavy modules. Defer anything not needed for first paint.
- Virtualize lists, memoize expensive components, and use stable keys.
- Debounce search and input handlers (250 to 300 ms). Cache results.
- Compress and resize images. Use responsive sizes and lazy loading.
- Self-host fonts and subset them (include Arabic and Latin). Provide fallbacks.
- Respect `prefers-reduced-motion` and keep animations short and GPU-friendly.

### Offline and network
- Design offline-first for read paths: cache the library, deadlines and FAQ.
- Show skeleton or loading states and clear error and retry states.
- Set timeouts and retry with backoff on every request. Cancel requests when a screen closes.

### Architecture
- Separate UI, state, data and services. Keep components small and single-purpose.
- Use one source of truth for state. Keep side effects in one place.
- Put every user-facing string in translation files (AR, FR, EN). Put colors and spacing in design tokens.
- Add error boundaries and a global error handler. Log errors without personal data.
- Pin dependency versions and run an audit before adding a package.

### Security and privacy
- Keep secrets on the server. Use short-lived tokens and secure storage (Keychain/Keystore).
- Validate and sanitize all input. Use parameterized queries and an allowlist for external content.
- Collect the minimum personal data and state clearly what is stored.

### UX and accessibility
- Support safe areas, notches, keyboard avoidance and system dark mode.
- Add labels for screen readers, visible focus states and a contrast ratio of at least 4.5:1.
- Test with real Arabic text, long strings and 200% font scale.
- Give instant feedback to taps (under 100 ms) and keep navigation predictable.

### Workflow
- Make small, reviewable changes. Explain what changed and why.
- Run lint, type checks and tests before declaring work done. Do not claim a fix without verifying it.
- Ask before big decisions (framework, state library, data model) instead of assuming.
- For the AI chatbot: stream responses, show sources for every answer, and handle "I don't know" gracefully.
