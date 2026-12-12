# Manga Downloader for iOS

A native SwiftUI iPhone/iPad client inspired by the workflow of [Manga Downloader](https://github.com/elboletaire/manga-downloader).

## Current implementation

- iPhone Duo-ready adaptive shell built with the iOS 27.1 SDK: the unfolded inner display uses a full-height navigation rail in both portrait and landscape, while the folded outer display returns to compact bottom navigation. Layout responds to the app window's size classes and safe areas rather than fixed device dimensions.
- Source Manager in Settings with enable/disable controls for publisher website shortcuts and custom browser shortcuts. Website entries are explicitly labeled browser-only and are not presented as native reader integrations.
- Normalized native source-adapter contract for cross-source manga search, chapter listings, and ordered page manifests. The shared online page-curl reader now consumes a source-neutral chapter payload instead of MangaDex API models.
- Nyora public-helper adapter for its live source catalogue, per-source manga search, chapter details, and page manifests. Discover prioritizes MangaFire when the helper lists it, then MangaPill / Weeb Central, and routes resolved pages into the existing native reader.
- Other HTTP/HTTPS manga website URLs open in an in-app browser with address entry, reload, and swipe navigation. This makes the app useful for browsing sites that do not yet have a native downloader adapter.
- Offline chapter library with adaptive card grids, ZIP/CBZ/PDF/image imports staged safely from Files and iCloud providers, and import progress/error feedback.
- Import user-provided ZIP/CBZ manga archives, PDF documents, and individual image pages into the built-in offline reader. ZIP/CBZ pages are sorted naturally and PDF pages are rendered into reader-ready images.
- Full-screen manga reader using a native UIKit page-curl controller. On unfolded Duo landscape it presents a right-to-left two-page book spread, with the opening page by itself; in portrait it uses a single full-display page. Reader controls include previous/next navigation and a page-position slider, and the reading position is preserved when switching between single-page and spread layouts.

## Current limitations

**The Nyora helper adapter is implemented but still needs a successful iOS build and live-device verification.** It calls the public helper's read-only catalogue/search/details/pages routes; it does not bundle Nyora parser code or attempt to solve source access challenges. The app filters adult, broken, anti-bot-flagged, and Cloudflare Wall-B sources from the returned catalogue. Discover can search a small preferred set of compatible sources in parallel (prioritizing MangaFire, MangaPill, and Weeb Central when present) or search an individual source. The source picker is searchable, and the last selected source is remembered locally. Search results retain source-specific identity so the same title returned by different sites does not collide in the grid. The Swift client follows the helper's documented response shapes for catalogue entries, manga/chapter details, and page objects; it also rewrites helper-generated loopback image-proxy URLs to the public helper host instead of nesting them as image targets. These mappings are based on the public Nyora API implementation and still require a live-device build/test. The helper is a third-party service, so its availability and supported sources can change independently of this app. Browser shortcuts remain available under Settings but are explicitly labeled as website-only. MangaDex has been removed from the default source list and Discover; legacy MangaDex API models remain in the older chapter workflow, while the shared page-curl renderer is now source-neutral. The local/offline reader and user imports remain available.

The app is intended for free-to-read content and does not provide paid access, bypass subscriptions or paywalls, solve anti-bot challenges, or remove DRM. Users should follow each site's terms and the rights holder's permissions. The online source catalogue and image relay are provided by the external Nyora helper; the app itself does not host manga.

Downloads currently save original page images individually. Archive export (CBZ/CBR/EPUB/PDF), background download scheduling, persistent reading-position sync, and additional native site adapters remain future work. The page-curl reader handles downloaded chapters and imported ZIP/CBZ/CBR/RAR archives, image-based EPUBs, PDFs, and image files. Text-only/reflowable EPUB novels are not yet supported by the image-page reader.

## Upstream project

The interface workflow and feature direction are based on the open-source [elboletaire/manga-downloader](https://github.com/elboletaire/manga-downloader) project. This iOS repository is not affiliated with or endorsed by the upstream author. Please consult the upstream repository for its current license and notices before redistributing derivative upstream code.

## iPhone Duo layout

The project is built with Xcode 27.1 and the iOS 27.1 SDK. The app avoids fixed screen-size and device-orientation assumptions, uses regular/compact size classes for the main navigation, and extends the reader artwork behind the system safe area while keeping controls inset. The unfolded Duo uses a navigation rail and adaptive chapter/catalog grids; the portrait reader uses one page at a time, while landscape uses right-to-left two-page spreads. The GitHub-hosted `xcode-27` runner includes the iPhone Duo simulator runtime for future pose-by-pose validation.

## Build

The GitHub Actions workflow is intentionally manual-only so ordinary commits do not consume build minutes. When the source is ready, open **Actions → iOS IPA Build → Run workflow** on `main`. The workflow builds an unsigned device IPA; sign it with your preferred signing service (such as Signulous) before installing it on an iPhone or iPad.


## Archive library notices

RAR extraction uses [Unrar.swift](https://github.com/mtgto/Unrar.swift), which wraps the UnRAR source from RARLAB. The UnRAR source may be used to handle RAR archives but must not be used to create a RAR-compatible archiver. The upstream source and its license notices are included by the Swift package dependency.
