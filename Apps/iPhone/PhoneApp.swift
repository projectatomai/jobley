import SwiftUI
import StoreKit
import JobsleyKit
import JobsleyUI

@main
struct JobsleyPhoneApp: App {
    @StateObject private var app = PhoneModel()

    var body: some Scene {
        WindowGroup {
            PhoneRoot(app: app, curator: app.curator, board: app.board)
                .tint(Theme.accent)
        }
    }
}

/// Everyone gets the board, saved jobs, "Put me forward" and "Post a job". Curators and moderators
/// paste their token in Settings to get the Review tab: the same queue as the Mac desk.
@MainActor
final class PhoneModel: ObservableObject {
    enum Tab: String { case jobs, saved, post, review, settings }

    let board: BoardModel
    let curator: CuratorModel
    let saved = SavedJobs()
    @Published var tab: Tab = .jobs

    init() {
        board = BoardModel(api: APIClient(client: .iphone))
        curator = CuratorModel(api: APIClient(client: .iphone, token: TokenStore.load()))
        #if DEBUG
        if let start = ProcessInfo.processInfo.environment["JOBSLEY_TAB"], let tab = Tab(rawValue: start) { self.tab = tab }
        #endif
    }
}

struct PhoneRoot: View {
    @ObservedObject var app: PhoneModel
    @ObservedObject var curator: CuratorModel
    @ObservedObject var board: BoardModel
    @Environment(\.requestReview) private var requestReview

    var body: some View {
        TabView(selection: $app.tab) {
            Tab("Jobs", systemImage: "list.bullet.rectangle", value: PhoneModel.Tab.jobs) {
                NavigationStack { BoardScreen(board: board, saved: app.saved) }
            }
            Tab("Saved", systemImage: "bookmark", value: PhoneModel.Tab.saved) {
                NavigationStack { SavedScreen(board: board, saved: app.saved) }
            }
            Tab("Post", systemImage: "square.and.pencil", value: PhoneModel.Tab.post) {
                NavigationStack { PostJobForm(api: board.api) { app.tab = .jobs }.navigationTitle("Post a job") }
            }
            if curator.isSignedIn {
                Tab("Review", systemImage: "tray.full", value: PhoneModel.Tab.review) {
                    NavigationStack { ReviewScreen(curator: curator, labels: board.labels) }
                }
                .badge(curator.stats?.jobs(.pending) ?? 0)
            }
            Tab("Settings", systemImage: "gearshape", value: PhoneModel.Tab.settings) {
                NavigationStack { PhoneSettings(curator: curator) }
            }
        }
        .task {
            await board.loadMeta()
            await board.reload()
            await curator.start()
        }
        .task(id: EngagementModel.shared.rules.coreActions) {
            // App Store builds ask for a rating once, after five core actions, two seconds after idle.
            try? await Task.sleep(for: .seconds(2))
            let production: Bool = await {
                guard case .verified(let transaction) = try? await AppTransaction.shared else { return false }
                return transaction.environment == .production
            }()
            if EngagementModel.shared.rules.claimReview(isProductionAppStore: production) { requestReview() }
        }
    }
}

struct BoardScreen: View {
    @ObservedObject var board: BoardModel
    @ObservedObject var saved: SavedJobs

    var body: some View {
        List {
            Section {
                ScrollView(.horizontal, showsIndicators: false) { BoardFilters(board: board) }
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                    .listRowBackground(Color.clear)
            }
            if let error = board.error, board.jobs.isEmpty {
                StateMessage("Couldn't load the board", detail: error, systemImage: "wifi.slash") { Task { await board.reload() } }
                    .listRowBackground(Color.clear)
            } else if board.jobs.isEmpty && !board.loading {
                StateMessage(board.hasFilters ? "Nothing matches" : "No jobs yet",
                             detail: board.hasFilters ? "Try fewer filters." : "Every job here is read by a person first. Check back soon.",
                             systemImage: "magnifyingglass")
                    .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(board.jobs) { job in
                        NavigationLink(value: job) { JobRow(job: job, labels: board.labels, saved: saved.contains(job)) }
                    }
                    if board.nextCursor != nil {
                        Button("Load more") { Task { await board.loadMore() } }.frame(maxWidth: .infinity)
                    }
                } header: {
                    Text("\(board.jobs.count) on the board · newest first").font(Theme.mono(11))
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Good jobs")
        .searchable(text: $board.query, prompt: "Title, company or place")
        .onSubmit(of: .search) { Task { await board.reload() } }
        .onChange(of: board.query) { if board.query.isEmpty { Task { await board.reload() } } }
        .refreshable { await board.reload() }
        .navigationDestination(for: Job.self) { JobScreen(job: $0, board: board, saved: saved) }
        .overlay { if board.loading && board.jobs.isEmpty { ProgressView() } }
        #if DEBUG
        .task {
            // Screenshot hooks: open the first job, or its "Put me forward" form.
            guard let mode = ProcessInfo.processInfo.environment["JOBSLEY_OPEN"] else { return }
            while board.jobs.isEmpty { try? await Task.sleep(for: .milliseconds(200)) }
            DebugOpen.shared.mode = mode
            debugJob = board.jobs.first
        }
        .navigationDestination(item: $debugJob) { JobScreen(job: $0, board: board, saved: saved) }
        #endif
    }

    #if DEBUG
    @State private var debugJob: Job?
    #endif
}

#if DEBUG
@MainActor
final class DebugOpen {
    static let shared = DebugOpen()
    var mode = ""
}
#endif

struct JobScreen: View {
    let job: Job
    @ObservedObject var board: BoardModel
    @ObservedObject var saved: SavedJobs
    @State private var puttingForward = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                JobBody(job: job, labels: board.labels)
            }
            .padding(20)
        }
        .background(Theme.background)
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 12) {
                Button { saved.toggle(job) } label: {
                    Label(saved.contains(job) ? "Saved" : "Save", systemImage: saved.contains(job) ? "bookmark.fill" : "bookmark")
                }
                .buttonStyle(SecondaryButtonStyle())
                Button { puttingForward = true } label: { Text("Put me forward").frame(maxWidth: .infinity) }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("putMeForward")
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            .background(.bar)
        }
        .toolbar { ShareLink(item: URL(string: job.url) ?? Engagement.Links.website) }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $puttingForward) {
            NavigationStack {
                PutMeForwardForm(api: board.api, job: job) { puttingForward = false }
                    .navigationTitle("Put me forward")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { puttingForward = false } } }
            }
        }
        #if DEBUG
        .onAppear { if DebugOpen.shared.mode == "forward" { DebugOpen.shared.mode = ""; puttingForward = true } }
        #endif
    }
}

struct SavedScreen: View {
    @ObservedObject var board: BoardModel
    @ObservedObject var saved: SavedJobs
    @State private var askingAnyJob = false

    var body: some View {
        List {
            if saved.jobs.isEmpty {
                StateMessage("Nothing saved", detail: "Tap Save on a job to keep it here, on this iPhone.", systemImage: "bookmark")
                    .listRowBackground(Color.clear)
            }
            ForEach(saved.jobs) { job in
                NavigationLink(value: job) { JobRow(job: job, labels: board.labels, saved: true) }
            }
            Section {
                Button { askingAnyJob = true } label: { Label("Put me forward for a kind of job", systemImage: "person.crop.circle.badge.plus") }
            } footer: {
                Text("Tell us what you're looking for. When a good job fits, a person introduces you.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Saved")
        .navigationDestination(for: Job.self) { JobScreen(job: $0, board: board, saved: saved) }
        .sheet(isPresented: $askingAnyJob) {
            NavigationStack {
                PutMeForwardForm(api: board.api, job: nil) { askingAnyJob = false }
                    .navigationTitle("Put me forward")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { askingAnyJob = false } } }
            }
        }
    }
}

/// The same review queue as the Mac desk, to decide on the go.
struct ReviewScreen: View {
    @ObservedObject var curator: CuratorModel
    let labels: Labels
    @State private var queue: CuratorModel.Queue = .pending

    var body: some View {
        List {
            Picker("Queue", selection: $queue) {
                Text("Waiting").tag(CuratorModel.Queue.pending)
                Text("Approved").tag(CuratorModel.Queue.approved)
                Text("Published").tag(CuratorModel.Queue.published)
                Text("Sent back").tag(CuratorModel.Queue.rejected)
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            let jobs = curator.jobs(queue)
            if jobs.isEmpty {
                StateMessage("Nothing here", detail: queue == .pending ? "Every post has been read." : "Posts move here as people decide.", systemImage: queue.systemImage)
                    .listRowBackground(Color.clear)
            }
            Section {
                ForEach(jobs) { job in
                    NavigationLink(value: job.id) { JobRow(job: job, labels: labels, showStatus: queue != .pending) }
                }
            } footer: {
                if queue == .pending && !jobs.isEmpty { Text("Oldest first. A person reads every one.") }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Review")
        .refreshable { await curator.refreshAll() }
        .navigationDestination(for: String.self) { id in ReviewItemScreen(curator: curator, id: id, labels: labels) }
        #if DEBUG
        .task {
            guard ProcessInfo.processInfo.environment["JOBSLEY_OPEN"] == "review" else { return }
            while curator.jobs(.pending).isEmpty { try? await Task.sleep(for: .milliseconds(200)) }
            reviewDebugID = curator.jobs(.pending).first?.id
        }
        .navigationDestination(item: $reviewDebugID) { id in ReviewItemScreen(curator: curator, id: id, labels: labels) }
        #endif
    }

    #if DEBUG
    @State private var reviewDebugID: String?
    #endif
}

struct ReviewItemScreen: View {
    @ObservedObject var curator: CuratorModel
    let id: String
    let labels: Labels

    var body: some View {
        Group {
            if let item = curator.item, item.job.id == id {
                ReviewDetail(model: curator, item: item, labels: labels, allowsEdit: false)
            } else {
                ProgressView()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task { await curator.open(id) }
    }
}
