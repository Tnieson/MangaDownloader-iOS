import SwiftUI

@MainActor
struct KeiyoushiRepositoryView: View {
    @State private var index: KeiyoushiRepositoryIndex?
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var searchText = ""
    @State private var selectedLanguage = "all"
    @AppStorage("keiyoushi.repositoryURL") private var repositoryURL = KeiyoushiRepositoryIndex.defaultURL.absoluteString
    @AppStorage("keiyoushi.enabledPackages") private var enabledPackagesStorage = ""

    private var enabledPackages: Set<String> { Set(enabledPackagesStorage.split(separator: "|").map(String.init)) }

    private func isEnabled(_ item: KeiyoushiExtension) -> Bool { enabledPackages.contains(item.packageName) }

    private func setEnabled(_ enabled: Bool, for item: KeiyoushiExtension) {
        var values = enabledPackages
        if enabled { values.insert(item.packageName) } else { values.remove(item.packageName) }
        enabledPackagesStorage = values.sorted().joined(separator: "|")
    }

    private var languages: [String] {
        let values = Set((index?.extensions ?? []).flatMap { $0.sources.map { $0.language.lowercased() } })
        return ["all"] + values.filter { !$0.isEmpty && $0 != "all" }.sorted()
    }

    private var filteredExtensions: [KeiyoushiExtension] {
        (index?.extensions ?? []).filter { item in
            let matchesText = searchText.isEmpty
                || item.name.localizedCaseInsensitiveContains(searchText)
                || item.sources.contains { $0.name.localizedCaseInsensitiveContains(searchText) }
            let matchesLanguage = selectedLanguage == "all"
                || item.sources.contains { $0.language.lowercased() == selectedLanguage }
            return matchesText && matchesLanguage
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if isLoading && index == nil {
                    ProgressView("Loading Keiyoushi repository…")
                } else if let index {
                    List {
                        Section {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(index.name).font(.headline)
                                Text("Official community extension catalogue")
                                    .font(.caption).foregroundStyle(.secondary)
                                Text("\(index.extensions.count) extension packages · \(index.extensions.reduce(0) { $0 + $1.sources.count }) providers")
                                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                        Section("Repository") {
                            TextField("HTTPS index.pb URL", text: $repositoryURL)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                                .onSubmit { Task { await refresh() } }
                            Button("Refresh repository") { Task { await refresh() } }
                        }
                        Section {
                            Picker("Language", selection: $selectedLanguage) {
                                Text("All languages").tag("all")
                                ForEach(languages.filter { $0 != "all" }, id: \.self) { language in
                                    Text(language.uppercased()).tag(language)
                                }
                            }
                        }
                        Section("Extensions and providers · \\(enabledPackages.count) enabled") {
                            ForEach(filteredExtensions) { item in
                                DisclosureGroup {
                                    ForEach(item.sources) { source in
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(source.name).font(.subheadline)
                                            HStack {
                                                Text(source.language.uppercased())
                                                if let url = source.homeURL {
                                                    Text("· \(url.host ?? url.absoluteString)")
                                                }
                                            }
                                            .font(.caption2).foregroundStyle(.secondary)
                                        }
                                        .padding(.vertical, 2)
                                    }
                                    Text("Package: \(item.packageName)")
                                        .font(.caption2.monospaced()).foregroundStyle(.tertiary)
                                    Text("This provider is listed in Keiyoushi, but its Android extension cannot run in this iOS app yet.")
                                        .font(.caption).foregroundStyle(.secondary)
                                        .padding(.top, 4)
                                } label: {
                                    HStack(spacing: 10) {
                                        AsyncImage(url: item.iconURL) { image in
                                            image.resizable().scaledToFit()
                                        } placeholder: {
                                            Image(systemName: "puzzlepiece.extension")
                                                .font(.title2).foregroundStyle(.secondary)
                                        }
                                        .frame(width: 34, height: 34)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(item.name).font(.subheadline.weight(.semibold))
                                            Text("\(item.sources.count) providers · v\(item.versionName)")
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .searchable(text: $searchText, prompt: "Find extensions or providers")
                } else {
                    ContentUnavailableView("Repository unavailable", systemImage: "network.slash", description: Text(errorMessage ?? "Try refreshing the repository."))
                }
            }
            .navigationTitle("Keiyoushi Repository")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await refresh() }
                    } label: {
                        if isLoading { ProgressView() } else { Image(systemName: "arrow.clockwise") }
                    }
                    .disabled(isLoading)
                    .accessibilityLabel("Refresh repository")
                }
            }
            .safeAreaInset(edge: .bottom) {
                Text("Catalogue support is active. Running Mihon/Keiyoushi Android packages requires a separate compatible runtime; this screen does not install or execute them.")
                    .font(.caption2).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).padding(.horizontal, 16).padding(.vertical, 8)
                    .background(.bar)
            }
            .task { if index == nil { await refresh() } }
        }
    }

    private func refresh() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            guard let url = URL(string: repositoryURL), url.scheme == "https" else {
                throw KeiyoushiRepositoryService.RepositoryError.badResponse
            }
            index = try await KeiyoushiRepositoryService.fetchIndex(from: url)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
