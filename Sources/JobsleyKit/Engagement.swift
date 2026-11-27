import Foundation

/// The house Standard Settings rules (app-factory standard-settings.md), the same on Mac and iPhone:
/// - successful core actions are counted (a decision on a post, a saved job, a "Put me forward");
/// - App Store builds ask for a rating once, after five, only in production App Store installs;
/// - the direct-download Mac app shows the reminder card after five, only while idle, then at most
///   once every seven days, until every one of its actions is checked or the person picks
///   "Don't show again". "Later" hides it until the next interval.
/// Jobsley is free: no tips, no purchases, no paid support.
public struct Engagement {
    public enum Action: String, CaseIterable, Identifiable, Sendable {
        case share, feedback, rate, newsletter, lab, apps
        public var id: Self { self }
    }

    /// Each prompt the app shows by itself has its own "Don't show again".
    public enum Prompt: String, Sendable { case reminder }

    public static let milestone = 5
    public static let interval: TimeInterval = 7 * 24 * 60 * 60

    public static let countKey = "jobsley.engagement.count"
    public static let clickedKey = "jobsley.engagement.clicked"
    public static let presentedKey = "jobsley.prompt.reminder.presentedAt"
    public static let reviewRequestedKey = "jobsley.engagement.reviewRequested"
    public static func neverShowKey(_ prompt: Prompt) -> String { "jobsley.prompt.\(prompt.rawValue).neverShow" }

    public enum Links {
        public static let website = URL(string: "https://jobsley.ai/")!
        public static let feedback = URL(string: "https://protomota.com/apps?app=jobsley#feedback")!
        public static let newsletter = URL(string: "https://newsletter.protomota.com")!
        public static let lab = URL(string: "https://lab.protomota.com")!
        public static let apps = URL(string: "https://protomota.com/apps")!
        /// Support is our Discord only, and it is free.
        public static let discord = URL(string: "https://discord.gg/FMfeU8cypS")!
        public static let source = URL(string: "https://github.com/protomota/jobsley")!
    }

    public let defaults: UserDefaults
    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public var coreActions: Int { defaults.integer(forKey: Self.countKey) }
    public func recordCoreAction() { defaults.set(coreActions + 1, forKey: Self.countKey) }

    public var clicked: Set<Action> {
        Set((defaults.stringArray(forKey: Self.clickedKey) ?? []).compactMap(Action.init(rawValue:)))
    }
    public var allClicked: Bool { clicked.count == Action.allCases.count }

    /// Records a clicked action. Returns true when that was the last unchecked one.
    @discardableResult
    public func record(_ action: Action) -> Bool {
        var all = clicked
        all.insert(action)
        defaults.set(all.map(\.rawValue).sorted(), forKey: Self.clickedKey)
        return all.count == Action.allCases.count
    }

    public func isNeverShown(_ prompt: Prompt) -> Bool { defaults.bool(forKey: Self.neverShowKey(prompt)) }

    /// "Don't show again": this prompt never comes back by itself (Settings still opens the card).
    public func neverShow(_ prompt: Prompt) { defaults.set(true, forKey: Self.neverShowKey(prompt)) }

    /// "Later": hide it for now; it may come back after the interval.
    public func later(now: Date = .now) { defaults.set(now.timeIntervalSince1970, forKey: Self.presentedKey) }

    public func isReminderDue(now: Date = .now) -> Bool {
        guard coreActions >= Self.milestone, !allClicked, !isNeverShown(.reminder) else { return false }
        let last = defaults.double(forKey: Self.presentedKey)
        return last == 0 || now.timeIntervalSince1970 - last >= Self.interval
    }

    /// Whether the Mac card should show now. Showing it starts the next seven-day wait.
    public func claimReminder(now: Date = .now) -> Bool {
        guard isReminderDue(now: now) else { return false }
        defaults.set(now.timeIntervalSince1970, forKey: Self.presentedKey)
        return true
    }

    /// App Store builds: ask for a rating once, after the milestone, in production installs only.
    public func claimReview(isProductionAppStore: Bool) -> Bool {
        guard isProductionAppStore, coreActions >= Self.milestone, !defaults.bool(forKey: Self.reviewRequestedKey),
              !clicked.contains(.rate) else { return false }
        defaults.set(true, forKey: Self.reviewRequestedKey)
        return true
    }
}
