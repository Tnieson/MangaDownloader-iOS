import Foundation

/// Native iOS implementation of the public JSON endpoints used by the
/// Keiyoushi One Piece Fans source. It does not load or execute the Android APK.
struct OnePieceFansSourceAdapter: MangaSourceAdapter {
    let sourceID: String
    let displayName: String
    let language: String

    private let baseURL = URL(string: "https://one-piece-fans2.com")!

    func searchManga(query: String) async throws -> [MangaCatalogEntry] {
        // This provider is a One Piece catalogue, not a general manga search.
        // The upstream extension exposes its available scan groups from this JSON.
        let url = baseURL.appendingPathComponent("fansubs-config.json")
        let root = try await getJSON(url)
        guard let groups = root[language] as? [[String: Any]] else {
            throw SourceError.unavailableLanguage(language)
        }

        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return groups.compactMap { item in
            guard let path = item["path"] as? String,
                  let title = item["title"] as? String,
                  !path.isEmpty else { return nil }
            let displayTitle = "One Piece (\(title))"
            guard term.isEmpty || displayTitle.localizedCaseInsensitiveContains(term) else { return nil }
            return MangaCatalogEntry(
                id: sourceID + "|" + path,
                sourceID: sourceID,
                title: displayTitle,
                description: "",
                coverURL: URL(string: "https://one-piece-fans2.com/images/luffy.png"),
                url: path
            )
        }
    }

    func chapters(for manga: MangaCatalogEntry) async throws -> [MangaChapterEntry] {
        let url = try endpoint("server.php", query: [
            URLQueryItem(name: "lang", value: language),
            URLQueryItem(name: "folderName", value: manga.url)
        ])
        let numbers = try await stringArray(url)
        return numbers.map { number in
            MangaChapterEntry(
                id: manga.url + "/" + number,
                sourceID: sourceID,
                mangaID: manga.id,
                title: "Chapter " + number,
                chapterNumber: number,
                languageCode: language,
                pageCount: nil,
                isAvailableInNativeReader: true,
                url: manga.url + "/" + number,
                branch: nil
            )
        }
    }

    func pageURLs(for chapter: MangaChapterEntry) async throws -> [URL] {
        let parts = chapter.url.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { throw SourceError.invalidChapter }
        let url = try endpoint("server.php", query: [
            URLQueryItem(name: "lang", value: language),
            URLQueryItem(name: "folderName", value: parts[0]),
            URLQueryItem(name: "chapter", value: parts[1])
        ])
        let images = try await stringArray(url)
        return images.compactMap { image in
            if let absolute = URL(string: image),
               let scheme = absolute.scheme?.lowercased(),
               scheme == "https" || scheme == "http" {
                return absolute
            }
            return baseURL
                .appendingPathComponent("mangafiles")
                .appendingPathComponent(language)
                .appendingPathComponent(parts[0])
                .appendingPathComponent(parts[1])
                .appendingPathComponent(image)
        }
    }

    private func endpoint(_ path: String, query: [URLQueryItem]) throws -> URL {
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        components.queryItems = query
        guard let url = components.url else { throw SourceError.invalidResponse }
        return url
    }

    private func getJSON(_ url: URL) async throws -> [String: Any] {
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        request.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue(baseURL.absoluteString + "/", forHTTPHeaderField: "Referer")
        request.setValue("same-origin", forHTTPHeaderField: "Sec-Fetch-Site")
        request.setValue("cors", forHTTPHeaderField: "Sec-Fetch-Mode")
        request.setValue("empty", forHTTPHeaderField: "Sec-Fetch-Dest")
        request.setValue(language == "es" ? "es-ES,es;q=0.9,en;q=0.8" : "en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw SourceError.http(status)
        }
        guard let value = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SourceError.invalidResponse
        }
        return value
    }

    private func stringArray(_ url: URL) async throws -> [String] {
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        request.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue(baseURL.absoluteString + "/", forHTTPHeaderField: "Referer")
        request.setValue("same-origin", forHTTPHeaderField: "Sec-Fetch-Site")
        request.setValue("cors", forHTTPHeaderField: "Sec-Fetch-Mode")
        request.setValue("empty", forHTTPHeaderField: "Sec-Fetch-Dest")
        request.setValue(language == "es" ? "es-ES,es;q=0.9,en;q=0.8" : "en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw SourceError.http(status)
        }
        guard let values = try JSONSerialization.jsonObject(with: data) as? [String] else {
            throw SourceError.invalidResponse
        }
        return values
    }

    private enum SourceError: LocalizedError {
        case invalidResponse
        case invalidChapter
        case unavailableLanguage(String)
        case http(Int)

        var errorDescription: String? {
            switch self {
            case .invalidResponse:
                return "One Piece Fans returned data the reader could not understand."
            case .invalidChapter:
                return "The selected One Piece Fans chapter has an invalid address."
            case .unavailableLanguage(let language):
                return "One Piece Fans does not currently list the \(language) catalogue."
            case .http(let status):
                return "One Piece Fans returned HTTP \(status)."
            }
        }
    }
}
