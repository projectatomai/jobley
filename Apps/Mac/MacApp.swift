import SwiftUI
import JobleyKit
import JobleyUI

/// `Jobley --mcp` runs the MCP server on stdin/stdout instead of the app.
@main
enum Launcher {
    static func main() {
        if CommandLine.arguments.contains("--mcp") {
            let done = DispatchSemaphore(value: 0)
            Task.detached { await MCPServer.live().run(); done.signal() }
            done.wait()
            return
        }
        JobleyMacApp.main()
    }
}

struct JobleyMacApp: App {
    @StateObject private var desk = DeskModel()
    @StateObject private var updates = AppUpdates()

    var body: some Scene {
        Window("Jobley", id: "desk") {
            DeskView()
                .environmentObject(desk)
                .frame(minWidth: 1080, minHeight: 680)
                .tint(Theme.accent)
        }
        .defaultSize(width: 1320, height: 840)
        .commands {
            CommandGroup(after: .appInfo) { CheckForUpdatesButton(updates: updates) }
            CommandGroup(after: .toolbar) {
                Button("Refresh") { Task { await desk.refresh() } }.keyboardShortcut("r")
            }
        }

        Settings {
            MacSettings(updates: updates)
                .environmentObject(desk)
                .tint(Theme.accent)
        }
    }
}

/// Everything the desk shows. The passkey sign-in (a session) comes from the Keychain.
@MainActor
final class DeskModel: ObservableObject {
    enum Section: Hashable {
        case queue(CuratorModel.Queue)
        case candidates, moderators, board, post
    }

    let curator: CuratorModel
    let board: BoardModel
    let candidates: CandidatesModel
    let moderators: ModeratorsModel
    @Published var section: Section = .queue(.pending)
    @Published var selectedJobID: String?
    @Published var selectedCandidateID: String?
    @Published var showingReminder = false
    private var purged = false

    init() {
        let api = APIClient(client: .mac, token: TokenStore.load())
        let curator = CuratorModel(api: api)
        self.curator = curator
        board = BoardModel(api: APIClient(client: .mac))
        candidates = CandidatesModel { curator.api }
        moderators = ModeratorsModel { curator.api }
        #if DEBUG
        if let start = ProcessInfo.processInfo.environment["JOBLEY_SECTION"] { section = Self.section(named: start) }
        selectedJobID = ProcessInfo.processInfo.environment["JOBLEY_JOB"]
        selectedCandidateID = ProcessInfo.processInfo.environment["JOBLEY_CANDIDATE"]
        showingReminder = ProcessInfo.processInfo.environment["JOBLEY_SHOW_CARD"] == "1"
        #endif
    }

    static func section(named name: String) -> Section {
        switch name {
        case "candidates": .candidates
        case "moderators": .moderators
        case "board": .board
        case "post": .post
        default: .queue(CuratorModel.Queue(rawValue: name) ?? .pending)
        }
    }

    func start() async {
        await board.loadMeta()
        await curator.start()
        await purgeOnce()
        await refreshSection()
    }

    func refresh() async {
        await curator.refreshAll()
        await refreshSection()
    }

    func refreshSection() async {
        switch section {
        case .board:
            await board.reload()
            #if DEBUG
            if ProcessInfo.processInfo.environment["JOBLEY_JOB"] == "first" { selectedJobID = board.jobs.first?.id }
            #endif
        case .candidates where curator.canSeeCandidates:
            await candidates.reload()
            await candidates.open(selectedCandidateID)
        case .moderators where curator.me?.isCurator == true: await moderators.reload()
        case .queue:
            if selectedJobID == nil, case .queue(let queue) = section { selectedJobID = curator.jobs(queue).first?.id }
            await curator.open(selectedJobID)
        default: break
        }
    }

    /// The privacy promise: posts off the board, candidates and applications are deleted
    /// 12 months after their last change. The curator's desk runs it when it opens.
    private func purgeOnce() async {
        guard !purged, curator.me?.isCurator == true else { return }
        purged = true
        _ = try? await curator.api.purge()
    }

    /// The reminder card shows only when the desk is idle and nothing is in front of it.
    func considerReminder() {
        guard !showingReminder, NSApp.isActive, NSApp.keyWindow?.attachedSheet == nil else { return }
        if EngagementModel.shared.rules.claimReminder() { showingReminder = true }
    }
}
