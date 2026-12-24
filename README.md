<div align="center">

# Shelfie

**Your own terminal shortcuts, in one nice little Mac app.**

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)
![SwiftUI](https://img.shields.io/badge/Swift-SwiftUI-orange?logo=swift)
![License: MIT](https://img.shields.io/badge/license-MIT-blue)

[Website](https://zeaiso.github.io/shelfie) · [Download](https://github.com/zeaiso/shelfie/releases/latest) · [Docs](docs/overview.md)

</div>

![Shelfie, showing a list of shortcuts and the code it creates](docs/assets/screens/my-shortcuts.png)

I kept writing little shortcuts for my terminal. Open this folder in my editor, jump to that project,
run my usual git routine. A few months later I never remembered what I had made or how.

So now they all live in one app where I can see them, change them and turn them on or off.

The app has four tabs:

* **My Shortcuts** for the ones you made
* **Ideas** with over 80 ready made shortcuts you can add with one click, plus your own folders
* **Terminal Basics**, a cheat sheet for everyday commands like `ls` and `cd`, keyboard tricks, and every command installed on your Mac
* **Found in Shell**, which finds the aliases you already have so you can bring them in

Your shortcuts also show up in Apple's **Shortcuts** app, Spotlight and Siri. Run them without a terminal,
put them on a hotkey, or pass their output to Apple Intelligence. [See how](docs/shortcuts-app.md)

Sort your shortcuts into groups, run them right from the menu bar, use them in zsh, bash and fish, and export them to another Mac.

Work on a Mac but use Linux at home? The file Shelfie writes works there too. [Take your shortcuts with you](docs/linux.md)

A few ideas of what you can make:

| You type | What happens |
|---|---|
| `projects` | jumps into your projects folder |
| `here` | opens the folder you're in with Finder |
| `update` | updates everything installed with Homebrew |
| `myip` | shows your public IP address |
| `serve` | starts a quick web server in the current folder |
| `ports` | lists which apps are using which ports |
| `note buy milk` | saves a quick note you can read later with `note` |
| `timer 25` | speaks "Time is up" after 25 minutes |
| `copyssh` | copies your public SSH key, ready to paste into GitHub |

## Install

```bash
brew tap zeaiso/shelfie https://github.com/zeaiso/shelfie
brew trust zeaiso/shelfie
brew install --cask shelfie
```

Or by hand:

1. Download the **Shelfie .dmg** file from the [latest release](https://github.com/zeaiso/shelfie/releases/latest)
2. Open it and drag **Shelfie** into **Applications**
3. Open Shelfie and click **Connect** once. Done.

Rather build it yourself? See [Getting started](docs/getting-started.md#build-it-yourself).

## Docs

* [Getting started](docs/getting-started.md)
* [The app](docs/the-app.md)
* [Shortcuts, Spotlight and Siri](docs/shortcuts-app.md)
* [Shortcut types](docs/shortcut-types.md)
* [How it works](docs/how-it-works.md)
* [On Linux](docs/linux.md)
* [FAQ](docs/faq.md)
* [Contributing](docs/development.md)
* [Changelog](docs/changelog.md)

## License

[MIT](LICENSE)
