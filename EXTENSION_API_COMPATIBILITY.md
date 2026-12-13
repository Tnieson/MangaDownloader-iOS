# Mihon and Keiyoushi Extension API Compatibility Notes

Last reviewed: 2026-12-12

## Pinned source references

These references are for engineering review; they are not a guarantee that all extension packages are compatible.

- Mihon source API: `mihonapp/mihon@2cf5477dd03632af1ba30b5a1a5da0dfaedb8637`
  - [Source.kt](https://github.com/mihonapp/mihon/blob/2cf5477dd03632af1ba30b5a1a5da0dfaedb8637/source-api/src/main/kotlin/eu/kanade/tachiyomi/source/Source.kt)
  - [SourceFactory.kt](https://github.com/mihonapp/mihon/blob/2cf5477dd03632af1ba30b5a1a5da0dfaedb8637/source-api/src/main/kotlin/eu/kanade/tachiyomi/source/SourceFactory.kt)
  - [HttpSource.kt](https://github.com/mihonapp/mihon/blob/2cf5477dd03632af1ba30b5a1a5da0dfaedb8637/source-api/src/main/kotlin/eu/kanade/tachiyomi/source/online/HttpSource.kt)
  - Mihon repository license: Apache-2.0.
- Suwayomi loader reference: `Suwayomi/Suwayomi-Server@4081b05f02456ec099c85127dfa5253e968d48a7`
  - [PackageTools.kt](https://github.com/Suwayomi/Suwayomi-Server/blob/4081b05f02456ec099c85127dfa5253e968d48a7/server/src/main/kotlin/suwayomi/tachidesk/manga/impl/util/PackageTools.kt)
  - [GetSource.kt](https://github.com/Suwayomi/Suwayomi-Server/blob/4081b05f02456ec099c85127dfa5253e968d48a7/server/src/main/kotlin/suwayomi/tachidesk/manga/impl/util/source/GetSource.kt)
  - Suwayomi-Server repository license: MPL-2.0.
- Current Keiyoushi extension conventions:
  - [CONTRIBUTING.md](https://github.com/keiyoushi/extensions-source/blob/main/CONTRIBUTING.md)
  - [KeiSource.kt](https://github.com/keiyoushi/extensions-source/blob/main/core/src/main/kotlin/keiyoushi/source/KeiSource.kt)
  - [Keiyoushi stub Source.kt](https://github.com/keiyoushi/extensions-source/blob/main/stub/src/main/java/eu/kanade/tachiyomi/source/Source.kt)
  - Keiyoushi extensions-source identifies its source code as Apache-2.0.

## Manifest format

The Keiyoushi manifest generator emits these metadata keys:

| Key | Meaning |
| --- | --- |
| `tachiyomix.name` | Display name |
| `tachiyomi.extension.class` | Generated extension entry-point class |
| `tachiyomi.extension.nsfw` | Legacy NSFW flag |
| `tachiyomix.contentWarning` | Content warning level |
| `tachiyomix.extensionLib` | Extension API compatibility version |

Package name, version name, and version code are Android manifest attributes:
- `manifest package`
- `android:versionName`
- `android:versionCode`

The fixture parser now uses these names. Current Keiyoushi build conventions set the generated entry point class name to `keiyoushi.source.Generated`; the loader must honor the manifest value rather than hard-code a class name. Older packages may expose `tachiyomi.extension.factory`, which is retained as a legacy entry-point option.

## Current Keiyoushi source contract

The current Keiyoushi contributor guide is the source of truth for its extensions:

- Extensions must implement `keiyoushi.source.KeiSource`, directly or through a theme base class.
- `KeiSource` extends Mihon's `HttpSource`.
- `KeiSource` is suspend-function based and requires implementations for popular manga, latest manga, search, manga update, and page-list retrieval.
- The Keiyoushi compile-time stub is derived from tachiyomix 1.6 with Keiyoushi-specific changes.
- `SourceFactory` is obsolete for current Keiyoushi sources; multiple sources are declared in Gradle `source {}` blocks and the generated entry point handles them.
- `HttpSource` is a superclass, but current Keiyoushi extensions must not extend it directly.

This supersedes the earlier assumption that a generic `SourceFactory` adapter alone would cover current Keiyoushi packages. We retain it only as a compatibility path for older Mihon/Tachiyomi packages.

## Mihon API shape

At the pinned Mihon source API snapshot:

- `eu.kanade.tachiyomi.source.Source` is the source contract.
- `SourceFactory.createSources()` returns a list of `Source` objects for legacy multi-source extensions.
- Source operations use Kotlin suspend functions for popular, latest, search, manga updates, and page lists.
- The API also exposes source identity/name/language and latest-support metadata.
- `HttpSource` provides common HTTP behavior and compatibility helpers.

The current Keiyoushi version catalog (reviewed 2026-12-12) specifies Kotlin Gradle plugin 2.4.10, coroutines 1.11.0, serialization 1.11.0, OkHttp 5.4.0, Jsoup 1.22.2, and Injekt commit `4135455a2a`. CI now successfully compiles the pinned Keiyoushi `core` Android library and its actual `KeiSource` source against the pinned stub API. The CI runner does not yet publish Android API 37, so the validation checkout temporarily lowers only the compile SDK catalog value to API 36; this validates the Kotlin/core source build but is not a production Android SDK target decision. This is not yet a resolved runtime dependency lock for the iOS app. Extension-specific libraries and older extension generations may require additional dependencies.

The newer Mihon `Source.language` property is marked as introduced in tachiyomix 1.7, but its default implementation falls back to the legacy `lang` property. Keiyoushi's current extension stub is based on 1.6 and does not require the 1.7 property. This alone is not evidence of a binary compatibility break.

## What the new host prototype does

The Java host has a reflection adapter that recognizes the public Mihon binary names:
- `eu.kanade.tachiyomi.source.Source`
- `eu.kanade.tachiyomi.source.SourceFactory`

It can instantiate an entry point, enumerate a `Source`, or call the legacy factory and enumerate its returned sources. The adapter prefers `language` when present and falls back to `lang`.

**API class ownership is now enforced:** the adapter resolves `Source` and `SourceFactory` from the host's parent classloader only. It will not accept a copy of those interfaces bundled inside an extension JAR. This prevents an extension from making itself appear compatible merely by packaging its own look-alike API classes.

The CI now checks out the pinned Keiyoushi source revision `845bdcac2c4627204cdb13372eeed2b4b30a2386` and compiles the actual `stub/Source.kt`, `SourceFactory.kt`, and their model contracts into the host classpath. The extension fixture JAR contains only Kotlin fixture classes; the API classes remain parent-owned. A Kotlin coroutine bridge calls the real suspend `Source.getSearchManga` method. The Java host retains the instantiated source object and routes its `searchManga` action through that bridge. CI verifies the complete load → enumerate → search → unload path, including a query-derived manga title returned through the host's JSON boundary.

This is stronger than the earlier test-only ABI stand-ins: it verifies the pinned upstream API bytecode contract, actual Keiyoushi core/`KeiSource` compilation, KSP generation and compilation of the real `keiyoushi.source.Generated` entry-point shape, source enumeration, metadata extraction, and suspend search invocation through the host dispatch path. The KSP test uses a small purpose-built Keiyoushi probe module; it is not an unmodified extension APK from the repository, and the generated entry point has not yet been loaded and executed by the host.

Search and page operations are not implemented for real Mihon sources yet. They are suspend functions and require a Kotlin coroutine bridge plus the actual model classes and compatible dependency graph. The existing echo search is still only a fixture.

## Runtime and dependency requirements

The actual extension runtime must supply more than the Source interfaces:

1. A coherent pinned Mihon source API and Keiyoushi runtime/API release.
2. Kotlin standard library and the exact coroutine ABI required by the extension.
3. The compatible OkHttp 5.x/Okio, Jsoup, serialization, compression, and Injekt dependencies.
4. Keiyoushi runtime helpers and extension-specific libraries; older extensions may bring additional RxJava or other dependencies.
5. Android API compatibility for classes used by extension code, including preferences, context, logging, WebView-related services, and AndroidX APIs.
6. APK binary-manifest parsing and DEX-to-JAR conversion for repository APK packages.
7. Source-specific network behavior, cookies, request headers, image fetch headers, and user-agent configuration.

The current Suwayomi loader demonstrates how much infrastructure is needed: it parses APK package metadata, converts DEX to JAR, uses an extension classloader, and supplies AndroidCompat and shared dependencies. Its current loader gate is extension-lib 1.3–1.6, but current Keiyoushi code has moved to a KeiSource-based extension convention. We should reuse neither its whole server nor assume its version gate automatically proves current Keiyoushi compatibility.

## Licensing and security

- Mihon's repository is Apache-2.0; preserve applicable notices if source is reused.
- Suwayomi-Server is MPL-2.0; modifications to MPL-covered files must comply with its source-disclosure and notice terms.
- Keiyoushi extensions-source is Apache-2.0, but individual packages and runtime dependencies still require review.
- AndroidCompat, OpenJDK Mobile, dex2jar, Android stubs, OkHttp, Kotlin, and every bundled dependency need a pinned bill of materials and per-component license review.
- No Suwayomi server implementation or TachiyomiAZ GPL-3.0 iOS code has been copied into this project.
- Extensions execute code with broad access to the host process. A classloader is not a security sandbox. Trust prompts, package/signature checks, and a realistic isolation strategy are required before distribution.

## Next acceptance milestones

1. Load and execute the KSP-generated entry point from the probe module through the host, then load an unmodified repository extension APK.
2. Resolve and pin the real extension's complete dependency graph, including AndroidCompat and required runtime services.
3. Bridge popular/latest/search, manga details, chapter updates, and page-list calls through Kotlin coroutines.
4. Verify HTTP behavior, cookies, request headers, and image requests with a current Keiyoushi source.
5. Produce a pinned runtime dependency bill of materials with license and compatibility checks.
6. Only then investigate iOS arm64 JVM packaging and Swift/JNI integration.
