import Foundation

/// What counts as a good job (PRD section 4, the same list as jobley.ai/help/#rules). A person
/// reads every post against it and ticks each rule by hand; nothing here checks a post automatically.
public enum HouseRules {
    public struct Rule: Identifiable, Hashable, Sendable {
        public let title: String
        public let detail: String
        public var id: String { title }
    }

    public static let all: [Rule] = [
        Rule(title: "A real company, named.", detail: "We can find it: a working website or a public record. A recruiter posting for someone else names who the job is with."),
        Rule(title: "Fair pay, shown.", detail: "\(payRule) We show a lowest and a highest figure, and whether it is by the year, month, week, day or hour. “Competitive” is not a number."),
        Rule(title: "Honest, paid work.", detail: "No commission-only roles, no multi-level marketing, no unpaid trials, no “pay to apply” and no fees for training, kits or equipment."),
        Rule(title: "A clear description.", detail: "It says what you would do, who you would work with, where and when. Not a list of buzzwords."),
        Rule(title: "One job per post.", detail: "A real opening that exists today, not a talent pool, an advertisement or a course."),
        Rule(title: "Legal and fair.", detail: "Nothing that asks for a photo, age, religion or anything else it is not fair or lawful to ask, and nothing that asks for bank or ID details up front."),
        Rule(title: "Reachable.", detail: "A real person’s name and email with the post, so we can introduce candidates. We keep those private.")
    ]

    /// The pay floor, in step with MIN_HOURLY_USD and PAY_FLOOR in jobley-site's src/config.js. The server
    /// enforces it; the apps only warn early with the same message. A full-time year is 2,080 hours.
    public static let minHourlyUSD = 100
    public static let hoursAYear = 2080
    static let periodsAYear: [String: Int] = ["hour": 2080, "day": 260, "week": 52, "month": 12, "year": 1]
    public static var payFloorShort: String { "$\(minHourlyUSD) an hour or more, or $\((minHourlyUSD * hoursAYear).formatted()) a year full time" }
    public static var payRule: String {
        "At least $\(minHourlyUSD) an hour, or $\((minHourlyUSD * hoursAYear).formatted()) a year full time, or the same in local currency. By the hour or salaried, full or part time, with or without benefits."
    }
    public static var payFloorMessage: String {
        "Pay must be at least $\(minHourlyUSD) an hour, or $\((minHourlyUSD * hoursAYear).formatted()) a year full time."
    }
    /// True when a USD job's lowest pay is under the floor. Other currencies are judged by the person reviewing.
    public static func belowPayFloor(min: Int?, period: String, currency: String) -> Bool {
        guard let min, currency.uppercased() == "USD", let perYear = periodsAYear[period] else { return false }
        return min * perYear < minHourlyUSD * hoursAYear
    }

    /// The promise every place that takes a post makes. Only a person's token can publish a job.
    public static let guarantee = "Every job you post is reviewed by a real person before it goes live. No AI decides."

    public static let neverPublished = "Never published: scams, adult services, anything unlawful, or a copy of another company's listing without their say."

    public static var text: String {
        guarantee + "\n\n" + all.enumerated().map { "\($0.offset + 1). \($0.element.title) \($0.element.detail)" }.joined(separator: "\n") + "\n\n" + neverPublished
    }
}
