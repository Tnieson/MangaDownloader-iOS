import Foundation
import UIKit
import PDFKit
import ZIPFoundation

/// Imports user-owned manga archives and documents into the same page-image
/// format used by the offline reader.
enum MangaImportService {
    static func importFile(from sourceURL: URL) throws -> LocalChapterRecord {
        let hasAccess = sourceURL.startAccessingSecurityScopedResource()
        defer { if hasAccess { sourceURL.stopAccessingSecurityScopedResource() } }

        let fileManager = FileManager.default
        let id = UUID().uuidString
        let title = sourceURL.deletingPathExtension().lastPathComponent
        let root = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MangaLibrary", isDirectory: true)
            .appendingPathComponent("Imported", isDirectory: true)
            .appendingPathComponent(id, isDirectory: true)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)

        let ext = sourceURL.pathExtension.lowercased()
        var pages: [String] = []
        do {
            if ext == "zip" || ext == "cbz" {
                pages = try importArchive(sourceURL, into: root)
            } else if ext == "pdf" {
                pages = try importPDF(sourceURL, into: root)
            } else if isImage(ext) {
                let name = "001-" + safeFilename(sourceURL.lastPathComponent)
                try fileManager.copyItem(at: sourceURL, to: root.appendingPathComponent(name))
                pages = [name]
            } else {
                throw ImportError.unsupportedFormat
            }
            guard !pages.isEmpty else { throw ImportError.noReadablePages }
            return LocalChapterRecord(
                id: id,
                seriesTitle: title,
                chapterTitle: "Imported · \\(ext.uppercased())",
                folderName: id,
                pageFiles: pages,
                coverURL: nil,
                groupNames: ["Imported"]
            )
        } catch {
            try? fileManager.removeItem(at: root)
            throw error
        }
    }

    private static func importArchive(_ url: URL, into folder: URL) throws -> [String] {
        guard let archive = Archive(url: url, accessMode: .read) else { throw ImportError.invalidArchive }
        let entries = archive.filter { entry in
            entry.type == .file && isImage(URL(fileURLWithPath: entry.path).pathExtension.lowercased())
        }.sorted { naturalLess($0.path, $1.path) }
        var names: [String] = []
        for (index, entry) in entries.enumerated() {
            let ext = URL(fileURLWithPath: entry.path).pathExtension.lowercased()
            let filename = String(format: "%04d", index + 1) + "." + ext
            let destination = folder.appendingPathComponent(filename)
            _ = try archive.extract(entry, to: destination)
            names.append(filename)
        }
        return names
    }

    private static func importPDF(_ url: URL, into folder: URL) throws -> [String] {
        guard let document = PDFDocument(url: url), document.pageCount > 0 else { throw ImportError.invalidPDF }
        var names: [String] = []
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let scale = min(min(2400 / max(bounds.width, 1), 3200 / max(bounds.height, 1)), 3.0)
            let image = page.thumbnail(of: CGSize(width: bounds.width * scale, height: bounds.height * scale), for: .mediaBox)
            guard let data = image.jpegData(compressionQuality: 0.92) else { continue }
            let name = String(format: "%04d.jpg", index + 1)
            try data.write(to: folder.appendingPathComponent(name), options: .atomic)
            names.append(name)
        }
        return names
    }

    private static func isImage(_ ext: String) -> Bool {
        ["jpg", "jpeg", "png", "webp", "gif", "heic", "tif", "tiff", "bmp"].contains(ext)
    }

    private static func safeFilename(_ value: String) -> String {
        value.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
    }

    private static func naturalLess(_ lhs: String, _ rhs: String) -> Bool {
        lhs.localizedStandardCompare(rhs) == .orderedAscending
    }

    private enum ImportError: LocalizedError {
        case unsupportedFormat, invalidArchive, invalidPDF, noReadablePages
        var errorDescription: String? {
            switch self {
            case .unsupportedFormat: return "This file type isn't supported yet. Import a ZIP/CBZ archive, PDF, or image file."
            case .invalidArchive: return "The ZIP/CBZ archive couldn't be opened."
            case .invalidPDF: return "The PDF couldn't be opened or contains no pages."
            case .noReadablePages: return "No readable manga pages were found in this file."
            }
        }
    }
}
