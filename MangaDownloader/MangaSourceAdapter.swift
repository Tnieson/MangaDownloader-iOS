import Foundation

/// Normalized manga metadata shared by every native source connector.
struct MangaCatalogEntry: Identifiable, Hashable, Sendable {
    let id: String
    let sourceID: String
    let title: String
    let description: String
    let coverURL: URL?
    let url: String
}

/// A chapter as presented by a source connector, independent of its website/API model.
struct MangaChapterEntry: Identifiable, Hashable, Sendable {
    let id: String
    let sourceID: String
    let mangaID: String
    let title: String
    let chapterNumber: String?
    let languageCode: String?
    let pageCount: Int?
    let isAvailableInNativeReader: Bool
    let url: String
    let branch: String?
}

/// The only payload the shared online reader needs after a source resolves a chapter.
struct MangaReaderChapter: Identifiable, Hashable, Sendable {
    let id: String
    let sourceID: String
    let seriesTitle: String
    let chapterTitle: String
    let pageURLs: [URL]
}

/// Implementations must use a source's documented/permitted access methods.
/// Website-only shortcuts deliberately do not conform to this protocol.
protocol MangaSourceAdapter: Sendable {
    var sourceID: String { get }
    var displayName: String { get }

    func searchManga(query: String) async throws -> [MangaCatalogEntry]
    func chapters(for manga: MangaCatalogEntry) async throws -> [MangaChapterEntry]
    func pageURLs(for chapter: MangaChapterEntry) async throws -> [URL]
}

/// Registry for native adapters. Browser shortcuts are intentionally stored elsewhere.
@MainActor
final class MangaSourceAdapterRegistry {
    private var adapters: [String: any MangaSourceAdapter] = [:]

    func register(_ adapter: any MangaSourceAdapter) {
        adapters[adapter.sourceID] = adapter
    }

    func adapter(for sourceID: String) -> (any MangaSourceAdapter)? {
        adapters[sourceID]
    }

    var registeredSourceIDs: [String] {
        adapters.keys.sorted()
    }
}


import SwiftUI
import UIKit

/// Loads provider images with the same browser-style request context used by
/// the native One Piece Fans connector. Other hosts receive a normal image request.
struct MangaRemoteImage: View {
    let url: URL
    var contentMode: ContentMode = .fit
    @State private var loadedImage: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let loadedImage {
                Image(uiImage: loadedImage)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else if failed {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(uiColor: .tertiarySystemFill))
                    .overlay(Image(systemName: "book.closed").foregroundStyle(.secondary))
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(uiColor: .tertiarySystemFill))
                    .overlay(ProgressView())
            }
        }
        .task(id: url) {
            loadedImage = nil
            failed = false
            do {
                var request = URLRequest(url: url)
                request.timeoutInterval = 25
                request.setValue("image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8", forHTTPHeaderField: "Accept")
                request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
                if url.host?.lowercased() == "one-piece-fans2.com" || url.host?.lowercased().hasSuffix(".one-piece-fans2.com") == true {
                    request.setValue("https://one-piece-fans2.com/", forHTTPHeaderField: "Referer")
                    request.setValue("same-origin", forHTTPHeaderField: "Sec-Fetch-Site")
                    request.setValue("no-cors", forHTTPHeaderField: "Sec-Fetch-Mode")
                    request.setValue("image", forHTTPHeaderField: "Sec-Fetch-Dest")
                }
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                      let image = UIImage(data: data) else {
                    failed = true
                    return
                }
                loadedImage = image
            } catch {
                failed = true
            }
        }
    }
}
