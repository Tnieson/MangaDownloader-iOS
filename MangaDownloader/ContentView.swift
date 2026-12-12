import SwiftUI
import UIKit
import WebKit
import UniformTypeIdentifiers

// MARK: - App shell

struct ContentView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @StateObject private var library = MangaLibraryStore()
    @StateObject private var sourceStore = MangaSourceStore()
    @State private var mangaURL = ""
    @AppStorage("manga.favoriteSeriesIDs") private var favoriteSeriesIDs = ""
    @AppStorage("manga.favoriteSeriesDetails") private var favoriteSeriesDetails = "[]"
    @State private var selectedTab = 0
    @State private var manga: MangaDexSeries?
    @State private var chapters: [MangaDexChapter] = []
    @State private var selectedChapterIDs = Set<String>()
    @State private var selectedGroups = Set<String>()
    @State private var selectedLanguage = "en"
    @State private var availableLanguages: [String] = []
    @State private var isLoading = false
    @State private var isDownloading = false
    @State private var downloadProgress = 0.0
    @State private var activity: [String] = []
    @AppStorage("manga.activity.history") private var activityHistoryStorage = "[]"
    @State private var errorMessage: String?
    @State private var readerRecord: LocalChapterRecord?
    @State private var onlineReader: MangaReaderChapter?
    @State private var webSource: WebSource?
    @State private var isImportingFiles = false
    @State private var isProcessingImport = false
    @State private var importProgressMessage = ""

    private let service = MangaDexService()

    var body: some View {
        GeometryReader { geometry in
            // Size classes describe the actual app window, unlike device orientation.
            // The Duo's inner display can be regular-width in either portrait or landscape.
            let usesExpandedNavigation = horizontalSizeClass == .regular && verticalSizeClass == .regular
            let sidebarWidth = min(max(geometry.size.width * 0.25, 232), 340)
            Group {
                if usesExpandedNavigation {
                    HStack(spacing: 0) {
                        sidebar.frame(width: sidebarWidth)
                        Divider()
                        mainContent.frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    VStack(spacing: 0) {
                        mainContent.frame(maxWidth: .infinity, maxHeight: .infinity)
                        bottomBar
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        }
        // Keep controls inside the system's potentially asymmetric safe area.
        // Only backgrounds extend behind the status bar, camera and edge controls.
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .preferredColorScheme(nil)
        .task { await refreshLibrary() }
        .onAppear { restoreActivityHistory() }
        .onChange(of: activity) { _, items in persistActivityHistory(items) }
        .fullScreenCover(item: $readerRecord) { record in
            MangaReaderView(record: record)
        }
        .fullScreenCover(item: $onlineReader) { request in
            OnlineMangaReaderView(request: request)
        }
        .fullScreenCover(item: $webSource) { source in
            InAppMangaBrowser(source: source)
        }
        .sheet(isPresented: $isImportingFiles) {
            MangaDocumentPicker { result in
                isImportingFiles = false
                guard let result else { return }
                handleImportedFiles(result)
            }
            .ignoresSafeArea()
        }
        .alert("Unable to complete action", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "Please try again.")
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 10) {
            brandHeader
                .padding(.horizontal, 18)
                .padding(.top, 26)
                .padding(.bottom, 18)
            navigationButton("Discover", icon: "house.fill", tab: 0)
            navigationButton("Library", icon: "books.vertical", tab: 1)
            navigationButton("History", icon: "clock.arrow.circlepath", tab: 2)
            navigationButton("Settings", icon: "gearshape", tab: 3)
            Spacer()
            Text("Native iPhone edition")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(18)
        }
        .frame(maxHeight: .infinity)
        .background(Color(uiColor: .secondarySystemBackground).ignoresSafeArea())
    }

    private var brandHeader: some View {
        HStack(spacing: 11) {
            Image(systemName: "books.vertical.fill")
                .font(.title2)
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background(
                    LinearGradient(colors: [Color.indigo, Color.purple], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 12)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text("MANGA").font(.system(.headline, design: .default).weight(.black))
                Text("READ YOUR WAY").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func navigationButton(_ title: String, icon: String, tab: Int) -> some View {
        Button { selectedTab = tab } label: {
            Label(title, systemImage: icon)
                .font(.body.weight(selectedTab == tab ? .semibold : .regular))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                .background(selectedTab == tab ? Color.accentColor.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
    }

    @ViewBuilder
    private var mainContent: some View {
        VStack(spacing: 0) {
            if selectedTab == 0 {
                seriesScreen
            } else if selectedTab == 1 {
                libraryScreen
            } else if selectedTab == 2 {
                activityScreen
            } else {
                MangaSourceManagerView(
                    store: sourceStore,
                    onBrowseNativeSources: { selectedTab = 0 }
                ) { url in
                    webSource = WebSource(url: url)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
    }

    private var seriesScreen: some View {
        Group {
            if let manga {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .top, spacing: 18) {
                                seriesDetails(manga)
                                    .frame(minWidth: 260, maxWidth: 340, alignment: .top)
                                chapterPanel
                                    .frame(minWidth: 420, maxWidth: .infinity, alignment: .top)
                            }
                            VStack(alignment: .leading, spacing: 20) {
                                seriesDetails(manga)
                                chapterPanel
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 18)
                    .padding(.bottom, 28)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(Color(uiColor: .systemBackground))
            } else {
                MangaNativeDiscoveryView(
                    onRead: { onlineReader = $0 },
                    onManageSources: { selectedTab = 3 },
                    onImport: { isImportingFiles = true }
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var favoriteSeries: Set<String> {
        Set(favoriteSeriesIDs.split(separator: "|").map(String.init))
    }

    private var followedSeries: [FavoriteSeriesInfo] {
        guard let data = favoriteSeriesDetails.data(using: .utf8),
              let values = try? JSONDecoder().decode([FavoriteSeriesInfo].self, from: data) else { return [] }
        return values.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    private func toggleFavorite(_ series: MangaDexSeries) {
        var updated = favoriteSeries
        var details = Dictionary(uniqueKeysWithValues: followedSeries.map { ($0.id, $0) })
        if updated.contains(series.id) {
            updated.remove(series.id)
            details.removeValue(forKey: series.id)
        } else {
            updated.insert(series.id)
            details[series.id] = FavoriteSeriesInfo(
                id: series.id,
                title: series.title,
                description: series.description,
                coverURL: series.coverURL?.absoluteString
            )
        }
        favoriteSeriesIDs = updated.sorted().joined(separator: "|")
        if let data = try? JSONEncoder().encode(Array(details.values)),
           let encoded = String(data: data, encoding: .utf8) {
            favoriteSeriesDetails = encoded
        }
    }

    private var followedSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Following").font(.title3.bold())
                Spacer()
                Text("\(followedSeries.count) titles").font(.caption).foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(followedSeries) { item in
                        Button {
                            mangaURL = "https://mangadex.org/title/\(item.id)"
                            Task { await loadManga() }
                        } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                if let raw = item.coverURL, let url = URL(string: raw) {
                                    AsyncImage(url: url) { image in
                                        image.resizable().scaledToFill()
                                    } placeholder: {
                                        RoundedRectangle(cornerRadius: 10).fill(Color(uiColor: .tertiarySystemFill))
                                    }
                                    .frame(width: 112, height: 158)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                } else {
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(Color(uiColor: .tertiarySystemFill))
                                        .frame(width: 112, height: 158)
                                        .overlay(Image(systemName: "book.closed").font(.title2).foregroundStyle(.secondary))
                                }
                                Text(item.title).font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary).lineLimit(2)
                                    .frame(width: 112, alignment: .leading)
                            }
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                var updated = favoriteSeries
                                updated.remove(item.id)
                                favoriteSeriesIDs = updated.sorted().joined(separator: "|")
                                favoriteSeriesDetails = (try? JSONEncoder().encode(followedSeries.filter { $0.id != item.id }))
                                    .flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
                            } label: {
                                Label("Unfollow", systemImage: "heart.slash")
                            }
                        }
                    }
                }
            }
        }
    }

    private func seriesDetails(_ series: MangaDexSeries) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                if let cover = series.coverURL {
                    AsyncImage(url: cover) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Color(uiColor: .secondarySystemBackground)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 210)
                    .clipped()
                    .overlay(Color.black.opacity(0.48))
                } else {
                    Color(uiColor: .secondarySystemBackground).frame(height: 210)
                }
                HStack(alignment: .bottom, spacing: 16) {
                    if let cover = series.coverURL {
                        AsyncImage(url: cover) { image in
                            image.resizable().scaledToFill()
                        } placeholder: {
                            RoundedRectangle(cornerRadius: 9).fill(Color(uiColor: .tertiarySystemFill))
                        }
                        .frame(width: 116, height: 160)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                        .shadow(radius: 8)
                    } else {
                        RoundedRectangle(cornerRadius: 9)
                            .fill(Color(uiColor: .tertiarySystemFill))
                            .frame(width: 116, height: 160)
                            .overlay(Image(systemName: "book.closed").font(.largeTitle))
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        Text(series.title).font(.title2.bold()).foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true).lineLimit(4)
                        Text("\(chapters.count) chapters available")
                            .font(.subheadline).foregroundStyle(.white.opacity(0.85))
                        Text("MANGADEX").font(.caption2.weight(.bold)).tracking(1.2)
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    Spacer(minLength: 0)
                }
                .padding(16)
            }
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Button {
                        manga = nil
                        chapters = []
                    } label: {
                        Label("Discover", systemImage: "chevron.left")
                            .font(.subheadline.weight(.semibold))
                    }
                    Spacer()
                    Button { toggleFavorite(series) } label: {
                        Label(favoriteSeries.contains(series.id) ? "Following" : "Follow",
                              systemImage: favoriteSeries.contains(series.id) ? "heart.fill" : "heart")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(favoriteSeries.contains(series.id) ? Color.red : Color.primary)
                            .padding(.horizontal, 13).padding(.vertical, 9)
                            .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                if !series.description.isEmpty {
                    Text(series.description).font(.subheadline).foregroundStyle(.secondary)
                        .lineLimit(6).fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Label("Chapter language", systemImage: "globe")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Menu {
                        ForEach(availableLanguages, id: \.self) { language in
                            Button(languageName(language)) {
                                selectedLanguage = language
                                Task { await reloadChapters() }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(languageName(selectedLanguage))
                            Image(systemName: "chevron.down")
                        }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.red)
                    }
                    .disabled(isLoading || isDownloading)
                }
            }
            .padding(16)
        }
        .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 18))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(uiColor: .separator).opacity(0.18), lineWidth: 1))
    }

    private var availableGroups: [String] {
        Array(Set(chapters.flatMap(\.groupNames))).sorted()
    }

    private var visibleChapters: [MangaDexChapter] {
        guard !selectedGroups.isEmpty else { return chapters }
        return chapters.filter { !Set($0.groupNames).isDisjoint(with: selectedGroups) }
    }

    private var chapterGridColumns: [GridItem] {
        if horizontalSizeClass == .regular && verticalSizeClass == .regular {
            return [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        }
        return [GridItem(.flexible())]
    }

    private var chapterPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Chapters").font(.title2.bold())
                    Text("\(visibleChapters.count) available · \(selectedChapterIDs.count) selected")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Menu {
                    Button("All groups") {
                        selectedGroups.removeAll()
                        selectedChapterIDs = Set(chapters.filter { $0.isDownloadable }.map(\.id))
                    }
                    ForEach(availableGroups, id: \.self) { group in
                        Button {
                            if selectedGroups.contains(group) { selectedGroups.remove(group) }
                            else { selectedGroups.insert(group) }
                            selectedChapterIDs = Set(visibleChapters.filter { $0.isDownloadable }.map(\.id))
                        } label: {
                            Label(group, systemImage: selectedGroups.isEmpty || selectedGroups.contains(group) ? "checkmark.circle.fill" : "circle")
                        }
                    }
                } label: {
                    Label(selectedGroups.isEmpty ? "All groups" : "Groups (\(selectedGroups.count))", systemImage: "person.2")
                        .font(.subheadline.weight(.medium))
                }
                .disabled(isDownloading || availableGroups.isEmpty)
                Button("All") { selectedChapterIDs = Set(visibleChapters.filter { $0.isDownloadable }.map(\.id)) }
                Button("None") { selectedChapterIDs.removeAll() }
            }
            .buttonStyle(.borderless)
            .disabled(isDownloading)
            if visibleChapters.isEmpty {
                ContentUnavailableView("No chapters found", systemImage: "text.book.closed", description: Text("Try another group or language."))
            } else {
                LazyVGrid(columns: chapterGridColumns, alignment: .leading, spacing: 10) {
                    ForEach(visibleChapters) { chapter in
                        VStack(alignment: .leading, spacing: 8) {
                            Button {
                                if let external = chapter.externalURL, let url = URL(string: external) {
                                    webSource = WebSource(url: url)
                                    activity.insert("Opened external chapter: \(chapter.displayTitle)", at: 0)
                                } else if selectedChapterIDs.contains(chapter.id) {
                                    selectedChapterIDs.remove(chapter.id)
                                } else {
                                    selectedChapterIDs.insert(chapter.id)
                                }
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: chapter.isDownloadable ? (selectedChapterIDs.contains(chapter.id) ? "checkmark.circle.fill" : "circle") : "minus.circle")
                                        .font(.title3)
                                        .foregroundStyle(chapter.isDownloadable && selectedChapterIDs.contains(chapter.id) ? Color.accentColor : Color.secondary)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(chapter.displayTitle).font(.body.weight(.semibold)).foregroundStyle(.primary)
                                        Text([chapter.volume.map { "Vol. \($0)" }, chapter.language.uppercased(), "\(chapter.pages) pages", chapter.groupNames.isEmpty ? nil : chapter.groupNames.joined(separator: ", "), chapter.externalURL == nil ? nil : "External source"].compactMap { $0 }.joined(separator: " · "))
                                            .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                    }
                                    Spacer(minLength: 0)
                                    if chapter.externalURL != nil { Image(systemName: "link").font(.caption).foregroundStyle(.secondary) }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(isDownloading || (!chapter.isDownloadable && chapter.externalURL == nil))
                            if chapter.isDownloadable, let series = manga {
                                Button { Task { await openReader(series: series, chapter: chapter) } } label: {
                                    Label("Read", systemImage: "book.pages")
                                        .font(.caption.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.red)
                                .disabled(isDownloading)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            if isDownloading {
                VStack(alignment: .leading, spacing: 8) {
                    ProgressView(value: downloadProgress)
                    Text("Downloading selected chapters · \(Int(downloadProgress * 100))%")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Button { Task { await downloadSelectedChapters() } } label: {
                HStack {
                    if isDownloading { ProgressView().tint(.white) }
                    Text(isDownloading ? "Downloading…" : "Download \(selectedChapterIDs.count) chapters")
                    Spacer()
                    Image(systemName: "arrow.down.circle.fill")
                }
                .font(.headline).padding(.horizontal, 16).padding(.vertical, 15)
                .foregroundStyle(.white)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 13))
            }
            .disabled(isDownloading || selectedChapterIDs.isEmpty)
        }
        .padding(18)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
    }
    private var libraryScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("My Library").font(.largeTitle.bold())
                        Text("\(library.records.count) books and chapters")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { isImportingFiles = true } label: {
                        Label(isProcessingImport ? "Importing…" : "Import", systemImage: "square.and.arrow.down")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isProcessingImport)
                }
                if isProcessingImport {
                    HStack(spacing: 10) {
                        ProgressView()
                        VStack(alignment: .leading, spacing: 3) {
                            Text(importProgressMessage.isEmpty ? "Preparing import…" : importProgressMessage)
                                .font(.subheadline.weight(.medium))
                            Text("Keep the app open while pages are extracted.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                }
                Text("Your downloaded chapters and imported books stay on this iPhone for offline reading.")
                    .font(.subheadline).foregroundStyle(.secondary)
                if library.records.isEmpty {
                    ContentUnavailableView("Your library is empty", systemImage: "books.vertical",
                        description: Text("Import ZIP or CBZ archives, CBR or RAR files, image-based EPUBs, PDFs, or individual page images to start reading."))
                        .frame(maxWidth: .infinity, minHeight: 260)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 240, maximum: 360), spacing: 12)], spacing: 12) {
                    ForEach(library.records) { record in
                        Button { readerRecord = record } label: {
                            HStack(spacing: 14) {
                                libraryCover(for: record)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(record.seriesTitle).font(.headline).foregroundStyle(.primary)
                                    Text(record.chapterTitle).font(.subheadline).foregroundStyle(.secondary)
                                    Text("\(record.pageFiles.count) pages · Offline")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                            .padding(12)
                            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 15))
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                library.delete(record)
                            } label: { Label("Delete chapter", systemImage: "trash") }
                        }
                    }
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func libraryCover(for record: LocalChapterRecord) -> some View {
        if let coverString = record.coverURL, let coverURL = URL(string: coverString), !coverURL.isFileURL {
            AsyncImage(url: coverURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                coverPlaceholder
            }
            .frame(width: 66, height: 88)
            .clipShape(RoundedRectangle(cornerRadius: 10))
        } else if let firstPage = localPageURL(for: record, filename: record.pageFiles.first),
                  let image = UIImage(contentsOfFile: firstPage.path) {
            Image(uiImage: image)
                .resizable().scaledToFill()
                .frame(width: 66, height: 88)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 10))
        } else {
            coverPlaceholder
        }
    }

    private var coverPlaceholder: some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(Color.accentColor.opacity(0.12))
            .frame(width: 66, height: 88)
            .overlay(Image(systemName: "book.pages").font(.title2).foregroundStyle(.tint))
    }

    private func localPageURL(for record: LocalChapterRecord, filename: String?) -> URL? {
        guard let filename else { return nil }
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let root = documents.appendingPathComponent("MangaLibrary", isDirectory: true)
        let matches = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        for seriesFolder in matches {
            let chapterFolder = seriesFolder.appendingPathComponent(record.id, isDirectory: true)
            if FileManager.default.fileExists(atPath: chapterFolder.path) {
                return chapterFolder.appendingPathComponent(filename)
            }
        }
        return nil
    }

    private var activityScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("Activity").font(.largeTitle.bold())
                    Spacer()
                    Button("Clear") { activity.removeAll() }.disabled(activity.isEmpty)
                }
                if activity.isEmpty {
                    ContentUnavailableView("No recent activity", systemImage: "clock.arrow.circlepath", description: Text("Loading and download updates will appear here."))
                        .frame(maxWidth: .infinity, minHeight: 250)
                } else {
                    ForEach(Array(activity.enumerated()), id: \.offset) { _, line in
                        Label(line, systemImage: "checkmark.circle")
                            .font(.subheadline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(13)
                            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .padding(18)
        }
    }

    private var bottomBar: some View {
        HStack {
            bottomButton("Discover", icon: "house.fill", tab: 0)
            Spacer()
            bottomButton("Library", icon: "books.vertical", tab: 1)
            Spacer()
            bottomButton("History", icon: "clock.arrow.circlepath", tab: 2)
            Spacer()
            bottomButton("Settings", icon: "gearshape", tab: 3)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private func bottomButton(_ title: String, icon: String, tab: Int) -> some View {
        Button { selectedTab = tab } label: {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.title3)
                Text(title).font(.caption)
            }
            .foregroundStyle(selectedTab == tab ? Color.accentColor : Color.secondary)
        }
        .buttonStyle(.plain)
    }

    private func restoreActivityHistory() {
        guard let data = activityHistoryStorage.data(using: .utf8),
              let saved = try? JSONDecoder().decode([String].self, from: data) else { return }
        activity = Array(saved.prefix(100))
    }

    private func persistActivityHistory(_ items: [String]) {
        let recent = Array(items.prefix(100))
        guard let data = try? JSONEncoder().encode(recent),
              let encoded = String(data: data, encoding: .utf8) else { return }
        activityHistoryStorage = encoded
    }

    private func loadManga() async {
        guard !isLoading && !isDownloading else { return }
        let trimmed = mangaURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed.contains("://") ? trimmed : "https://" + trimmed
        if let url = URL(string: normalized),
           let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
           let host = url.host, host.contains(".") {
            let normalizedHost = host.lowercased().replacingOccurrences(of: "www.", with: "")
            if normalizedHost != "mangadex.org" {
                webSource = WebSource(url: url)
                activity.insert("Opened \(host) in the built-in browser", at: 0)
                return
            }
            mangaURL = url.absoluteString
        }
        isLoading = true
        manga = nil
        chapters = []
        selectedChapterIDs = []
        selectedGroups.removeAll()
        do {
            let result = try await service.loadSeries(from: mangaURL, language: selectedLanguage)
            manga = result.series
            chapters = result.chapters
            availableLanguages = result.languages
            if !availableLanguages.contains(selectedLanguage) {
                selectedLanguage = availableLanguages.first ?? "en"
            }
            if let targetChapterID = result.targetChapterID {
                selectedChapterIDs = chapters.contains(where: { $0.id == targetChapterID && $0.isDownloadable }) ? [targetChapterID] : []
            } else {
                selectedChapterIDs = Set(chapters.filter { $0.isDownloadable }.map(\.id))
            }
            activity.insert("Loaded \(result.series.title) · \(chapters.count) chapters", at: 0)
        } catch {
            errorMessage = error.localizedDescription
            activity.insert("Load failed: \(error.localizedDescription)", at: 0)
        }
        isLoading = false
    }

    private func reloadChapters() async {
        guard let manga, !isLoading, !isDownloading else { return }
        isLoading = true
        do {
            chapters = try await service.fetchChapters(mangaID: manga.id, language: selectedLanguage)
            selectedGroups.removeAll()
            selectedChapterIDs = Set(chapters.filter { $0.isDownloadable }.map(\.id))
            activity.insert("Loaded \(chapters.count) chapters · \(languageName(selectedLanguage))", at: 0)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func downloadSelectedChapters() async {
        guard let manga else { return }
        let requested = chapters.filter { selectedChapterIDs.contains($0.id) }
        let selected = requested.filter { $0.isDownloadable }
        let skipped = requested.count - selected.count
        guard !selected.isEmpty else {
            errorMessage = "None of the selected chapters can be downloaded directly. Chapters hosted by external websites are not supported yet."
            return
        }
        isDownloading = true
        downloadProgress = 0
        var finished = 0
        for chapter in selected {
            do {
                let record = try await service.download(chapter: chapter, series: manga)
                try library.add(record)
                activity.insert("Saved \(manga.title) · \(chapter.displayTitle)", at: 0)
            } catch {
                activity.insert("Failed \(chapter.displayTitle): \(error.localizedDescription)", at: 0)
            }
            finished += 1
            downloadProgress = Double(finished) / Double(selected.count)
        }
        if skipped > 0 {
            activity.insert("Skipped \(skipped) externally hosted or empty chapter(s)", at: 0)
        }
        isDownloading = false
        selectedChapterIDs.subtract(Set(requested.map(\.id)))
        selectedTab = 2
    }

    private func handleImportedFiles(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard !urls.isEmpty else {
                errorMessage = "No files were selected. Choose a ZIP, CBZ, CBR, RAR, PDF, image-based EPUB, or page image and try again."
                return
            }
            isProcessingImport = true
            activity.insert("Starting import of \(urls.count) file(s)…", at: 0)
            Task { @MainActor in
                var failures: [String] = []
                var importedCount = 0
                for (index, url) in urls.enumerated() {
                    importProgressMessage = "Importing \(url.lastPathComponent) (\(index + 1) of \(urls.count))…"
                    do {
                        // Archive extraction and PDF rendering can be expensive. Run the
                        // file work off the main actor so the picker dismissal never leaves
                        // the app looking frozen after the user taps its confirmation button.
                        let record = try await Task.detached(priority: .userInitiated) {
                            try MangaImportService.importFile(from: url)
                        }.value
                        try library.add(record)
                        importedCount += 1
                        activity.insert("Imported \(record.seriesTitle) · \(record.pageFiles.count) pages", at: 0)
                    } catch {
                        failures.append("\(url.lastPathComponent): \(error.localizedDescription)")
                        activity.insert("Import failed: \(url.lastPathComponent)", at: 0)
                    }
                }
                isProcessingImport = false
                importProgressMessage = ""
                selectedTab = 1
                if !failures.isEmpty {
                    errorMessage = (importedCount > 0
                        ? "Imported \(importedCount) file(s), but some files could not be imported.\n\n"
                        : "No files were imported.\n\n") + failures.joined(separator: "\n")
                } else if importedCount > 0 {
                    let summary = "Successfully imported \(importedCount) file(s). Your manga is ready in Library."
                    activity.insert(summary, at: 0)
                    errorMessage = summary
                }
            }
        case .failure(let error):
            isProcessingImport = false
            importProgressMessage = ""
            errorMessage = "The Files picker could not provide the selected files: \(error.localizedDescription)"
        }
    }

    private func openReader(series: MangaDexSeries, chapter: MangaDexChapter) async {
        do {
            let pages = try await service.pageURLs(for: chapter)
            guard !pages.isEmpty else {
                errorMessage = "This chapter has no readable pages."
                return
            }
            onlineReader = MangaReaderChapter(
                id: chapter.id,
                sourceID: "legacy-mangadex",
                seriesTitle: series.title,
                chapterTitle: chapter.displayTitle,
                pageURLs: pages
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func refreshLibrary() async {
        library.reload()
    }

    private func languageName(_ code: String) -> String {
        Locale.current.localizedString(forLanguageCode: code)?.capitalized ?? code.uppercased()
    }
}

// MARK: - MangaDex API

private struct MangaDexService {
    private let base = URL(string: "https://api.mangadex.org")!

    func loadSeries(from rawURL: String, language: String) async throws -> (series: MangaDexSeries, chapters: [MangaDexChapter], languages: [String], targetChapterID: String?) {
        guard let url = URL(string: rawURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host?.lowercased(), host == "mangadex.org" || host == "www.mangadex.org" else {
            throw MangaAppError.invalidURL
        }
        let parts = url.pathComponents
        var mangaID: String?
        var targetChapterID: String?
        if let index = parts.firstIndex(of: "title"), parts.indices.contains(index + 1) {
            mangaID = parts[index + 1]
        } else if let index = parts.firstIndex(of: "chapter"), parts.indices.contains(index + 1) {
            let chapterID = parts[index + 1]
            targetChapterID = chapterID
            let chapter: ChapterLookup = try await get("/chapter/\(chapterID)")
            mangaID = chapter.data.relationships.first(where: { $0.type == "manga" })?.id
        }
        guard let id = mangaID, UUID(uuidString: id) != nil else { throw MangaAppError.invalidURL }

        let detail: MangaDetail = try await get("/manga/\(id)")
        let attrs = detail.data.attributes
        let title = attrs.title["en"] ?? attrs.title.values.first ?? "Untitled manga"
        let description = attrs.description["en"] ?? attrs.description.values.first ?? ""
        let languages = Array(Set(attrs.availableTranslatedLanguages)).sorted()
        let coverID = detail.data.relationships.first(where: { $0.type == "cover_art" })?.id
        var coverURL: URL?
        if let coverID {
            let cover: CoverDetail = try await get("/cover/\(coverID)")
            if let filename = cover.data.attributes.fileName {
                coverURL = URL(string: "https://uploads.mangadex.org/covers/\(id)/\(filename).256.jpg")
            }
        }
        let series = MangaDexSeries(id: id, title: title, description: description, coverURL: coverURL)
        let lang = languages.contains(language) ? language : (languages.first ?? "en")
        let feed = try await fetchChapters(mangaID: id, language: lang)
        return (series, feed, languages, targetChapterID)
    }

    func fetchChapters(mangaID: String, language: String) async throws -> [MangaDexChapter] {
        var result: [MangaDexChapter] = []
        var offset = 0
        while true {
            var components = URLComponents(url: base.appendingPathComponent("manga/\(mangaID)/feed"), resolvingAgainstBaseURL: false)!
            components.queryItems = [
                URLQueryItem(name: "limit", value: "500"),
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: "order[volume]", value: "asc"),
                URLQueryItem(name: "order[chapter]", value: "asc"),
                URLQueryItem(name: "translatedLanguage[]", value: language),
                URLQueryItem(name: "includes[]", value: "scanlation_group")
            ]
            let response: ChapterFeed = try await request(components.url!)
            let items = response.data.map { item in
                MangaDexChapter(
                    id: item.id,
                    number: item.attributes.chapter ?? "?",
                    title: item.attributes.title ?? "",
                    volume: item.attributes.volume,
                    language: item.attributes.translatedLanguage,
                    pages: item.attributes.pages,
                    externalURL: item.attributes.externalURL,
                    groupNames: item.relationships.filter { $0.type == "scanlation_group" }.map { $0.attributes?.name ?? $0.id }
                )
            }
            result.append(contentsOf: items)
            if response.data.count < 500 { break }
            offset += 500
        }
        return result
    }

    func pageURLs(for chapter: MangaDexChapter) async throws -> [URL] {
        let feed: AtHomeResponse = try await get("/at-home/server/\(chapter.id)")
        return feed.chapter.data.compactMap { name in
            URL(string: feed.baseURL + "/data/" + feed.chapter.hash + "/" + name)
        }
    }

    func download(chapter: MangaDexChapter, series: MangaDexSeries) async throws -> LocalChapterRecord {
        let feed: AtHomeResponse = try await get("/at-home/server/\(chapter.id)")
        let names = feed.chapter.data
        guard !names.isEmpty else { throw MangaAppError.noPages }

        let folder = try libraryFolder(series: series, chapter: chapter)
        // A failed retry must never leave an incomplete chapter that looks fully downloaded.
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        var saved: [String] = []
        do {
            for (index, name) in names.enumerated() {
                guard let url = URL(string: feed.baseURL + "/data/" + feed.chapter.hash + "/" + name) else {
                    throw MangaAppError.downloadFailed
                }
                let data = try await fetchPage(from: url)
                let filename = String(format: "%03d", index + 1) + "-" + URL(fileURLWithPath: name).lastPathComponent
                try data.write(to: folder.appendingPathComponent(filename), options: .atomic)
                saved.append(filename)
            }
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }

        return LocalChapterRecord(
            id: chapter.id,
            seriesTitle: series.title,
            chapterTitle: chapter.displayTitle,
            folderName: folder.lastPathComponent,
            pageFiles: saved,
            coverURL: series.coverURL?.absoluteString,
            groupNames: chapter.groupNames
        )
    }

    private func fetchPage(from url: URL) async throws -> Data {
        for attempt in 0..<3 {
            var request = URLRequest(url: url)
            request.timeoutInterval = 45
            request.setValue("Manga Downloader iOS", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw MangaAppError.downloadFailed
            }
            if http.statusCode == 429 || (500..<600).contains(http.statusCode) {
                if attempt < 2 {
                    try await Task.sleep(nanoseconds: UInt64(attempt + 1) * 800_000_000)
                    continue
                }
                throw MangaAppError.downloadFailed
            }
            guard http.statusCode == 200, !data.isEmpty else {
                throw MangaAppError.downloadFailed
            }
            return data
        }
        throw MangaAppError.downloadFailed
    }

    private func libraryFolder(series: MangaDexSeries, chapter: MangaDexChapter) throws -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let safeTitle = series.title.map { $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" ? $0 : "-" }
        let root = documents.appendingPathComponent("MangaLibrary", isDirectory: true)
            .appendingPathComponent(String(safeTitle), isDirectory: true)
            .appendingPathComponent(chapter.id, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func get<T: Decodable>(_ path: String) async throws -> T {
        let cleanPath = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return try await request(base.appendingPathComponent(cleanPath))
    }

    private func request<T: Decodable>(_ url: URL) async throws -> T {
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("Manga Downloader iOS (+https://github.com/Tnieson/MangaDownloader-iOS)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        for attempt in 0..<3 {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw MangaAppError.serverResponse
            }
            if http.statusCode == 429 || (500..<600).contains(http.statusCode) {
                if attempt < 2 {
                    try await Task.sleep(nanoseconds: UInt64(attempt + 1) * 800_000_000)
                    continue
                }
                throw MangaAppError.serverResponse
            }
            guard (200..<300).contains(http.statusCode) else {
                throw MangaAppError.serverResponse
            }
            return try JSONDecoder().decode(T.self, from: data)
        }
        throw MangaAppError.serverResponse
    }
}

// MARK: - API models and local library

private struct MangaDetail: Decodable {
    struct DataObject: Decodable {
        struct Attributes: Decodable {
            let title: [String: String]
            let description: [String: String]
            let availableTranslatedLanguages: [String]
        }
        let id: String
        let attributes: Attributes
        let relationships: [Relationship]
    }
    let data: DataObject
}
private struct GroupAttributes: Decodable { let name: String? }
private struct Relationship: Decodable {
    let id: String
    let type: String
    let attributes: GroupAttributes?
}
private struct ChapterLookup: Decodable {
    struct DataObject: Decodable { let relationships: [Relationship] }
    let data: DataObject
}
private struct CoverDetail: Decodable {
    struct DataObject: Decodable {
        struct Attributes: Decodable { let fileName: String? }
        let attributes: Attributes
    }
    let data: DataObject
}
private struct ChapterFeed: Decodable {
    struct Item: Decodable {
        struct Attributes: Decodable {
            let volume: String?
            let chapter: String?
            let title: String?
            let translatedLanguage: String
            let pages: Int
            let externalURL: String?
            enum CodingKeys: String, CodingKey {
                case volume, chapter, title, pages
                case translatedLanguage
                case externalURL = "externalUrl"
            }
        }
        let id: String
        let attributes: Attributes
        let relationships: [Relationship]
    }
    let data: [Item]
}
private struct AtHomeResponse: Decodable {
    struct Chapter: Decodable { let hash: String; let data: [String] }
    let baseURL: String
    let chapter: Chapter
    enum CodingKeys: String, CodingKey { case baseURL = "baseUrl"; case chapter }
}

private struct MangaDexSeries {
    let id: String
    let title: String
    let description: String
    let coverURL: URL?
}

private struct FavoriteSeriesInfo: Codable, Identifiable {
    let id: String
    let title: String
    let description: String
    let coverURL: String?
}
private struct MangaDexChapter: Identifiable {
    let id: String
    let number: String
    let title: String
    let volume: String?
    let language: String
    let pages: Int
    let externalURL: String?
    let groupNames: [String]
    var isDownloadable: Bool { externalURL == nil && pages > 0 }
    var displayTitle: String {
        let prefix = number == "?" ? "Chapter" : "Chapter \(number)"
        return title.isEmpty ? prefix : "\(prefix) · \(title)"
    }
}
struct LocalChapterRecord: Identifiable, Codable {
    let id: String
    let seriesTitle: String
    let chapterTitle: String
    let folderName: String
    let pageFiles: [String]
    let coverURL: String?
    let groupNames: [String]?
}

private final class MangaLibraryStore: ObservableObject {
    @Published private(set) var records: [LocalChapterRecord] = []
    private var indexURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("manga-library.json")
    }
    init() { reload() }
    func reload() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([LocalChapterRecord].self, from: data) else {
            records = []
            return
        }
        records = decoded
    }
    func add(_ record: LocalChapterRecord) throws {
        let previousRecords = records
        records.removeAll { $0.id == record.id }
        records.insert(record, at: 0)
        do {
            try save()
        } catch {
            records = previousRecords
            throw error
        }
    }
    func delete(_ record: LocalChapterRecord) {
        records.removeAll { $0.id == record.id }
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let root = documents.appendingPathComponent("MangaLibrary", isDirectory: true)
        let matches = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        for seriesFolder in matches {
            let chapterFolder = seriesFolder.appendingPathComponent(record.id, isDirectory: true)
            if FileManager.default.fileExists(atPath: chapterFolder.path) {
                try? FileManager.default.removeItem(at: chapterFolder)
            }
        }
        try? save()
    }
    private func save() throws {
        let data = try JSONEncoder().encode(records)
        try data.write(to: indexURL, options: .atomic)
    }
}


private struct WebSource: Identifiable {
    let id = UUID()
    let url: URL
}

private struct InAppMangaBrowser: View {
    let source: WebSource
    @Environment(\.dismiss) private var dismiss
    @State private var address: String
    @State private var currentURL: URL

    init(source: WebSource) {
        self.source = source
        _currentURL = State(initialValue: source.url)
        _address = State(initialValue: source.url.absoluteString)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    TextField("Website address", text: $address)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .onSubmit { navigate() }
                    Button("Go") { navigate() }.fontWeight(.semibold)
                }
                .padding(12)
                MangaWebView(url: currentURL)
                    .ignoresSafeArea(edges: .bottom)
            }
            .navigationTitle(currentURL.host ?? "Manga website")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if let url = URL(string: address) { currentURL = url }
                    } label: { Image(systemName: "arrow.clockwise") }
                }
            }
        }
    }

    private func navigate() {
        let value = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = value.contains("://") ? value : "https://" + value
        guard let url = URL(string: normalized),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              url.host != nil else { return }
        currentURL = url
        address = url.absoluteString
    }
}

private struct MangaWebView: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> WKWebView {
        let view = WKWebView()
        view.allowsBackForwardNavigationGestures = true
        view.load(URLRequest(url: url))
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {
        if view.url != url { view.load(URLRequest(url: url)) }
    }
}

private struct BookSpread {
    let leftPage: URL?
    let rightPage: URL?
}

private struct MangaReaderView: View {
    let record: LocalChapterRecord
    @Environment(\.dismiss) private var dismiss
    @State private var readerControlsVisible = true
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var currentPage = 0
    @State private var isWideLayout = false
    @State private var showingReadingSettings = false
    @AppStorage("reader.direction") private var readingDirection = "ltr"
    @AppStorage("reader.layout") private var pageLayout = "auto"
    @AppStorage("reader.separateFirstPage") private var separateFirstPage = true

    private var pageURLs: [URL] {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let root = documents.appendingPathComponent("MangaLibrary", isDirectory: true)
        let matches = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        for series in matches {
            let folder = series.appendingPathComponent(record.id)
            if FileManager.default.fileExists(atPath: folder.path) {
                return record.pageFiles.map { folder.appendingPathComponent($0) }
            }
        }
        return []
    }

    var body: some View {
        GeometryReader { geometry in
            // Use the shape of the available window: Duo is regular in both size classes
            // when unfolded, but portrait reading remains a single full-screen page.
            let naturallyWide = horizontalSizeClass == .regular && verticalSizeClass == .regular && geometry.size.width > geometry.size.height
            let wide = pageLayout == "double" || (pageLayout == "auto" && naturallyWide)
            let spreads = makeSpreads(pages: pageURLs, wide: wide)
            ZStack {
                Color.black.ignoresSafeArea()
                if pageLayout == "vertical" && !pageURLs.isEmpty {
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(pageURLs.enumerated()), id: \.offset) { _, url in
                                BookSpreadView(spread: BookSpread(leftPage: nil, rightPage: url), wide: false)
                                    .frame(height: geometry.size.height)
                            }
                        }
                    }
                    .ignoresSafeArea()
                    .simultaneousGesture(TapGesture().onEnded { toggleReaderControls() })
                } else if !spreads.isEmpty {
                    BookPageCurlView(spreads: spreads, wide: wide, readingDirection: readingDirection, currentPage: $currentPage)
                        .id("\(wide)-\(readingDirection)-\(separateFirstPage)-\(pageLayout)")
                        .ignoresSafeArea()
                        .simultaneousGesture(TapGesture().onEnded { toggleReaderControls() })
                } else {
                    ContentUnavailableView("No readable pages", systemImage: "book.closed", description: Text("This chapter does not contain any pages."))
                        .foregroundStyle(.white)
                }
                if readerControlsVisible {
                VStack(spacing: 0) {
                    HStack {
                        Button { dismiss() } label: { Image(systemName: "xmark").font(.headline).frame(width: 40, height: 40) }
                            .background(.ultraThinMaterial, in: Circle())
                            .accessibilityLabel("Close reader")
                        Spacer()
                        Text(record.chapterTitle).font(.caption.weight(.semibold)).lineLimit(1)
                            .padding(.horizontal, 12).padding(.vertical, 9)
                            .background(.ultraThinMaterial, in: Capsule())
                        Button { showingReadingSettings = true } label: {
                            Image(systemName: "textformat.size").font(.headline).frame(width: 40, height: 40)
                        }
                        .background(.ultraThinMaterial, in: Circle())
                        .accessibilityLabel("Reading settings")
                    }
                    Spacer(minLength: 12)
                    if pageLayout != "vertical" {
                        readerFooter(seriesTitle: record.seriesTitle, spreads: spreads, wide: wide)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear {
                isWideLayout = wide
                restoreReadingProgress(wide: wide)
            }
            .onChange(of: wide) { oldValue, newValue in
                let absolutePage = absolutePageIndex(for: currentPage, wide: oldValue)
                isWideLayout = newValue
                currentPage = spreadIndex(for: absolutePage, wide: newValue)
            }
        }
        .background(Color.black)
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .onChange(of: currentPage) { _, page in saveReadingProgress(page) }
        .sheet(isPresented: $showingReadingSettings) {
            ReaderPreferencesView()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private func toggleReaderControls() {
        withAnimation(.easeInOut(duration: 0.2)) {
            readerControlsVisible.toggle()
        }
    }

    private func restoreReadingProgress(wide: Bool) {
        let saved = UserDefaults.standard.dictionary(forKey: "manga.reader.progress") as? [String: Int] ?? [:]
        let absolutePage = min(max(saved[record.id] ?? 0, 0), max(pageURLs.count - 1, 0))
        currentPage = spreadIndex(for: absolutePage, wide: wide)
    }

    private func saveReadingProgress(_ spread: Int) {
        var saved = UserDefaults.standard.dictionary(forKey: "manga.reader.progress") as? [String: Int] ?? [:]
        saved[record.id] = absolutePageIndex(for: spread, wide: isWideLayout)
        UserDefaults.standard.set(saved, forKey: "manga.reader.progress")
    }

    private func absolutePageIndex(for spread: Int, wide: Bool) -> Int {
        guard wide else { return max(spread, 0) }
        if separateFirstPage { return spread == 0 ? 0 : 1 + (spread - 1) * 2 }
        return max(spread, 0) * 2
    }

    private func spreadIndex(for absolutePage: Int, wide: Bool) -> Int {
        let page = max(absolutePage, 0)
        guard wide else { return page }
        if separateFirstPage { return page == 0 ? 0 : 1 + (page - 1) / 2 }
        return page / 2
    }

    private func readerFooter(seriesTitle: String, spreads: [BookSpread], wide: Bool) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(seriesTitle).lineLimit(1)
                Spacer()
                Text("\(wide ? "Spread" : "Page") \(spreads.isEmpty ? 0 : min(currentPage + 1, spreads.count)) of \(spreads.count)")
                    .monospacedDigit()
            }
            .font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.85))
            HStack(spacing: 10) {
                if readingDirection == "rtl" {
                    Button { currentPage = min(currentPage + 1, max(spreads.count - 1, 0)) } label: {
                        Image(systemName: "chevron.left").font(.headline).frame(width: 34, height: 34)
                    }
                    .disabled(currentPage >= spreads.count - 1)
                } else {
                    Button { currentPage = max(0, currentPage - 1) } label: {
                        Image(systemName: "chevron.left").font(.headline).frame(width: 34, height: 34)
                    }
                    .disabled(currentPage <= 0)
                }
                Slider(value: Binding(
                    get: { Double(min(currentPage, max(spreads.count - 1, 0))) },
                    set: { currentPage = Int($0.rounded()) }
                ), in: 0...Double(max(spreads.count - 1, 0)), step: 1)
                .tint(.white)
                .disabled(spreads.count <= 1)
                if readingDirection == "rtl" {
                    Button { currentPage = max(0, currentPage - 1) } label: {
                        Image(systemName: "chevron.right").font(.headline).frame(width: 34, height: 34)
                    }
                    .disabled(currentPage <= 0)
                } else {
                    Button { currentPage = min(currentPage + 1, max(spreads.count - 1, 0)) } label: {
                        Image(systemName: "chevron.right").font(.headline).frame(width: 34, height: 34)
                    }
                    .disabled(currentPage >= spreads.count - 1)
                }
            }
            .foregroundStyle(.white)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
    }
    private func makeSpreads(pages: [URL], wide: Bool) -> [BookSpread] {
        guard !pages.isEmpty else { return [] }
        if !wide {
            return pages.map { BookSpread(leftPage: nil, rightPage: $0) }
        }
        var result: [BookSpread] = []
        var index = 0
        if separateFirstPage {
            let coverOnLeft = readingDirection == "ltr"
            result.append(BookSpread(leftPage: coverOnLeft ? pages[0] : nil, rightPage: coverOnLeft ? nil : pages[0]))
            index = 1
        }
        while index < pages.count {
            let first = pages[index]
            let second = index + 1 < pages.count ? pages[index + 1] : nil
            let left = readingDirection == "rtl" ? second : first
            let right = readingDirection == "rtl" ? first : second
            result.append(BookSpread(leftPage: left, rightPage: right))
            index += 2
        }
        return result
    }
}

private struct OnlineMangaReaderView: View {
    let request: MangaReaderChapter
    @Environment(\.dismiss) private var dismiss
    @State private var readerControlsVisible = true
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var pageURLs: [URL] = []
    @State private var currentPage = 0
    @State private var isWideLayout = false
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var showingReadingSettings = false
    @AppStorage("reader.direction") private var readingDirection = "ltr"
    @AppStorage("reader.layout") private var pageLayout = "auto"
    @AppStorage("reader.separateFirstPage") private var separateFirstPage = true

    var body: some View {
        GeometryReader { geometry in
            let naturallyWide = horizontalSizeClass == .regular && verticalSizeClass == .regular && geometry.size.width > geometry.size.height
            let wide = pageLayout == "double" || (pageLayout == "auto" && naturallyWide)
            let spreads = makeSpreads(pages: pageURLs, wide: wide)
            ZStack {
                Color.black.ignoresSafeArea()
                if pageLayout == "vertical" && !pageURLs.isEmpty {
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(pageURLs.enumerated()), id: \.offset) { _, url in
                                BookSpreadView(spread: BookSpread(leftPage: nil, rightPage: url), wide: false)
                                    .frame(height: geometry.size.height)
                            }
                        }
                    }
                    .ignoresSafeArea()
                    .simultaneousGesture(TapGesture().onEnded { toggleReaderControls() })
                } else if !spreads.isEmpty {
                    BookPageCurlView(spreads: spreads, wide: wide, readingDirection: readingDirection, currentPage: $currentPage)
                        .id("\(wide)-\(readingDirection)-\(separateFirstPage)-\(pageLayout)")
                        .ignoresSafeArea()
                        .simultaneousGesture(TapGesture().onEnded { toggleReaderControls() })
                } else if isLoading {
                    VStack(spacing: 14) {
                        ProgressView().tint(.white)
                        Text("Preparing chapter…").foregroundStyle(.white)
                    }
                } else {
                    ContentUnavailableView("Unable to load chapter", systemImage: "wifi.exclamationmark", description: Text(errorMessage ?? "Please try again."))
                        .foregroundStyle(.white)
                }
                if readerControlsVisible {
                VStack(spacing: 0) {
                    HStack {
                        Button { dismiss() } label: { Image(systemName: "xmark").font(.headline).frame(width: 40, height: 40) }
                            .background(.ultraThinMaterial, in: Circle())
                            .accessibilityLabel("Close reader")
                        Spacer()
                        Text(request.chapterTitle).font(.caption.weight(.semibold)).lineLimit(1)
                            .padding(.horizontal, 12).padding(.vertical, 9)
                            .background(.ultraThinMaterial, in: Capsule())
                        Button { showingReadingSettings = true } label: {
                            Image(systemName: "textformat.size").font(.headline).frame(width: 40, height: 40)
                        }
                        .background(.ultraThinMaterial, in: Circle())
                        .accessibilityLabel("Reading settings")
                    }
                    Spacer(minLength: 12)
                    if pageLayout != "vertical" {
                        readerFooter(spreads: spreads, wide: wide)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear { isWideLayout = wide }
            .onChange(of: wide) { oldValue, newValue in
                let absolutePage = absolutePageIndex(for: currentPage, wide: oldValue)
                isWideLayout = newValue
                currentPage = spreadIndex(for: absolutePage, wide: newValue)
            }
            .task { await loadPages(wide: wide) }
        }
        .background(Color.black)
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .onChange(of: currentPage) { _, page in saveReadingProgress(page) }
        .sheet(isPresented: $showingReadingSettings) {
            ReaderPreferencesView()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private func toggleReaderControls() {
        withAnimation(.easeInOut(duration: 0.2)) {
            readerControlsVisible.toggle()
        }
    }

    private func readerFooter(spreads: [BookSpread], wide: Bool) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(request.seriesTitle).lineLimit(1)
                Spacer()
                Text("\(wide ? "Spread" : "Page") \(spreads.isEmpty ? 0 : min(currentPage + 1, spreads.count)) of \(spreads.count)")
                    .monospacedDigit()
            }
            .font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.85))
            HStack(spacing: 10) {
                if readingDirection == "rtl" {
                    Button { currentPage = min(currentPage + 1, max(spreads.count - 1, 0)) } label: {
                        Image(systemName: "chevron.left").font(.headline).frame(width: 34, height: 34)
                    }
                    .disabled(currentPage >= spreads.count - 1)
                } else {
                    Button { currentPage = max(0, currentPage - 1) } label: {
                        Image(systemName: "chevron.left").font(.headline).frame(width: 34, height: 34)
                    }
                    .disabled(currentPage <= 0)
                }
                Slider(value: Binding(
                    get: { Double(min(currentPage, max(spreads.count - 1, 0))) },
                    set: { currentPage = Int($0.rounded()) }
                ), in: 0...Double(max(spreads.count - 1, 0)), step: 1)
                .tint(.white)
                .disabled(spreads.count <= 1)
                if readingDirection == "rtl" {
                    Button { currentPage = max(0, currentPage - 1) } label: {
                        Image(systemName: "chevron.right").font(.headline).frame(width: 34, height: 34)
                    }
                    .disabled(currentPage <= 0)
                } else {
                    Button { currentPage = min(currentPage + 1, max(spreads.count - 1, 0)) } label: {
                        Image(systemName: "chevron.right").font(.headline).frame(width: 34, height: 34)
                    }
                    .disabled(currentPage >= spreads.count - 1)
                }
            }
            .foregroundStyle(.white)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
    }
    private func loadPages(wide: Bool) async {
        pageURLs = request.pageURLs
        let saved = UserDefaults.standard.dictionary(forKey: "manga.reader.progress") as? [String: Int] ?? [:]
        let absolutePage = min(max(saved[request.id] ?? 0, 0), max(pageURLs.count - 1, 0))
        currentPage = spreadIndex(for: absolutePage, wide: wide)
        if pageURLs.isEmpty { errorMessage = "This chapter has no readable pages." }
        isLoading = false
    }

    private func saveReadingProgress(_ spread: Int) {
        var saved = UserDefaults.standard.dictionary(forKey: "manga.reader.progress") as? [String: Int] ?? [:]
        saved[request.id] = absolutePageIndex(for: spread, wide: isWideLayout)
        UserDefaults.standard.set(saved, forKey: "manga.reader.progress")
    }

    private func absolutePageIndex(for spread: Int, wide: Bool) -> Int {
        guard wide else { return max(spread, 0) }
        if separateFirstPage { return spread == 0 ? 0 : 1 + (spread - 1) * 2 }
        return max(spread, 0) * 2
    }

    private func spreadIndex(for absolutePage: Int, wide: Bool) -> Int {
        let page = max(absolutePage, 0)
        guard wide else { return page }
        if separateFirstPage { return page == 0 ? 0 : 1 + (page - 1) / 2 }
        return page / 2
    }

    private func makeSpreads(pages: [URL], wide: Bool) -> [BookSpread] {
        guard !pages.isEmpty else { return [] }
        if !wide { return pages.map { BookSpread(leftPage: nil, rightPage: $0) } }
        var result: [BookSpread] = []
        var index = 0
        if separateFirstPage {
            let coverOnLeft = readingDirection == "ltr"
            result.append(BookSpread(
                leftPage: coverOnLeft ? pages[0] : nil,
                rightPage: coverOnLeft ? nil : pages[0]
            ))
            index = 1
        }
        while index < pages.count {
            let first = pages[index]
            let second = index + 1 < pages.count ? pages[index + 1] : nil
            let left = readingDirection == "rtl" ? second : first
            let right = readingDirection == "rtl" ? first : second
            result.append(BookSpread(leftPage: left, rightPage: right))
            index += 2
        }
        return result
    }
}

private struct BookSpreadView: View {
    let spread: BookSpread
    let wide: Bool

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 1) {
                if wide {
                    page(spread.leftPage)
                        .frame(width: geometry.size.width / 2)
                    page(spread.rightPage)
                        .frame(width: geometry.size.width / 2)
                } else {
                    page(spread.rightPage)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .background(Color.black)
        }
        .background(Color.black)
    }

    @ViewBuilder
    private func page(_ url: URL?) -> some View {
        if let url, url.isFileURL, let image = UIImage(contentsOfFile: url.path) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
        } else if let url {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFit()
                case .failure:
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.white.opacity(0.7))
                case .empty:
                    ProgressView().tint(.white)
                @unknown default:
                    ProgressView().tint(.white)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
        } else {
            Color.black
        }
    }
}

private final class SpreadHostingController: UIHostingController<BookSpreadView> {
    let spreadIndex: Int
    init(rootView: BookSpreadView, spreadIndex: Int) {
        self.spreadIndex = spreadIndex
        super.init(rootView: rootView)
        view.backgroundColor = .black
    }
    @objc required dynamic init?(coder aDecoder: NSCoder) {
        spreadIndex = 0
        super.init(coder: aDecoder)
        rootView = BookSpreadView(spread: BookSpread(leftPage: nil, rightPage: nil), wide: false)
        view.backgroundColor = .black
    }
}

private struct BookPageCurlView: UIViewControllerRepresentable {
    let spreads: [BookSpread]
    let wide: Bool
    let readingDirection: String
    @Binding var currentPage: Int

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIPageViewController {
        let controller = UIPageViewController(
            transitionStyle: .pageCurl,
            navigationOrientation: .horizontal,
            options: [UIPageViewController.OptionsKey.spineLocation: NSNumber(value: UIPageViewController.SpineLocation.min.rawValue)]
        )
        controller.dataSource = context.coordinator
        controller.delegate = context.coordinator
        controller.isDoubleSided = false
        controller.view.backgroundColor = .black
        if !spreads.isEmpty {
            context.coordinator.displayedIndex = min(max(currentPage, 0), spreads.count - 1)
            let first = context.coordinator.makeController(index: context.coordinator.displayedIndex)
            controller.setViewControllers([first], direction: .reverse, animated: false)
        }
        return controller
    }

    func updateUIViewController(_ controller: UIPageViewController, context: Context) {
        context.coordinator.parent = self
        guard !spreads.isEmpty else { return }
        let target = min(max(currentPage, 0), spreads.count - 1)
        guard target != context.coordinator.displayedIndex else { return }
        let movingForward = target > context.coordinator.displayedIndex
        let useForwardTransition = readingDirection == "rtl" ? !movingForward : movingForward
        let direction: UIPageViewController.NavigationDirection = useForwardTransition ? .forward : .reverse
        let page = context.coordinator.makeController(index: target)
        controller.setViewControllers([page], direction: direction, animated: false)
        context.coordinator.displayedIndex = target
    }

    final class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        var parent: BookPageCurlView
        var displayedIndex = 0

        init(_ parent: BookPageCurlView) { self.parent = parent }

        func makeController(index: Int) -> SpreadHostingController {
            let spread = parent.spreads[index]
            let view = BookSpreadView(spread: spread, wide: parent.wide)
            return SpreadHostingController(rootView: view, spreadIndex: index)
        }

        func pageViewController(_ pageViewController: UIPageViewController, viewControllerBefore viewController: UIViewController) -> UIViewController? {
            guard let page = viewController as? SpreadHostingController else { return nil }
            if parent.readingDirection == "rtl" {
                guard page.spreadIndex + 1 < parent.spreads.count else { return nil }
                return makeController(index: page.spreadIndex + 1)
            }
            guard page.spreadIndex > 0 else { return nil }
            return makeController(index: page.spreadIndex - 1)
        }

        func pageViewController(_ pageViewController: UIPageViewController, viewControllerAfter viewController: UIViewController) -> UIViewController? {
            guard let page = viewController as? SpreadHostingController else { return nil }
            if parent.readingDirection == "rtl" {
                guard page.spreadIndex > 0 else { return nil }
                return makeController(index: page.spreadIndex - 1)
            }
            guard page.spreadIndex + 1 < parent.spreads.count else { return nil }
            return makeController(index: page.spreadIndex + 1)
        }

        func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            guard completed, let page = pageViewController.viewControllers?.first as? SpreadHostingController else { return }
            displayedIndex = page.spreadIndex
            parent.currentPage = page.spreadIndex
        }
    }
}

private struct MangaDocumentPicker: UIViewControllerRepresentable {
    let onCompletion: (Result<[URL], Error>?) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: [.zip, .archive, .pdf, .image],
            asCopy: true
        )
        picker.allowsMultipleSelection = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onCompletion: onCompletion)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let onCompletion: (Result<[URL], Error>?) -> Void

        init(onCompletion: @escaping (Result<[URL], Error>?) -> Void) {
            self.onCompletion = onCompletion
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onCompletion(.success(urls))
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCompletion(nil)
        }
    }
}

private enum MangaAppError: LocalizedError {
    case invalidURL, serverResponse, noPages, downloadFailed
    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Please enter a valid MangaDex series or chapter URL."
        case .serverResponse: return "MangaDex returned an unexpected response. Please try again later."
        case .noPages: return "This chapter does not contain downloadable pages."
        case .downloadFailed: return "A page could not be downloaded. Check your connection and try again."
        }
    }
}
