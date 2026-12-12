import SwiftUI

struct ContentView: View {
    @State private var mangaURL = ""
    @State private var selectedTab = 0
    @State private var showEngineNotice = false

    var body: some View {
        GeometryReader { geometry in
            let wideLayout = geometry.size.width >= 700

            Group {
                if wideLayout {
                    HStack(spacing: 0) {
                        sidebar
                            .frame(width: 230)
                        Divider()
                        mainContent
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    VStack(spacing: 0) {
                        mainContent
                        bottomBar
                    }
                }
            }
            .background(Color(uiColor: .systemBackground))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        // Let the app surface reach the physical left and right display edges.
        // Keep the top and bottom content safe from system status/navigation areas.
        .ignoresSafeArea(.container, edges: .horizontal)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        .alert("Downloader setup", isPresented: $showEngineNotice) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("The iPhone interface is in place. Next we’ll connect the downloader engine and supported manga sites.")
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Manga Downloader", systemImage: "books.vertical.fill")
                .font(.title3.bold())
                .padding(.horizontal, 18)
                .padding(.top, 28)

            navigationButton("Download", icon: "arrow.down.circle.fill", tab: 0)
            navigationButton("My Library", icon: "books.vertical", tab: 1)
            navigationButton("Activity", icon: "clock.arrow.circlepath", tab: 2)

            Spacer()

            Text("iPhone edition")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(18)
        }
        .frame(maxHeight: .infinity)
        .background(Color(uiColor: .secondarySystemBackground))
    }

    private func navigationButton(_ title: String, icon: String, tab: Int) -> some View {
        Button {
            selectedTab = tab
        } label: {
            Label(title, systemImage: icon)
                .font(.body.weight(selectedTab == tab ? .semibold : .regular))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.vertical, 13)
                .background(selectedTab == tab ? Color.accentColor.opacity(0.14) : .clear)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
    }

    @ViewBuilder
    private var mainContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(pageTitle)
                            .font(.largeTitle.bold())
                        Text(pageSubtitle)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "books.vertical.fill")
                        .font(.title)
                        .foregroundStyle(.tint)
                        .padding(14)
                        .background(Color.accentColor.opacity(0.12), in: Circle())
                }

                if selectedTab == 0 {
                    downloadPanel
                } else if selectedTab == 1 {
                    emptyPanel(
                        icon: "books.vertical",
                        title: "Your library is waiting",
                        detail: "Downloaded manga will appear here for offline reading."
                    )
                } else {
                    emptyPanel(
                        icon: "clock.arrow.circlepath",
                        title: "No downloads yet",
                        detail: "Download activity and progress will appear here."
                    )
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
            // Use the full available width instead of constraining the interface
            // to a desktop-style centered column.
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground))
    }

    private var downloadPanel: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Start a download")
                    .font(.title2.bold())
                Text("Paste the address of a manga series to get started.")
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Image(systemName: "link")
                    .foregroundStyle(.secondary)
                TextField("https://example.com/manga/series", text: $mangaURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .padding(16)
            .background(Color(uiColor: .tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 14))

            Button {
                showEngineNotice = true
            } label: {
                Label("Load manga", systemImage: "arrow.down.circle.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
            }
            .buttonStyle(.borderedProminent)
            .disabled(mangaURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Divider()

            Label("Designed for your iPhone Duo", systemImage: "rectangle.split.2x1")
                .font(.headline)
            Text("The layout expands to use the available screen in landscape and portrait, with edge-to-edge backgrounds and a full-width content area.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22))
    }

    private func emptyPanel(icon: String, title: String, detail: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 38))
                .foregroundStyle(.tint)
            Text(title).font(.title3.bold())
            Text(detail)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(40)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22))
    }

    private var bottomBar: some View {
        HStack {
            bottomButton("Download", icon: "arrow.down.circle.fill", tab: 0)
            Spacer()
            bottomButton("Library", icon: "books.vertical", tab: 1)
            Spacer()
            bottomButton("Activity", icon: "clock.arrow.circlepath", tab: 2)
        }
        .padding(.horizontal, 30)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(.bar)
    }

    private func bottomButton(_ title: String, icon: String, tab: Int) -> some View {
        Button {
            selectedTab = tab
        } label: {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.title3)
                Text(title).font(.caption)
            }
            .foregroundStyle(selectedTab == tab ? Color.accentColor : Color.secondary)
        }
        .buttonStyle(.plain)
    }

    private var pageTitle: String {
        selectedTab == 0 ? "Download manga" : selectedTab == 1 ? "My Library" : "Activity"
    }

    private var pageSubtitle: String {
        selectedTab == 0 ? "Your manga, ready to read offline." : selectedTab == 1 ? "Your saved series and chapters." : "Track your recent downloads."
    }
}