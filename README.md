# Manga Downloader for iOS

A native SwiftUI iPhone/iPad client inspired by the workflow of [Manga Downloader](https://github.com/elboletaire/manga-downloader).

## Current implementation

- Responsive, edge-to-edge SwiftUI interface with Series, Library and Activity sections.
- MangaDex series and chapter URL loading through the public MangaDex API, with a visible MangaDex credit.
- Language selection, scanlation group filtering, and chapter selection (All / None), with group credits displayed in chapter details and the reader.
- Sequential chapter-page downloads to the app's local Documents storage, with temporary API-failure retries and cleanup of incomplete chapters.
- Offline chapter library with MangaDex cover artwork and a full-screen, swipe-through reader.

## Current limitations

This is an independent native iOS implementation, not a direct build of the upstream desktop application. The upstream project has hundreds of site adapters and a browser-backed downloader; those Go/browser components are not included in this iOS app. **At this stage, MangaDex is the first supported source.** Sites that require Chromium, JavaScript challenges or Cloudflare verification are not supported by this native downloader yet. The app does not include ads or paid access to MangaDex content. If a scanlation group requests removal of its work, that content must be removed or made unavailable.

Downloads currently save the original page images individually. Archive export (CBZ/CBR/EPUB/PDF), background download scheduling, richer library management and additional site adapters are future work.

## Upstream project

The interface workflow and feature direction are based on the open-source [elboletaire/manga-downloader](https://github.com/elboletaire/manga-downloader) project. This iOS repository is not affiliated with or endorsed by the upstream author. Please consult the upstream repository for its current license and notices before redistributing derivative upstream code.

## Build

The GitHub Actions workflow is intentionally manual-only so ordinary commits do not consume build minutes. When the source is ready, open **Actions → iOS IPA Build → Run workflow** on `main`. The workflow builds an unsigned device IPA; sign it with your preferred signing service (such as Signulous) before installing it on an iPhone or iPad.
