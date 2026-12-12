import SwiftUI

struct MangaDiscoveryView: View {
    var onSelect: (String) -> Void
    var isEnabled: Bool = true

    @State private var query = ""
    @State private var results: [DiscoveryManga] = []
    @State private var trending: [DiscoveryManga] = []
    @State private var isSearching = false
    @State private var isLoadingTrending = false
    @State private var hasSearched = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            searchBar

            if !isEnabled {
                Label("Enable MangaDex in Settings → Sources to browse its catalog.", systemImage: "pause.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }

            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(.red)
            }

            if hasSearched {
                searchResults
            } else {
                featuredSection
                popularSection
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task { await loadTrending() }
        .onChange(of: isEnabled) { _, enabled in
            if enabled && trending.isEmpty { Task { await loadTrending() } }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search manga", text: $query)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .submitLabel(.search).onSubmit { Task { await search() } }
            if !query.isEmpty {
                Button {
                    query = ""
                    results = []
                    hasSearched = false
                    errorMessage = nil
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
            }
            Button { Task { await search() } } label: {
                if isSearching { ProgressView().frame(width: 30, height: 30) }
                else { Image(systemName: "arrow.right").font(.headline).frame(width: 30, height: 30) }
            }
            .foregroundStyle(.white)
            .background(Color.red, in: Circle())
            .disabled(!isEnabled || isSearching || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 11)
        .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
    }

    private var featuredSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeading("Popular on MangaDex", subtitle: "Reader favorites")
            if isLoadingTrending && trending.isEmpty {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 28)
            } else if trending.isEmpty {
                Text("Popular titles will appear here when the catalog is available.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(Array(trending.prefix(8))) { manga in
                            coverCard(manga, width: 142, height: 204)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private var popularSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeading("More to explore", subtitle: "Discover something new")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 190, maximum: 280), spacing: 14)], spacing: 14) {
                ForEach(Array(trending.dropFirst(8).prefix(8))) { manga in
                    Button { onSelect("https://mangadex.org/title/\(manga.id)") } label: {
                        HStack(alignment: .top, spacing: 9) {
                            AsyncImage(url: manga.coverURL) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                RoundedRectangle(cornerRadius: 7).fill(Color(uiColor: .tertiarySystemFill))
                            }
                            .frame(width: 66, height: 88)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                            Text(manga.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(3)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var searchResults: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeading("Search results", subtitle: "\(results.count) titles")
            if isSearching {
                ProgressView().frame(maxWidth: .infinity).padding()
            } else if results.isEmpty && errorMessage == nil {
                ContentUnavailableView("No manga found", systemImage: "book.closed", description: Text("Try another title or spelling."))
                    .frame(maxWidth: .infinity, minHeight: 110)
            } else {
                LazyVStack(spacing: 0) {
                    ForEach(results) { manga in
                        Button { onSelect("https://mangadex.org/title/\(manga.id)") } label: {
                            HStack(spacing: 12) {
                                AsyncImage(url: manga.coverURL) { image in
                                    image.resizable().scaledToFill()
                                } placeholder: {
                                    RoundedRectangle(cornerRadius: 8).fill(Color(uiColor: .tertiarySystemFill))
                                }
                                .frame(width: 62, height: 84)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(manga.title).font(.body.weight(.semibold)).foregroundStyle(.primary)
                                    if !manga.description.isEmpty {
                                        Text(manga.description).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                                    }
                                    Text("MangaDex").font(.caption2.weight(.medium)).foregroundStyle(.red)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if manga.id != results.last?.id { Divider() }
                    }
                }
            }
        }
    }

    private func sectionHeading(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.title3.bold())
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func coverCard(_ manga: DiscoveryManga, width: CGFloat, height: CGFloat) -> some View {
        Button { onSelect("https://mangadex.org/title/\(manga.id)") } label: {
            VStack(alignment: .leading, spacing: 7) {
                AsyncImage(url: manga.coverURL) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(uiColor: .tertiarySystemFill))
                        .overlay(Image(systemName: "book.closed").foregroundStyle(.secondary))
                }
                .frame(width: width, height: height)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                Text(manga.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(width: width, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
    }

    private func loadTrending() async {
        guard isEnabled, trending.isEmpty, !isLoadingTrending else { return }
        isLoadingTrending = true
        do {
            trending = try await fetchCatalog(query: nil, limit: 16, orderByPopularity: true)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoadingTrending = false
    }

    private func search() async {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isEnabled, !term.isEmpty, !isSearching else { return }
        isSearching = true
        hasSearched = true
        errorMessage = nil
        results = []
        do {
            results = try await fetchCatalog(query: term, limit: 24, orderByPopularity: false)
        } catch {
            errorMessage = error.localizedDescription
        }
        isSearching = false
    }

    private func fetchCatalog(query: String?, limit: Int, orderByPopularity: Bool) async throws -> [DiscoveryManga] {
        var components = URLComponents(string: "https://api.mangadex.org/manga")!
        var items = [
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "includes[]", value: "cover_art"),
            URLQueryItem(name: "contentRating[]", value: "safe"),
            URLQueryItem(name: "contentRating[]", value: "suggestive")
        ]
        if let query {
            items.append(URLQueryItem(name: "title", value: query))
            items.append(URLQueryItem(name: "order[relevance]", value: "desc"))
        } else if orderByPopularity {
            items.append(URLQueryItem(name: "order[followedCount]", value: "desc"))
        }
        components.queryItems = items
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 25
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw DiscoveryError.server
        }
        return try JSONDecoder().decode(DiscoveryResponse.self, from: data).data.map { item in
            let title = item.attributes.title["en"] ?? item.attributes.title.values.first ?? "Untitled manga"
            let description = item.attributes.description["en"] ?? item.attributes.description.values.first ?? ""
            let filename = item.relationships.first(where: { $0.type == "cover_art" })?.attributes?.fileName
            let cover = filename.flatMap { URL(string: "https://uploads.mangadex.org/covers/\(item.id)/\($0).256.jpg") }
            return DiscoveryManga(id: item.id, title: title, description: description, coverURL: cover)
        }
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
    var errorDescription: String? { "MangaDex is temporarily unavailable. Please try again." }
}
