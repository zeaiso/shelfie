# Changelog

What changed in each version of Shelfie, newest first. Every version is on the
[releases page](https://github.com/zeaiso/shelfie/releases), and Shelfie tells you when a new one is out.

## 0.3.1

December 24, 2026. Fixes for what a review of the redesign found.

* **Try It** and **Get Output** tell you when the command was killed, and no longer lose its last lines
* Running from the menu bar only says it worked when your terminal took the command. An app that can't open shows its error
* The import confirmation counts Windows line breaks as lines, and shows where the app of an app shortcut is
* **Try It** opens an app shortcut with the files you type, or the current folder, like typing it would
* **Try It** says what to fix first, and **Run** is off for a shortcut with an error in the Terminal look too
* After moving a shortcut to another group or deleting it, the editor shows one you can see
* **Usage** shows every word a command needs, also when it only reads the second one
* The **New Shortcut** preview follows the current folder switch
* Idea cards open with the keyboard
* The welcome screen names the shells that are connected
* New screenshots on the website

## 0.3.0

December 24, 2026. The redesign, built from Figma designs by [Tringin](https://github.com/Tringin).

**A new look.** A cleaner window with three columns: your groups, your shortcuts, and the one you picked.
When **My Shortcuts** is still empty, a welcome screen shows you where to start.

**Your own groups.** Name them however you like, pick any color (a hex code works too), and reorder or
rename them whenever you want. A group stays, also while it is empty.

**Ideas as topics and cards.** **Ideas** are sorted into topics, and every idea opens as its own page
before you add it.

**A New Shortcut sheet that checks first.** It tells you right away when a name is taken or can't be used,
and shows what typing the shortcut will do before you create it.

**A menu bar launcher.** Search your shortcuts and run them from the menu bar. Open it from any app
with ⌥⌘S. Shortcuts that open an app can take a folder or file along.

**The Terminal look.** A switch at the top left of the toolbar turns the whole window into a terminal:
a folder tree, tabs, the shortcut as the shell function it becomes, and **Try It** to run it right there.

**Terminal Basics with tabs.** Examples you can turn into a shortcut with one click, and a warning
next to risky commands like `rm` and `sudo`.

**Smaller things**

* **Settings** are sorted into tabs
* **Try It** and **Get Output** stop everything the command started, also what it put in the background,
  and cut off endless output
* A note with Windows line breaks, for example from an imported file, always stays a comment in `~/.shelfie.sh`
* What the import confirmation can't show you comes in turned off

## 0.2.0

December 18, 2026

**Every command on your Mac, explained.** **Terminal Basics** lists every command installed on your Mac,
read live and grouped by where it came from: macOS, Homebrew or somewhere else. Click one and Shelfie reads
its manual page for you.

**Your shortcuts on Linux.** Mac at work, Linux at home? Copy `~/.shelfie.sh` over and load it from your
`~/.bashrc`. [Here's how](linux.md)

**Updates.** Shelfie checks GitHub once a day and tells you when there's a new version.
**Shelfie › Check for Updates** checks right away, and you can turn it off in **Settings**.

**Homebrew.** Install with `brew install --cask shelfie` after adding the tap.
See [Getting started](getting-started.md).

**Smaller things**

* **Ideas** and **Terminal Basics** show how many entries they have
* `~/.shelfie.sh` is refreshed when Shelfie starts, so updates reach your terminal right away

## 0.1.0

December 18, 2026. The first public release.

* **My Shortcuts:** shortcuts that open the current folder in an app, jump to a folder or run a command, sorted into groups
* **Ideas:** over 80 ready made shortcuts, plus one for every folder you have
* **Terminal Basics:** a cheat sheet for everyday commands, Mac only commands and keyboard tricks
* **Found in Shell:** finds the aliases already in your shell files and imports them
* **Menu bar:** run any shortcut from the menu bar in Terminal or iTerm
* **zsh, bash and fish:** connect one or all. Shelfie adds a single line and keeps a backup
* **Shortcuts app, Spotlight and Siri:** run your shortcuts from anywhere and pass their output to Apple Intelligence
* **Export and import:** take your shortcuts to your next Mac
