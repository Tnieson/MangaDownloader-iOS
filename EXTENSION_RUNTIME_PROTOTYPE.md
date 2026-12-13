# Extension Runtime Prototype

## Goal

Replace the temporary Keiyoushi-provider name matching in Discover with actual execution of compatible Mihon/Tachiyomi JVM extension JARs, while keeping Manga Downloader's native SwiftUI library, chapter list, downloads, and reader.

This work is isolated on the `extension-runtime-prototype` branch. The existing `main` branch and its IPA workflow remain unchanged until the runtime passes its acceptance tests.

## Architecture

1. **Mobile JVM** — a reproducible, pinned OpenJDK Mobile runtime for arm64 iOS devices, with its Java runtime image packaged as app resources.
2. **Compatibility API** — a pinned, allowlisted set of Mihon source API and Android compatibility components. The app must not start the Suwayomi server or use its web UI.
3. **Extension host** — a small Java host with a JSON request/response boundary. It inspects extension manifests, validates explicitly supported extension-library versions, loads extension entry points, and exposes source operations.
4. **Swift/JNI bridge** — one persistent JVM per app process; Swift sends typed JSON requests and receives typed results. No Java/Kotlin objects cross the bridge.
5. **Native adapters** — convert host results to the existing `MangaCatalogEntry`, `MangaChapterEntry`, and `MangaReaderChapter` models. The native reader remains the only reading UI.

## Licensing boundary

- Do **not** copy or link the TachiyomiAZ iOS application, its GPL-3.0 Swift/JNI runner, Java extension host, or build scripts into this project as part of this prototype.
- Use TachiyomiAZ as an architectural reference only unless a separate, explicit GPL-3.0 distribution decision is made.
- Mihon's repository is Apache-2.0; preserve applicable copyright, license, and NOTICE text if source is reused.
- Suwayomi-Server is MPL-2.0; preserve notices and comply with source-disclosure requirements for any MPL-covered files that are modified or distributed.
- Evaluate AndroidCompat and every selected dependency at the exact file/version level before reuse. Do not assume the parent project's license covers dependencies.
- Audit the OpenJDK Mobile revision and all bundled third-party libraries independently.
- This is an engineering checklist, not legal advice. Do not distribute a runtime bundle until the dependency/license inventory is complete.

## Staged milestones

### Stage 0 — compatibility and license audit

- [x] Record a pinned Mihon source API reference: `mihonapp/mihon@2cf5477dd03632af1ba30b5a1a5da0dfaedb8637`.
- [x] Record a pinned Suwayomi loader reference: `Suwayomi/Suwayomi-Server@4081b05f02456ec099c85127dfa5253e968d48a7`.
- [x] Confirm the top-level Mihon repository license is Apache-2.0 and Suwayomi-Server is MPL-2.0.
- [x] Inspect the Keiyoushi manifest generator and correct the fixture's metadata field names to match it.
- [ ] Complete per-file AndroidCompat notice review and a dependency bill of materials, including OpenJDK Mobile.
- [ ] Confirm the exact OpenJDK Mobile revision and iOS device target before adopting any binary.
- [x] Corrected the compatibility notes: current Keiyoushi extensions compile against a tachiyomix 1.6-derived stub and must implement `KeiSource`; the Mihon `language` property introduced in 1.7 has a default legacy fallback and is not by itself a confirmed binary incompatibility.

See [EXTENSION_API_COMPATIBILITY.md](EXTENSION_API_COMPATIBILITY.md) for the detailed source references and compatibility notes.

### Stage 1 — host and fixture proof

- [x] Add an independently maintained Java host prototype on this branch.
- [x] Add safe textual-manifest inspection, extension-lib metadata gating (1.3–1.6 fixture gate only), isolated JAR classloading, source enumeration, search dispatch, and unload.
- [x] Correct the fixture manifest to use Keiyoushi's real metadata keys: `tachiyomix.name`, `tachiyomi.extension.class`, and `tachiyomix.extensionLib`; read version fields from manifest attributes.
- [x] Add a fixture JAR built from source during CI; no binary fixture is committed.
- [x] Corrected manifest fixture and host metadata handling passed the separate CI job: [run 5](https://github.com/Tnieson/MangaDownloader-iOS/actions/runs/48939469364).
- [x] Add a separate GitHub Actions job so host tests do not invoke the IPA workflow.
- [x] Fixture and Mihon entry-point ABI tests pass in CI: [latest passing host test](https://github.com/Tnieson/MangaDownloader-iOS/actions/runs/48939756388).
- [x] Verify the extension fixture classes are loaded from the test JAR rather than the host test classpath.
- [x] Add a reflection adapter for the public Mihon `Source` / `SourceFactory` binary names, with test-only ABI-shaped fixtures for direct source and legacy factory entry points.
- [x] Compile the pinned Keiyoushi `Source`, `SourceFactory`, and model API sources from `extensions-source@845bdcac2c4627204cdb13372eeed2b4b30a2386` in CI; keep API classes in the parent host classpath.
- [x] Add a host-owned Kotlin coroutine bridge and wire Java host `searchManga` dispatch through it.
- [x] Verify the full extension host load → source enumeration → suspend search → unload path against the pinned upstream API.
- [x] Compile the pinned Keiyoushi `core` Android library and actual `KeiSource` source with its pinned stub module in CI (Android API 36 compile SDK override because API 37 is not yet available on the runner).
- [x] Generate and compile the actual KSP-generated `keiyoushi.source.Generated` entry-point class from a small Keiyoushi probe module in CI: [passing runtime test](https://github.com/Tnieson/MangaDownloader-iOS/actions/runs/48943591535). This validates the real Keiyoushi KSP plugin and generated class shape; the probe is not a genuine repository extension APK.
- [ ] Load and execute the generated probe entry point through the host, then load an unmodified repository extension APK with its complete runtime dependency graph.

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
- The Java host can enumerate Mihon `Source` and legacy `SourceFactory` entry points and routes real-source `searchManga` dispatch through its Kotlin coroutine bridge. CI compiles the pinned upstream Keiyoushi stub API and actual core/`KeiSource` Android library, verifies load → source listing → suspend search → unload, and runs the real Keiyoushi KSP plugin to generate and compile `keiyoushi.source.Generated` from a small probe module. The generated probe entry point has not yet been loaded and executed by the host; an unmodified repository extension APK and AndroidCompat/runtime linkage remain unproven.
- The fixture mirrors real manifest metadata names and the host tests the public entry-point shape, but still does not prove execution of a real extension.
- The host currently uses a simple URLClassLoader and desktop JDK; it is not an extension sandbox and does not include AndroidCompat.
- No JVM, Android compatibility layer, or Swift/JNI bridge is integrated into the app.
- No Xcode build or device test has been performed for this prototype.
