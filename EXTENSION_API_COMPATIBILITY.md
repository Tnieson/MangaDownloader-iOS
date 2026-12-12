# Mihon Extension API Compatibility Notes

Last reviewed: 2026-12-12

## Pinned source references

These are source snapshots for engineering review, not a declaration that every extension built against them is supported.

- Mihon source API: `mihonapp/mihon@2cf5477dd03632af1ba30b5a1a5da0dfaedb8637`
  - [Source.kt](https://github.com/mihonapp/mihon/blob/2cf5477dd03632af1ba30b5a1a5da0dfaedb8637/source-api/src/main/kotlin/eu/kanade/tachiyomi/source/Source.kt)
  - [SourceFactory.kt](https://github.com/mihonapp/mihon/blob/2cf5477dd03632af1ba30b5a1a5da0dfaedb8637/source-api/src/main/kotlin/eu/kanade/tachiyomi/source/SourceFactory.kt)
  - [HttpSource.kt](https://github.com/mihonapp/mihon/blob/2cf5477dd03632af1ba30b5a1a5da0dfaedb8637/source-api/src/main/kotlin/eu/kanade/tachiyomi/source/online/HttpSource.kt)
  - Mihon repository license: Apache-2.0.
- Suwayomi extension loader reference: `Suwayomi/Suwayomi-Server@4081b05f02456ec099c85127dfa5253e968d48a7`
  - [PackageTools.kt](https://github.com/Suwayomi/Suwayomi-Server/blob/4081b05f02456ec099c85127dfa5253e968d48a7/server/src/main/kotlin/suwayomi/tachidesk/manga/impl/util/PackageTools.kt)
  - [GetSource.kt](https://github.com/Suwayomi/Suwayomi-Server/blob/master/server/src/main/kotlin/suwayomi/tachidesk/manga/impl/util/source/GetSource.kt)
  - [CONTRIBUTING.md](https://github.com/Suwayomi/Suwayomi-Server/blob/master/CONTRIBUTING.md)
  - Suwayomi repository license: MPL-2.0.
- Keiyoushi manifest generator reference:
  - [GenerateManifestTask.kt](https://github.com/keiyoushi/extensions-source/blob/845bdcac2c4627204cdb13372eeed2b4b30a2386/gradle/build-logic/src/main/kotlin/io/github/keiyoushi/gradle/tasks/GenerateManifestTask.kt)
  - Keiyoushi extensions-source identifies its source code as Apache-2.0.

## Real extension manifest fields

The Keiyoushi manifest generator currently emits these application metadata keys:

| Key | Meaning |
| --- | --- |
| `tachiyomix.name` | Display name |
| `tachiyomi.extension.class` | Generated extension entry-point class |
| `tachiyomi.extension.nsfw` | Legacy NSFW flag |
| `tachiyomix.contentWarning` | Content warning level |
| `tachiyomix.extensionLib` | Extension library/API compatibility version |

The package name and version information are Android manifest attributes, not metadata keys:
- `manifest package`
- `android:versionName`
- `android:versionCode`

The older fixture's `tachiyomi.extension.name`, `tachiyomi.extension.version`, and `tachiyomi.extension-lib` keys were wrong for this format. The prototype parser and fixture have now been corrected. It also recognizes the optional `tachiyomi.extension.factory` key used by some extension layouts, but the fixture host does not yet instantiate a real Mihon factory.

## Source API shape observed in Mihon

At the pinned Mihon snapshot:

- `eu.kanade.tachiyomi.source.Source` is the base contract.
- `SourceFactory.createSources()` returns a list of `Source` objects when an extension entry point is a factory.
- The current `Source` contract exposes source identity/name/language and suspend operations for popular manga, latest updates, search, manga updates, and chapter page lists.
- `CatalogueSource` is deprecated in favor of `Source` directly, but remains as a compatibility interface.
- `HttpSource` remains a common abstract base for web sources, with legacy Observable helpers and newer suspend APIs.

This means the fixture-only `MangaExtension` interface must not become the production API. The production host must load the actual entry-point class and adapt either a `Source` or `SourceFactory`, then bridge the asynchronous/suspend calls safely across the JNI boundary.

## Version compatibility warning

Suwayomi's inspected loader currently declares an extension-lib range of 1.3 through 1.6. The pinned Mihon source API already contains a `language` property marked as introduced in `tachiyomix 1.7`. This is a concrete compatibility gap: the existing Suwayomi loader's advertised range cannot simply be treated as proof of support for all newer Mihon/Keiyoushi builds.

The prototype therefore keeps its 1.3–1.6 metadata check explicitly labelled as a fixture-host gate only. Before claiming real support, we must:
1. Determine the actual `tachiyomix.extensionLib` values used by the current Keiyoushi packages we intend to support.
2. Pin a coherent source-api and extensions-lib release pair.
3. Resolve all transitive classes required by that pair (Kotlin/coroutines, RxJava where needed, OkHttp, Injekt, Jsoup, AndroidX preferences, and Mihon common utilities).
4. Verify the extension's bytecode target and Android API calls against the selected JVM/AndroidCompat implementation.
5. Test a real, user-selected extension through source enumeration, search, details, chapters, and page retrieval.

## Loader implications

Suwayomi's loader does more than create a URLClassLoader:
- It handles APK-to-JAR conversion for APK packages.
- It parses package metadata and extension entry-point names.
- It uses a child-first classloader strategy and caches loaded extension classloaders.
- It handles `Source` and `SourceFactory` entry points.
- It supplies a substantial Android compatibility environment and shared extension dependencies.

Manga Downloader currently accepts only a JAR fixture, uses a simple parent-first URLClassLoader, and runs on a desktop JDK in CI. It does not yet implement APK/DEX conversion, AndroidCompat, the real source API, the Android services/preferences/WebView environment, or device JVM integration. The current loader is not a security sandbox; executable extensions must be treated as untrusted code and isolated accordingly.

## Licensing and dependency audit status

- Mihon's repository license is Apache-2.0; preserve applicable copyright/license/NOTICE text when reusing covered source.
- Suwayomi-Server is MPL-2.0; modifications to MPL-covered files must follow MPL source-disclosure and notice requirements.
- Keiyoushi extensions-source is Apache-2.0, but individual extension packages may have their own site-specific behavior and should be evaluated independently.
- AndroidCompat, OpenJDK Mobile, dex2jar, Android stubs, OkHttp, Kotlin, RxJava, and every other runtime dependency still need a versioned bill of materials and per-component license review.
- No Suwayomi server implementation or TachiyomiAZ GPL-3.0 iOS code has been copied into the app.

## Current status

The fixture now uses a manifest shaped like the current Keiyoushi generator and verifies the corrected metadata keys. This improves package inspection accuracy only. It does **not** demonstrate that the fixture can load or execute an actual Mihon extension. The next implementation milestone is to build a minimal host against a pinned, license-reviewed Mihon source API and exercise a real test extension on a desktop JVM before attempting iOS integration.
