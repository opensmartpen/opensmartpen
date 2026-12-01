import XCTest
@testable import OpenSmartPenCore

final class MCPServerTests: XCTestCase {
    private var root: URL!
    private var server: MCPServer!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("mcp-\(UUID().uuidString)")
        try write("{\"title\":\"Field notes\",\"first_page\":10,\"surface\":\"s3/o27/b450\"}", to: "books/s3-o27-b450-7f3a9c/book.json")
        try write("png", to: "books/s3-o27-b450-7f3a9c/pages/p12.png")
        try write("{\"t\":\"image\",\"file\":\"p1.jpg\",\"added\":1794673547470}\n", to: "books/s0-o0-b0-0124e9/raw/p1.jsonl")
        try write("png", to: "books/s0-o0-b0-0124e9/pages/p1.png")
        server = MCPServer(root: root, version: "test")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func write(_ text: String, to path: String) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func ask(_ method: String, _ params: [String: Any] = [:]) throws -> [String: Any] {
        let line = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": method, "params": params])
        let answer = try XCTUnwrap(server.answer(to: line))
        XCTAssertFalse(answer.contains(UInt8(ascii: "\n")), "an answer is one line")
        return try XCTUnwrap(JSONSerialization.jsonObject(with: answer) as? [String: Any])
    }

    /// The first text of a tool's answer, and whether the tool refused.
    private func call(_ tool: String, _ arguments: [String: Any] = [:]) throws -> (text: String, failed: Bool) {
        let result = try XCTUnwrap(ask("tools/call", ["name": tool, "arguments": arguments])["result"] as? [String: Any])
        let content = try XCTUnwrap(result["content"] as? [[String: Any]])
        return (content.first?["text"] as? String ?? "", result["isError"] as? Bool ?? false)
    }

    private func pages(owedOnly: Bool = false) throws -> [[String: Any]] {
        let object = try JSONSerialization.jsonObject(with: Data(call("list_pages", ["owed_only": owedOnly]).text.utf8))
        return try XCTUnwrap((object as? [String: Any])?["pages"] as? [[String: Any]])
    }

    func testAClientIsGreetedAndANotificationGetsNoAnswer() throws {
        let hello = try XCTUnwrap(ask("initialize", ["protocolVersion": "2025-03-26"])["result"] as? [String: Any])
        XCTAssertEqual(hello["protocolVersion"] as? String, "2025-03-26")
        XCTAssertNil(server.answer(to: Data(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#.utf8)))
        let tools = try XCTUnwrap((ask("tools/list")["result"] as? [String: Any])?["tools"] as? [[String: Any]])
        XCTAssertEqual(tools.compactMap { $0["name"] as? String }, ["list_pages", "get_page", "write_transcript"])
        XCTAssertNotNil(try ask("pages/add")["error"], "nothing here adds a page")

        let batch = Data(#"[{"jsonrpc":"2.0","id":1,"method":"ping"},{"jsonrpc":"2.0","method":"notifications/initialized"}]"#.utf8)
        let replies = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(server.answer(to: batch))) as? [[String: Any]])
        XCTAssertEqual(replies.count, 1, "a list is answered as a list, and a notification in it is not")
        XCTAssertNil(server.answer(to: Data(#"{"jsonrpc":"2.0","id":7,"result":{}}"#.utf8)), "an answer gets no answer")
    }

    func testAPageIsOwedUntilItsTranscriptIsWritten() throws {
        let owed = try pages(owedOnly: true)
        XCTAssertEqual(Set(owed.compactMap { $0["source"] as? String }), ["pen", "photo"])
        let pen = try XCTUnwrap(owed.first { $0["source"] as? String == "pen" })
        XCTAssertEqual(pen["notebook"] as? String, "Field notes")
        XCTAssertEqual(pen["page_in_notebook"] as? Int, 3)

        let page: [String: Any] = ["copy": "s3-o27-b450-7f3a9c", "page": 12]
        XCTAssertFalse(try call("write_transcript", page.merging(["text": "milk\neggs"]) { a, _ in a }).failed)
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent("transcripts/s3-o27-b450-7f3a9c/p12.md"), encoding: .utf8),
                       "milk\neggs")
        XCTAssertEqual(try pages(owedOnly: true).compactMap { $0["source"] as? String }, ["photo"])
        XCTAssertTrue(try call("get_page", page).text.contains(#""transcript":"milk\neggs""#))
        XCTAssertTrue(try call("get_page", ["copy": "s0-o0-b0-0124e9", "page": 1]).text.contains(#""taken":"2026-11-14T"#))
    }

    /// The name of a copy comes from the agent, and becomes part of a path.
    func testATranscriptGoesOnlyToAPageThatHasAPicture() throws {
        try write("png", to: "elsewhere/books/s3-o27-b450-7f3a9c/pages/p12.png")
        for copy in ["../elsewhere/books/s3-o27-b450-7f3a9c", "s3-o27-b450-000000", "s3-o27-b450-7f3a9c/../s3-o27-b450-7f3a9c"] {
            XCTAssertTrue(try call("write_transcript", ["copy": copy, "page": 12, "text": "x"]).failed, copy)
        }
        XCTAssertTrue(try call("write_transcript", ["copy": "s3-o27-b450-7f3a9c", "page": 13, "text": "x"]).failed)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("transcripts").path))
    }
}
