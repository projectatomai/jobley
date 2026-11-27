import SwiftUI
import JobsleyKit

/// The public board: search, filters and "load more", exactly as jobsley.ai/jobs/ shows it.
@MainActor
public final class BoardModel: ObservableObject {
    @Published public var query = ""
    @Published public var workplace = ""
    @Published public var type = ""
    @Published public var category = ""
    @Published public private(set) var jobs: [Job] = []
    @Published public private(set) var nextCursor: String?
    @Published public private(set) var loading = false
    @Published public private(set) var error: String?
    @Published public private(set) var labels = Labels()

    public private(set) var api: APIClient

    public init(api: APIClient) { self.api = api }

    public var hasFilters: Bool { !query.isEmpty || !workplace.isEmpty || !type.isEmpty || !category.isEmpty }

    public func loadMeta() async {
        if let meta = try? await api.meta() { labels = Labels(meta) }
    }

    public func reload() async {
        loading = true; error = nil
        defer { loading = false }
        do {
            let page = try await api.jobs(query: query, workplace: workplace, type: type, category: category)
            jobs = page.jobs; nextCursor = page.nextCursor
        } catch {
            self.error = error.localizedDescription
        }
    }

    public func loadMore() async {
        guard let cursor = nextCursor, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let page = try await api.jobs(query: query, workplace: workplace, type: type, category: category, cursor: cursor)
            jobs += page.jobs; nextCursor = page.nextCursor
        } catch {
            self.error = error.localizedDescription
        }
    }

    public func clearFilters() { query = ""; workplace = ""; type = ""; category = "" }
}

/// Jobs saved on this device (iPhone). Kept as the job itself so the list works offline.
@MainActor
public final class SavedJobs: ObservableObject {
    static let key = "jobsley.savedJobs"
    @Published public private(set) var jobs: [Job]
    let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        jobs = (defaults.data(forKey: Self.key)).flatMap { try? JSONDecoder().decode([Job].self, from: $0) } ?? []
    }

    public func contains(_ job: Job) -> Bool { jobs.contains { $0.id == job.id } }

    public func toggle(_ job: Job) {
        if contains(job) { jobs.removeAll { $0.id == job.id } }
        else { jobs.insert(job, at: 0); EngagementModel.shared.recordCoreAction() }
        defaults.set(try? JSONEncoder().encode(jobs), forKey: Self.key)
    }
}

/// The review queue and everything a curator or moderator does, for both apps.
/// People decide here. Lists are oldest first and are never sorted by anything but time.
@MainActor
public final class CuratorModel: ObservableObject {
    public enum Queue: String, CaseIterable, Identifiable, Sendable {
        case pending, approved, published, rejected, unpublished
        public var id: Self { self }
        public var title: String {
            switch self {
            case .pending: "Review queue"
            case .approved: "Approved"
            case .published: "Published"
            case .rejected: "Sent back"
            case .unpublished: "Unpublished"
            }
        }
        public var systemImage: String {
            switch self {
            case .pending: "tray.full"
            case .approved: "checkmark.circle"
            case .published: "megaphone"
            case .rejected: "arrow.uturn.backward.circle"
            case .unpublished: "eye.slash"
            }
        }
    }

    @Published public private(set) var me: Me?
    @Published public private(set) var stats: Stats?
    @Published public private(set) var lists: [Queue: [Job]] = [:]
    @Published public private(set) var item: JobReviewItem?
    @Published public var error: String?
    @Published public private(set) var busy = false
    @Published public private(set) var signingIn = false

    public private(set) var api: APIClient
    let saveToken: (String?) throws -> Void

    public init(api: APIClient, saveToken: @escaping (String?) throws -> Void = { token in
        if let token { try TokenStore.save(token) } else { TokenStore.remove() }
    }) {
        self.api = api
        self.saveToken = saveToken
    }

    public var isSignedIn: Bool { me != nil }
    public var canSeeCandidates: Bool { me?.isCurator == true || me?.canSeeCandidates == true }
    public func jobs(_ queue: Queue) -> [Job] { lists[queue] ?? [] }

    /// Checks the saved token. Called at launch.
    public func start() async {
        guard api.hasToken else { return }
        do { me = try await api.me(); await refreshAll() }
        catch let error as APIError where error.code == "unauthorized" { me = nil; self.error = "That token no longer works. Paste a new one in Settings." }
        catch { self.error = error.localizedDescription }
    }

    public func signIn(token: String) async -> Bool {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { error = "Paste your token first."; return false }
        signingIn = true
        defer { signingIn = false }
        let candidate = api.withToken(trimmed)
        do {
            let who = try await candidate.me()
            try saveToken(trimmed)
            api = candidate; me = who; error = nil
            await refreshAll()
            return true
        } catch {
            self.error = (error as? APIError)?.code == "unauthorized" ? "That token didn't work. Check it and try again." : error.localizedDescription
            return false
        }
    }

    public func signOut() {
        try? saveToken(nil)
        api = api.withToken(nil); me = nil; stats = nil; lists = [:]; item = nil
    }

    public func refreshAll() async {
        await refreshStats()
        for queue in Queue.allCases { await load(queue) }
    }

    public func refreshStats() async {
        do { stats = try await api.stats() } catch { report(error) }
    }

    public func load(_ queue: Queue) async {
        do { lists[queue] = try await api.adminJobs(status: queue.rawValue) } catch { report(error) }
    }

    public func open(_ id: String?) async {
        guard let id else { item = nil; return }
        if item?.job.id != id { item = nil }
        do { item = try await api.reviewItem(id) } catch { report(error) }
    }

    // MARK: Decisions (people only)

    /// The normal one-step Publish: approve and publish.
    public func publishNow(_ job: Job) async -> Bool {
        await decide(job) { try await self.api.approve(job: job.id, publish: true) }
    }
    public func approveOnly(_ job: Job) async -> Bool {
        await decide(job) { try await self.api.approve(job: job.id, publish: false) }
    }
    public func publish(_ job: Job) async -> Bool {
        await decide(job) { try await self.api.publish(job: job.id) }
    }
    public func sendBack(_ job: Job, reason: String) async -> Bool {
        await decide(job) { try await self.api.reject(job: job.id, reason: reason) }
    }
    public func unpublish(_ job: Job, reason: String) async -> Bool {
        await decide(job) { try await self.api.unpublish(job: job.id, reason: reason) }
    }

    public func save(_ job: Job, edit: JobEdit) async -> Bool {
        let changes = edit.changes(from: job)
        guard !changes.isEmpty else { return true }
        return await decide(job, countsAsCore: false) { try await self.api.edit(job: job.id, changes: changes) }
    }

    public func addNote(_ job: Job, note: String) async -> Bool {
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }
        busy = true
        defer { busy = false }
        do {
            try await api.addNote(job: job.id, note: text)
            await open(job.id)
            return true
        } catch { report(error); return false }
    }

    private func decide(_ job: Job, countsAsCore: Bool = true, _ work: @escaping () async throws -> Job) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            _ = try await work()
            if countsAsCore { EngagementModel.shared.recordCoreAction() }
            await refreshAll()
            await open(job.id)
            return true
        } catch { report(error); return false }
    }

    func report(_ error: Error) {
        self.error = error.localizedDescription
    }
}

/// Candidates and introductions (the curator, or moderators the curator switched on).
@MainActor
public final class CandidatesModel: ObservableObject {
    public enum Scope: Hashable, Sendable { case everyone, anyJob, job(String) }

    @Published public var scope: Scope = .everyone
    @Published public var status = ""
    @Published public private(set) var candidates: [Candidate] = []
    @Published public private(set) var detail: CandidateDetail?
    @Published public var error: String?

    let api: () -> APIClient
    public init(api: @escaping () -> APIClient) { self.api = api }

    public func reload() async {
        let jobID: String? = switch scope { case .everyone: nil; case .anyJob: "none"; case .job(let id): id }
        do { candidates = try await api().candidates(jobID: jobID, status: status.isEmpty ? nil : status) }
        catch { self.error = error.localizedDescription }
    }

    public func open(_ id: String?) async {
        guard let id else { detail = nil; return }
        do { detail = try await api().candidate(id) } catch { self.error = error.localizedDescription }
    }

    public func setStatus(_ candidate: Candidate, _ status: String) async {
        do { _ = try await api().setStatus(candidate: candidate.id, status: status); await reload(); await open(candidate.id) }
        catch { self.error = error.localizedDescription }
    }

    /// Records an introduction a person made (the email itself goes from their own mail app).
    public func introduce(_ candidate: Candidate, jobID: String, note: String) async -> Bool {
        do {
            _ = try await api().introduce(candidate: candidate.id, jobID: jobID, note: note)
            EngagementModel.shared.recordCoreAction()
            await reload(); await open(candidate.id)
            return true
        } catch { self.error = error.localizedDescription; return false }
    }
}

/// Moderator applications and moderators (curator only).
@MainActor
public final class ModeratorsModel: ObservableObject {
    @Published public private(set) var applications: [ModeratorApplication] = []
    @Published public private(set) var moderators: [Moderator] = []
    /// Shown once, right after approving, with a Copy button.
    @Published public var newToken: NewModerator?
    @Published public var error: String?

    let api: () -> APIClient
    public init(api: @escaping () -> APIClient) { self.api = api }

    public func reload() async {
        do {
            applications = try await api().moderatorApplications()
            moderators = try await api().moderators()
        } catch { self.error = error.localizedDescription }
    }

    public func approve(_ application: ModeratorApplication, canSeeCandidates: Bool) async {
        do { newToken = try await api().approve(application: application.id, canSeeCandidates: canSeeCandidates); await reload() }
        catch { self.error = error.localizedDescription }
    }

    public func decline(_ application: ModeratorApplication) async {
        do { try await api().decline(application: application.id); await reload() } catch { self.error = error.localizedDescription }
    }

    public func setAccess(_ moderator: Moderator, _ value: Bool) async {
        do { try await api().setAccess(moderator: moderator.id, canSeeCandidates: value); await reload() }
        catch { self.error = error.localizedDescription }
    }

    public func revoke(_ moderator: Moderator) async {
        do { try await api().revoke(moderator: moderator.id); await reload() } catch { self.error = error.localizedDescription }
    }
}
