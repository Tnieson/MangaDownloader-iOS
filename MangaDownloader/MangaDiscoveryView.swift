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
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search manga and series", text: $query)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.search).onSubmit { Task { await search() } }
                if !query.isEmpty {
                    Button { query = ""; results = []; hasSearched = false } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                    }
                }
                Button { Task { await search() } } label: {
                    if isSearching { ProgressView().frame(width: 32, height: 32) }
                    else { Image(systemName: "arrow.right").font(.headline).frame(width: 32, height: 32) }
                }
                .foregroundStyle(.white)
                .background(Color.red, in: Circle())
                .disabled(!isEnabled || isSearching || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
            if !isEnabled {
                Label("Enable MangaDex in Settings → Sources to search its catalog.", systemImage: "pause.circle")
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
        .frame(maxWidth: .infinity, alignment: .leading)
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
