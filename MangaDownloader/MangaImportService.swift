import Foundation
import UIKit
import PDFKit
import ZIPFoundation
import Unrar

/// Imports user-provided manga archives and documents into reader-ready pages.
/// EPUB support targets fixed-layout/image-based manga publications.
enum MangaImportService {
    static func importFile(from sourceURL: URL) throws -> LocalChapterRecord {
        let hasAccess = sourceURL.startAccessingSecurityScopedResource()
        defer { if hasAccess { sourceURL.stopAccessingSecurityScopedResource() } }

        let fileManager = FileManager.default
        let id = UUID().uuidString
        let ext = sourceURL.pathExtension.lowercased()
        guard !ext.isEmpty else { throw ImportError.unsupportedFormat }

        // Files selected from iCloud Drive and other providers may be security-scoped
        // or only temporarily available. Stage a local copy before opening the archive.
        let stagingFolder = fileManager.temporaryDirectory
            .appendingPathComponent("MangaImport-\(id)", isDirectory: true)
        try fileManager.createDirectory(at: stagingFolder, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: stagingFolder) }

        let stagedURL = stagingFolder.appendingPathComponent("source.\(ext)")
        var coordinationError: NSError?
        var copyError: Error?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(readingItemAt: sourceURL, options: [], error: &coordinationError) { readableURL in
            do {
                try fileManager.copyItem(at: readableURL, to: stagedURL)
            } catch {
                copyError = error
            }
        }
        if let coordinationError { throw ImportError.fileAccess(coordinationError.localizedDescription) }
        if let copyError { throw ImportError.fileAccess(copyError.localizedDescription) }
        guard fileManager.fileExists(atPath: stagedURL.path) else { throw ImportError.fileAccess("The selected file could not be copied into the app.") }

        let title = sourceURL.deletingPathExtension().lastPathComponent
        let root = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MangaLibrary", isDirectory: true)
            .appendingPathComponent("Imported", isDirectory: true)
            .appendingPathComponent(id, isDirectory: true)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)

        var pages: [String] = []
        do {
            switch ext {
            case "zip", "cbz":
                pages = try importZIP(stagedURL, into: root)
            case "cbr", "rar":
                pages = try importRAR(stagedURL, into: root)
            case "epub":
                pages = try importEPUB(stagedURL, into: root)
            case "pdf":
                pages = try importPDF(stagedURL, into: root)
            default:
                if isImage(ext) {
                    let name = "0001-" + safeFilename(sourceURL.lastPathComponent)
                    try fileManager.copyItem(at: stagedURL, to: root.appendingPathComponent(name))
                    pages = [name]
                } else {
                    throw ImportError.unsupportedFormat
                }
            }
            guard !pages.isEmpty else { throw ImportError.noReadablePages }
            return LocalChapterRecord(
                id: id,
                seriesTitle: title,
                chapterTitle: "Imported · \(ext.uppercased())",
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

    private static func importZIP(_ url: URL, into folder: URL) throws -> [String] {
        guard let archive = ZIPFoundation.Archive(url: url, accessMode: .read) else {
            throw ImportError.invalidArchive
        }
        let entries = archive.filter { entry in
            let components = entry.path.split(separator: "/").map(String.init)
            let isMetadata = components.contains("__MACOSX")
                || components.contains(where: { $0.hasPrefix(".") || $0.hasPrefix("._") })
            return entry.type == .file
                && !isMetadata
                && isImage(URL(fileURLWithPath: entry.path).pathExtension.lowercased())
        }
        .sorted { naturalLess($0.path, $1.path) }
        var names: [String] = []
        for (index, entry) in entries.enumerated() {
            let ext = URL(fileURLWithPath: entry.path).pathExtension.lowercased()
            let filename = String(format: "%04d", index + 1) + "." + ext
            try archive.extract(entry, to: folder.appendingPathComponent(filename))
            names.append(filename)
        }
        return names
    }

    private static func importRAR(_ url: URL, into folder: URL) throws -> [String] {
        let archive: Unrar.Archive
        do { archive = try Unrar.Archive(fileURL: url) }
        catch { throw ImportError.invalidArchive }
        let entries = try archive.entries()
            .filter { !$0.directory && isImage(URL(fileURLWithPath: $0.fileName).pathExtension.lowercased()) }
            .sorted { naturalLess($0.fileName, $1.fileName) }
        var names: [String] = []
        for (index, entry) in entries.enumerated() {
            let ext = URL(fileURLWithPath: entry.fileName).pathExtension.lowercased()
            let filename = String(format: "%04d", index + 1) + "." + ext
            let data = try archive.extract(entry)
            guard !data.isEmpty else { continue }
            try data.write(to: folder.appendingPathComponent(filename), options: .atomic)
            names.append(filename)
        }
        return names
    }

    private static func importEPUB(_ url: URL, into folder: URL) throws -> [String] {
        guard let archive = ZIPFoundation.Archive(url: url, accessMode: .read) else {
            throw ImportError.invalidEPUB
        }
        guard let containerEntry = archive["META-INF/container.xml"] else { throw ImportError.invalidEPUB }
        let containerURL = folder.appendingPathComponent("container.xml")
        try archive.extract(containerEntry, to: containerURL)
        let containerData = try Data(contentsOf: containerURL)
        try? FileManager.default.removeItem(at: containerURL)
        let containerParser = EPUBContainerParser()
        let containerXMLParser = XMLParser(data: containerData)
        containerXMLParser.delegate = containerParser
        guard containerXMLParser.parse(),
              let packagePath = containerParser.packagePath else { throw ImportError.invalidEPUB }

        guard let packageEntry = archive[packagePath] else { throw ImportError.invalidEPUB }
        let packageURL = folder.appendingPathComponent("package.opf")
        try archive.extract(packageEntry, to: packageURL)
        let packageData = try Data(contentsOf: packageURL)
        try? FileManager.default.removeItem(at: packageURL)
        let packageParser = EPUBPackageParser()
        let parser = XMLParser(data: packageData)
        parser.delegate = packageParser
        guard parser.parse(), !packageParser.spineIDs.isEmpty else { throw ImportError.invalidEPUB }

        let packageDirectory = (packagePath as NSString).deletingLastPathComponent
        var orderedImagePaths: [String] = []
        for id in packageParser.spineIDs {
            guard let item = packageParser.manifest[id] else { continue }
            let resourcePath = normalizedArchivePath(base: packageDirectory, relative: item.href)
            if isImageMediaType(item.mediaType) || isImage(URL(fileURLWithPath: resourcePath).pathExtension.lowercased()) {
                orderedImagePaths.append(resourcePath)
            } else if item.mediaType.contains("html") || item.href.lowercased().hasSuffix(".xhtml") || item.href.lowercased().hasSuffix(".html") {
                guard let entry = archive[resourcePath] else { continue }
                let tempURL = folder.appendingPathComponent("epub-page-temp.xhtml")
                try archive.extract(entry, to: tempURL)
                let xhtml = try Data(contentsOf: tempURL)
                try? FileManager.default.removeItem(at: tempURL)
                let imageParser = EPUBImageReferenceParser()
                let xhtmlParser = XMLParser(data: xhtml)
                xhtmlParser.delegate = imageParser
                _ = xhtmlParser.parse()
                let pageDirectory = (resourcePath as NSString).deletingLastPathComponent
                for href in imageParser.references {
                    let resolved = normalizedArchivePath(base: pageDirectory, relative: href)
                    if isImage(URL(fileURLWithPath: resolved).pathExtension.lowercased()) {
                        orderedImagePaths.append(resolved)
                    }
                }
            }
        }

        var uniquePaths: [String] = []
        var seen = Set<String>()
        for path in orderedImagePaths where seen.insert(path).inserted { uniquePaths.append(path) }
        var names: [String] = []
        for path in uniquePaths {
            guard let entry = archive[path] else { continue }
            let ext = URL(fileURLWithPath: path).pathExtension.lowercased()
            let filename = String(format: "%04d", names.count + 1) + "." + ext
            try archive.extract(entry, to: folder.appendingPathComponent(filename))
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
        ["jpg", "jpeg", "png", "webp", "gif", "heic", "tif", "tiff", "bmp"].contains(ext.lowercased())
    }

    private static func isImageMediaType(_ mediaType: String) -> Bool {
        mediaType.lowercased().hasPrefix("image/")
    }

    private static func normalizedArchivePath(base: String, relative: String) -> String {
        let decoded = relative.removingPercentEncoding ?? relative
        var parts: [String] = []
        let combined = decoded.hasPrefix("/") ? decoded : (base.isEmpty || base == "." ? decoded : base + "/" + decoded)
        for part in combined.split(separator: "/") {
            if part == "." { continue }
            if part == ".." { if !parts.isEmpty { parts.removeLast() }; continue }
            parts.append(String(part))
        }
        return parts.joined(separator: "/")
    }

    private static func safeFilename(_ value: String) -> String {
        value.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
    }

    private static func naturalLess(_ lhs: String, _ rhs: String) -> Bool {
        lhs.localizedStandardCompare(rhs) == .orderedAscending
    }

    private enum ImportError: LocalizedError {
        case unsupportedFormat, invalidArchive, invalidPDF, invalidEPUB, noReadablePages
        case fileAccess(String)
        var errorDescription: String? {
            switch self {
            case .unsupportedFormat: return "This file type isn't supported. Import ZIP, CBZ, CBR, RAR, image, PDF, or image-based EPUB files."
            case .invalidArchive: return "The ZIP/CBZ/CBR/RAR archive couldn't be opened."
            case .invalidPDF: return "The PDF couldn't be opened or contains no pages."
            case .invalidEPUB: return "The EPUB package couldn't be read. Image-based manga EPUBs are supported; text-only EPUB books need a dedicated text reader."
            case .noReadablePages: return "No readable manga pages were found in this file."
            case .fileAccess(let detail): return "The selected file could not be accessed. Make sure it is available in Files and try again. Details: \(detail)"
            }
        }
    }
}

private final class EPUBContainerParser: NSObject, XMLParserDelegate {
    var packagePath: String?
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        if elementName == "rootfile" { packagePath = attributeDict["full-path"] }
    }
}

private final class EPUBPackageParser: NSObject, XMLParserDelegate {
    struct Item { let href: String; let mediaType: String }
    var manifest: [String: Item] = [:]
    var spineIDs: [String] = []
    private var inSpine = false

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        switch elementName {
        case "item":
            if let id = attributeDict["id"], let href = attributeDict["href"] {
                manifest[id] = Item(href: href, mediaType: attributeDict["media-type"] ?? "")
            }
        case "spine": inSpine = true
        case "itemref":
            if inSpine, let id = attributeDict["idref"] { spineIDs.append(id) }
        default: break
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "spine" { inSpine = false }
    }
}

private final class EPUBImageReferenceParser: NSObject, XMLParserDelegate {
    var references: [String] = []
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        if elementName == "img", let src = attributeDict["src"] { references.append(src) }
        if elementName == "image", let href = attributeDict["href"] ?? attributeDict["xlink:href"] { references.append(href) }
    }
}
