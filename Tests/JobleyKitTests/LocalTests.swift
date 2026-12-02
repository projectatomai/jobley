import XCTest
@testable import JobleyKit

final class EngagementTests: XCTestCase {
    var defaults: UserDefaults!
    var engagement: Engagement!

    override func setUp() {
        defaults = UserDefaults(suiteName: "jobley.tests.\(UUID().uuidString)")!
        engagement = Engagement(defaults: defaults)
    }

    func reachMilestone() { for _ in 0..<Engagement.milestone { engagement.recordCoreAction() } }

    func testNotBeforeTheMilestone() {
        for _ in 0..<(Engagement.milestone - 1) { engagement.recordCoreAction() }
        XCTAssertFalse(engagement.claimReminder())
        engagement.recordCoreAction()
        XCTAssertTrue(engagement.claimReminder())
    }

    func testSevenDayWait() {
        reachMilestone()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertTrue(engagement.claimReminder(now: start))
        XCTAssertFalse(engagement.claimReminder(now: start.addingTimeInterval(6 * 86_400)))
        XCTAssertTrue(engagement.claimReminder(now: start.addingTimeInterval(7 * 86_400)))
    }

    func testKeepsComingBackUntilEveryActionIsChecked() {
        reachMilestone()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertFalse(engagement.record(.share), "one click does not stop it")
        XCTAssertTrue(engagement.claimReminder(now: start))
        for action in Engagement.Action.allCases.dropLast() { engagement.record(action) }
        XCTAssertTrue(engagement.claimReminder(now: start.addingTimeInterval(8 * 86_400)))
        XCTAssertTrue(engagement.record(Engagement.Action.allCases.last!))
        XCTAssertFalse(engagement.claimReminder(now: start.addingTimeInterval(30 * 86_400)))
    }

    func testLaterReturnsAfterTheInterval() {
        reachMilestone()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        engagement.later(now: start)
        XCTAssertFalse(engagement.isReminderDue(now: start.addingTimeInterval(86_400)))
        XCTAssertTrue(engagement.isReminderDue(now: start.addingTimeInterval(7 * 86_400)))
    }

    func testDontShowAgainIsPermanentAndPerPrompt() {
        reachMilestone()
        engagement.neverShow(.reminder)
        XCTAssertFalse(engagement.claimReminder(now: .distantFuture))
        XCTAssertTrue(defaults.bool(forKey: "jobley.prompt.reminder.neverShow"))
        XCTAssertTrue(engagement.claimReview(isProductionAppStore: true), "another prompt is not hidden by it")
    }

    func testReviewOnlyInProductionOnceAfterTheMilestone() {
        XCTAssertFalse(engagement.claimReview(isProductionAppStore: true))
        reachMilestone()
        XCTAssertFalse(engagement.claimReview(isProductionAppStore: false), "never in TestFlight or Xcode")
        XCTAssertTrue(engagement.claimReview(isProductionAppStore: true))
        XCTAssertFalse(engagement.claimReview(isProductionAppStore: true), "only once")
    }
}

final class LocalModelTests: XCTestCase {
    func testPayText() {
        XCTAssertEqual(Pay(min: 82000, max: 98000, currency: "USD", period: "year").text, "$82,000 to $98,000 a year")
        XCTAssertEqual(Pay(min: 70, max: 85, currency: "USD", period: "hour").text, "$70 to $85 an hour")
        XCTAssertEqual(Pay(min: 40, max: 40, currency: "USD", period: "hour").text, "$40 an hour")
    }

    func testErrorBodyIsReadWithFields() {
        let body = #"{"ok":false,"error":"invalid","message":"Please check the form.","fields":{"title":"Add a title."}}"#
        let error = APIClient.error(from: Data(body.utf8), status: 422)
        XCTAssertEqual(error.code, "invalid")
        XCTAssertEqual(error.fields["title"], "Add a title.")
        XCTAssertEqual(error.httpStatus, 422)
    }

    func testAdminCallsNeedAToken() async {
        let client = APIClient(base: URL(string: "http://localhost:1")!, client: .mac, token: nil)
        do { _ = try await client.me(); XCTFail("expected signedOut") }
        catch { XCTAssertEqual(error as? APIError, .signedOut) }
    }

    func testPasskeyResponsesAndSetupLinks() throws {
        let id = Data([0xfb, 0xff, 0x01]), client = Data("{}".utf8), auth = Data([1, 2, 3]), signature = Data([4, 5]), user = Data([6])
        XCTAssertEqual(id.base64URL, "-_8B")
        XCTAssertEqual(Data(base64URL: "-_8B"), id)
        let assertion = PasskeyResponse.assertion(credentialID: id, clientDataJSON: client, authenticatorData: auth, signature: signature, userID: user)
        XCTAssertEqual(assertion["id"] as? String, "-_8B")
        XCTAssertEqual(assertion["type"] as? String, "public-key")
        let response = try XCTUnwrap(assertion["response"] as? [String: Any])
        XCTAssertEqual(response["clientDataJSON"] as? String, "e30")
        XCTAssertEqual(response["userHandle"] as? String, "Bg")
        let registration = PasskeyResponse.registration(credentialID: id, clientDataJSON: client, attestationObject: auth)
        XCTAssertEqual((registration["response"] as? [String: Any])?["attestationObject"] as? String, "AQID")

        let code = "jl_enroll_" + String(repeating: "ab", count: 32)
        XCTAssertEqual(PasskeyResponse.setupCode(from: " https://jobley.ai/passkey/#\(code)\n"), code)
        XCTAssertEqual(PasskeyResponse.setupCode(from: code), code)
        XCTAssertNil(PasskeyResponse.setupCode(from: "jl_mod_" + String(repeating: "ab", count: 32)))
        XCTAssertNil(PasskeyResponse.setupCode(from: "https://jobley.ai/passkey/"))
    }

    func testRequestsCarryClientAndToken() throws {
        let client = APIClient(base: URL(string: "https://example.org")!, client: .iphone, token: " abc ")
        let request = try client.request("GET", "api/admin/me", admin: true)
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Client"), "iphone")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer abc")
        XCTAssertEqual(request.url?.absoluteString, "https://example.org/api/admin/me")
    }
}

final class MCPServerTests: XCTestCase {
    var defaults: UserDefaults!
    var logURL: URL!

    override func setUp() {
        defaults = UserDefaults(suiteName: "jobley.mcp.\(UUID().uuidString)")!
        logURL = FileManager.default.temporaryDirectory.appending(path: "jobley-agent-log-\(UUID().uuidString).json")
    }

    func server(base: URL = URL(string: "http://localhost:1")!, token: String? = "t") -> MCPServer {
        MCPServer(api: APIClient(base: base, client: .mcp, token: token), defaults: defaults, logURL: logURL)
    }

    func call(_ server: MCPServer, _ name: String, _ args: [String: Any] = [:]) async -> (text: String, isError: Bool) {
        let reply = await server.handle(["jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": ["name": name, "arguments": args]])
        let result = reply?["result"] as? [String: Any] ?? [:]
        let text = ((result["content"] as? [[String: Any]])?.first?["text"] as? String) ?? ""
        return (text, result["isError"] as? Bool ?? false)
    }

    func testNoToolDecidesOrTouchesCandidates() async {
        let reply = await server().handle(["jsonrpc": "2.0", "id": 1, "method": "tools/list"])
        let tools = ((reply?["result"] as? [String: Any])?["tools"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        XCTAssertEqual(Set(tools), Set(MCPServer.toolNames))
        for banned in ["approve", "reject", "publish", "candidate", "send_back", "score", "rank"] {
            XCTAssertFalse(tools.contains { $0.contains(banned) }, banned)
        }
        let writes = MCPServer.tools.filter(\.writes).map(\.name)
        XCTAssertEqual(Set(writes), ["tidy_job_post", "add_review_note"])
    }

    func testWritesAreOffUntilAllowed() async {
        let result = await call(server(), "add_review_note", ["job_id": "j_x", "note": "Looks fine"])
        XCTAssertTrue(result.isError)
        XCTAssertTrue(result.text.contains("Let agents make changes"))
        XCTAssertTrue(AgentLog.entries(at: logURL).isEmpty)
    }

    func testPayFloorMatchesTheServer() {
        XCTAssertTrue(HouseRules.belowPayFloor(min: 99, period: "hour", currency: "USD"))
        XCTAssertFalse(HouseRules.belowPayFloor(min: 100, period: "hour", currency: "USD"))
        XCTAssertTrue(HouseRules.belowPayFloor(min: 207_999, period: "year", currency: "USD"))
        XCTAssertFalse(HouseRules.belowPayFloor(min: 4000, period: "week", currency: "usd"))
        XCTAssertFalse(HouseRules.belowPayFloor(min: 41_000, period: "year", currency: "GBP"))
        XCTAssertEqual(HouseRules.payFloorMessage, "Pay must be at least $100 an hour, or $208,000 a year full time.")
    }

    func testHouseRules() async {
        let result = await call(server(), "get_house_rules")
        XCTAssertFalse(result.isError)
        XCTAssertTrue(result.text.contains("Fair pay, shown."))
        XCTAssertTrue(result.text.contains(HouseRules.guarantee))
    }

    /// Against the dev server: the queue never shows contact details, and a tidy is logged.
    func testQueueHidesContactAndTidyIsLogged() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let value = env["JOBLEY_TEST_BASE"], let base = URL(string: value) else { throw XCTSkip("Run scripts/test-api.sh.") }
        let token = env["JOBLEY_TEST_TOKEN"] ?? "dev-admin-token-not-for-production-0000"
        var draft = JobDraft()
        draft.title = "Warehouse Lead"; draft.company = "Northbank Supply"; draft.location = "Leeds"
        draft.workplace = "onsite"; draft.employmentType = "full_time"; draft.category = "operations"
        draft.payMin = "32000"; draft.payMax = "36000"; draft.payCurrency = "GBP"
        draft.description = String(repeating: "Run the morning shift of a small, friendly warehouse team. ", count: 3)
        draft.contactName = "Private Person"; draft.contactEmail = "private@example.org"
        let posted = try await APIClient(base: base, client: .iphone).post(draft, turnstileToken: nil)

        let mcp = server(base: base, token: token)
        let queue = await call(mcp, "list_review_queue")
        XCTAssertFalse(queue.isError, queue.text)
        XCTAssertTrue(queue.text.contains(posted.id))
        XCTAssertFalse(queue.text.contains("private@example.org"), "contact details never reach the agent")

        AgentSettings.setAllowsWrites(true, defaults)
        let tidy = await call(mcp, "tidy_job_post", ["job_id": posted.id, "title": "Warehouse Shift Lead"])
        XCTAssertFalse(tidy.isError, tidy.text)
        let log = AgentLog.entries(at: logURL)
        XCTAssertEqual(log.first?.tool, "tidy_job_post")
        XCTAssertEqual(log.first?.jobID, posted.id)

        let item = await call(mcp, "get_review_item", ["job_id": posted.id])
        XCTAssertTrue(item.text.contains("Warehouse Shift Lead"))
        XCTAssertFalse(item.text.contains("private@example.org"))
    }
}
