import Foundation

/// The GitHub token Elevate uses to read TennisTVBot, which is private.
///
/// A token pasted into Customise is kept in the login Keychain. It's written
/// and read through Apple's `security` tool, so the Keychain trusts that tool
/// rather than Elevate's own signature, which changes with every update and
/// would otherwise mean a Keychain password prompt after each one. Without a
/// saved token, the GitHub CLI's login is used if `gh` is installed.
enum GitHubToken {
    enum Source: Sendable {
        case saved
        case githubCLI
    }

    private static let security = "/usr/bin/security"
    private static let service = "com.zebra0723.elevate.github"
    private static let account = "TennisTVBot"
    private static let ghPaths = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/usr/bin/gh"]

    /// The token to use and where it came from. Blocks briefly: call off the main thread.
    static func resolve() -> (token: String, source: Source)? {
        if let token = saved() { return (token, .saved) }
        if let token = fromGitHubCLI() { return (token, .githubCLI) }
        return nil
    }

    static func saved() -> String? {
        let result = run(security, ["find-generic-password", "-s", service, "-a", account, "-w"])
        guard result.status == 0 else { return nil }
        let token = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        return token.isEmpty ? nil : token
    }

    /// Tokens are letters, digits and underscores ("ghp_…", "github_pat_…").
    static func isPlausible(_ token: String) -> Bool {
        token.count >= 20 && token.range(of: "^[A-Za-z0-9_]+$", options: .regularExpression) != nil
    }

    /// Saves (or replaces) the token. It goes to `security` on standard input,
    /// never as a command-line argument other programs could see.
    @discardableResult
    static func save(_ token: String) -> Bool {
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isPlausible(token) else { return false }
        let command = "add-generic-password -U -s \(service) -a \(account) -w \(token)\n"
        return run(security, ["-i"], input: command).status == 0 && saved() == token
    }

    static func remove() {
        _ = run(security, ["delete-generic-password", "-s", service, "-a", account])
    }

    static func fromGitHubCLI() -> String? {
        guard let gh = ghPaths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else { return nil }
        let result = run(gh, ["auth", "token", "--hostname", "github.com"])
        let token = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        return result.status == 0 && isPlausible(token) ? token : nil
    }

    private static func run(_ path: String, _ arguments: [String], input: String? = nil) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let stdin = Pipe()
        process.standardInput = stdin
        do {
            try process.run()
        } catch {
            return (-1, "")
        }
        if let input {
            stdin.fileHandleForWriting.write(Data(input.utf8))
        }
        try? stdin.fileHandleForWriting.close()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}
