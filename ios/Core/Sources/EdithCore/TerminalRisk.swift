import Foundation

/// Decides whether a coding task spoken to EDITH needs a spoken "yes, run it" instead of a
/// double nod. Tasks that delete, overwrite, install, or reach the network are risky; plain
/// edits are not. When unsure, it errs towards risky.
public enum TerminalRisk {
    /// Whole words that make a task risky.
    static let words: Set<String> = [
        // deleting and overwriting
        "delete", "deletes", "deleting", "remove", "removes", "removing", "rm", "rmdir", "erase",
        "wipe", "purge", "drop", "truncate", "overwrite", "overwrites", "replace", "clean",
        "reset", "revert", "force", "destroy", "format", "kill", "shred",
        // installing and system changes
        "install", "installs", "uninstall", "upgrade", "update", "npm", "pnpm", "yarn", "pip",
        "pip3", "brew", "apt", "winget", "choco", "cargo", "gem", "sudo", "chmod", "chown",
        "migrate", "migration",
        // network and publishing
        "push", "pull", "fetch", "deploy", "publish", "release", "upload", "download", "curl",
        "wget", "ssh", "scp", "rsync", "network", "send", "email", "post", "api", "http", "https",
        "docker", "kubectl", "terraform",
    ]

    /// Phrases that make a task risky even though each word alone is harmless.
    static let phrases = ["git reset", "git clean", "git push", "--force", "-rf", "hard reset"]

    public static func isRisky(_ task: String) -> Bool {
        let lower = task.lowercased()
        if phrases.contains(where: { lower.contains($0) }) { return true }
        let tokens = lower.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        return tokens.contains(where: words.contains)
    }
}
