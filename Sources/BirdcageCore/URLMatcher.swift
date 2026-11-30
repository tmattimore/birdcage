import Foundation

public enum URLMatcher {
    public static let blockedRootDomains: [String] = [
        "x.com",
        "twitter.com",
    ]

    public static let allowedHosts: Set<String> = [
        "api.x.com",
        "api.twitter.com",
    ]

    public static func isBlockedURL(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host?.lowercased()
        else {
            return false
        }
        return isBlockedHost(host)
    }

    public static func isBlockedHost(_ rawHost: String) -> Bool {
        let host = rawHost
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard !host.isEmpty else { return false }
        if allowedHosts.contains(host) {
            return false
        }
        for root in blockedRootDomains {
            if host == root || host.hasSuffix("." + root) {
                return true
            }
        }
        return false
    }
}
