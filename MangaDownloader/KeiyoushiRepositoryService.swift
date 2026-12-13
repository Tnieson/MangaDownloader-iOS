import Foundation
import Darwin

struct KeiyoushiRepositoryIndex: Sendable {
    let name: String
    let badgeLabel: String
    let signingKey: String
    let extensions: [KeiyoushiExtension]

    static let defaultURL = URL(string: "https://github.com/keiyoushi/extensions/raw/repo/index.pb")!
}

struct KeiyoushiExtension: Identifiable, Sendable {
    let name: String
    let packageName: String
    let apkURL: URL?
    let jarURL: URL?
    let iconURL: URL?
    let libraryVersion: String
    let versionCode: UInt64
    let versionName: String
    let contentWarning: UInt64
    let sources: [KeiyoushiSource]

    var id: String { packageName }
}

struct KeiyoushiSource: Identifiable, Sendable {
    let sourceID: UInt64
    let packageName: String
    let name: String
    let language: String
    let homeURL: URL?
    let message: String?
    let mirrorURLs: [String]

    var id: String { "\(packageName):\(sourceID)" }
}

/// Reads the public Mihon/Keiyoushi protobuf catalogue. It parses package metadata;
/// executing downloaded extension bytecode requires the separate iOS runtime.
enum KeiyoushiRepositoryService {
    static func fetchIndex(from url: URL = KeiyoushiRepositoryIndex.defaultURL) async throws -> KeiyoushiRepositoryIndex {
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw RepositoryError.badResponse
        }
        let indexData = try decompressIfNeeded(data)
        let root = try ProtoMessage(data: indexData)
        let listMessage = root.message(101)
        let extensions = (listMessage?.messages(1) ?? []).compactMap(parseExtension)
        guard !extensions.isEmpty else { throw RepositoryError.emptyIndex }
        return KeiyoushiRepositoryIndex(
            name: root.string(1) ?? "Keiyoushi Extensions",
            badgeLabel: root.string(2) ?? "",
            signingKey: root.string(3) ?? "",
            extensions: extensions
        )
    }

    private static func decompressIfNeeded(_ data: Data) throws -> Data {
        guard data.count >= 2, data[data.startIndex] == 0x1f, data[data.startIndex + 1] == 0x8b else {
            return data
        }
        var output: UnsafeMutablePointer<UInt8>?
        var outputLength = 0
        let status = data.withUnsafeBytes { rawBuffer in
            gzip_decompress_buffer(
                rawBuffer.bindMemory(to: UInt8.self).baseAddress,
                data.count,
                &output,
                &outputLength
            )
        }
        guard status == 0, let output else { throw RepositoryError.badResponse }
        defer { free(output) }
        return Data(bytes: output, count: outputLength)
    }

    private static func parseExtension(_ message: ProtoMessage) -> KeiyoushiExtension? {
        guard let package = message.string(2), !package.isEmpty else { return nil }
        let resources = message.message(3)
        // Keiyoushi's index.proto defines Extension.sources as field 8.
        let sources = message.messages(8).compactMap { item -> KeiyoushiSource? in
            let rawURL = item.string(4) ?? ""
            return KeiyoushiSource(
                sourceID: item.varint(1) ?? 0,
                packageName: package,
                name: item.string(2) ?? "Unknown source",
                language: item.string(3) ?? "all",
                homeURL: URL(string: rawURL),
                message: item.string(7),
                mirrorURLs: item.strings(5)
            )
        }
        return KeiyoushiExtension(
            name: message.string(1) ?? package,
            packageName: package,
            apkURL: URL(string: resources?.string(1) ?? ""),
            jarURL: resources?.string(501).flatMap { URL(string: $0) },
            iconURL: URL(string: resources?.string(2) ?? ""),
            libraryVersion: message.string(4) ?? "",
            versionCode: message.varint(5) ?? 0,
            versionName: message.string(6) ?? "",
            contentWarning: message.varint(7) ?? 0,
            sources: sources
        )
    }

    enum RepositoryError: LocalizedError {
        case badResponse
        case emptyIndex
        var errorDescription: String? {
            switch self {
            case .badResponse: return "The repository did not return a successful response."
            case .emptyIndex: return "The repository index was downloaded, but no extension entries could be decoded."
            }
        }
    }
}

/// Small protobuf wire-format reader for the published Keiyoushi Index message.
/// Supports varint and length-delimited fields used by the repository schema.
private struct ProtoMessage {
    private enum Value {
        case integer(UInt64)
        case bytes(Data)
    }

    private var fields: [Int: [Value]] = [:]

    init(data: Data) throws {
        var cursor = 0
        while cursor < data.count {
            let key = try Self.readVarint(data, cursor: &cursor)
            let number = Int(key >> 3)
            let wireType = Int(key & 0x7)
            guard number > 0 else { throw KeiyoushiRepositoryService.RepositoryError.badResponse }
            switch wireType {
            case 0:
                let value = try Self.readVarint(data, cursor: &cursor)
                fields[number, default: []].append(.integer(value))
            case 1:
                guard cursor + 8 <= data.count else { throw KeiyoushiRepositoryService.RepositoryError.badResponse }
                cursor += 8
            case 2:
                let length = Int(try Self.readVarint(data, cursor: &cursor))
                guard length >= 0, cursor + length <= data.count else { throw KeiyoushiRepositoryService.RepositoryError.badResponse }
                fields[number, default: []].append(.bytes(data.subdata(in: cursor..<(cursor + length))))
                cursor += length
            case 5:
                guard cursor + 4 <= data.count else { throw KeiyoushiRepositoryService.RepositoryError.badResponse }
                cursor += 4
            default:
                throw KeiyoushiRepositoryService.RepositoryError.badResponse
            }
        }
    }

    func varint(_ number: Int) -> UInt64? {
        guard let values = fields[number] else { return nil }
        for value in values {
            if case .integer(let integer) = value { return integer }
        }
        return nil
    }

    func string(_ number: Int) -> String? {
        guard let values = fields[number] else { return nil }
        for value in values {
            if case .bytes(let bytes) = value, let value = String(data: bytes, encoding: .utf8) { return value }
        }
        return nil
    }

    func strings(_ number: Int) -> [String] {
        guard let values = fields[number] else { return [] }
        return values.compactMap { value in
            guard case .bytes(let bytes) = value else { return nil }
            return String(data: bytes, encoding: .utf8)
        }
    }

    func message(_ number: Int) -> ProtoMessage? {
        messages(number).first
    }

    func messages(_ number: Int) -> [ProtoMessage] {
        guard let values = fields[number] else { return [] }
        return values.compactMap { value in
            guard case .bytes(let bytes) = value else { return nil }
            return try? ProtoMessage(data: bytes)
        }
    }

    private static func readVarint(_ data: Data, cursor: inout Int) throws -> UInt64 {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while cursor < data.count && shift < 64 {
            let byte = data[cursor]
            cursor += 1
            result |= UInt64(byte & 0x7f) << shift
            if byte & 0x80 == 0 { return result }
            shift += 7
        }
        throw KeiyoushiRepositoryService.RepositoryError.badResponse
    }
}
