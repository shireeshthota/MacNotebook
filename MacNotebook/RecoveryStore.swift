import Foundation

struct RecoveryRecord: Codable {
    struct Source: Codable {
        let url: URL
        let baselineDigest: Data
    }

    var version = 1
    let id: UUID
    let order: UInt64
    let text: String
    let format: TextFile.Format
    let source: Source?
    let recoveredName: String?
}

struct RecoveryStore {
    let directory: URL

    func load() throws -> (records: [RecoveryRecord], skipped: Bool) {
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return ([], false)
        }

        var records: [RecoveryRecord] = []
        var skipped = false
        for file in files where file.pathExtension == "json" {
            guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) else { continue }
            guard let data = try? Data(contentsOf: file),
                  let record = try? JSONDecoder().decode(RecoveryRecord.self, from: data),
                  record.version == 1, record.id == id, file.lastPathComponent == url(for: id).lastPathComponent,
                  record.order < UInt64(Int.max), record.source?.url.isFileURL != false else {
                skipped = true
                continue
            }
            records.append(record)
        }
        records.sort {
            if $0.order != $1.order { return $0.order < $1.order }
            return $0.id.uuidString < $1.id.uuidString
        }
        return (records, skipped)
    }

    func write(_ record: RecoveryRecord) throws {
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
        )
        try JSONEncoder().encode(record).write(to: url(for: record.id), options: .atomic)
    }

    func remove(_ id: UUID) throws {
        do {
            try FileManager.default.removeItem(at: url(for: id))
        } catch let error as CocoaError where error.code == .fileNoSuchFile {}
    }

    private func url(for id: UUID) -> URL {
        directory.appending(path: "\(id.uuidString).json")
    }
}
