import Foundation

struct NyoraAvailableSource: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let language: String
    let isAdult: Bool
    let isBroken: Bool
    let antiBot: String?
    let cloudflareWall: String?

    var canUseInNativeReader: Bool {
        !isAdult && !isBroken && antiBot == nil && cloudflareWall?.uppercased() != "B"
    }
}

struct NyoraHelperService: Sendable {
    static let shared = NyoraHelperService()
    private let baseURL = URL(string: "https://api.nyora.xyz")!

    func sourceCatalog() async throws -> [NyoraAvailableSource] {
        let root = try await get("/sources/catalog", query: [
            URLQueryItem(name: "format", value: "data-v1")
        ])
        let entries = (root["entries"] as? [[String: Any]])
            ?? (root["sources"] as? [[String: Any]])
            ?? (root["data"] as? [[String: Any]])
            ?? []
        return entries.compactMap { item in
            guard let id = item["id"] as? String,
                  id.hasPrefix("data:"),
                  let name = item["name"] as? String else { return nil }
            let contentType = (item["contentType"] as? String ?? "").lowercased()
            let isAdult = (item["isNsfw"] as? Bool ?? false)
                || (item["nsfw"] as? Bool ?? false)
                || contentType.contains("hentai")
                || contentType.contains("adult")
            return NyoraAvailableSource(
                id: id,
                name: name,
                language: item["lang"] as? String ?? item["locale"] as? String ?? "",
                isAdult: isAdult,
                isBroken: item["isBroken"] as? Bool ?? item["broken"] as? Bool ?? false,
                antiBot: item["antiBot"] as? String,
                cloudflareWall: item["cfWall"] as? String
            )
        }
        .filter(\.canUseInNativeReader)
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func search(sourceID: String, query: String, page: Int = 1) async throws -> [MangaCatalogEntry] {
        let root = try await get("/sources/search", query: [
            URLQueryItem(name: "id", value: sourceID),
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "page", value: String(page))
        ])
        let entries = (root["entries"] as? [[String: Any]]) ?? []
        return entries.compactMap { item in
            guard let url = item["url"] as? String,
                  let title = item["title"] as? String else { return nil }
            let sourceEntryID = String(describing: item["id"] ?? url)
            let cover = item["coverUrl"] as? String ?? item["coverURL"] as? String ?? ""
            return MangaCatalogEntry(
                // A title can appear in several source results; keep SwiftUI identity unique.
                id: sourceID + "|" + sourceEntryID,
                sourceID: sourceID,
                title: title,
                description: item["description"] as? String ?? "",
                coverURL: proxiedImageURL(cover),
                url: url
            )
        }
    }

    func details(sourceID: String, mangaURL: String) async throws -> (description: String, chapters: [MangaChapterEntry]) {
        let root = try await get("/manga/details", query: [
            URLQueryItem(name: "id", value: sourceID),
            URLQueryItem(name: "url", value: mangaURL)
        ])
        let manga = root["manga"] as? [String: Any] ?? root
        let description = manga["description"] as? String ?? ""
        let chapterItems = (root["chapters"] as? [[String: Any]])
            ?? (manga["chapters"] as? [[String: Any]])
            ?? []
        let mangaID = String(describing: manga["id"] ?? mangaURL)
        let chapters = chapterItems.compactMap { item -> MangaChapterEntry? in
            guard let url = item["url"] as? String else { return nil }
            let number = item["number"].map { String(describing: $0) }
                ?? item["chapter"].map { String(describing: $0) }
            let title = item["title"] as? String
                ?? (number.map { "Chapter \($0)" } ?? "Chapter")
            return MangaChapterEntry(
                id: String(describing: item["id"] ?? url),
                sourceID: sourceID,
                mangaID: mangaID,
                title: title,
                chapterNumber: number,
                languageCode: item["language"] as? String ?? item["lang"] as? String,
                pageCount: item["pageCount"] as? Int ?? item["pagesCount"] as? Int,
                isAvailableInNativeReader: true,
                url: url,
                branch: item["branch"] as? String
            )
        }
        return (description, chapters)
    }

    func pageURLs(sourceID: String, chapterURL: String, branch: String? = nil) async throws -> [URL] {
        var query = [
            URLQueryItem(name: "id", value: sourceID),
            URLQueryItem(name: "url", value: chapterURL)
        ]
        if let branch, !branch.isEmpty {
            query.append(URLQueryItem(name: "branch", value: branch))
        }
        let root = try await get("/manga/pages", query: query)
        // The helper contract returns { pages: [{ url, headers? }] }. Accept a
        // string URL too so older helper payloads remain readable.
        let pages = root["pages"] as? [Any] ?? []
        return pages.compactMap { value in
            if let raw = value as? String {
                return proxiedImageURL(raw)
            }
            guard let item = value as? [String: Any],
                  let raw = item["url"] as? String else { return nil }
            let headers = item["headers"] as? [String: String] ?? [:]
            return proxiedImageURL(raw, headers: headers)
        }
    }

    private func get(_ path: String, query: [URLQueryItem]) async throws -> [String: Any] {
        let cleanPath = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        components.path = "/" + cleanPath
        components.queryItems = query
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 45
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Manga Downloader iOS (+https://github.com/Tnieson/MangaDownloader-iOS)", forHTTPHeaderField: "User-Agent")
        // Nyora validates the requesting web-app origin on cross-origin API calls.
        // URLSession does not add this browser Fetch header automatically.
        request.setValue("https://web.nyora.xyz", forHTTPHeaderField: "Origin")

        // The hosted catalogue is session-gated. Browser clients receive an
        // Origin header automatically, then exchange /app/session for a short-
        // lived bearer token before requesting /sources/catalog. Native URLSession
        // does not add Origin to this flow, so provide the public Nyora web origin.
        if cleanPath == "sources/catalog" {
            // Match Nyora Web's catalogueFetch contract: the short-lived bearer
            // ticket is sent on a no-store GET. The browser does not add an Origin
            // header to cross-origin GET requests, so do not synthesize one here.
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
            let token = try await NyoraAppSession.shared.token(baseURL: baseURL)
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }

        var (data, response) = try await URLSession.shared.data(for: request)
        guard var http = response as? HTTPURLResponse else { throw NyoraHelperError.invalidResponse }
        // Nyora Web refreshes the catalogue ticket once if the helper rejects it.
        if cleanPath == "sources/catalog", http.statusCode == 401 {
            let token = try await NyoraAppSession.shared.token(baseURL: baseURL, forceRefresh: true)
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
            (data, response) = try await URLSession.shared.data(for: request)
            guard let refreshed = response as? HTTPURLResponse else { throw NyoraHelperError.invalidResponse }
            http = refreshed
        }
        guard (200..<300).contains(http.statusCode) else {
            let payload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let bodyText = String(data: data.prefix(500), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let message = payload?["error"] as? String
                ?? (http.statusCode == 403
                    ? "The Nyora catalogue request was forbidden (HTTP 403). The helper may be rejecting this request or returning an access challenge."
                    : "The manga source service returned HTTP \(http.statusCode).")
            throw NyoraHelperError.server(message + ((bodyText?.isEmpty == false && payload == nil) ? " Response: " + bodyText! : ""))
        }
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NyoraHelperError.invalidResponse
        }
        if let message = root["error"] as? String { throw NyoraHelperError.server(message) }
        return root
    }

    private func proxiedImageURL(_ raw: String, headers: [String: String] = [:]) -> URL? {
        guard !raw.isEmpty else { return nil }
        if raw.hasPrefix("data:") || raw.hasPrefix("blob:") { return URL(string: raw) }
        if raw.hasPrefix("/image?u=") {
            var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
            components.path = "/image"
            components.percentEncodedQuery = raw.components(separatedBy: "?").dropFirst().joined(separator: "?")
            if !headers.isEmpty, !(components.percentEncodedQuery?.contains("h=") ?? false) {
                var items = components.queryItems ?? []
                items.append(contentsOf: headers.map { URLQueryItem(name: "h", value: "\($0.key):\($0.value)") })
                components.queryItems = items
            }
            return components.url
        }
        if let url = URL(string: raw), url.path.contains("/image"), url.query?.contains("u=") == true {
            // The helper may serialize its own loopback image URL. Repoint that
            // proxy URL to the public helper host; wrapping the loopback URL as
            // the image target would be rejected by the helper's SSRF guard.
            var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
            let sourceComponents = URLComponents(url: url, resolvingAgainstBaseURL: false)
            components.path = url.path
            components.query = sourceComponents?.query
            if !headers.isEmpty, !(url.query?.contains("h=") ?? false) {
                var items = components.queryItems ?? []
                items.append(contentsOf: headers.map { URLQueryItem(name: "h", value: "\($0.key):\($0.value)") })
                components.queryItems = items
            }
            return components.url
        }
        guard let sourceURL = URL(string: raw.hasPrefix("//") ? "https:" + raw : raw),
              let scheme = sourceURL.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return nil }
        var components = URLComponents(url: baseURL.appendingPathComponent("image"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "u", value: sourceURL.absoluteString)]
            + headers.map { URLQueryItem(name: "h", value: "\($0.key):\($0.value)") }
        return components.url
    }
}

struct NyoraSourceAdapter: MangaSourceAdapter {
    let sourceID: String
    let displayName: String
    private let service = NyoraHelperService.shared

    func searchManga(query: String) async throws -> [MangaCatalogEntry] {
        try await service.search(sourceID: sourceID, query: query)
    }

    func chapters(for manga: MangaCatalogEntry) async throws -> [MangaChapterEntry] {
        let details = try await service.details(sourceID: sourceID, mangaURL: manga.url)
        return details.chapters
    }

    func pageURLs(for chapter: MangaChapterEntry) async throws -> [URL] {
        try await service.pageURLs(sourceID: sourceID, chapterURL: chapter.url, branch: chapter.branch)
    }
}

enum NyoraHelperError: LocalizedError {
    case invalidResponse
    case server(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "The manga source service returned an unreadable response."
        case .server(let message):
            return message
        }
    }
}


/// Keeps the helper's short-lived app-session ticket in memory only.
private actor NyoraAppSession {
    static let shared = NyoraAppSession()

    private var cachedToken: String?
    private var expiresAt: Date?

    func token(baseURL: URL, forceRefresh: Bool = false) async throws -> String {
        if forceRefresh {
            cachedToken = nil
            expiresAt = nil
        }
        if let cachedToken, let expiresAt, expiresAt.timeIntervalSinceNow > 15 {
            return cachedToken
        }

        let url = baseURL.appendingPathComponent("app/session")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("https://web.nyora.xyz", forHTTPHeaderField: "Origin")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            let payload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let message = payload?["error"] as? String
                ?? "The manga catalogue could not establish an app session."
            throw NyoraHelperError.server(message)
        }

        guard let payload = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = payload["token"] as? String,
              let lifetime = payload["expiresIn"] as? TimeInterval,
              lifetime > 0, lifetime <= 300 else {
            throw NyoraHelperError.invalidResponse
        }

        cachedToken = token
        expiresAt = Date().addingTimeInterval(lifetime)
        return token
    }
}
