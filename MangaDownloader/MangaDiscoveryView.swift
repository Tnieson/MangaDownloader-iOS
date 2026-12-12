import SwiftUI

struct MangaDiscoveryView: View {
    var onSelect: (String) -> Void
    var isEnabled: Bool = true
    @State private var query = ""
    @State private var results: [DiscoveryManga] = []
    @State private var isSearching = false
    @State private var hasSearched = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Discover manga").font(.title2.bold())
                Text("Search the MangaDex catalog and open a series to browse its chapters.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                TextField("Search titles, e.g. One Piece", text: $query)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.search).onSubmit { Task { await search() } }
                    .padding(13)
                    .background(Color(uiColor: .tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 11))
                Button { Task { await search() } } label: {
                    if isSearching { ProgressView().frame(width: 44, height: 44) }
                    else { Image(systemName: "magnifyingglass").frame(width: 44, height: 44) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!isEnabled || isSearching || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if isEnabled {
                Label("Native catalog: MangaDex", systemImage: "books.vertical.fill")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Label("MangaDex search is disabled in Settings → Sources.", systemImage: "pause.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(.red)
            }
            if hasSearched && results.isEmpty && !isSearching && errorMessage == nil {
                ContentUnavailableView("No manga found", systemImage: "book.closed", description: Text("Try another title or spelling."))
                    .frame(maxWidth: .infinity, minHeight: 110)
            }
            if !results.isEmpty {
                LazyVStack(spacing: 0) {
                    ForEach(results) { manga in
                        Button { onSelect("https://mangadex.org/title/\(manga.id)") } label: {
                            HStack(spacing: 12) {
                                AsyncImage(url: manga.coverURL) { image in
                                    image.resizable().scaledToFill()
                                } placeholder: {
                                    RoundedRectangle(cornerRadius: 8).fill(Color(uiColor: .tertiarySystemFill))
                                        .overlay(Image(systemName: "book.closed").foregroundStyle(.secondary))
                                }
                                .frame(width: 62, height: 84).clipShape(RoundedRectangle(cornerRadius: 8))
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(manga.title).font(.body.weight(.semibold)).foregroundStyle(.primary)
                                        .multilineTextAlignment(.leading)
                                    if !manga.description.isEmpty {
                                        Text(manga.description).font(.caption).foregroundStyle(.secondary)
                                            .lineLimit(3).multilineTextAlignment(.leading)
                                    }
                                    Text("MangaDex").font(.caption2.weight(.medium)).foregroundStyle(.tint)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 10).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if manga.id != results.last?.id { Divider() }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
    }

    private func search() async {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isEnabled, !term.isEmpty, !isSearching else { return }
        isSearching = true
        hasSearched = true
        errorMessage = nil
        results = []
        do {
            var components = URLComponents(string: "https://api.mangadex.org/manga")!
            components.queryItems = [
                URLQueryItem(name: "title", value: term),
                URLQueryItem(name: "limit", value: "24"),
                URLQueryItem(name: "order[relevance]", value: "desc"),
                URLQueryItem(name: "includes[]", value: "cover_art"),
                URLQueryItem(name: "contentRating[]", value: "safe"),
                URLQueryItem(name: "contentRating[]", value: "suggestive")
            ]
            var request = URLRequest(url: components.url!)
            request.timeoutInterval = 25
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw DiscoveryError.server
            }
            results = try JSONDecoder().decode(DiscoveryResponse.self, from: data).data.map { item in
                let title = item.attributes.title["en"] ?? item.attributes.title.values.first ?? "Untitled manga"
                let description = item.attributes.description["en"] ?? item.attributes.description.values.first ?? ""
                let filename = item.relationships.first(where: { $0.type == "cover_art" })?.attributes?.fileName
                let cover = filename.flatMap { URL(string: "https://uploads.mangadex.org/covers/\(item.id)/\($0).256.jpg") }
                return DiscoveryManga(id: item.id, title: title, description: description, coverURL: cover)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        isSearching = false
    }
}

private struct DiscoveryManga: Identifiable {
    let id: String
    let title: String
    let description: String
    let coverURL: URL?
}

private struct DiscoveryResponse: Decodable {
    struct Item: Decodable {
        struct Attributes: Decodable {
            let title: [String: String]
            let description: [String: String]
        }
        let id: String
        let attributes: Attributes
        let relationships: [Relationship]
    }
    struct Relationship: Decodable {
        struct Attributes: Decodable {
            let fileName: String?
        }
        let id: String
        let type: String
        let attributes: Attributes?
    }
    let data: [Item]
}

private enum DiscoveryError: LocalizedError {
    case server
    var errorDescription: String? { "MangaDex search is temporarily unavailable. Please try again." }
}
