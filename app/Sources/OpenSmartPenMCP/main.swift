import Foundation
import OpenSmartPenCore

// `opensmartpen-mcp [folder]`: the pages of the notes folder for an agent, over standard input
// and output. An agent starts it; it stops when the agent closes its input. The folder is the one
// the app uses, unless one is given. All of it is `MCPServer`.
let folder = CommandLine.arguments.dropFirst().first
    .map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
    ?? ((try? JSONDecoder().decode(Config.self, from: Data(contentsOf: Config.defaultLocation))) ?? Config()).dataURL
// Inside the app bundle, the version is the app's.
let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
let server = MCPServer(root: folder, version: version)

while let line = readLine() {
    guard !line.isEmpty, let answer = server.answer(to: Data(line.utf8)) else { continue }
    FileHandle.standardOutput.write(answer + Data("\n".utf8))
}
