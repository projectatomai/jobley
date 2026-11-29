import SwiftUI
import JobleyKit

/// The house Standard Settings set: rating, the reminder card, share, feedback, more free apps from
/// Project ATOM and free support through the feedback form. Jobley is free: no tips, no purchases.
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
                JobleyMark(size: 44)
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
                        row("Share Jobley", "Help someone find a good job", "square.and.arrow.up", .share)
                    }
                    .simultaneousGesture(TapGesture().onEnded { model.record(.share) })
                    .accessibilityIdentifier("supportShare")
                    action("Send Feedback", "Tell us what to fix or add", "bubble.left.and.bubble.right", .feedback, Engagement.Links.feedback)
                    action("Rate Jobley", "Share your experience", "star", .rate, Engagement.Links.feedback)
                    action("More Free Apps from Project ATOM", "Every one is a Project ATOM project", "square.grid.2x2", .apps, Engagement.Links.apps)
                }
                .buttonStyle(.plain)
            }
            .scrollBounceBehavior(.basedOnSize)
            Text("Jobley is free. Sharing it, rating it and sending feedback help the most.")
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
            ShareLink(item: Engagement.Links.website) { label("Share Jobley", "square.and.arrow.up") }
                .simultaneousGesture(TapGesture().onEnded { model.record(.share) })
            Button { visit(.feedback, Engagement.Links.feedback) } label: { label("Send Feedback", "bubble.left.and.bubble.right") }
            Button { visit(.apps, Engagement.Links.apps) } label: { label("More Free Apps from Project ATOM", "square.grid.2x2") }
            Button { openURL(Engagement.Links.feedback) } label: { label("Technical Support", "questionmark.bubble", detail: "We read every note") }
                .accessibilityIdentifier("settingsSupport")
            Button { showingCard = true } label: { label("More Information & Support", "info.circle") }
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showingCard) {
            SupportCard(model: model) { showingCard = false }
                #if os(macOS)
                .frame(width: 520, height: 500)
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
        Text("A Project ATOM project. Jobley is free and open source, public domain (Unlicense). Sharing it, rating it and sending feedback help the most.")
            .font(.footnote).foregroundStyle(Theme.muted)
    }
}

/// The shared "A Project ATOM project" brand pill: black capsule, the atom icon (AtomIcon in each
/// app's asset catalog), white semibold label.
public struct AtomProductPill: View {
    public init() {}
    public var body: some View {
        Link(destination: URL(string: "https://jobley.ai/volunteer/")!) {
            HStack(spacing: 9) {
                Image("AtomIcon")
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1))
                    .accessibilityHidden(true)
                Text("Help build Project ATOM")
                    .font(.system(size: 13.5, weight: .semibold))
                    .lineLimit(1)
                Image(systemName: "arrow.up.right")
                    .font(.caption.weight(.medium))
                    .accessibilityHidden(true)
            }
            .fixedSize()
            .padding(.leading, 10)
            .padding(.trailing, 16)
            .padding(.vertical, 9)
            .foregroundStyle(.white)
            .background(Color(red: 11 / 255, green: 14 / 255, blue: 22 / 255), in: Capsule())
            .overlay { Capsule().strokeBorder(Color(red: 29 / 255, green: 34 / 255, blue: 48 / 255)) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("settings.atomProduct")
        #if os(macOS)
        .help("Explore Project ATOM volunteer work")
        #endif
    }
}
