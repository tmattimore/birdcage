import Foundation

public enum HostsFileEditor {
    public static let startMarker = "# >>> BIRDCAGE-START >>>"
    public static let endMarker = "# <<< BIRDCAGE-END <<<"

    public static let blockedHosts: [String] = [
        "x.com",
        "www.x.com",
        "mobile.x.com",
        "pro.x.com",
        "tweetdeck.x.com",
        "twitter.com",
        "www.twitter.com",
        "mobile.twitter.com",
        "tweetdeck.twitter.com",
        "syndication.twitter.com",
        "abs.twimg.com",
        "pbs.twimg.com",
    ]

    public static func isBlocked(content: String) -> Bool {
        content.contains(startMarker) && content.contains(endMarker)
    }

    public static func removingBlock(from content: String) -> String {
        let lines = content.components(separatedBy: "\n")
        var result: [String] = []
        var skipping = false
        for line in lines {
            if line.trimmingCharacters(in: .whitespaces) == startMarker {
                skipping = true
                continue
            }
            if skipping {
                if line.trimmingCharacters(in: .whitespaces) == endMarker {
                    skipping = false
                }
                continue
            }
            result.append(line)
        }
        // Trim extra trailing blank lines left behind by our block while keeping final newline.
        while result.count > 1 && result.last == "" && result[result.count - 2] == "" {
            result.removeLast()
        }
        let joined = result.joined(separator: "\n")
        if joined.isEmpty {
            return ""
        }
        return joined.hasSuffix("\n") ? joined : joined + "\n"
    }

    public static func applyingBlock(to content: String) -> String {
        let cleaned = removingBlock(from: content)
        let hostList = blockedHosts.joined(separator: " ")
        let blockLines = [
            startMarker,
            "127.0.0.1 \(hostList)",
            "::1 \(hostList)",
            endMarker,
        ].joined(separator: "\n")

        if cleaned.isEmpty {
            return blockLines + "\n"
        }
        let prefix = cleaned.hasSuffix("\n") ? cleaned : cleaned + "\n"
        return prefix + "\n" + blockLines + "\n"
    }
}

public enum HostsBlockerError: LocalizedError {
    case cancelled
    case commandFailed(String)

    public var errorDescription: String? {
        switch self {
        case .cancelled:
            return "Admin authorization was cancelled."
        case .commandFailed(let message):
            return message.isEmpty ? "Failed to update /etc/hosts." : message
        }
    }
}

public final class HostsBlocker {
    public static let hostsPath = "/etc/hosts"
    public static let helperPath = "/usr/local/libexec/birdcage-hosts"
    public static let sudoersPath = "/etc/sudoers.d/birdcage"

    public init() {}

    public func isCurrentlyBlocked() -> Bool {
        guard let content = try? String(contentsOfFile: Self.hostsPath, encoding: .utf8) else {
            return false
        }
        return HostsFileEditor.isBlocked(content: content)
    }

    public func isHelperInstalled() -> Bool {
        guard FileManager.default.isExecutableFile(atPath: Self.helperPath) else {
            return false
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        process.arguments = ["-n", Self.helperPath, "status"]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    public func setBlocked(_ blocked: Bool) throws {
        if isHelperInstalled() {
            try runViaHelper(action: blocked ? "block" : "unblock")
            return
        }
        try runViaAppleScriptAdmin(action: blocked ? "block" : "unblock")
    }

    public func installPrivilegedHelper() throws {
        let installCmd = Self.installHelperShellCommand(username: NSUserName())
        try runAppleScriptPrivileged(shellCommand: installCmd)
    }

    public static func sudoersLine(username: String) -> String {
        "\(username) ALL=(root) NOPASSWD: \(helperPath) block, \(helperPath) unblock, \(helperPath) status\n"
    }

    public static func installHelperShellCommand(username: String) -> String {
        let scriptB64 = Data(helperScriptSource().utf8).base64EncodedString()
        let sudoersB64 = Data(sudoersLine(username: username).utf8).base64EncodedString()

        return [
            "set -e",
            "mkdir -p /usr/local/libexec",
            "printf '%s' '\(scriptB64)' | /usr/bin/base64 -D > '\(helperPath).tmp'",
            "chown root:wheel '\(helperPath).tmp'",
            "chmod 755 '\(helperPath).tmp'",
            "mv -f '\(helperPath).tmp' '\(helperPath)'",
            "mkdir -p /etc/sudoers.d",
            "printf '%s' '\(sudoersB64)' | /usr/bin/base64 -D > '\(sudoersPath).tmp'",
            "chown root:wheel '\(sudoersPath).tmp'",
            "chmod 440 '\(sudoersPath).tmp'",
            "/usr/sbin/visudo -cf '\(sudoersPath).tmp'",
            "mv -f '\(sudoersPath).tmp' '\(sudoersPath)'",
        ].joined(separator: "; ")
    }

    public static func directActionShellCommand(action: String) -> String {
        let scriptB64 = Data(helperScriptSource().utf8).base64EncodedString()
        return [
            "set -e",
            "TMP_HELPER=$(mktemp /tmp/birdcage-hosts.XXXXXX)",
            "trap 'rm -f \"$TMP_HELPER\"' EXIT",
            "printf '%s' '\(scriptB64)' | /usr/bin/base64 -D > \"$TMP_HELPER\"",
            "/bin/sh \"$TMP_HELPER\" \(action)",
        ].joined(separator: "; ")
    }

    private func runViaHelper(action: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        process.arguments = ["-n", Self.helperPath, action]
        let stderr = Pipe()
        process.standardOutput = Pipe()
        process.standardError = stderr
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let errText = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw HostsBlockerError.commandFailed(errText.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    private func runViaAppleScriptAdmin(action: String) throws {
        let cmd = Self.directActionShellCommand(action: action)
        try runAppleScriptPrivileged(shellCommand: cmd)
    }

    private func runAppleScriptPrivileged(shellCommand: String) throws {
        let oneLine = shellCommand
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "; ")

        let escaped = oneLine
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")

        let appleScript = "do shell script \"\(escaped)\" with administrator privileges"

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", appleScript]
        let stderr = Pipe()
        process.standardOutput = Pipe()
        process.standardError = stderr
        try process.run()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            let errText = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            if errText.contains("-128") || errText.localizedCaseInsensitiveContains("User canceled") {
                throw HostsBlockerError.cancelled
            }
            let summary = errText
                .components(separatedBy: .newlines)
                .first?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? "Admin command failed."
            let clipped = summary.count > 220 ? String(summary.prefix(220)) + "…" : summary
            throw HostsBlockerError.commandFailed(clipped)
        }
    }

    public static func helperScriptSource() -> String {
        let hostList = HostsFileEditor.blockedHosts.joined(separator: " ")
        return """
        #!/bin/sh
        set -eu

        HOSTS_FILE="/etc/hosts"
        START_MARKER="\(HostsFileEditor.startMarker)"
        END_MARKER="\(HostsFileEditor.endMarker)"
        HOSTS="\(hostList)"

        flush_dns() {
            /usr/bin/dscacheutil -flushcache 2>/dev/null || true
            /usr/bin/killall -HUP mDNSResponder 2>/dev/null || true
        }

        strip_block() {
            /usr/bin/awk -v s="$START_MARKER" -v e="$END_MARKER" '
                $0 == s { skip = 1; next }
                skip && $0 == e { skip = 0; next }
                !skip { print }
            ' "$HOSTS_FILE"
        }

        case "${1:-}" in
            status)
                if /usr/bin/grep -qF "$START_MARKER" "$HOSTS_FILE"; then
                    echo "blocked"
                else
                    echo "unblocked"
                fi
                ;;
            block)
                TMP=$(/usr/bin/mktemp /etc/hosts.birdcage.XXXXXX)
                trap 'rm -f "$TMP"' EXIT
                strip_block > "$TMP"
                printf '\n%s\n127.0.0.1 %s\n::1 %s\n%s\n' "$START_MARKER" "$HOSTS" "$HOSTS" "$END_MARKER" >> "$TMP"
                /bin/chmod 644 "$TMP"
                /usr/sbin/chown root:wheel "$TMP"
                /bin/mv -f "$TMP" "$HOSTS_FILE"
                trap - EXIT
                flush_dns
                ;;
            unblock)
                TMP=$(/usr/bin/mktemp /etc/hosts.birdcage.XXXXXX)
                trap 'rm -f "$TMP"' EXIT
                strip_block > "$TMP"
                /bin/chmod 644 "$TMP"
                /usr/sbin/chown root:wheel "$TMP"
                /bin/mv -f "$TMP" "$HOSTS_FILE"
                trap - EXIT
                flush_dns
                ;;
            *)
                echo "usage: birdcage-hosts {block|unblock|status}" >&2
                exit 2
                ;;
        esac
        """
    }
}
