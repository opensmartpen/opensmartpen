import Foundation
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
// Inside the app bundle, the version is the app's.
let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
let server = MCPServer(root: folder, version: version)

while let line = readLine() {
    let message = line.trimmingCharacters(in: .whitespaces.union(.controlCharacters))
    guard !message.isEmpty, let answer = server.answer(to: Data(message.utf8)) else { continue }
    FileHandle.standardOutput.write(answer + Data("\n".utf8))
}
