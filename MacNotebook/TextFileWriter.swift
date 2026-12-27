import Foundation

extension TextFile {
    static func write(_ bytes: Data, to url: URL, replacing expected: Data?) throws {
        var coordinationError: NSError?
        var result: Result<Void, Error> = .failure(Failure.coordinationFailed)
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { coordinatedURL in
            result = Result {
                if let expected {
                    guard (try? Data(contentsOf: coordinatedURL)) == expected else { throw Failure.changedOnDisk }
                }
                try bytes.write(to: coordinatedURL, options: .atomic)
            }
        }
        if let coordinationError { throw coordinationError }
        try result.get()
    }
}
