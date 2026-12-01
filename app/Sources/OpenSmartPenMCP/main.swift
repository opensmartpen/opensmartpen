import Foundation
import ImageIO
import OpenSmartPenCore

// `opensmartpen-mcp [folder]`: the pages of the notes folder for an agent, over standard input
// and output. An agent starts it; it stops when the agent closes its input. The folder is the one
// the app uses, unless one is given. All of it is `MCPServer`.
let folder: URL
if let given = CommandLine.arguments.dropFirst().first {
    folder = URL(fileURLWithPath: (given as NSString).expandingTildeInPath)
} else if !FileManager.default.fileExists(atPath: Config.defaultLocation.path) {
    folder = Config().dataURL
} else {
    do {
        folder = try JSONDecoder().decode(Config.self, from: Data(contentsOf: Config.defaultLocation)).dataURL
    } catch {
        // Not the default folder in its place: that one could be empty, or not the person's.
        FileHandle.standardError.write(Data("opensmartpen-mcp: cannot read \(Config.defaultLocation.path): \(error)\n".utf8))
        exit(1)
    }
}
// No pages and no folder are not the same thing, and an agent must not report the second as the first.
var isFolder: ObjCBool = false
guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isFolder), isFolder.boolValue else {
    FileHandle.standardError.write(Data("opensmartpen-mcp: there is no folder \(folder.path)\n".utf8))
    exit(1)
}

/// A large picture is a photo, and goes as JPEG. A page of ink is small, and goes as it is.
func compact(_ png: Data) -> (data: Data, mimeType: String) {
    let out = NSMutableData()
    guard png.count > 500_000,
          let source = CGImageSourceCreateWithData(png as CFData, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
          let jpeg = CGImageDestinationCreateWithData(out, "public.jpeg" as CFString, 1, nil) else { return (png, "image/png") }
    CGImageDestinationAddImage(jpeg, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
    return CGImageDestinationFinalize(jpeg) ? (out as Data, "image/jpeg") : (png, "image/png")
}

// Inside the app bundle, the version is the app's.
let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
let server = MCPServer(root: folder, version: version, compact: compact)

while let line = readLine() {
    let message = line.trimmingCharacters(in: .whitespaces.union(.controlCharacters))
    guard !message.isEmpty, let answer = server.answer(to: Data(message.utf8)) else { continue }
    FileHandle.standardOutput.write(answer + Data("\n".utf8))
}
