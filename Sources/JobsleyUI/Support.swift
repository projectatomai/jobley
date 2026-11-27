import SwiftUI
import JobsleyKit

/// The house Standard Settings set: rating, the reminder card, share, feedback, newsletter, Join the
/// Lab, more free apps and free support in our Discord. Jobsley is free: no tips, no purchases.
@MainActor
public final class EngagementModel: ObservableObject {
    public static let shared = EngagementModel()
    public let rules: Engagement
    @Published public private(set) var clicked: Set<Engagement.Action>

    public init(rules: Engagement = Engagement()) {
        self.rules = rules
        clicked = rules.clicked
    }

    public func record(_ action: Engagement.Action) {
        rules.record(action)
        clicked = rules.clicked
    }

    public func recordCoreAction() { rules.recordCoreAction(); objectWillChange.send() }
}

public struct SupportCard: View {
    @ObservedObject var model: EngagementModel
    let dismiss: () -> Void
    @Environment(\.openURL) private var openURL

    @MainActor public init(model: EngagementModel = .shared, dismiss: @escaping () -> Void) {
        self.model = model; self.dismiss = dismiss
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                JobsleyMark(size: 44)
                VStack(alignment: .leading, spacing: 4) {
                    Text("FREE AND OPEN SOURCE").font(.caption.weight(.bold)).tracking(1.3).foregroundStyle(Theme.muted)
                    Text("Free software.\nKept going by people.").font(Theme.display(24)).foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.bottom, 18)
            ScrollView {
                VStack(spacing: 8) {
                    ShareLink(item: Engagement.Links.website) {
                        row("Share Jobsley", "Help someone find a good job", "square.and.arrow.up", .share)
                    }
                    .simultaneousGesture(TapGesture().onEnded { model.record(.share) })
                    .accessibilityIdentifier("supportShare")
                    action("Send Feedback", "Tell us what to fix or add", "bubble.left.and.bubble.right", .feedback, Engagement.Links.feedback)
                    action("Rate Jobsley", "Share your experience", "star", .rate, Engagement.Links.feedback)
                    action("Join the Newsletter", "What we're building, once in a while", "envelope", .newsletter, Engagement.Links.newsletter)
                    action("Join the Lab", "Our community on Discord", "person.3", .lab, Engagement.Links.lab)
                    action("More Free Apps by Protomota", "Explore more free apps from our studio", "square.grid.2x2", .apps, Engagement.Links.apps)
                }
                .buttonStyle(.plain)
            }
            .scrollBounceBehavior(.basedOnSize)
            Text("Jobsley is free. Sharing it, rating it and sending feedback help the most.")
                .font(.footnote).foregroundStyle(Theme.muted)
                .padding(.top, 14)
            // "Don't show again" sits far left, small and readable; "Later" is the large pill far right.
            HStack {
                Button("Don't show again") {
                    model.rules.neverShow(.reminder)
                    dismiss()
                }
                .buttonStyle(.plain)
                .font(.subheadline)
                .foregroundStyle(Theme.ink2)
                .accessibilityIdentifier("supportNeverShow")
                Spacer(minLength: 40)
                Button {
                    model.rules.later()
                    dismiss()
                } label: {
                    Text("Later").frame(minWidth: 96)
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("supportLater")
            }
            .padding(.top, 14)
        }
        .padding(26)
        .background(Theme.surface)
    }

    private func action(_ title: String, _ detail: String, _ icon: String, _ kind: Engagement.Action, _ url: URL) -> some View {
        Button {
            model.record(kind)
            openURL(url)
        } label: { row(title, detail, icon, kind) }
        .accessibilityIdentifier("support-\(kind.rawValue)")
    }

    private func row(_ title: String, _ detail: String, _ icon: String, _ kind: Engagement.Action) -> some View {
        let done = model.clicked.contains(kind)
        return HStack(spacing: 14) {
            Image(systemName: icon).font(.title3).foregroundStyle(Theme.accent).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold)).foregroundStyle(Theme.ink)
                Text(detail).font(.caption).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
            Image(systemName: done ? "checkmark.circle.fill" : "arrow.up.right")
                .foregroundStyle(done ? Theme.accent : Theme.muted)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .contentShape(Rectangle())
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line))
        .accessibilityValue(done ? "Clicked" : "")
    }
}

/// The Settings rows, the same on Mac and iPhone.
public struct SupportRows: View {
    @ObservedObject var model: EngagementModel
    @State private var showingCard = false
    @Environment(\.openURL) private var openURL

    @MainActor public init(model: EngagementModel = .shared) { self.model = model }

    public var body: some View {
        Group {
            Button { visit(.rate, Engagement.Links.feedback) } label: { label("Share Your Experience", "star") }
                .accessibilityIdentifier("settingsRate")
            Button { showingCard = true } label: { label("Share or send feedback", "heart") }
                .accessibilityIdentifier("settingsCard")
            ShareLink(item: Engagement.Links.website) { label("Share Jobsley", "square.and.arrow.up") }
                .simultaneousGesture(TapGesture().onEnded { model.record(.share) })
            Button { visit(.feedback, Engagement.Links.feedback) } label: { label("Send Feedback", "bubble.left.and.bubble.right") }
            Button { visit(.newsletter, Engagement.Links.newsletter) } label: { label("Newsletter", "envelope") }
            Button { visit(.lab, Engagement.Links.lab) } label: { label("Join the Lab", "person.3") }
            Button { visit(.apps, Engagement.Links.apps) } label: { label("More Free Apps by Protomota", "square.grid.2x2") }
            Button { openURL(Engagement.Links.discord) } label: { label("Support", "questionmark.bubble", detail: "Free, in our Discord") }
                .accessibilityIdentifier("settingsSupport")
            Button { showingCard = true } label: { label("More Information & Support", "info.circle") }
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showingCard) {
            SupportCard(model: model) { showingCard = false }
                #if os(macOS)
                .frame(width: 520, height: 640)
                #else
                .presentationDetents([.large])
                #endif
        }
    }

    private func visit(_ action: Engagement.Action, _ url: URL) {
        model.record(action)
        openURL(url)
    }

    private func label(_ title: String, _ icon: String, detail: String? = nil) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(Theme.accent).frame(width: 22)
            Text(title).foregroundStyle(Theme.ink)
            Spacer()
            if let detail { Text(detail).font(.caption).foregroundStyle(Theme.muted) }
            Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(Theme.muted)
        }
        .frame(minHeight: 30)
        .contentShape(Rectangle())
    }
}

public struct SupportFooter: View {
    public init() {}
    public var body: some View {
        Text("Jobsley is free and open source (MIT). Sharing it, rating it and sending feedback help the most.")
            .font(.footnote).foregroundStyle(Theme.muted)
    }
}
