import SwiftUI
import JobsleyKit
import JobsleyUI

struct DeskView: View {
    @EnvironmentObject var desk: DeskModel
    var body: some View { DeskColumns(desk: desk, curator: desk.curator, board: desk.board) }
}

struct DeskColumns: View {
    @ObservedObject var desk: DeskModel
    @ObservedObject var curator: CuratorModel
    @ObservedObject var board: BoardModel

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 210, ideal: 230)
        } content: {
            content
                .navigationSplitViewColumnWidth(min: 300, ideal: 360)
        } detail: {
            detail
        }
        .task {
            #if DEBUG
            Snapshot.runIfRequested()
            #endif
            await desk.start()
        }
        .onChange(of: desk.section) {
            desk.selectedJobID = nil; desk.selectedCandidateID = nil
            desk.candidates.scope = .everyone
            Task { await desk.refreshSection() }
        }
        .onChange(of: desk.selectedJobID) { Task { await curator.open(desk.selectedJobID) } }
        .task(id: curator.busy) {
            // Idle for a few seconds after a decision: the only time the reminder card may appear.
            guard !curator.busy else { return }
            try? await Task.sleep(for: .seconds(8))
            desk.considerReminder()
        }
        .sheet(isPresented: $desk.showingReminder) {
            SupportCard { desk.showingReminder = false }.frame(width: 520, height: 640)
        }
        .alert("Something went wrong", isPresented: Binding(get: { curator.error != nil }, set: { if !$0 { curator.error = nil } })) {
            Button("OK") { curator.error = nil }
        } message: { Text(curator.error ?? "") }
    }

    // MARK: Sidebar

    var sidebar: some View {
        List(selection: $desk.section) {
            Section("Review") {
                ForEach(CuratorModel.Queue.allCases) { queue in
                    Label(queue.title, systemImage: queue.systemImage)
                        .badge(count(queue))
                        .tag(DeskModel.Section.queue(queue))
                }
            }
            if curator.canSeeCandidates || curator.me?.isCurator == true {
                Section("People") {
                    if curator.canSeeCandidates {
                        Label("Candidates", systemImage: "person.2").badge(curator.stats?.candidates?["new"] ?? 0).tag(DeskModel.Section.candidates)
                    }
                    if curator.me?.isCurator == true {
                        Label("Moderators", systemImage: "person.badge.shield.checkmark")
                            .badge(curator.stats?.moderatorApplications?.new ?? 0).tag(DeskModel.Section.moderators)
                    }
                }
            }
            Section("The board") {
                Label("Browse jobs", systemImage: "list.bullet.rectangle").tag(DeskModel.Section.board)
                Label("Post a job", systemImage: "square.and.pencil").tag(DeskModel.Section.post)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.surface2)
        .safeAreaInset(edge: .bottom) { signedInFooter }
        .navigationTitle("Jobsley")
    }

    func count(_ queue: CuratorModel.Queue) -> Int {
        guard let stats = curator.stats, let status = JobStatus(rawValue: queue.rawValue) else { return 0 }
        return queue == .published ? 0 : stats.jobs(status)
    }

    var signedInFooter: some View {
        HStack(spacing: 8) {
            JobsleyMark(size: 22)
            VStack(alignment: .leading, spacing: 0) {
                Text(curator.me.map { $0.isCurator ? "Curator" : "Moderator · \($0.name)" } ?? "Not signed in")
                    .font(.caption.weight(.semibold))
                if let stats = curator.stats {
                    Text("\(stats.jobs(.published)) on the board · \(stats.jobs(.pending)) waiting").font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer()
            SettingsLink { Image(systemName: "gearshape") }.buttonStyle(.borderless)
        }
        .padding(12)
    }

    // MARK: Content column

    @ViewBuilder var content: some View {
        switch desk.section {
        case .queue(let queue):
            if curator.isSignedIn { QueueList(desk: desk, curator: curator, queue: queue, labels: board.labels) }
            else { SignInPanel(curator: curator) }
        case .candidates: CandidateList(desk: desk, model: desk.candidates, jobs: curator.jobs(.published))
        case .moderators: ModeratorsView(model: desk.moderators)
        case .board: BoardList(desk: desk, board: board)
        case .post: PostJobForm(api: board.api) { desk.section = .board }.navigationTitle("Post a job")
        }
    }

    // MARK: Detail column

    @ViewBuilder var detail: some View {
        switch desk.section {
        case .queue:
            if let item = curator.item, item.job.id == desk.selectedJobID {
                ReviewDetail(model: curator, item: item, labels: board.labels).id(item.job.id + (item.job.updatedAt ?? ""))
            } else if curator.isSignedIn {
                StateMessage("Pick a post", detail: "The oldest post is at the top. A person reads every one.", systemImage: "tray")
            } else {
                Color.clear
            }
        case .candidates:
            CandidateDetailColumn(model: desk.candidates, selectedID: desk.selectedCandidateID, jobs: curator.jobs(.published), curator: curator)
        case .board:
            if let job = board.jobs.first(where: { $0.id == desk.selectedJobID }) {
                ScrollView { JobBody(job: job, labels: board.labels).padding(28).frame(maxWidth: 760, alignment: .leading) }
                    .frame(maxWidth: .infinity, alignment: .leading).background(Theme.background)
            } else {
                StateMessage("Pick a job", detail: "This is the board exactly as everyone sees it.", systemImage: "list.bullet.rectangle")
            }
        case .moderators:
            StateMessage("Moderators read posts against the rules", detail: "Approving an application shows their token once. Only you can see candidates unless you switch it on for them.", systemImage: "person.badge.shield.checkmark")
        case .post:
            Color.clear
        }
    }
}

struct CandidateDetailColumn: View {
    @ObservedObject var model: CandidatesModel
    let selectedID: String?
    let jobs: [Job]
    @ObservedObject var curator: CuratorModel

    var body: some View {
        if let detail = model.detail, detail.candidate.id == selectedID {
            CandidateDetailView(model: model, detail: detail, jobs: jobs, curator: curator)
        } else {
            StateMessage("Pick a person", detail: "Listed oldest first. Nothing here ranks or scores anyone.", systemImage: "person.2")
        }
    }
}

struct QueueList: View {
    @ObservedObject var desk: DeskModel
    @ObservedObject var curator: CuratorModel
    let queue: CuratorModel.Queue
    let labels: Labels

    var body: some View {
        let jobs = curator.jobs(queue)
        Group {
            if jobs.isEmpty {
                StateMessage(queue == .pending ? "Nothing waiting" : "Nothing here",
                             detail: queue == .pending ? "Every post has been read. New posts appear here, oldest first." : "Posts move here as people decide.",
                             systemImage: queue.systemImage) { Task { await desk.refresh() } }
            } else {
                List(jobs, selection: $desk.selectedJobID) { job in
                    JobRow(job: job, labels: labels, showStatus: queue != .pending).tag(job.id)
                }
            }
        }
        .navigationTitle(queue.title)
        .navigationSubtitle(queue == .pending || queue == .approved ? "Oldest first" : "")
        .toolbar { Button { Task { await desk.refresh() } } label: { Label("Refresh", systemImage: "arrow.clockwise") } }
    }
}

struct BoardList: View {
    @ObservedObject var desk: DeskModel
    @ObservedObject var board: BoardModel

    var body: some View {
        VStack(spacing: 0) {
            BoardFilters(board: board).padding(10)
            if let error = board.error, board.jobs.isEmpty {
                StateMessage("Couldn't load the board", detail: error, systemImage: "wifi.slash") { Task { await board.reload() } }
            } else if board.jobs.isEmpty && !board.loading {
                StateMessage(board.hasFilters ? "Nothing matches" : "No jobs yet", detail: board.hasFilters ? "Try fewer filters." : "Published jobs appear here.",
                             systemImage: "magnifyingglass")
            } else {
                List(selection: $desk.selectedJobID) {
                    ForEach(board.jobs) { JobRow(job: $0, labels: board.labels).tag($0.id) }
                    if board.nextCursor != nil {
                        Button("Load more") { Task { await board.loadMore() } }.frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .searchable(text: $board.query, prompt: "Title, company or place")
        .onSubmit(of: .search) { Task { await board.reload() } }
        .navigationTitle("The board")
        .navigationSubtitle("Newest first")
    }
}

struct SignInPanel: View {
    @ObservedObject var curator: CuratorModel
    @State private var token = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            JobsleyMark(size: 48)
            Text("The curator's desk").font(Theme.display(26))
            Text("Paste your curator or moderator token to read the review queue. It's kept in your Mac's Keychain.")
                .foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
            SecureField("Token", text: $token).textFieldStyle(.roundedBorder)
            Button(curator.signingIn ? "Checking…" : "Sign in") { Task { if await curator.signIn(token: token) { token = "" } } }
                .buttonStyle(PrimaryButtonStyle()).disabled(curator.signingIn)
            Text("Moderators get a token when the curator approves their application.").font(.caption).foregroundStyle(Theme.muted)
            Spacer()
        }
        .padding(24)
        .navigationTitle("Sign in")
    }
}
