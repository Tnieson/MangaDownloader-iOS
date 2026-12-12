import SwiftUI

/// Persistent reader preferences shared by online and offline reading experiences.
struct ReaderPreferencesView: View {
    @AppStorage("reader.direction") private var readingDirection = "ltr"
    @AppStorage("reader.layout") private var pageLayout = "auto"
    @AppStorage("reader.separateFirstPage") private var separateFirstPage = true

    var body: some View {
        NavigationStack {
            Form {
                Section("Reading direction") {
                    Picker("Page order", selection: $readingDirection) {
                        Text("Left to right").tag("ltr")
                        Text("Right to left").tag("rtl")
                    }
                    .pickerStyle(.segmented)
                    Text(readingDirection == "ltr" ? "Pages advance from left to right." : "Pages advance from right to left, for traditional manga.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section("Page layout") {
                    Picker("Layout", selection: $pageLayout) {
                        Text("Automatic").tag("auto")
                        Text("Single page").tag("single")
                        Text("Double-page spread").tag("double")
                        Text("Vertical scrolling").tag("vertical")
                    }
                    .pickerStyle(.inline)
                    Text("Automatic uses a two-page spread when the Duo is unfolded in landscape. Vertical scrolling stacks full pages continuously.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Section("Book presentation") {
                    Toggle("Separate first page / cover", isOn: $separateFirstPage)
                    Text("Show the opening page by itself before pairing the remaining pages.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Reading Settings")
            .navigationBarTitleDisplayMode(.inline)
        }
        .tint(.accentColor)
    }
}
