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
