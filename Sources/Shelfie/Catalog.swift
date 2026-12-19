import Foundation

// MARK: - Ideas: ready made shortcuts people can add with one click

struct Idea: Identifiable, Hashable {
    var id: String { shortcut.name }
    let category: String
    /// Where the idea is listed. Usually its category, "From Your Mac" for folders found in the home folder.
    var topic: String
    let summary: String
    let usage: String
    let requirement: String?
    let shortcut: Shortcut

    init(_ category: String, _ name: String, _ kind: ShortcutKind, _ value: String,
         summary: String, usage: String? = nil, requires: String? = nil) {
        self.category = category
        self.topic = category
        self.summary = summary
        self.usage = usage ?? name
        self.requirement = requires
        var s = Shortcut(name: name, kind: kind, note: summary, group: category)
        switch kind {
        case .openApp: s.appPath = value
        case .goToFolder: s.folderPath = value
        case .command: s.command = value
        }
        self.shortcut = s
    }
}

enum Catalog {
    static let finderPath = "/System/Library/CoreServices/Finder.app"

    /// Turns a folder name like "My Projects" into a command name like "my-projects".
    static func commandName(for folder: String) -> String {
        let lowered = folder.lowercased().replacingOccurrences(of: " ", with: "-")
        var name = String(lowered.filter { ($0.isASCII && $0.isLetter) || $0.isNumber || "-_.".contains($0) })
        while let first = name.first, !(first.isASCII && first.isLetter) { name.removeFirst() }
        return name
    }

    /// All ideas: folders found on this Mac first, then the fixed list.
    static func allIdeas() -> [Idea] {
        let fixed = Set(ideas.map(\.id))
        return folderIdeas().filter { !fixed.contains($0.id) } + ideas
    }

    /// One "Go to Folder" idea for every folder in the user's home, so nothing is hardcoded.
    static func folderIdeas() -> [Idea] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let skip: Set<String> = ["Library", "Applications", "Public"]
        // Common places for code come first, then the usual Mac folders, then everything else A to Z.
        let preferred = ["Projects", "Developer", "Code", "code", "Sites", "dev", "src", "repos", "workspace",
                         "GitHub", "Desktop", "Downloads", "Documents"]
        let urls = (try? fm.contentsOfDirectory(at: home, includingPropertiesForKeys: [.isDirectoryKey],
                                                options: [.skipsHiddenFiles])) ?? []
        let folders = urls
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .map(\.lastPathComponent)
            .filter { !skip.contains($0) }
            .sorted { a, b in
                let ia = preferred.firstIndex(of: a) ?? .max, ib = preferred.firstIndex(of: b) ?? .max
                return ia != ib ? ia < ib : a.localizedCaseInsensitiveCompare(b) == .orderedAscending
            }
        var seen = Set<String>()
        var result = folders.compactMap { folder -> Idea? in
            let name = commandName(for: folder)
            guard !name.isEmpty, seen.insert(name).inserted else { return nil }
            var idea = Idea("Folders", name, .goToFolder, "~/\(folder)", summary: "Jump into your \(folder) folder")
            idea.topic = Catalog.fromYourMac
            return idea
        }
        if fm.fileExists(atPath: home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs").path) {
            var idea = Idea("Folders", "icloud", .goToFolder, "~/Library/Mobile Documents/com~apple~CloudDocs",
                            summary: "Jump into your iCloud Drive")
            idea.topic = Catalog.fromYourMac
            result.append(idea)
        }
        return result
    }

    static let ideas: [Idea] = [
        // Folders
        Idea("Folders", "up", .command, #"cd "$(printf '../%.0s' $(seq 1 "${1:-1}"))""#,
             summary: "Go up one or more folders", usage: "up 3"),
        Idea("Folders", "mkcd", .command, #"mkdir -p "$1" && cd "$1""#,
             summary: "Create a folder and step into it", usage: "mkcd new-project"),
        Idea("Folders", "sizes", .command, "find . -mindepth 1 -maxdepth 1 -exec du -sh {} + 2>/dev/null | sort -h",
             summary: "Show how big everything in this folder is, biggest last"),
        Idea("Folders", "bigfiles", .command, #"find "${1:-.}" -type f -size +100M -exec ls -lh {} + 2>/dev/null"#,
             summary: "Find files bigger than 100 MB", usage: "bigfiles ~/Downloads"),
        Idea("Folders", "extract", .command, """
            case "$1" in
              *.tar.gz|*.tgz) tar -xzf "$1" ;;
              *.tar.bz2|*.tbz) tar -xjf "$1" ;;
              *.tar.xz) tar -xJf "$1" ;;
              *.tar) tar -xf "$1" ;;
              *.zip) unzip "$1" ;;
              *.gz) gunzip "$1" ;;
              *.bz2) bunzip2 "$1" ;;
              *) echo "Don't know how to extract $1" ;;
            esac
            """, summary: "Unpack any archive without remembering the right command", usage: "extract files.tar.gz"),
        Idea("Folders", "cdf", .command,
             #"cd "$(osascript -e 'tell application "Finder" to POSIX path of (insertion location as alias)')""#,
             summary: "Jump to the folder that is open in Finder right now"),
        Idea("Folders", "tmpd", .command, #"cd "$(mktemp -d)""#,
             summary: "Step into a fresh temporary folder to try things out"),
        Idea("Folders", "ff", .command,
             #"find "${2:-.}" -iname "*$1*" -not -path '*/node_modules/*' -not -path '*/.git/*' 2>/dev/null"#,
             summary: "Find files by part of their name", usage: "ff invoice"),
        Idea("Folders", "search", .command,
             #"grep -rn --color=auto --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=vendor "$1" "${2:-.}""#,
             summary: "Search for text inside all files here", usage: "search \"TODO\""),
        Idea("Folders", "recent", .command,
             #"find . -type f -mtime -"${1:-1}" -not -path '*/.git/*' -not -path '*/node_modules/*' 2>/dev/null"#,
             summary: "Files changed in the last days", usage: "recent 3"),
        Idea("Folders", "count", .command, #"find "${1:-.}" -type f | wc -l | tr -d ' '"#,
             summary: "Count the files in a folder"),
        Idea("Folders", "backup", .command, #"cp -R "$1" "$1.$(date +%Y%m%d-%H%M%S).bak" && echo "Backup done""#,
             summary: "Make a dated copy of a file or folder before you change it", usage: "backup .env"),
        Idea("Folders", "zipit", .command, #"zip -qr "${1%/}.zip" "$1" && echo "Created ${1%/}.zip""#,
             summary: "Zip a folder", usage: "zipit my-folder"),

        // Finder
        Idea("Finder", "here", .openApp, finderPath, summary: "Open the current folder in Finder"),
        Idea("Finder", "reveal", .command, #"open -R "${1:-.}""#,
             summary: "Show a file selected in Finder", usage: "reveal notes.txt"),
        Idea("Finder", "ql", .command, #"qlmanage -p "$@" >/dev/null 2>&1"#,
             summary: "Quick Look a file without leaving the terminal", usage: "ql photo.jpg"),
        Idea("Finder", "showhidden", .command,
             "defaults write com.apple.finder AppleShowAllFiles -bool true && killall Finder",
             summary: "Show hidden files in Finder"),
        Idea("Finder", "hidehidden", .command,
             "defaults write com.apple.finder AppleShowAllFiles -bool false && killall Finder",
             summary: "Hide hidden files in Finder again"),
        Idea("Finder", "cleanup", .command, #"find . -name '.DS_Store' -type f -print -delete"#,
             summary: "Delete all .DS_Store files in this folder and below"),
        Idea("Finder", "hidedesktop", .command,
             "defaults write com.apple.finder CreateDesktop -bool false && killall Finder",
             summary: "Hide all icons on your desktop, great for screen sharing"),
        Idea("Finder", "showdesktop", .command,
             "defaults write com.apple.finder CreateDesktop -bool true && killall Finder",
             summary: "Show the desktop icons again"),
        Idea("Finder", "emptytrash", .command, #"osascript -e 'tell application "Finder" to empty trash'"#,
             summary: "Empty the Trash"),

        // Clipboard
        Idea("Clipboard", "copypath", .command, #"pwd | tr -d '\n' | pbcopy && echo "Copied $(pwd)""#,
             summary: "Copy the current folder path"),
        Idea("Clipboard", "copyfile", .command, #"pbcopy < "$1" && echo "Copied contents of $1""#,
             summary: "Copy the contents of a file", usage: "copyfile .env.example"),
        Idea("Clipboard", "password", .command,
             #"openssl rand -base64 "${1:-24}" | tr -d '\n' | pbcopy && echo "New password copied""#,
             summary: "Create a random password and copy it"),
        Idea("Clipboard", "uuid", .command, #"uuidgen | tr -d '\n' | pbcopy && echo "UUID copied""#,
             summary: "Create a UUID and copy it"),
        Idea("Clipboard", "json", .command, "pbpaste | python3 -m json.tool",
             summary: "Pretty print JSON from your clipboard"),
        Idea("Clipboard", "pasteto", .command, #"pbpaste > "$1" && echo "Saved clipboard to $1""#,
             summary: "Save what's on your clipboard into a file", usage: "pasteto notes.txt"),
        Idea("Clipboard", "copyssh", .command, """
            local key="${1:-$(find ~/.ssh -maxdepth 1 -name '*.pub' 2>/dev/null | head -1)}"
            if [ -n "$key" ]; then pbcopy < "$key" && echo "Copied $key"; else echo "No public SSH key found"; fi
            """, summary: "Copy your public SSH key, ready to paste into GitHub"),

        // System
        Idea("System", "update", .command, "brew update && brew upgrade && brew cleanup",
             summary: "Update everything installed with Homebrew", requires: "Homebrew"),
        Idea("System", "reload", .command, #"exec "$SHELL" -l"#,
             summary: "Restart your shell so it picks up every change"),
        Idea("System", "path", .command, #"echo "$PATH" | tr ':' '\n'"#,
             summary: "Show every folder in your PATH, one per line"),
        Idea("System", "week", .command, "date +%V",
             summary: "Show the current week number"),
        Idea("System", "hosts", .command, "sudo nano /etc/hosts",
             summary: "Edit your hosts file"),
        Idea("System", "awake", .command, #"caffeinate -d "$@""#,
             summary: "Keep your Mac awake until you press Ctrl+C"),
        Idea("System", "lock", .command, "pmset displaysleepnow",
             summary: "Turn off the screen right away"),
        Idea("System", "battery", .command, "pmset -g batt",
             summary: "Show battery level and charging state"),
        Idea("System", "flushdns", .command, "sudo dscacheutil -flushcache && sudo killall -HUP mDNSResponder",
             summary: "Clear the DNS cache when websites don't load right"),
        Idea("System", "unquarantine", .command, #"xattr -dr com.apple.quarantine "$1""#,
             summary: "Fix “app is damaged and can't be opened” for apps you trust",
             usage: "unquarantine /Applications/Some.app"),
        Idea("System", "topmem", .command, "ps -Ao pid,%mem,comm -m | head -11",
             summary: "The 10 processes using the most memory"),
        Idea("System", "topcpu", .command, "ps -Ao pid,%cpu,comm -r | head -11",
             summary: "The 10 processes using the most CPU"),
        Idea("System", "disk", .command, "df -h /",
             summary: "How much space is left on your disk"),
        Idea("System", "sleepnow", .command, "pmset sleepnow",
             summary: "Put your Mac to sleep"),

        // Network
        Idea("Network", "myip", .command, "curl -s https://ifconfig.me; echo",
             summary: "Show your public IP address"),
        Idea("Network", "localip", .command, "ipconfig getifaddr en0",
             summary: "Show your IP address in the local network"),
        Idea("Network", "ports", .command, "lsof -iTCP -sTCP:LISTEN -n -P",
             summary: "List which apps are listening on which ports"),
        Idea("Network", "whoport", .command, #"lsof -nP -iTCP:"$1" -sTCP:LISTEN"#,
             summary: "Find out what is using a port", usage: "whoport 3000"),
        Idea("Network", "killport", .command, #"lsof -ti tcp:"$1" | xargs kill"#,
             summary: "Stop whatever is blocking a port", usage: "killport 3000"),
        Idea("Network", "headers", .command, #"curl -sI "$1""#,
             summary: "Show the HTTP headers of a website", usage: "headers https://apple.com"),
        Idea("Network", "httpcode", .command, #"curl -s -o /dev/null -w '%{http_code}\n' "$1""#,
             summary: "Show only the status code of a website", usage: "httpcode https://apple.com"),
        Idea("Network", "dns", .command, #"dig +short "$1""#,
             summary: "Look up where a domain points", usage: "dns example.com"),
        Idea("Network", "ssl", .command,
             #"echo | openssl s_client -servername "$1" -connect "$1:443" 2>/dev/null | openssl x509 -noout -subject -dates"#,
             summary: "Check when a website's SSL certificate expires", usage: "ssl apple.com"),
        Idea("Network", "speedtest", .command, "networkQuality",
             summary: "Test your internet speed with Apple's built in tool"),
        Idea("Network", "weather", .command, #"curl -s "wttr.in/${1}?format=3""#,
             summary: "Show the weather, optionally for a city", usage: "weather Vienna"),

        // Git
        Idea("Git", "gs", .command, "git status -sb",
             summary: "Short git status"),
        Idea("Git", "gac", .command, #"git add -A && git commit -m "$*""#,
             summary: "Add everything and commit in one go", usage: "gac \"fix typo in footer\""),
        Idea("Git", "gpush", .command, #"git push -u origin "$(git branch --show-current)""#,
             summary: "Push the current branch, even the first time"),
        Idea("Git", "glog", .command, "git log --oneline --graph --decorate -20",
             summary: "Pretty git history of the last 20 commits"),
        Idea("Git", "gundo", .command, "git reset --soft HEAD~1",
             summary: "Undo the last commit but keep the changes"),
        Idea("Git", "gb", .command, "git branch --sort=-committerdate",
             summary: "Git branches, most recently used first"),
        Idea("Git", "gclean", .command,
             #"git branch --merged | grep -vE '^\*|^\s*(main|master|develop)$' | xargs -n 1 git branch -d"#,
             summary: "Delete local branches that are already merged"),
        Idea("Git", "groot", .command, #"cd "$(git rev-parse --show-toplevel)""#,
             summary: "Jump to the top folder of the current git project"),
        Idea("Git", "gopen", .command,
             #"open "$(git remote get-url origin | sed -E 's#^git@([^:]+):#https://\1/#; s#\.git$##')""#,
             summary: "Open the current project on GitHub or GitLab in your browser"),
        Idea("Git", "clone", .command, #"git clone "$1" && cd "$(basename "$1" .git)""#,
             summary: "Clone a repository and step right into it", usage: "clone https://github.com/user/repo.git"),

        // Development
        Idea("Development", "serve", .command, #"python3 -m http.server "${1:-8000}""#,
             summary: "Start a web server for the current folder", usage: "serve 3000"),
        Idea("Development", "ll", .command, #"ls -lahG "$@""#,
             summary: "List all files with details and colors"),
        Idea("Development", "venv", .command,
             #"[ -d .venv ] || python3 -m venv .venv; . .venv/bin/activate"#,
             summary: "Create a Python virtual environment if needed and activate it"),
        Idea("Development", "epoch", .command,
             #"if [ -n "$1" ]; then date -r "$1"; else date +%s; fi"#,
             summary: "Show the Unix timestamp, or turn one into a date", usage: "epoch 1700000000"),
        Idea("Development", "cheat", .command, #"curl -s "cheat.sh/$1""#,
             summary: "Quick cheat sheet for any command", usage: "cheat tar"),
        Idea("Development", "art", .command, #"php artisan "$@""#,
             summary: "Shorter Laravel artisan", usage: "art migrate", requires: "PHP and a Laravel project"),
        Idea("Development", "nr", .command, #"npm run "$@""#,
             summary: "Shorter npm run", usage: "nr dev", requires: "Node.js"),
        Idea("Development", "dco", .command, #"docker compose "$@""#,
             summary: "Shorter docker compose", usage: "dco up -d", requires: "Docker"),
        Idea("Development", "dps", .command,
             #"docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}'"#,
             summary: "Running containers in a clean table", requires: "Docker"),
        Idea("Development", "dclean", .command, "docker system prune -f",
             summary: "Remove stopped containers and unused images", requires: "Docker"),

        // Everyday
        Idea("Everyday", "note", .command, """
            if [ $# -eq 0 ]; then
              cat ~/notes.txt 2>/dev/null || echo "No notes yet"
            else
              echo "$(date '+%Y-%m-%d %H:%M')  $*" >> ~/notes.txt && echo "Saved"
            fi
            """, summary: "Jot down a quick note, or show all notes", usage: "note call the dentist"),
        Idea("Everyday", "calc", .command, #"echo "scale=4; $*" | bc -l"#,
             summary: "Quick calculator", usage: "calc \"19.99 * 3\""),
        Idea("Everyday", "timer", .command,
             #"echo "Timer set for ${1:-5} minutes"; sleep $(( ${1:-5} * 60 )) && say "Time is up""#,
             summary: "Set a timer in minutes that speaks when it's done", usage: "timer 25"),
        Idea("Everyday", "notify", .command,
             #"osascript -e 'on run argv' -e 'display notification (item 1 of argv) with title "Terminal"' -e 'end run' "${*:-Done}""#,
             summary: "Show a Mac notification, perfect after a long task", usage: "npm run build; notify"),
        Idea("Everyday", "define", .command, #"open "dict://$1""#,
             summary: "Look up a word in the Dictionary app", usage: "define serendipity"),
        Idea("Everyday", "google", .command,
             #"open "https://www.google.com/search?q=$(printf '%s' "$*" | sed 's/ /+/g')""#,
             summary: "Search Google from the terminal", usage: "google swift string format"),
        Idea("Everyday", "darkmode", .command,
             #"osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to not dark mode'"#,
             summary: "Switch between light and dark mode"),
        Idea("Everyday", "mute", .command, #"osascript -e 'set volume output muted true'"#,
             summary: "Mute your Mac"),
        Idea("Everyday", "unmute", .command, #"osascript -e 'set volume output muted false'"#,
             summary: "Unmute your Mac"),
    ]

    /// The topic for folders Shelfie found in the home folder.
    static let fromYourMac = "From Your Mac"

    /// The topics in the order the ideas list them.
    static func topics(of ideas: [Idea]) -> [String] {
        var seen = Set<String>()
        return ideas.map(\.topic).filter { seen.insert($0).inserted }
    }

    static func symbol(forTopic topic: String) -> String {
        switch topic {
        case fromYourMac: "laptopcomputer"
        case "Folders": "folder"
        case "Finder": "macwindow"
        case "Clipboard": "doc.on.clipboard"
        case "System": "command"
        case "Network": "network"
        case "Git": "arrow.triangle.branch"
        case "Development": "chevron.left.forwardslash.chevron.right"
        case "Everyday": "sun.max"
        default: "lightbulb"
        }
    }

    // MARK: - macOS basics: commands and keys that already exist

    struct Example: Hashable {
        let code: String
        let meaning: String

        /// Deletes whole folders, forces or erases, so it's shown in red.
        var isRisky: Bool {
            var words = code.split(separator: " ").map(String.init)
            if words.first == "sudo" { words.removeFirst() }
            let flags = words.dropFirst().filter { $0.hasPrefix("-") && !$0.hasPrefix("--") }
            switch words.first {
            case "rm": return flags.contains { $0.contains("r") || $0.contains("f") }
            case "kill", "killall": return flags.contains("-9")
            case "diskutil": return words.contains { $0.lowercased().hasPrefix("erase") }
            default: return false
            }
        }
    }

    /// A warning shown before people run a command that can't be undone or can break things.
    struct Caution: Hashable {
        enum Level { case careful, warning }
        let level: Level
        let text: String
    }

    /// Warnings by command name. "Careful" for what destroys data, a warning for what can surprise.
    static let cautions: [String: Caution] = [
        "rm": Caution(level: .careful, text: "Check the path twice. Use rm -i to confirm each file, or move files to the Trash in Finder."),
        "sudo": Caution(level: .careful, text: "It runs as the administrator, with no safety net. Only use it with commands you understand."),
        "diskutil": Caution(level: .careful, text: "Some of its actions erase whole disks. Read the disk's name twice before you press Return."),
        "mv": Caution(level: .warning, text: "A file with the same name at the new place is replaced without asking. Use mv -i to be asked."),
        "chmod": Caution(level: .warning, text: "The wrong permissions can lock you out of a file, or let anyone read it. Avoid chmod 777."),
        "kill": Caution(level: .warning, text: "The program stops, and work it didn't save is lost. kill -9 doesn't even let it clean up."),
        "killall": Caution(level: .warning, text: "Every program with that name stops, and work it didn't save is lost."),
        "defaults": Caution(level: .warning, text: "It changes hidden settings. Write down the old value first, so you can put it back."),
    ]

    struct Basic: Identifiable, Hashable {
        enum Kind: String {
            case unix = "Everyday commands"
            case command = "Mac only commands"
            case key = "Keyboard tricks"
            case installed = "Installed on this Mac"
        }
        let id: String
        let kind: Kind
        let title: String
        let summary: String
        let examples: [Example]
        /// For commands found on this Mac: where it lives, which group it belongs to, and whether it has a manual.
        var path: String? = nil
        var group: String? = nil
        var hasManual = true
        var manPage: String? { kind == .key || !hasManual ? nil : title.components(separatedBy: " ").first }
        var caution: Caution? { kind == .key ? nil : Catalog.cautions[title] }

        /// Where it works, shown as a badge.
        var platform: String {
            switch kind {
            case .unix: "Mac and Linux"
            case .command: "Mac only"
            case .key: "Any terminal app"
            case .installed: (group ?? "On this Mac").replacingOccurrences(of: "Installed with ", with: "With ")
            }
        }

        init(id: String, kind: Kind, title: String, summary: String, examples: [Example]) {
            self.id = id; self.kind = kind; self.title = title; self.summary = summary; self.examples = examples
        }

        init(installed c: InstalledCommands.Command) {
            self.init(id: "bin.\(c.name)", kind: .installed, title: c.name,
                      summary: c.summary.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "No description in the manual pages",
                      examples: [])
            path = c.path
            group = c.source.rawValue
            hasManual = c.summary != nil
        }
    }

    private static func cmd(_ title: String, _ summary: String, _ examples: [(String, String)]) -> Basic {
        Basic(id: "cmd.\(title)", kind: .command, title: title, summary: summary,
              examples: examples.map { Example(code: $0.0, meaning: $0.1) })
    }

    private static func key(_ title: String, _ summary: String, _ examples: [(String, String)] = []) -> Basic {
        Basic(id: "key.\(title)", kind: .key, title: title, summary: summary,
              examples: examples.map { Example(code: $0.0, meaning: $0.1) })
    }

    private static func unix(_ title: String, _ summary: String, _ examples: [(String, String)]) -> Basic {
        Basic(id: "unix.\(title)", kind: .unix, title: title, summary: summary,
              examples: examples.map { Example(code: $0.0, meaning: $0.1) })
    }

    static let basics: [Basic] = [
        // Everyday commands: work in every terminal on Mac and Linux
        unix("ls", "List what's in a folder.", [
            ("ls", "files and folders here"),
            ("ls -la", "everything with details, hidden files too (-l details, -a all)"),
            ("ls -lh", "details with readable sizes like 4K or 2M"),
            ("ls -lt", "newest first"),
        ]),
        unix("cd", "Change the folder you're in.", [
            ("cd Projects", "go into a folder"),
            ("cd ..", "go up one folder"),
            ("cd ~", "go to your home folder"),
            ("cd -", "go back to where you were before"),
        ]),
        unix("pwd", "Show the full path of the folder you're in.", [
            ("pwd", "print the current folder"),
        ]),
        unix("mkdir", "Create folders.", [
            ("mkdir photos", "create a folder"),
            ("mkdir -p a/b/c", "create nested folders at once"),
        ]),
        unix("touch", "Create an empty file, or update its date.", [
            ("touch notes.txt", "create a file"),
        ]),
        unix("cp", "Copy files and folders.", [
            ("cp a.txt b.txt", "copy a file"),
            ("cp -R folder backup", "copy a whole folder"),
        ]),
        unix("mv", "Move or rename.", [
            ("mv old.txt new.txt", "rename a file"),
            ("mv file.txt ~/Desktop", "move it somewhere else"),
        ]),
        unix("rm", "Delete files. Careful: there's no Trash, it's gone right away.", [
            ("rm file.txt", "delete a file"),
            ("rm -i *.log", "ask before deleting each file"),
            ("rm -r folder", "delete a folder and everything in it"),
            ("rm -rf build", "the same, without asking. Be very careful"),
        ]),
        unix("cat", "Print a file.", [
            ("cat notes.txt", "show the whole file"),
            ("cat a.txt b.txt > both.txt", "join files together"),
        ]),
        unix("less", "Read long files page by page. Press q to quit, / to search.", [
            ("less big.log", "scroll through a file"),
        ]),
        unix("head", "Show the start of a file.", [
            ("head -n 20 file.txt", "first 20 lines"),
        ]),
        unix("tail", "Show the end of a file, or follow it live.", [
            ("tail -n 50 app.log", "last 50 lines"),
            ("tail -f app.log", "watch new lines appear (Ctrl+C to stop)"),
        ]),
        unix("grep", "Search for text inside files.", [
            ("grep \"error\" app.log", "lines containing error"),
            ("grep -ri \"todo\" .", "search all files here, ignoring case"),
            ("history | grep ssh", "filter the output of another command"),
        ]),
        unix("find", "Find files by name, size or date.", [
            ("find . -name \"*.pdf\"", "all PDFs in this folder and below"),
            ("find . -size +100M", "files bigger than 100 MB"),
        ]),
        unix("echo", "Print text, or write it into a file.", [
            ("echo \"hello\"", "print text"),
            ("echo \"note\" >> notes.txt", "add a line to a file"),
            ("echo $PATH", "show a variable"),
        ]),
        unix("wc", "Count lines, words and characters.", [
            ("wc -l file.txt", "number of lines"),
        ]),
        unix("chmod", "Change who may read, write or run a file.", [
            ("chmod +x script.sh", "make a script runnable"),
        ]),
        unix("ln", "Create links to files or folders.", [
            ("ln -s ~/Projects/app ~/Desktop/app", "a shortcut to a folder"),
        ]),
        unix("ps", "Show running programs.", [
            ("ps aux | grep node", "find a running program"),
        ]),
        unix("kill", "Stop a program by its number (PID).", [
            ("kill 1234", "ask it to stop"),
            ("kill -9 1234", "force it to stop"),
        ]),
        unix("top", "Live list of what's using your CPU and memory. Press q to quit.", [
            ("top -o cpu", "sorted by CPU usage"),
        ]),
        unix("df", "Show free disk space.", [
            ("df -h", "readable sizes"),
        ]),
        unix("tar", "Pack and unpack archives.", [
            ("tar -czf backup.tar.gz folder", "pack a folder"),
            ("tar -xzf backup.tar.gz", "unpack it"),
        ]),
        unix("curl", "Download things or talk to websites and APIs.", [
            ("curl -O https://example.com/file.zip", "download a file"),
            ("curl -I https://apple.com", "only show the headers"),
        ]),
        unix("ssh", "Log in to another computer.", [
            ("ssh user@server.com", "connect to a server"),
        ]),
        unix("which", "Find out where a command lives.", [
            ("which python3", "path of the command"),
        ]),
        unix("sudo", "Run a command as admin. Asks for your password.", [
            ("sudo !!", "run the last command again as admin"),
        ]),
        unix("man", "Read the manual of any command. Press q to quit.", [
            ("man ls", "everything ls can do"),
        ]),
        unix("nano", "A simple text editor inside the terminal. Ctrl+O saves, Ctrl+X quits.", [
            ("nano ~/.zshrc", "edit a file"),
        ]),

        // Mac only commands
        cmd("open", "Open files, folders, links and apps like a double click.", [
            ("open .", "open the current folder in Finder"),
            ("open file.pdf", "open a file with its default app"),
            ("open -a Safari https://apple.com", "open a link in a specific app"),
            ("open -R file.txt", "show the file in Finder"),
        ]),
        cmd("pbcopy", "Copy text from the terminal to the clipboard.", [
            ("pwd | pbcopy", "copy the current path"),
            ("pbcopy < notes.txt", "copy a whole file"),
        ]),
        cmd("pbpaste", "Paste the clipboard into the terminal.", [
            ("pbpaste > notes.txt", "save the clipboard to a file"),
            ("pbpaste | wc -w", "count the words you copied"),
        ]),
        cmd("caffeinate", "Keep your Mac from sleeping.", [
            ("caffeinate -d", "keep the display on until Ctrl+C"),
            ("caffeinate -t 3600", "stay awake for one hour"),
            ("caffeinate -i make build", "stay awake while a command runs"),
        ]),
        cmd("say", "Let your Mac speak text out loud.", [
            ("say \"Build finished\"", "great at the end of long commands"),
            ("long-task; say done", "get notified when something is done"),
        ]),
        cmd("mdfind", "Spotlight search from the terminal.", [
            ("mdfind -name invoice", "find files by name"),
            ("mdfind -onlyin ~/Documents tax", "search inside one folder"),
        ]),
        cmd("networkQuality", "Apple's built in internet speed test.", [
            ("networkQuality", "test download and upload speed"),
        ]),
        cmd("softwareupdate", "Check for and install macOS updates.", [
            ("softwareupdate -l", "list available updates"),
            ("softwareupdate -ia", "install all updates"),
        ]),
        cmd("screencapture", "Take screenshots from the terminal.", [
            ("screencapture -i shot.png", "select an area"),
            ("screencapture -T 5 shot.png", "wait 5 seconds first"),
        ]),
        cmd("sips", "Resize and convert images.", [
            ("sips -Z 800 photo.jpg", "make the longest side 800 pixels"),
            ("sips -s format png photo.heic --out photo.png", "convert HEIC to PNG"),
        ]),
        cmd("textutil", "Convert text documents.", [
            ("textutil -convert txt file.docx", "Word to plain text"),
            ("textutil -convert html notes.rtf", "RTF to HTML"),
        ]),
        cmd("ditto", "Copy folders or make zip files the Mac way.", [
            ("ditto -c -k --keepParent folder folder.zip", "zip a folder like Finder does"),
            ("ditto source/ backup/", "copy a folder with all metadata"),
        ]),
        cmd("pmset", "Power and battery settings.", [
            ("pmset -g batt", "battery status"),
            ("pmset displaysleepnow", "turn the screen off"),
        ]),
        cmd("diskutil", "Manage disks and drives.", [
            ("diskutil list", "show all disks"),
            ("diskutil eject /Volumes/USB", "eject a drive"),
        ]),
        cmd("defaults", "Read and change hidden app settings.", [
            ("defaults read com.apple.dock", "show Dock settings"),
            ("defaults write com.apple.screencapture location ~/Desktop/Shots", "change where screenshots go"),
        ]),
        cmd("killall", "Quit an app or restart a part of macOS.", [
            ("killall Finder", "restart Finder"),
            ("killall Dock", "restart the Dock"),
        ]),
        cmd("osascript", "Run AppleScript, for example to show notifications.", [
            ("osascript -e 'display notification \"Done\" with title \"Terminal\"'", "show a notification"),
            ("osascript -e 'set volume output volume 30'", "set the volume"),
        ]),
        cmd("xattr", "Show or remove hidden file attributes.", [
            ("xattr -l file", "list attributes"),
            ("xattr -dr com.apple.quarantine App.app", "fix “app is damaged” for apps you trust"),
        ]),
        cmd("du", "See how much space folders use.", [
            ("du -sh *", "size of everything in this folder"),
            ("du -sh ~/Library/Caches", "size of one folder"),
        ]),
        cmd("lsof", "See which files and ports are in use.", [
            ("lsof -iTCP -sTCP:LISTEN -n -P", "everything listening on a port"),
            ("lsof -i :3000", "who is using port 3000"),
        ]),
        cmd("system_profiler", "Detailed information about your Mac.", [
            ("system_profiler SPHardwareDataType", "chip, memory, serial number"),
            ("system_profiler SPDisplaysDataType", "connected displays"),
        ]),
        cmd("history", "See the commands you typed before.", [
            ("history 20", "the last 20 commands"),
            ("history | grep git", "search old commands"),
        ]),

        key("Ctrl + A", "Jump to the start of the line."),
        key("Ctrl + E", "Jump to the end of the line."),
        key("Ctrl + U", "Delete the whole line before the cursor."),
        key("Ctrl + K", "Delete everything after the cursor."),
        key("Ctrl + W", "Delete the word before the cursor."),
        key("Ctrl + R", "Search through commands you typed before. Press again for older matches."),
        key("Ctrl + L", "Clear the screen but keep what you typed."),
        key("Ctrl + C", "Stop the running command."),
        key("Ctrl + D", "Close the shell, or exit a program waiting for input."),
        key("Ctrl + Z", "Pause the running command.", [("fg", "continue it again")]),
        key("⌘ + K", "Clear the whole Terminal window including the scrollback."),
        key("Option + Click", "Move the cursor to where you click in the current line."),
        key("Tab", "Complete file names and commands. Press twice to see all options."),
        key("↑ and ↓", "Go through the commands you typed before."),
        key("!!", "Repeat the last command.", [("sudo !!", "run the last command again as admin")]),
        key("!$", "Reuse the last word of the previous command.", [("mkdir new && cd !$", "step into the folder you just made")]),
        key("cd -", "Go back to the folder you were in before."),
        key("Drag and drop", "Drag a file from Finder into the terminal to paste its full path."),
    ]
}
