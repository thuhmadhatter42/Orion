import Foundation

public enum SelectionHost: CaseIterable {
    case proTools, ableton, reaper

    public var bundlePrefix: String {
        switch self {
        case .proTools: return "com.avid.ProTools"
        case .ableton: return "com.ableton.live"
        case .reaper: return "com.cockos.reaper"
        }
    }

    public var namePrefixes: [String] {
        switch self {
        case .proTools: return ["Pro Tools"]
        case .ableton: return ["Ableton Live", "Live"]
        case .reaper: return ["REAPER"]
        }
    }

    public static func of(bundleID: String, name: String) -> SelectionHost? {
        let b = bundleID.lowercased()
        return allCases.first { b.hasPrefix($0.bundlePrefix.lowercased()) }
            ?? allCases.first { $0.namePrefixes.contains { name == $0 || name.hasPrefix($0 + " ") } }
    }

    public static func refusal(_ host: String) -> String { "\(host.isEmpty ? "This host" : host) can't give Beat Key its selection." }
}
