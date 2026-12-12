# Extension Runtime Prototype

## Goal

Replace the temporary Keiyoushi-provider name matching in Discover with actual execution of compatible Mihon/Tachiyomi JVM extension JARs, while keeping Manga Downloader's native SwiftUI library, chapter list, downloads, and reader.

This work is isolated on the `extension-runtime-prototype` branch. The existing `main` branch and its IPA workflow remain unchanged until the runtime passes its acceptance tests.

## Architecture

1. **Mobile JVM** — a statically linked OpenJDK Mobile runtime for arm64 iOS devices, with its Java runtime image packaged as app resources.
2. **Compatibility API** — a pinned, allowlisted set of Suwayomi AndroidCompat and Mihon source API components. The app must not start the Suwayomi server or use its web UI.
3. **Extension host** — a small Java host with a JSON request/response boundary. It inspects extension manifests, validates supported extension-library versions, loads each extension in its own classloader, and exposes source operations.
4. **Swift/JNI bridge** — one persistent JVM per app process; Swift sends typed JSON requests and receives typed results. No Java/Kotlin objects cross the bridge.
5. **Native adapters** — convert host results to the existing `MangaCatalogEntry`, `MangaChapterEntry`, and `MangaReaderChapter` models. The native reader remains the only reading UI.

## Licensing boundary

- Do **not** copy or link the TachiyomiAZ iOS application, its GPL-3.0 Swift/JNI runner, Java extension host, or build scripts into this project as part of this prototype.
- Use TachiyomiAZ as an architectural reference only unless a separate, explicit GPL-3.0 distribution decision is made.
- Evaluate the exact pinned Suwayomi files and their per-file notices before reuse. Suwayomi is MPL-2.0; AndroidCompat and some Mihon-derived portions carry Apache-2.0 notices. Preserve the applicable notices and publish modifications to MPL-covered files as required.
- Audit the OpenJDK Mobile revision and all bundled third-party libraries independently. Do not assume the parent project's license covers dependencies.
- This is an engineering checklist, not legal advice. Do not distribute a runtime bundle until the dependency/license inventory is complete.

## Staged milestones

### Stage 0 — compatibility and license audit

- [x] Pin the upstream Suwayomi commit used by the reference implementation: `eb2dc0b19a9571b27c02bebc5c883e404b7bd7fb`.
- [x] Confirm the upstream Suwayomi repository is MPL-2.0 and inspect AndroidCompat's per-file Apache-2.0 notices.
- [ ] Produce a complete dependency manifest, including OpenJDK Mobile and every bundled runtime library.
- [ ] Confirm the exact OpenJDK Mobile revision and iOS device target before adopting any binary.

### Stage 1 — host and fixture proof

- [x] Add an independently maintained Java host prototype on this branch.
- [x] Add safe textual-manifest inspection, extension-lib metadata gating (1.4–1.6), isolated JAR classloading, source enumeration, search dispatch, and unload.
- [x] Add a fixture JAR built from source during CI; no binary fixture is committed.
- [x] Add a separate GitHub Actions job so host tests do not invoke the IPA workflow.
- [x] First GitHub Actions run passed: [run 1](https://github.com/Tnieson/MangaDownloader-iOS/actions/runs/48939165698).
- [ ] Replace the temporary fixture-only interface with the approved Mihon/Suwayomi source API. The current fixture contract is **not** a real Tachiyomi extension API and does not prove real JAR compatibility.

### Stage 2 — iOS JVM proof

- [ ] Build or obtain a reproducible, pinned OpenJDK Mobile device runtime.
- [ ] Add a separate Swift package for the JNI bridge, isolated from the app's existing source adapters.
- [ ] Start one persistent VM, call a host `ping`, and shut down only when the app process exits.
- [ ] Package the runtime only after the app can verify all required runtime files and report actionable errors.

### Stage 3 — first real source

- [ ] Install one user-selected, trusted test JAR after validating package name, version, manifest, and SHA-256.
- [ ] Verify source listing, search, manga details, chapter listing, and page-list retrieval.
- [ ] Verify extension-specific image headers/cookies can be represented by the native image pipeline.
- [ ] Keep login, WebView, JavaScript, and image decryption as separately tested compatibility features.

### Stage 4 — Discover integration

- [ ] Replace the temporary name-based Keiyoushi-to-Nyora mapping with a runtime-backed source adapter.
- [ ] Keep repositories opt-in and show trust/security warnings before installing executable extensions.
- [ ] Preserve native reader, downloads, import, reading progress, and per-source settings.

## Acceptance criteria

- The existing app builds with no runtime installed and behaves as it does today.
- A separate CI job can build/test the host without spending an IPA build.
- An iOS arm64 device can start the bundled JVM and receive a successful host response.
- A compatible fixture JAR loads and can be unloaded without restarting the JVM.
- A real compatible source can return search results, chapters, and page URLs to the existing Swift models.
- Unsupported extension versions and missing Android APIs fail with explicit, user-readable errors.
- Runtime artifacts, source revisions, checksums, licenses, and notices are reproducible and documented.

## Current limitations

- The current Keiyoushi catalogue parser only reads repository metadata. It does not execute JARs.
- The current Discover bridge matches provider names to existing Nyora native connectors; it is temporary and is not extension compatibility.
- The Java host currently loads only the prototype fixture interface. Real Mihon/Tachiyomi source API support is not implemented.
- No JVM, Android compatibility layer, or Swift/JNI bridge is integrated into the app.
- No Xcode build or device test has been performed for this prototype.
