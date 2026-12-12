# Manga Downloader for iOS

A native SwiftUI iPhone/iPad client inspired by the workflow of [Manga Downloader](https://github.com/elboletaire/manga-downloader).

## Current implementation

- Adaptive interface with a Duo-friendly wider-layout breakpoint and horizontal edge-to-edge content.
- Persistent Source Manager in Settings with enable/disable controls for built-in source entries and custom website shortcuts that open in the in-app browser. MangaDex is currently the only native searchable catalog; other listed websites are browser access until separately permitted native connectors are implemented.
- MangaDex title discovery and search with cover art, descriptions, and direct selection into the series/chapter workflow, plus URL-based loading through the public MangaDex API.
- Other HTTP/HTTPS manga website URLs open in an in-app browser with address entry, reload, and swipe navigation. This makes the app useful for browsing sites that do not yet have a native downloader adapter.
- Language selection, scanlation group filtering, and chapter selection (All / None), with group credits displayed in chapter details and the reader.
- Sequential MangaDex chapter-page downloads to local Documents storage, with temporary API-failure retries and cleanup of incomplete chapters.
- Online MangaDex chapter reader that retrieves the chapter page manifest first, then loads page images progressively as the reader displays them; it uses the same full-screen right-to-left page-curl and Duo two-page spread layout without first saving the whole chapter.
- Offline chapter library with MangaDex cover artwork.
- Import user-provided ZIP/CBZ manga archives, PDF documents, and individual image pages into the built-in offline reader. ZIP/CBZ pages are sorted naturally and PDF pages are rendered into reader-ready images.
- Full-screen manga reader using a native UIKit page-curl controller. On wider displays it presents a right-to-left two-page book spread, with the opening page by itself; on narrower displays it uses single-page reading.

## Current limitations

**MangaDex is currently the only source with native chapter-list and download integration.** Other sites open in the built-in browser, but their chapters are not yet parsed or downloaded into the offline library. The upstream desktop project has hundreds of site adapters and browser-backed downloader components; those Go/browser components are not included in this iOS app. Native adapters must be implemented and tested individually. Sites that require desktop Chromium, JavaScript challenges, or Cloudflare verification may not work reliably in the iOS browser.

The app is intended for free-to-read content and does not provide paid access, bypass subscriptions or paywalls, or remove DRM. Users should follow each site's terms and the rights holder's permissions.

Downloads currently save original page images individually. Archive export (CBZ/CBR/EPUB/PDF), background download scheduling, persistent reading-position sync, and additional native site adapters remain future work. The page-curl reader handles downloaded chapters and imported ZIP/CBZ/CBR/RAR archives, image-based EPUBs, PDFs, and image files. Text-only/reflowable EPUB novels are not yet supported by the image-page reader.

## Upstream project

The interface workflow and feature direction are based on the open-source [elboletaire/manga-downloader](https://github.com/elboletaire/manga-downloader) project. This iOS repository is not affiliated with or endorsed by the upstream author. Please consult the upstream repository for its current license and notices before redistributing derivative upstream code.

## Build

The GitHub Actions workflow is intentionally manual-only so ordinary commits do not consume build minutes. When the source is ready, open **Actions → iOS IPA Build → Run workflow** on `main`. The workflow builds an unsigned device IPA; sign it with your preferred signing service (such as Signulous) before installing it on an iPhone or iPad.


## Archive library notices

RAR extraction uses [Unrar.swift](https://github.com/mtgto/Unrar.swift), which wraps the UnRAR source from RARLAB. The UnRAR source may be used to handle RAR archives but must not be used to create a RAR-compatible archiver. The upstream source and its license notices are included by the Swift package dependency.
