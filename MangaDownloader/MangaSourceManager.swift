import SwiftUI

enum MangaSourceCapability: String, Codable {
    case nativeCatalog
    case website
}

struct MangaSource: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    var website: String
    var capability: MangaSourceCapability
    var isEnabled: Bool
    var isCustom: Bool
    var note: String

    static let builtIns: [MangaSource] = [
        MangaSource(
            id: "mangaplus",
            name: "MANGA Plus",
            website: "https://mangaplus.shueisha.co.jp/",
            capability: .website,
            isEnabled: true,
            isCustom: false,
            note: "Official One Piece and Shueisha catalog access in the in-app browser; chapter availability and reread rules are set by the publisher."
        ),
        MangaSource(
            id: "webtoon",
            name: "WEBTOON",
            website: "https://www.webtoons.com/",
            capability: .website,
            isEnabled: true,
            isCustom: false,
            note: "Official website access. Vertical-scroll reader integration is not yet available."
        ),
        MangaSource(
            id: "viz",
            name: "VIZ",
            website: "https://www.viz.com/",
            capability: .website,
            isEnabled: true,
            isCustom: false,
            note: "Official website access; free chapter availability varies."
        ),
        MangaSource(
            id: "comikey",
            name: "Comikey",
            website: "https://comikey.com/",
            capability: .website,
            isEnabled: true,
            isCustom: false,
            note: "Official website access; free chapter availability varies."
        ),
        MangaSource(
            id: "kmanga",
            name: "K MANGA",
            website: "https://kmanga.kodansha.com/",
            capability: .website,
            isEnabled: true,
            isCustom: false,
            note: "Official website access; account and regional restrictions may apply."
        ),
        MangaSource(
            id: "tapas",
            name: "Tapas",
            website: "https://tapas.io/",
            capability: .website,
            isEnabled: true,
            isCustom: false,
            note: "Official website access; free episode availability varies."
        )
    ]
}

@MainActor
final class MangaSourceStore: ObservableObject {
    @Published private(set) var sources: [MangaSource] = []

    private let storageKey = "manga.sourceRegistry.v1"

    init() {
        load()
    }

    var enabledSources: [MangaSource] {
        sources.filter(\.isEnabled)
    }

    var nativeSources: [MangaSource] {
        enabledSources.filter { $0.capability == .nativeCatalog }
    }

    func setEnabled(_ enabled: Bool, for source: MangaSource) {
        guard let index = sources.firstIndex(where: { $0.id == source.id }) else { return }
        sources[index].isEnabled = enabled
        save()
    }

    func addWebsite(name: String, address: String) throws {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = cleanAddress.contains("://") ? cleanAddress : "https://" + cleanAddress

        guard !cleanName.isEmpty,
              let url = URL(string: normalized),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              let host = url.host, host.contains(".") else {
            throw SourceRegistryError.invalidWebsite
        }

        let identifier = "custom-" + UUID().uuidString.lowercased()
        let source = MangaSource(
            id: identifier,
            name: cleanName,
            website: url.absoluteString,
            capability: .website,
            isEnabled: true,
            isCustom: true,
            note: "Browser shortcut only. It does not provide native catalog or reader integration."
        )
        sources.append(source)
        save()
    }

    func remove(_ source: MangaSource) {
        guard source.isCustom else { return }
        sources.removeAll { $0.id == source.id }
        save()
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let stored = try? JSONDecoder().decode([MangaSource].self, from: data) {
            var merged = MangaSource.builtIns
            for item in stored {
                if let index = merged.firstIndex(where: { $0.id == item.id }) {
                    merged[index].isEnabled = item.isEnabled
                } else if item.isCustom {
                    merged.append(item)
                }
            }
            sources = merged
        } else {
            sources = MangaSource.builtIns
            save()
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(sources) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }
}

private enum SourceRegistryError: LocalizedError {
    case invalidWebsite

    var errorDescription: String? {
        "Enter a source name and a valid website address."
    }
}

struct MangaSourceManagerView: View {
    @ObservedObject var store: MangaSourceStore
    var onBrowseNativeSources: () -> Void = {}
    var onOpenWebsite: (URL) -> Void
    @State private var showingAddSource = false
    @State private var showingExtensionRepositories = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Website shortcuts are separate from the built-in reader.")
                            .font(.subheadline)
                        Text("These entries open publisher or service websites in the in-app browser. They do not provide native manga search, chapter downloads, or page images. Native reader integrations will be listed separately after they are implemented and verified.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Section("Extension repositories") {
                    Button {
                        showingExtensionRepositories = true
                    } label: {
                        Label("Extension Repositories", systemImage: "puzzlepiece.extension")
                    }
                    Text("Add repositories, browse available extensions, and enable the providers you want to use. Android extensions still require an iOS-compatible execution layer before they can read chapters here.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Native reader sources") {
                    Button(action: onBrowseNativeSources) {
                        Label("Browse native source catalogue", systemImage: "books.vertical")
                    }
                    Text("Discover loads the available catalogue and lets you choose sources that can return chapter pages to the built-in reader. Adult and access-blocked sources are excluded.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Website shortcuts · browser only") {
                    ForEach(store.sources.filter { !$0.isCustom }) { source in
                        sourceRow(source)
                    }
                }

                if store.sources.contains(where: \.isCustom) {
                    Section("Custom websites") {
                        ForEach(store.sources.filter(\.isCustom)) { source in
                            sourceRow(source)
                        }
                    }
                }

                Section {
                    Button {
                        showingAddSource = true
                    } label: {
                        Label("Add website source", systemImage: "plus.circle.fill")
                    }
                } footer: {
                    Text("Custom websites are browser shortcuts only. Adding a URL does not make it a native manga source or reader.")
                }
            }
            .navigationTitle("Sources")
            .sheet(isPresented: $showingAddSource) {
                AddMangaWebsiteView(store: store)
            }
            .sheet(isPresented: $showingExtensionRepositories) {
                KeiyoushiRepositoryView()
            }
        }
    }

    @ViewBuilder
    private func sourceRow(_ source: MangaSource) -> some View {
        HStack(spacing: 12) {
            Image(systemName: source.capability == .nativeCatalog ? "books.vertical.fill" : "safari")
                .font(.title3)
                .foregroundStyle(source.capability == .nativeCatalog ? Color.accentColor : Color.secondary)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 3) {
                Text(source.name).font(.body.weight(.medium))
                Text(source.note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button {
                if let url = URL(string: source.website) {
                    onOpenWebsite(url)
                }
            } label: {
                Image(systemName: "arrow.up.right.square")
                    .font(.body)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Open " + source.name)
            Toggle(source.name, isOn: Binding(
                get: { source.isEnabled },
                set: { store.setEnabled($0, for: source) }
            ))
            .labelsHidden()
        }
        .padding(.vertical, 4)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if source.isCustom {
                Button(role: .destructive) {
                    store.remove(source)
                } label: {
                    Label("Remove", systemImage: "trash")
                }
            }
        }
    }
}

private struct AddMangaWebsiteView: View {
    @ObservedObject var store: MangaSourceStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var address = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Website details") {
                    TextField("Source name", text: $name)
                        .textInputAutocapitalization(.words)
                    TextField("Website address", text: $address)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section {
                    Text("This adds a shortcut to the website. Native search and chapter reading require a compatible, permitted source connector.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Add Website")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        do {
                            try store.addWebsite(name: name, address: address)
                            dismiss()
                        } catch {
                            self.error = error.localizedDescription
                        }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                              address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert("Unable to add website", isPresented: Binding(
                get: { error != nil },
                set: { if !$0 { error = nil } }
            )) {
                Button("OK", role: .cancel) { error = nil }
            } message: {
                Text(error ?? "Please check the website address.")
            }
        }
    }
}
