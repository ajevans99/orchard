import Foundation

/// The menu's rows: the active window, then tagged windows, then the rest by app. A search
/// replaces the sections with its matches, best first.
nonisolated struct WindowList: Equatable {
    enum Section: Hashable {
        case active
        case tagged
        case other
    }

    /// Headers and windows share one list, so a window keeps its identity, and slides into place,
    /// when tagging moves it to another section.
    enum Item: Equatable, Identifiable {
        case header(Section, count: Int)
        case window(WindowRecord)

        enum ID: Hashable {
            case header(Section)
            case window(WindowRecord.ID)
        }

        var id: ID {
            switch self {
            case .header(let section, _): .header(section)
            case .window(let window): .window(window.id)
            }
        }
    }

    let items: [Item]
    let windows: [WindowRecord]
    let isSearch: Bool

    init(_ windows: [WindowRecord], activeWindowID: String?, query: String = "") {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        isSearch = !words.isEmpty
        guard !isSearch else {
            self.windows = Self.matches(for: words, in: windows, activeWindowID: activeWindowID)
            items = self.windows.map(Item.window)
            return
        }

        let others = windows.filter { $0.id != activeWindowID }
        let sections: [(section: Section, windows: [WindowRecord])] = [
            (.active, windows.filter { $0.id == activeWindowID }),
            (.tagged, others.filter(\.isTagged).sorted(using: Self.titleOrder)),
            (.other, others.filter { !$0.isTagged }.sorted(using: Self.appOrder)),
        ]
        self.windows = sections.flatMap { $0.windows }
        items = sections.flatMap { section, windows -> [Item] in
            guard !windows.isEmpty else { return [] }
            return [.header(section, count: windows.count)] + windows.map(Item.window)
        }
    }

    /// The header directly above a window, which should stay in view with it.
    func header(above windowID: WindowRecord.ID) -> Item.ID? {
        guard let index = items.firstIndex(where: { $0.id == .window(windowID) }), index > 0,
              case .header = items[index - 1] else { return nil }
        return items[index - 1].id
    }

    // The window ID breaks ties, so windows with the same title don't trade places on a refresh.
    private static var titleOrder: [KeyPathComparator<WindowRecord>] {
        [
            KeyPathComparator(\.displayTitle, comparator: .localizedStandard),
            KeyPathComparator(\.appName, comparator: .localizedStandard),
            KeyPathComparator(\.id),
        ]
    }

    private static var appOrder: [KeyPathComparator<WindowRecord>] {
        [
            KeyPathComparator(\.appName, comparator: .localizedStandard),
            KeyPathComparator(\.displayTitle, comparator: .localizedStandard),
            KeyPathComparator(\.id),
        ]
    }

    /// Windows that contain every word. The active window comes last, because a search is for
    /// getting to another one.
    private static func matches(
        for words: [String],
        in windows: [WindowRecord],
        activeWindowID: String?
    ) -> [WindowRecord] {
        var ranked: [[WindowRecord]] = [[], [], [], []]
        for window in WindowList(windows, activeWindowID: nil).windows {
            guard let rank = rank(of: window, for: words) else { continue }
            ranked[window.id == activeWindowID ? 3 : rank].append(window)
        }
        return Array(ranked.joined())
    }

    /// 0 if every word starts one in the tag or title, 1 if some only start one in the app's name
    /// or the window's own title, 2 if some match elsewhere, or `nil` if one doesn't match.
    private static func rank(of window: WindowRecord, for words: [String]) -> Int? {
        var rank = 0
        for word in words {
            if window.displayTitle.hasWord(startingWith: word) {
                continue
            } else if window.appName.hasWord(startingWith: word)
                        || window.nativeTitle.hasWord(startingWith: word) {
                rank = max(rank, 1)
            } else if [window.displayTitle, window.appName, window.nativeTitle]
                        .contains(where: { $0.localizedStandardContains(word) }) {
                rank = 2
            } else {
                return nil
            }
        }
        return rank
    }
}

extension WindowRecord {
    nonisolated var isTagged: Bool {
        customTitle != nil || color != nil
    }

    /// The color of the window's tag and outline. Orchard draws a tag that has no color in green.
    nonisolated var tagColor: OrchardColor? {
        isTagged ? color ?? .green : nil
    }

    /// What the title leaves out: the app, and the window's own title once a tag replaces it.
    nonisolated var detail: String? {
        var parts = [appName]
        if nativeTitle != appName { parts.append(nativeTitle) }
        parts.removeAll { $0 == displayTitle }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// How VoiceOver reads the window.
    nonisolated func spokenDescription(isActive: Bool) -> String {
        [
            displayTitle,
            tagColor.map { "\($0.displayName.lowercased()) tag" },
            detail,
            isActive ? "active window" : nil,
        ]
        .compactMap { $0 }
        .joined(separator: ", ")
    }
}

private extension String {
    /// Whether a word in the string starts with `prefix`, ignoring case and accents.
    nonisolated func hasWord(startingWith prefix: String) -> Bool {
        var remaining = startIndex..<endIndex
        while let match = range(
            of: prefix,
            options: [.caseInsensitive, .diacriticInsensitive],
            range: remaining
        ) {
            guard match.lowerBound > startIndex else { return true }
            let previous = self[index(before: match.lowerBound)]
            if !previous.isLetter && !previous.isNumber { return true }
            remaining = index(after: match.lowerBound)..<endIndex
        }
        return false
    }
}
