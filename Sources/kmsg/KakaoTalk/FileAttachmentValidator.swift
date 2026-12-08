import Foundation

/// Shared CLI/MCP validation without ArgumentParser state or UI access.
struct FileAttachmentValidator {
    let paths: [String]

    func validatedURLs() throws -> [URL] {
        guard !paths.isEmpty else { throw Failure(message: "At least one file is required.") }
        return try paths.map { path in
            let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), !isDirectory.boolValue,
                  (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else {
                throw Failure(message: "Not an existing file: \(path)")
            }
            guard FileManager.default.isReadableFile(atPath: url.path) else {
                throw Failure(message: "File is not readable: \(path)")
            }
            return url
        }
    }

    struct Failure: Error, CustomStringConvertible {
        let message: String
        var description: String { message }
    }
}
