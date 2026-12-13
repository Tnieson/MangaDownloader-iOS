import SwiftUI

@MainActor
struct KeiyoushiRepositoryView: View {
    @State private var index: KeiyoushiRepositoryIndex?
    @State private var nativeSources: [NyoraAvailableSource] = []
    @State private var nativeCatalogLoaded = false
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var searchText = ""
    @State private var selectedLanguage = "all"
    @AppStorage("keiyoushi.repositoryURL") private var repositoryURL = KeiyoushiRepositoryIndex.defaultURL.absoluteString
    @AppStorage("keiyoushi.enabledSources") private var enabledSourcesStorage = ""

    private var enabledSources: Set<String> { Set(enabledSourcesStorage.split(separator: "|").map(String.init)) }

    private func isEnabled(_ source: KeiyoushiSource) -> Bool { enabledSources.contains(source.id) }

    private func setEnabled(_ enabled: Bool, for source: KeiyoushiSource) {
        var values = enabledSources
        if enabled { values.insert(source.id) } else { values.remove(source.id) }
        enabledSourcesStorage = values.sorted().joined(separator: "|")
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
                                Text(index.badgeLabel.isEmpty ? "Community extension catalogue" : index.badgeLabel)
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
                        Section("Extensions and providers · \(enabledSources.count) enabled") {
                            ForEach(filteredExtensions) { item in
                                DisclosureGroup {
                                    ForEach(item.sources) { source in
                                        VStack(alignment: .leading, spacing: 5) {
                                            HStack(alignment: .top) {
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
                                                Spacer(minLength: 8)
                                                Toggle("Enable provider", isOn: Binding(
                                                    get: { isEnabled(source) },
                                                    set: { setEnabled($0, for: source) }
                                                ))
                                                .labelsHidden()
                                                .accessibilityLabel("Enable \(source.name)")
                                            }
                                            if let message = source.message, !message.isEmpty {
                                                Text(message).font(.caption2).foregroundStyle(.secondary)
                                            }
                                        }
                                        .padding(.vertical, 3)
                                    }
                                    Text("Package: \(item.packageName)")
                                        .font(.caption2.monospaced()).foregroundStyle(.tertiary)
                                    if let jarURL = item.jarURL {
                                        Label("JAR extension package available", systemImage: "shippingbox")
                                            .font(.caption).foregroundStyle(.secondary)
                                        Text(jarURL.lastPathComponent)
                                            .font(.caption2.monospaced()).foregroundStyle(.tertiary)
                                    } else {
                                        Label("No JAR package listed in this repository entry", systemImage: "exclamationmark.triangle")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    if item.packageName.caseInsensitiveCompare("eu.kanade.tachiyomi.extension.all.onepiecefans") == .orderedSame {
                                        Label("Native iOS adapter available · English and Spanish", systemImage: "checkmark.circle.fill")
                                            .font(.caption).foregroundStyle(.green)
                                            .padding(.top, 4)
                                        Text("The app uses its own iOS connector for catalogue, chapters, and pages. The Android package is not executed.")
                                            .font(.caption).foregroundStyle(.secondary)
                                    } else if !nativeCatalogLoaded {
                                        Label("Native support status could not be verified", systemImage: "questionmark.circle")
                                            .font(.caption).foregroundStyle(.secondary)
                                            .padding(.top, 4)
                                        Text("Refresh the repository when the native source catalogue is available to check for a matching connector.")
                                            .font(.caption).foregroundStyle(.secondary)
                                    } else if item.sources.contains(where: hasNativeConnector) {
                                        Label("Native reader connector available", systemImage: "checkmark.circle.fill")
                                            .font(.caption).foregroundStyle(.green)
                                            .padding(.top, 4)
                                        Text("A matching source is available in the app's native catalogue and can be selected in Discover. The Android package itself is not executed.")
                                            .font(.caption).foregroundStyle(.secondary)
                                    } else {
                                        Label("Selection saved · native iOS support not available yet", systemImage: "info.circle")
                                            .font(.caption).foregroundStyle(.secondary)
                                            .padding(.top, 4)
                                        Text(item.jarURL == nil ? "This entry does not list an iOS-compatible JAR package. The app cannot run its Android APK directly." : "The JAR package is listed and can be downloaded once the iOS extension runtime is integrated. It is not executable in the app yet.")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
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
                Text("Provider selections are saved individually. Running Mihon/Keiyoushi Android packages still requires a separate compatible iOS runtime; selection alone does not execute them.")
                    .font(.caption2).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).padding(.horizontal, 16).padding(.vertical, 8)
                    .background(.bar)
            }
            .task { if index == nil { await refresh() } }
        }
    }

    private func normalizedSourceName(_ value: String) -> String {
        value.lowercased().filter { $0.isLetter || $0.isNumber }
            .replacingOccurrences(of: "english", with: "")
    }

    private func normalizedLanguage(_ value: String) -> String {
        let language = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return language.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? language
    }

    private func hasNativeConnector(_ provider: KeiyoushiSource) -> Bool {
        nativeSources.contains { source in
            source.canUseInNativeReader
                && normalizedSourceName(source.name) == normalizedSourceName(provider.name)
                && normalizedLanguage(source.language) == normalizedLanguage(provider.language)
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
            do {
                nativeSources = try await NyoraHelperService.shared.sourceCatalog()
                nativeCatalogLoaded = true
            } catch {
                nativeSources = []
                nativeCatalogLoaded = false
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
