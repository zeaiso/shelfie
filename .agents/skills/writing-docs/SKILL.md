---
name: writing-docs
description: Write or edit Shelfie's README, the doc pages in docs/*.md, website copy and GitHub release notes in the owner's style. Use whenever text for users is written or changed.
---

# Writing for Shelfie

## Hard rules

* **No dashes in prose.** No em dash, en dash or " - " between clauses. Use a period, a comma or a colon.
  Dashes inside code and command flags (`ls -la`) are fine.
* **Never name specific editors** like PhpStorm or VS Code in examples. Say "your editor" or use
  shortcuts like `projects`, `here`, `update`, `myip`, `serve`, `note`, `timer`, `copyssh`.
* **Keep the README short**: intro story, four tabs, example table, Install, Docs links, License.
  Details go into `docs/`.
* Don't add a section that defends or justifies the project ("why not dotfiles?"). The owner decided
  against it. The intro story about forgetting shortcuts is enough.
* Don't claim nothing like Shelfie exists. Similar alias apps exist. If comparing, say what you checked.
* The changelog is `docs/changelog.md` (also a page on the website). Every release gets an entry at the top,
  the same text as the GitHub release notes without the Install part. No issue templates: the owner removed
  them on purpose.
* Never include private details (Apple ID email, Team ID).

## Voice

Plain, friendly, first person where it's the owner's story. Short sentences. Explain what happens for
the user ("opens the folder in Finder") rather than how it's built. Bold the UI names: **My Shortcuts**,
**Ideas**, **Terminal Basics**, **Found in Shell**, **Settings**, **Shelfie › Check for Updates**.

The story, in the owner's words: they set up shortcuts on the work Mac and again on their own computer,
kept losing track of what they made and how, and got mad thinking they were getting forgetful.
It wasn't them, the shortcuts had no home. Mac at work and Linux at home is a real use case: see `docs/linux.md`.

## Doc pages

Order (also the side menu and the "Next:" links): getting-started, the-app, shortcuts-app,
shortcut-types, how-it-works, linux, faq, development. `overview.md` is the docs home.
The first `# Heading` of a page becomes its title (shown big in the header).

## Release notes

```markdown
## What's new

**Bold lead.** One or two sentences on what users can do now.

**Smaller things**
* ...

## Install

Download **Shelfie-X.Y.Z.dmg**, open it and drag Shelfie into Applications. Signed and notarized by Apple.
macOS 14 or newer, Apple silicon and Intel.
```

Include the three Homebrew lines when install changed. Only list changes since the last tag.
