# Helm

Helm is a keyboard launcher for macOS. Press one hotkey in any app, type a few letters, and run the result.

![The Helm launcher with a calculator answer](docs/images/launcher.png)

Helm is a native app written in Swift 6 and AppKit. It uses no web view, no account, and no sync. The idle memory budget is 100 MB with every feature on.

## Features

| Feature | What it does |
|---|---|
| Root search | Finds applications, commands, and quicklinks with fuzzy matching. It ranks results by how often and how recently you use them. |
| Calculator | Answers arithmetic, percentages, unit and currency conversion, time zones, and dates in the search field. |
| Translate | Translates `<text> in <language>` in the search field, with Apple Translation offline or an AI model. |
| Clipboard history | Keeps text, links, colors, images, and files. You can pin an entry, paste it, or paste it as plain text. |
| Snippets | Saves text that you use often. A keyword expands to its snippet in any app. |
| Quicklinks | Opens a saved link with arguments that you type in the search field. |
| Window management | Moves the front window to a half, third, quarter, or sixth of the screen, to another display, or into a saved layout. |
| Window switcher | Lists the open windows and switches to the one that you select. |
| File search | Searches files through Spotlight, with typo matching and Quick Look. |
| Menu bar search | Searches the menu items of the front app and runs the one that you select. |
| Emoji and symbols | Shows a grid picker and pastes into the previous app. |
| Color picker | Picks a color from the screen and converts color values that you type. |
| Floating notes | Opens a Markdown notes window that floats above other apps. |
| AI chat | Has a chat window and a quick chat in the launcher. It works with Anthropic, OpenAI-compatible servers, and the local Claude Code CLI. |
| System commands | Runs lock, sleep, restart, shut down, trash, volume, appearance, and disk commands. |
| Kill Process | Lists processes with CPU and memory use and stops the one that you select. |
| Hyper key | Turns Caps Lock into ⌃⌥⌘⇧. |
| Mouse scrolling | Makes a mouse wheel smooth or reverses it, with rules for each app. |

Each command can have an alias, a global hotkey, and a place in Favorites.

## Requirements

- macOS 26 or later on Apple silicon
- Xcode with the macOS 26 SDK. Helm is built and tested with Xcode 27.2.
- XcodeGen and SwiftLint: `brew install xcodegen swiftlint`

## Build

Helm has no release download. Build it from source.

```sh
git clone https://github.com/aljanshere/helm.git
cd helm
scripts/build.sh CODE_SIGN_IDENTITY=- HELM_ERROR_REPORTS_DSN=
open DerivedData/Build/Products/Release/Helm.app
```

`scripts/build.sh` generates the Xcode project, fetches the pinned tree-sitter grammars, and makes a Release build. The two arguments change that build:

- `CODE_SIGN_IDENTITY=-` signs the app ad hoc, which means with no certificate.
- `HELM_ERROR_REPORTS_DSN=` turns off error reports. See [Privacy](#privacy).

macOS ties each permission grant to the signature of the app. An ad hoc signature changes on every build, so macOS drops the grants after each rebuild. To keep the grants, create a self-signed code signing certificate named `Helm Dev` in Keychain Access. Then run `scripts/build.sh` without `CODE_SIGN_IDENTITY=-`.

## Use

On the first launch, Helm shows a short setup for the hotkey and the permissions. The default hotkey is ⌥Space.

| Keys | Action |
|---|---|
| ⌥Space | Show or hide the launcher |
| ↵ | Run the primary action of the selected result |
| ⌘K | Show the other actions of the selected result |
| ⌘1 to ⌘9 | Run that result |
| Tab | Ask the AI about the text in the search field |
| Esc | Go back, or hide the launcher |
| ⌘, | Open Settings |

`docs/spec.md` lists every shortcut.

## Permissions

When you first use a feature that needs a permission, Helm asks for it.

| Feature | Permission |
|---|---|
| Root search, quicklinks, calculator, color picker, notes, file search, clipboard history | None |
| System commands | Automation for System Events and Finder |
| Window management, window switcher, menu bar search, Hyper key, mouse scrolling, paste into the previous app | Accessibility |
| Snippet keyword expansion | Input Monitoring and Accessibility |

## Privacy

Helm keeps its data in SQLite files under `~/Library/Application Support/com.aljan.helm/`. API keys for AI providers stay in the Keychain. Clipboard history skips a copy that its app marks as concealed or transient, and every copy from Passwords and Keychain Access.

Helm uses the network in these cases:

- AI chat sends your messages to the provider that you set up.
- Translate uses Apple Translation offline. For a language pair that Apple Translation lacks, it sends the text to the AI provider that you set up.
- The calculator fetches currency rates from `open.er-api.com` and caches them for a day.
- A Release build sends crash, hang, and error reports to the Bugsink server that `project.yml` names. A report holds no interpolated string: only literals, numbers, and error types. A build with an empty `HELM_ERROR_REPORTS_DSN` sends no reports.

## Performance budgets

Each budget has a probe in `scripts/verify`. `docs/spec.md` lists all of them.

| Budget | Limit |
|---|---|
| Hotkey to panel visible | p50 ≤ 25 ms, p95 ≤ 50 ms |
| Keystroke to results drawn | p95 ≤ 16 ms |
| Launch to ready | ≤ 500 ms |
| Idle memory, every feature on | ≤ 100 MB |
| Idle CPU | ≤ 0.1% |

## Development

`scripts/check.sh` runs the three steps that GitHub Actions runs on every pull request:

1. `scripts/lint.sh` runs `swiftlint --strict`.
2. `scripts/test.sh` runs `swift test`.
3. `scripts/build.sh` makes the Release build.

| Path | Content |
|---|---|
| `Sources/HelmCore` | Logic with no AppKit, tested by `Tests/HelmCoreTests` |
| `Sources/NotesCore`, `Sources/NotesUI` | The floating notes module |
| `Sources/ErrorReports` | The error report client |
| `App` | The AppKit app target, generated from `project.yml` |
| `Packages/Grammars` | The tree-sitter grammars that highlight code |
| `scripts/verify` | The driver for live interface and performance tests on a test machine |
| `docs/spec.md`, `docs/plan.md` | The product spec and the build plan |

## Acknowledgements

- [GRDB.swift](https://github.com/groue/GRDB.swift) for SQLite
- [FuzzyMatch](https://github.com/ordo-one/FuzzyMatch) for search matching
- [swift-markdown](https://github.com/swiftlang/swift-markdown) for notes
- [SwiftTreeSitter](https://github.com/tree-sitter/swift-tree-sitter) and the tree-sitter grammars for code highlighting
- [Inter](https://rsms.me/inter/) and [JetBrains Mono](https://www.jetbrains.com/lp/mono/), under the SIL Open Font License
- Unicode CLDR for the emoji names and keywords

## License

Helm is free software under the GNU General Public License, version 3. See [LICENSE](LICENSE).
