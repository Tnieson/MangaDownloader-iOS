import SwiftUI

private struct KeiyoushiNativeSourceMatch: Identifiable {
    let provider: KeiyoushiSource
    let source: NyoraAvailableSource
    var id: String { provider.id }
}

@MainActor
struct MangaNativeDiscoveryView: View {
    var onRead: (MangaReaderChapter) -> Void
    var onManageSources: () -> Void
    var onImport: () -> Void

    @State private var adapterRegistry = MangaSourceAdapterRegistry()
    @State private var sources: [NyoraAvailableSource] = []
    @State private var repositoryProviders: [KeiyoushiSource] = []
    @AppStorage("keiyoushi.enabledSources") private var enabledSourcesStorage = ""
    @AppStorage("keiyoushi.repositoryURL") private var repositoryURL = KeiyoushiRepositoryIndex.defaultURL.absoluteString
    @AppStorage("manga.native.selectedSourceID") private var selectedSourceID = ""
    @State private var showingSourcePicker = false
    @State private var showingKeiyoushiRepository = false
    @State private var sourceFilter = ""
    @State private var query = "One Piece"
    @State private var results: [MangaCatalogEntry] = []
    @State private var selectedManga: MangaCatalogEntry?
    @State private var chapters: [MangaChapterEntry] = []
    @State private var isLoadingSources = true
    @State private var isSearching = false
    @State private var isLoadingDetails = false
    @State private var readingChapterID: String?
    @State private var errorMessage: String?

    private var enabledRepositoryProviders: [KeiyoushiSource] {
        let enabledIDs = Set(enabledSourcesStorage.split(separator: "|").map(String.init))
        return repositoryProviders.filter { enabledIDs.contains($0.id) }
    }

    /// A repository provider can use the existing native connector only when the
    /// helper catalogue exposes the same source name. This does not execute its APK.
    private var bridgedRepositorySources: [KeiyoushiNativeSourceMatch] {
        // One Piece Fans has a native iOS adapter, so it is available as soon as
        // the repository metadata is loaded; it does not depend on the Android
        // extension's per-provider enable toggle.
        let nativeProviders = repositoryProviders.filter {
            $0.packageName.caseInsensitiveCompare("eu.kanade.tachiyomi.extension.all.onepiecefans") == .orderedSame
        }
        let otherEnabledProviders = enabledRepositoryProviders.filter {
            $0.packageName.caseInsensitiveCompare("eu.kanade.tachiyomi.extension.all.onepiecefans") != .orderedSame
        }
        return (nativeProviders + otherEnabledProviders).compactMap { provider in
            if provider.packageName.caseInsensitiveCompare("eu.kanade.tachiyomi.extension.all.onepiecefans") == .orderedSame {
                let nativeSource = NyoraAvailableSource(
                    id: provider.id,
                    name: provider.name,
                    language: provider.language,
                    isAdult: false,
                    isBroken: false,
                    antiBot: nil,
                    cloudflareWall: nil
                )
                return KeiyoushiNativeSourceMatch(provider: provider, source: nativeSource)
            }
            guard let source = sources.first(where: {
                normalizedSourceName($0.name) == normalizedSourceName(provider.name)
                    && normalizedLanguage($0.language) == normalizedLanguage(provider.language)
            }) else { return nil }
            return KeiyoushiNativeSourceMatch(provider: provider, source: source)
        }
    }

    private var discoverySources: [NyoraAvailableSource] {
        var seen = Set<String>()
        return (preferredSources + bridgedRepositorySources.map(\.source)).filter { seen.insert($0.id).inserted }
    }

    private func normalizedSourceName(_ value: String) -> String {
        value.lowercased().filter { $0.isLetter || $0.isNumber }
            .replacingOccurrences(of: "english", with: "")
    }

    private func normalizedLanguage(_ value: String) -> String {
        let language = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return language.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? language
    }

    private var selectedSource: NyoraAvailableSource? {
        discoverySources.first { $0.id == selectedSourceID }
    }

    /// A small, predictable cross-source search set avoids firing requests at the entire
    /// catalogue while still checking several likely sources for popular titles.
    private var preferredSources: [NyoraAvailableSource] {
        let preferredIDs = ["data:mangafire"]
        let preferredNames = ["mangapill", "weeb central"]
        let preferred = sources.filter { source in
            preferredIDs.contains(source.id)
                || preferredNames.contains(where: { source.name.localizedCaseInsensitiveContains($0) })
        }
        return preferred.isEmpty ? Array(sources.prefix(3)) : preferred
    }

    private var filteredSources: [NyoraAvailableSource] {
        let term = sourceFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return sources }
        return sources.filter {
            $0.name.localizedCaseInsensitiveContains(term)
                || $0.id.localizedCaseInsensitiveContains(term)
                || $0.language.localizedCaseInsensitiveContains(term)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                if let selectedManga {
                    mangaDetails(selectedManga)
                } else {
                    searchPanel
                    resultsPanel
                }
                Text("Catalogue and image delivery use the Nyora public helper. This app does not host manga. Source availability can change; adult, broken, and access-blocked sources are excluded.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(uiColor: .systemBackground))
        .sheet(isPresented: $showingSourcePicker) {
            sourcePicker
        }
        .sheet(isPresented: $showingKeiyoushiRepository) {
            KeiyoushiRepositoryView()
        }
        .task { await loadSources() }
        .onChange(of: enabledSourcesStorage) { _, _ in Task { await refreshRepositorySelection() } }
        .onChange(of: repositoryURL) { _, _ in Task { await refreshRepositorySelection() } }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Discover")
                    .font(.system(.largeTitle, design: .default).weight(.black))
                Text("Search sources and read in the built-in reader")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button(action: onImport) {
                Label("Import from Files", systemImage: "folder.badge.plus")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityHint("Choose manga archives or page files from the Files app")
            Menu {
                Button {
                    showingKeiyoushiRepository = true
                } label: {
                    Label("Keiyoushi extensions", systemImage: "puzzlepiece.extension")
                }
                Button(action: onManageSources) {
                    Label("Manage websites", systemImage: "slider.horizontal.3")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title2)
                    .foregroundStyle(.primary)
                    .frame(width: 38, height: 42)
            }
            .accessibilityLabel("More discovery actions")
        }
    }

    private var searchPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Reader sources", systemImage: "books.vertical")
                    .font(.headline)
                Spacer()
                if isLoadingSources {
                    ProgressView().controlSize(.small)
                }
            }
            if discoverySources.isEmpty {
                Text(isLoadingSources ? "Loading available sources…" : "No compatible sources are currently available.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Button {
                    sourceFilter = ""
                    showingSourcePicker = true
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(selectedSourceID == "all" ? "Recommended + enabled sources" : (selectedSource?.name ?? "Choose a source"))
                                .font(.body.weight(.semibold))
                            Text(selectedSourceID == "all" ? "\(discoverySources.count) sources available" : (selectedSource?.language.uppercased() ?? "Source catalogue"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(13)
                    .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search manga (e.g. One Piece)", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit { Task { await search() } }
                    Button {
                        Task { await search() }
                    } label: {
                        if isSearching {
                            ProgressView().tint(.white).frame(width: 34, height: 34)
                        } else {
                            Image(systemName: "arrow.right")
                                .font(.headline)
                                .frame(width: 34, height: 34)
                        }
                    }
                    .foregroundStyle(.white)
                    .background(Color.accentColor, in: Circle())
                    .disabled(isSearching || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
            }
        }
        .padding(15)
        .background(Color(uiColor: .secondarySystemBackground).opacity(0.55), in: RoundedRectangle(cornerRadius: 18))
    }

    @ViewBuilder
    private var sourcePicker: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        selectedSourceID = "all"
                        showingSourcePicker = false
                        Task { await search() }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Recommended + enabled sources").font(.body.weight(.semibold))
                                Text(discoverySources.map(\.name).joined(separator: ", "))
                                    .font(.caption).foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                            Spacer()
                            if selectedSourceID == "all" {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                    }
                }
                Section("Repository providers with native support") {
                    ForEach(bridgedRepositorySources) { item in
                        Button {
                            selectedSourceID = item.source.id
                            showingSourcePicker = false
                            Task { await search() }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.provider.name).foregroundStyle(.primary)
                                    Text("Matched native connector available")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if selectedSourceID == item.source.id { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }
                        }
                    }
                    ForEach(enabledRepositoryProviders.filter { provider in
                        !bridgedRepositorySources.contains(where: { $0.provider.id == provider.id })
                    }) { provider in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(provider.name).foregroundStyle(.primary)
                            Text("Selected in repository · iOS connector not available yet")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Section("Available native sources") {
                    ForEach(filteredSources) { source in
                        Button {
                            selectedSourceID = source.id
                            showingSourcePicker = false
                            Task { await search() }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(source.name).foregroundStyle(.primary)
                                    Text([source.language.uppercased(), source.id].filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if selectedSourceID == source.id {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $sourceFilter, prompt: "Find a source")
            .navigationTitle("Reader Sources")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showingSourcePicker = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private var resultsPanel: some View {
        if let errorMessage {
            ContentUnavailableView("Unable to search", systemImage: "wifi.exclamationmark", description: Text(errorMessage))
        } else if isSearching && results.isEmpty {
            ProgressView("Searching…").frame(maxWidth: .infinity).padding(.vertical, 30)
        } else if !results.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Search results")
                    .font(.title3.bold())
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 132, maximum: 220), spacing: 14)], alignment: .leading, spacing: 16) {
                    ForEach(results) { manga in
                        Button {
                            Task { await openManga(manga) }
                        } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                Group {
                                    if let coverURL = manga.coverURL {
                                        MangaRemoteImage(url: coverURL, contentMode: .fill)
                                    } else {
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(Color(uiColor: .tertiarySystemFill))
                                            .overlay(Image(systemName: "book.closed").foregroundStyle(.secondary))
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .aspectRatio(0.68, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                Text(manga.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text(discoverySources.first(where: { $0.id == manga.sourceID })?.name ?? "Reader source")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        } else if !isLoadingSources && !isSearching {
            ContentUnavailableView("Search for manga", systemImage: "books.vertical", description: Text("Choose a reader source and search for a title."))
                .frame(maxWidth: .infinity, minHeight: 130)
        } else {
            EmptyView()
        }
    }

    private func mangaDetails(_ manga: MangaCatalogEntry) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                selectedManga = nil
                chapters = []
                errorMessage = nil
            } label: {
                Label("Back to results", systemImage: "chevron.left")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.plain)

            HStack(alignment: .top, spacing: 14) {
                Group {
                    if let coverURL = manga.coverURL {
                        MangaRemoteImage(url: coverURL, contentMode: .fill)
                    } else {
                        RoundedRectangle(cornerRadius: 9).fill(Color(uiColor: .tertiarySystemFill))
                    }
                }
                .frame(width: 112, height: 158)
                .clipShape(RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 7) {
                    Text(manga.title).font(.title2.bold())
                    Text(discoverySources.first(where: { $0.id == manga.sourceID })?.name ?? "Online source")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    if !manga.description.isEmpty {
                        Text(manga.description)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(5)
                    }
                }
                Spacer(minLength: 0)
            }

            HStack {
                Text("Chapters").font(.title3.bold())
                Spacer()
                Text("\(chapters.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if isLoadingDetails {
                ProgressView("Loading chapters…").frame(maxWidth: .infinity).padding()
            } else if chapters.isEmpty {
                ContentUnavailableView("No chapters available", systemImage: "text.book.closed")
            } else {
                LazyVStack(spacing: 2) {
                    ForEach(chapters) { chapter in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(chapter.title).font(.subheadline.weight(.medium)).lineLimit(1)
                                HStack(spacing: 6) {
                                    if let number = chapter.chapterNumber {
                                        Text("Chapter \(number)")
                                    }
                                    if let pageCount = chapter.pageCount {
                                        Text("· \(pageCount) pages")
                                    }
                                }
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 4)
                            Button {
                                Task { await read(chapter, manga: manga) }
                            } label: {
                                if readingChapterID == chapter.id {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: "book.pages")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(width: 30, height: 28)
                                }
                            }
                            .buttonStyle(.borderless)
                            .tint(.accentColor)
                            .disabled(readingChapterID != nil)
                            .accessibilityLabel("Read \(chapter.title)")
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(Color(uiColor: .secondarySystemBackground).opacity(0.65), in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
    }

    private func languageSuffix(_ source: NyoraAvailableSource) -> String {
        source.language.isEmpty ? "" : " · " + source.language.uppercased()
    }

    private func adapter(for sourceID: String) -> any MangaSourceAdapter {
        if let existing = adapterRegistry.adapter(for: sourceID) {
            return existing
        }
        if let provider = repositoryProviders.first(where: { $0.id == sourceID }),
           provider.packageName.caseInsensitiveCompare("eu.kanade.tachiyomi.extension.all.onepiecefans") == .orderedSame {
            let created = OnePieceFansSourceAdapter(
                sourceID: sourceID,
                displayName: provider.name,
                language: provider.language
            )
            adapterRegistry.register(created)
            return created
        }
        let name = discoverySources.first(where: { $0.id == sourceID })?.name ?? "Manga source"
        let created = NyoraSourceAdapter(sourceID: sourceID, displayName: name)
        adapterRegistry.register(created)
        return created
    }

    private func loadSources() async {
        isLoadingSources = true
        errorMessage = nil

        // Load the repository independently of Nyora. A Nyora helper outage or
        // HTTP 403 must not hide native providers that talk directly to their site.
        do {
            sources = try await NyoraHelperService.shared.sourceCatalog()
        } catch {
            sources = []
            errorMessage = error.localizedDescription
        }
        await loadRepositoryProviders()

        if selectedSourceID.isEmpty
            || (selectedSourceID != "all" && !discoverySources.contains(where: { $0.id == selectedSourceID })) {
            selectedSourceID = discoverySources.isEmpty ? "" : "all"
        }
        isLoadingSources = false
        if !selectedSourceID.isEmpty {
            await search()
        } else if discoverySources.isEmpty && errorMessage == nil {
            errorMessage = "No compatible manga sources are currently available."
        }
    }
    private func loadRepositoryProviders() async {
        guard let repoURL = URL(string: repositoryURL),
              repoURL.scheme == "https" else {
            repositoryProviders = []
            return
        }
        do {
            let index = try await KeiyoushiRepositoryService.fetchIndex(from: repoURL)
            repositoryProviders = index.extensions.flatMap(\.sources)
        } catch {
            repositoryProviders = []
        }
    }

    /// Keep the selected provider valid when repository settings change. In
    /// particular, disabling a provider must not leave it silently searchable.
    private func refreshRepositorySelection() async {
        await loadRepositoryProviders()
        if selectedSourceID != "all",
           !discoverySources.contains(where: { $0.id == selectedSourceID }) {
            selectedSourceID = discoverySources.isEmpty ? "" : "all"
        }
        if selectedSourceID == "all" {
            await search()
        }
    }

    private func search() async {
        guard !selectedSourceID.isEmpty else { return }
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        isSearching = true
        errorMessage = nil
        results = []
        selectedManga = nil
        if selectedSourceID == "all" {
            let adapters = discoverySources.map { adapter(for: $0.id) }
            let searchOutcome = await withTaskGroup(of: (entries: [MangaCatalogEntry], failed: Bool).self) { group in
                for source in adapters {
                    group.addTask {
                        do {
                            return (try await source.searchManga(query: term), false)
                        } catch {
                            return ([], true)
                        }
                    }
                }
                var collected: [MangaCatalogEntry] = []
                var failedCount = 0
                for await outcome in group {
                    collected.append(contentsOf: outcome.entries)
                    if outcome.failed { failedCount += 1 }
                }
                return (entries: collected, failedCount: failedCount)
            }
            results = searchOutcome.entries.sorted {
                let titleOrder = $0.title.localizedCaseInsensitiveCompare($1.title)
                if titleOrder == .orderedSame {
                    return $0.sourceID < $1.sourceID
                }
                return titleOrder == .orderedAscending
            }
            if results.isEmpty {
                if searchOutcome.failedCount == adapters.count {
                    errorMessage = "None of the preferred sources could be reached. Check your connection or choose an individual source and try again."
                } else if searchOutcome.failedCount > 0 {
                    errorMessage = "No matches were returned. Some preferred sources could not be reached; try an individual source or another title."
                } else {
                    errorMessage = "No matches were returned by the preferred sources. Try an individual source or another title."
                }
            }
        } else {
            do {
                results = try await adapter(for: selectedSourceID).searchManga(query: term)
                if results.isEmpty {
                    errorMessage = "No matches were returned by this source."
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
        isSearching = false
    }

    private func openManga(_ manga: MangaCatalogEntry) async {
        selectedManga = manga
        chapters = []
        isLoadingDetails = true
        errorMessage = nil
        do {
            chapters = try await adapter(for: manga.sourceID).chapters(for: manga)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoadingDetails = false
    }

    private func read(_ chapter: MangaChapterEntry, manga: MangaCatalogEntry) async {
        readingChapterID = chapter.id
        errorMessage = nil
        do {
            let pages = try await adapter(for: chapter.sourceID).pageURLs(for: chapter)
            guard !pages.isEmpty else {
                throw NyoraHelperError.server("This chapter has no readable pages.")
            }
            onRead(MangaReaderChapter(
                id: chapter.sourceID + ":" + chapter.id,
                sourceID: chapter.sourceID,
                seriesTitle: manga.title,
                chapterTitle: chapter.title,
                pageURLs: pages
            ))
        } catch {
            errorMessage = error.localizedDescription
        }
        readingChapterID = nil
    }
}
