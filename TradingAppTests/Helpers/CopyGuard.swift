import Foundation
import XCTest

/// Flags advice, promises and performance claims in user-facing copy.
///
/// Text is normalized first (lowercased, curly apostrophes straightened, hyphens and runs of
/// whitespace collapsed to one space), so "Risk-free", "risk  free" and "risk\nfree" all match.
/// Stems catch every form where any form is a claim ("guaranteed", "outperforms"); exact words
/// stay exact where a stem would misfire ("best" vs. "bestow", "safe" vs. "safety").
enum CopyGuard {

    /// Regular expressions over normalized text, each wrapped in word boundaries.
    static let bannedPatterns = [
        "you should\\w*",
        "recommend\\w*",
        "guarantee\\w*",
        "safe(ly|r|st)?",
        "risk free",
        "best",
        "will rise",
        "will fall",
        "profit\\w*",
        "returns",
        "outperform\\w*",
        // Competitive framing: comparisons describe, they never say who came out on top.
        "beat\\w*",
        "win(s|ning|ners?)?",
        "lose to",
        "losing to",
        "ahead of",
        "behind",
        "can't lose",
        "sure thing",
        "largest",
        "biggest",
        "leading",
        "recently",
        "this year"
    ]

    /// Onboarding's own extras, matched anywhere so "earned", "unprofitable" and "unsafe
    /// investment" are caught as the screen's older substring checks did.
    static let onboardingExtras = ["earn", "profit", "safe investment"]

    static func normalize(_ text: String) -> String {
        var result = text.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{2018}", with: "'")
        result = result.replacingOccurrences(of: "[-\u{2010}\u{2011}\u{2013}\u{2014}]", with: " ", options: .regularExpression)
        result = result.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return result.trimmingCharacters(in: .whitespaces)
    }

    /// The banned patterns found in `text`, in list order, then any of a screen's own `extraPhrases`
    /// it contains. Empty means the copy is clean.
    ///
    /// Extra phrases match anywhere in the normalized text, word boundaries or not, so a screen's
    /// older substring checks keep their reach ("earn" still catches "earned"). `allowing` drops
    /// a core pattern for copy where the word is plain description, never a claim. Each allowed
    /// entry must name a core pattern exactly, so a typo can't silently allow nothing.
    static func violations(
        in text: String,
        alsoBanning extraPhrases: [String] = [],
        allowing allowed: Set<String> = [],
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> [String] {
        for entry in allowed.subtracting(bannedPatterns).sorted() {
            XCTFail("CopyGuard can't allow \"\(entry)\": it isn't a core pattern", file: file, line: line)
        }
        let normalized = normalize(text)
        let core = bannedPatterns.filter { pattern in
            !allowed.contains(pattern)
                && normalized.range(of: "\\b(\(pattern))\\b", options: .regularExpression) != nil
        }
        return core + extraPhrases.filter { normalized.contains(normalize($0)) }
    }
}
