# Helm product spec

Helm is a personal macOS launcher for Aljan, with the features he picked on 2026-11-17. It is native Swift 6 and AppKit, runs on macOS 26 and later on Apple silicon, and has no account, sync, telemetry, or extension runtime. The build plan is `docs/plan.md`.

Evidence labels used below. **[V]** means verified by reading code or measuring live. **[I]** means inferred from code or docs. **[U]** means unverified, and the plan PR named next to it settles it before shipping.

## Goal

Open Helm with one hotkey from any app, type a few letters, and run the thing you meant, with the window, keys, and ranking this spec defines. Helm must open fast and stay small in memory (it targets 100 MB, where a WebView launcher uses 350 to 450 MB).

## User

One user, Aljan, on his own Macs (an M4 Pro on macOS 27.2.1 with three displays, one of them the built-in 1512 by 982 notch screen). He types in English and Azerbaijani layouts. He reads English at B1 level, so every user-facing string is short and plain.

## Scope for v1

Each row lists the plan PR that builds it.

| Area | What v1 ships | Plan PR |
|---|---|---|
| Core shell | Launcher panel, global hotkey, focus and screen rules, root search, app launch, navigation stack, ⌘K action panel, footer, toasts, HUD, Settings window, menu bar item, launch at login, light and dark appearance | H00 to H05 |
| Command configuration | Per-command alias, per-command hotkey, favorites, enable and disable | H05 |
| Quicklinks | Create, search, open, edit, delete; inline arguments; fallback commands | H06, H07 |
| Color picker | Pick Color from the screen; color values typed in root search | H08 |
| System commands | Lock, sleep, restart, shut down, log out, screen saver, empty and open trash, appearance, mute, volume, media keys, hide, unhide, quit, and restart apps, show desktop, hidden files, Stage Manager, eject disks | H09, system-commands-batch |
| Floating notes | The standalone notes app's window, absorbed as a module | H10 |
| Calculator | Arithmetic, percentages, functions, unit conversion, time zones, and dates inline in root search | H11 |
| Translate | `<text> in <language>` translated inline in root search, by Apple Translation offline or the Translate AI model | translate-card |
| Window management | Halves, thirds, fourths, quarters, sixths, maximize (also almost, height, width), center, reasonable size, larger and smaller, move to an edge, fullscreen, displays, restore; layouts with a preview | H12, window-layouts |
| Window switcher | Switch Windows list of open windows | H13 |
| Kill Process | List processes with CPU and memory, sort, search by name or PID, kill and force kill | kill-process |
| Menu bar search | Search Menu Items of the frontmost app | H14 |
| Emoji and symbols | Grid picker that pastes into the previous app | H15 |
| File search | Search Files command over Spotlight | H16 |
| Hyper key | Caps Lock as ⌃⌥⌘⇧ | H17 |
| Mouse scrolling | Smooth and reverse a mouse wheel system-wide, with per-app rules | After v1 |
| Clipboard history | Text, links, colors, images, files; pin; paste; plain-text paste | H18 |
| Snippets | Create, search, paste, and keyword expansion in any app | H19 |
| AI chat | Chat window, Quick AI from root search, Ask AI fallback | H20 |

## Non-goals for v1

- Third-party extensions and an extension store. The runtime choice (JavaScriptCore or a Node host) waits until after v1.
- Script commands, calendar, focus sessions, dictation, Apple Shortcuts, cloud sync, accounts, and telemetry.
- Custom themes, Theme Studio, and Interface Size.
- The "screen with active window" and "primary screen" presentation modes. Helm always opens on the screen under the mouse.
- Search history on ↑ at the list edge, number hints beside the rows, and auto-switching the input source.
- Clipboard OCR, snippet and quicklink import, and a quicklink library.

## Core data shapes

These names are binding across the codebase. Field lists are the minimum. Each shape replaces a set of scattered conditionals with one structure: the registry replaces per-feature branches in root search, the panel state machine replaces show and hide flags, and the rank key replaces a comparator written as nested `if` statements.

### Identity and the command registry

Every feature module exports one static table of commands. The app merges the tables at launch into `CommandRegistry`. Root search, the Settings commands table, hotkeys, and fallbacks all read the registry. No feature adds a branch to root search.

```swift
struct ItemID: Hashable, Sendable { let raw: String }      // "app:<bundle id>", "cmd:<command id>", "quicklink:<ulid>"
struct CommandID: Hashable, Sendable { let raw: String }   // "helm.clipboard-history"

struct Command: Sendable {
    let id: CommandID
    let title: String
    let subtitle: String?
    let icon: IconRef
    let keywords: [String]
    let mode: CommandMode
    let fallback: FallbackSupport          // .none or .takesQuery
    let permissions: Set<Permission>
}

enum CommandMode: Sendable {
    case view(ScreenKind)                  // pushes a screen on the navigation stack
    case noView(EffectID)                  // runs, then hides the panel or shows a toast
}

struct CommandRegistry { let commands: [CommandID: Command] }
```

### Root items, preferences, and frecency

```swift
struct RootItem: Sendable {
    let id: ItemID
    let title: String
    let subtitle: String?
    let keywords: [String]
    let icon: IconRef
    let kind: ItemKind                     // typeLabel and typePriority derive from kind
}

enum ItemKind: Sendable {
    case application(AppRecord)            // label "Application", priority 5
    case command(CommandID)                // label "Command", priority 4
    case quicklink(QuicklinkID)            // label "Quicklink", priority 3
}

struct ItemPreferences: Sendable {         // persisted per item
    let item: ItemID
    var alias: Alias?                      // lowercase a-z, 0-9, and spaces
    var hotkey: KeyCombo?
    var favoriteOrder: Double?             // nil means not a favorite; fractional index
    var isEnabled: Bool
    var fallbackOrder: Double?             // nil means not a fallback
}

struct FrecencyRecord: Sendable {
    let item: ItemID
    var frecencyDate: Double               // seconds since 1970; the score is derived from it
    var searchTerms: [String]              // last 3 unique terms
    var openedAt: Date
}

struct KeyCombo: Hashable, Sendable { let keyCode: UInt16; let modifiers: Modifiers }
```

### Search results and the rank key

```swift
struct Match: Sendable { let field: MatchField; let score: Int; let ranges: [Range<Int>] }
enum MatchField: Sendable { case alias, title, subtitle, keyword, bundleID }

struct RankKey: Comparable, Sendable {     // compared field by field, first difference wins
    let exactAlias: Bool
    let exactSearchTerm: Bool
    let exactTitle: Bool
    let aliasPrefix: Bool
    let searchTermPrefix: Bool
    let fuzzyScore: Int
    let frecency: Double
    let typePriority: Int
    let collationKey: String
}

struct RankedItem: Sendable { let item: RootItem; let match: Match?; let key: RankKey }

enum InlineResult: Sendable { case translation(TranslationCard), calculator(CalcResult), color(ColorValue) }

enum SectionKind: Sendable {
    case inline, favorites, suggestions, commands, applications, results, fallback(term: String)
}

struct ResultSection: Sendable { let kind: SectionKind; let title: String; let rows: [Row] }
```

### Panel state machine

The panel has one state value. A pure reducer turns events into a new state and a list of effects. The AppKit panel runs the effects. Unit tests drive the reducer with no window.

```swift
enum PanelState: Equatable, Sendable {
    case hidden(popToRootAt: Date?)
    case shown(actionRanAt: Date?)          // when a command last ran without closing the window
}

enum PanelEvent: Sendable {
    case hotkey(Date)
    case resignedKey(toOwnChildWindow: Bool, at: Date)
    case escape(EscapeContext, at: Date)
    case popToRootRequested                // ⌘Esc
    case close(PopToRootKind, at: Date)    // .default or .immediate
    case commandRan(closesWindow: Bool, at: Date)
    case helmWindowOpened(at: Date)        // notes commands and Settings
    case timerFired(Date)
}

enum PanelEffect: Sendable {
    case show, hide, handFocusBack, clearSearch, popToRoot, popScreen
    case scheduleTimer(Date), cancelTimer
}

func reduce(_ state: PanelState, _ event: PanelEvent) -> (PanelState, [PanelEffect])
```

### Navigation stack and screens

```swift
struct NavigationStack: Sendable { var screens: [Screen] }   // empty means root search

struct Screen: Sendable {
    let command: CommandID
    var content: ScreenContent
    var searchText: String
    var selection: RowID?
    let openedByHotkey: Bool               // Esc on this screen closes the panel
}

enum ScreenContent: Sendable { case list(ListModel), grid(GridModel), form(FormModel) }
```

### Actions

```swift
struct Action: Sendable {
    let id: String
    let title: String
    let icon: IconRef?
    let shortcut: KeyCombo?
    let style: ActionStyle                 // .regular or .destructive
    let kind: ActionKind
}

enum ActionKind: Sendable {
    case perform(EffectID)
    case submenu([ActionSection])
    case inline(InlineEditor)              // .aliasField or .hotkeyRecorder
}

struct ActionSection: Sendable { let title: String?; let actions: [Action] }
```

The first action of a row is the primary action (↵). The second is the secondary action (⌘↵).

H03 ships `Action` with `id`, `title`, and `shortcut` only. `icon`, `style`, and `kind` arrive with the first action that needs them (a destructive action, a submenu, or an inline editor). An action's `id` names its effect, such as `copyPath` in `AppAction`.

### Feedback and permissions

```swift
struct Toast: Sendable { let style: ToastStyle; let title: String; let message: String? }  // .pending, .success, .failure
struct HUD: Sendable { let title: String }

enum Permission: Hashable, Sendable { case accessibility, inputMonitoring, automation(bundleID: String) }
enum PermissionStatus: Sendable { case granted, denied, notDetermined }
```

### Feature records

```swift
struct AppRecord: Sendable { let bundleID: String?; let url: URL; let name: String; let displayName: String }
struct Quicklink: Sendable { let id: QuicklinkID; var name: String; var link: LinkTemplate; var openWith: String? }
struct LinkTemplate: Sendable { let raw: String; let parts: [TemplatePart] }   // .text(String) or .placeholder(Placeholder)
enum Placeholder: Sendable {
    case argument(name: String, defaultValue: String?)
    case clipboard, date, time, datetime, day, uuid, cursor
}
struct ClipboardEntry: Sendable {
    let id: String                         // ULID
    let kind: ClipboardKind                // .text, .link, .color, .image, .file
    var title: String?
    let text: String?
    let sourceBundleID: String?
    let contentHash: String                // SHA-256 of the primary representation
    let firstCopiedAt: Date
    var lastCopiedAt: Date
    var copyCount: Int
    var pinnedPosition: Double?
}
struct Snippet: Sendable { let id: String; var name: String; var text: String; var keyword: String?; var language: SnippetLanguage }
struct EmojiRecord: Sendable { let value: String; let name: String; let keywords: [String]; let category: EmojiCategory; let rank: Int? }
enum WindowCommand: CaseIterable, Sendable { /* see Window management */ }
struct WindowRecord: Sendable { let pid: pid_t; let windowNumber: CGWindowID; let title: String; let appName: String; let isMinimized: Bool }
struct MenuItemRecord: Sendable { let path: [String]; let shortcut: MenuShortcut?; let isEnabled: Bool }
struct FileResult: Sendable { let url: URL; let name: String; let parentPath: String; let lastUsed: Date? }
struct ChatThread: Sendable { let id: String; var title: String; let createdAt: Date; var updatedAt: Date }
struct ChatMessage: Sendable { let id: String; let thread: String; let role: ChatRole; var text: String; let createdAt: Date }
```

### Who owns what at runtime

The main actor owns `PanelState`, `NavigationStack`, the visible results, and every window. Root ranking runs on the main actor, because about 1,000 items rank in under 1 ms. Work that can block runs elsewhere, and each one owns its data alone:

- The `AppIndex` actor scans application folders and hands the main actor an immutable `[AppRecord]` snapshot.
- File search runs one search at a time on its own serial queue. Each keystroke stops the running search's queries before it starts the next one.
- Event taps for snippets, the Hyper key, and mouse scrolling run on one dedicated thread with its own run loop, so a busy main thread never times a tap out. The mouse scrolling smoother's 120 Hz timer runs on the same run loop, and its settings reach that thread as one value under a lock, so a smooth scroll never waits on main.
- GRDB's `DatabasePool` serializes writes and runs reads concurrently. No other code opens the database file.

## Window and visual tokens

All values are points at zoom 1.

### Launcher panel configuration [V]

| Property | Value |
|---|---|
| Class | `LauncherPanel`, an `NSPanel` subclass |
| `styleMask` | `[.titled, .nonactivatingPanel, .fullSizeContentView]`, set once in `init` and never changed |
| `isFloatingPanel` | `true` |
| `level` | `.modalPanel` (8), set after `isFloatingPanel` |
| `collectionBehavior` | `[.transient, .ignoresCycle, .canJoinAllApplications]` |
| `tabbingMode` | `.disallowed` |
| `isMovable`, `isMovableByWindowBackground` | `false`, `false` (Helm moves the panel itself, see Drag and remembered place) |
| Title bar | `titleVisibility = .hidden`, `titlebarAppearsTransparent = true`, traffic-light buttons hidden |
| `animationBehavior` | `.none` |
| `isOpaque`, `backgroundColor` | `false`, `.clear` |
| `canHide` | `false` |
| Hidden state | `alphaValue = 0`, `ignoresMouseEvents = true`, ordered out |
| `canBecomeKey` | `true` |
| `canBecomeMain` | `false` |
| Size | 750 by 475 |
| Corner radius | 26, continuous curve |

The app is `LSUIElement`, so it starts with the `.accessory` activation policy, and it never switches the policy. Switching from `.regular` back to `.accessory` makes macOS slide the whole menu bar up and back for about 0.13 s, which a recording measured at about 9 px on every Settings close and on about 1 in 10 AI chat closes. So Settings, onboarding, AI chat, and Notes open with no Dock icon and no ⌘Tab entry, the menu bar keeps showing the app the user came from, and their keys (⌘N, ⌘W, ⌘Q, ⌘Z, ⌘X, ⌘C, ⌘V, ⌘A) still work through the main menu's key equivalents. Settings, onboarding, and AI chat activate Helm as they open. An `.accessory` app stays active after its window closes, so when a Helm window that had the keyboard closes, the keyboard goes to the front one of Settings, onboarding, AI chat, and the notes window still on screen, and Helm activates for it; with none left, it goes back to the app that was frontmost before the window opened, or, if that app quit meanwhile, to the app owning the frontmost window (Finder when there is none), so Helm never stays active with no window.

### Material

Every Helm window sits on one `GlassSurface`, whose glass Settings › Theme picks for all of them (see Theme page): the launcher, the notes window, the three ⌘K panels, the AI Chat panes, the Settings window, the model picker cards, the confirm alert, the dropdown picker, and the footer tooltip. A surface that is not its window's content view is a `ThemeSurface`. The glass pills (the footer pills, the toast, the HUD, the AI input bar) keep the system glass under both choices. **Clear**, the default, is each surface's look of before: the `PanelSurface` below, or untinted system glass for the AI Chat ⌘K and the model picker. **Dark** is an `NSGlassEffectView` tinted black at 45% in dark mode and white at 35% in light mode, with a black gradient from 64% at the top to clear at the middle over it in dark mode. A glass change swaps only the glass under the window's content, so an open window changes at once and keeps its focus. Every other Helm panel (⌘K, confirm alert, the Notes ⌘K) sits on one `PanelSurface`: `NSVisualEffectView` with `material = .popover`, `blendingMode = .behindWindow`, and `state = .active`, under a tint of black at 40% in dark mode and white at 40% in light mode (both ⌘K panels use the popover tint below), with the 26-point continuous corner (18 for ⌘K). The window frame draws the 1-point edge, and the system draws the shadow. Every `PanelSurface` carries a rounded `maskImage` of its corner, so the window server shapes a borderless window's shadow to the corners instead of the rectangle; without it the ⌘K panel showed a square corner behind its rounded one [V live].

The Notes actions panel floats over the notes window, which has the same surface, so on that surface alone it would melt into the window. Its `PanelSurface` is the popover kind: a tint of white at 6% in dark mode and 60% in light mode, so it reads lighter than the window, and a 1-point inner edge of white at 14% (black at 12% in light mode).

The target surface reads 76 over a white backdrop and 20 over a black one in dark mode, and 244 over white and 191 over black in light mode. Without a tint, `.popover` reads 127 and 34 in dark mode and 236 and 148 in light mode, so a 40% tint in both modes lands on the target over both backdrops, within 1 [V helm-vm2, 2026-11-20]. Over the desktop the launcher surface lands within 2 of the target in dark mode. The 35% dark tint read 2 to 3 too light, and the 60% light tint read 21 too light over black. Footer pills use `NSGlassEffectView`. When the panel is not key, the pills drop their glass and the pill content drops to 40% opacity, and the frame edge and the shadow change with them. A child window that takes the keyboard for the launcher (the picker, ⌘K, the confirm alert) must not cause that, and the launcher can never be main, so `LauncherPanel` answers AppKit's private `hasKeyAppearance` getter with `keepsKeyLook`: true while the panel is key or shows a child window that can become key. With the picker or ⌘K open, every launcher pixel outside the child's shadow, the picker's trigger, and the search caret is the same as with it closed [V m1-vm2, 2026-11-23]. `AIChatWindow` answers the same way: it stays main under its model picker and action list, but its glass close button outside the toolbar dimmed without it. AppKit turns the text caret on and off only when that look changes, so both windows update their caret when they become or resign key (`updateCaret`): while a child is key, only the child's caret blinks [V helm-vm2, 2026-11-24].

### Layout

| Part | Token |
|---|---|
| Header | Height 64, horizontal padding 16, gap 12, no bottom hairline [V, the target root panel on Aljan's Mac] |
| Logo | SF Symbol `helm`, 22 by 22, `textTertiary` |
| Search field | Height 32, Inter 18 at weight 350, letter spacing −0.1, line height 32 |
| Placeholder | "Search for apps or commands…" in `textPlaceholder`; when the selected item has arguments, the item's title |
| Caret | `textPrimary` in every panel field, not the accent color: an accent caret made the first key of each query about 5 ms slower at p95 [V m1-desk, 2026-11-24]. The text selection takes Settings › Theme's accent at 45 %, or the system selection color while the accent is System |
| Back button | Pushed screens only, 22 by 22 `chevron.left`, `textSecondary`, tooltip "Esc to go back, ⌘Esc to go to root search"; under the pointer a round `fg5` fill and a `textPrimary` glyph, within one frame |
| Icon buttons | Every borderless icon button outside Settings (`HoverButton`: the back button, the compact favorites, Quick AI's header buttons, AI Chat's round + and ⌘) lights like the back button. A button that hides, or whose window hides, under the pointer drops the hover. The Notes format pills take the 5 % fill and a primary glyph under the pointer; the onboarding buttons add half their own light on top (`HoverHighlightStyle`). All switch within one frame, as the footer buttons do |
| Loading bar | 1-point line at the header bottom, a moving gradient, 1.5 s per cycle |
| List padding | 8 on every side |
| Scroll padding | 64 at the start, 52 at the end, so rows never hide under the footer pills |
| Scroller | Overlay only, even when macOS shows scroll bars always, so it never takes a column and rows span the list's full width with a mouse attached. A knob and no track: 6 wide with round ends, 3 from the list's right edge in the list padding, white at 40% in dark mode and black at 40% in light mode (reads 118 over 27 and 146 over 244). It runs from 3 under the search header to 2 above the footer, shows while the list scrolls, and hides about 1.3 s after the last scroll step, as macOS hides overlay scrollers [V helm-vm2, 2026-11-20] |
| Footer fade | The list fades out over its bottom 70 points, so a row under the footer reads as covered: opacity 100% at 70 above the bottom edge, 65% at 60, 43% at 50, 28% at 40, 15% at 25, and 5% at the edge. A gradient mask on the results scroll view |
| Top fade | Rows fade out as they scroll up under the search header. At rest at the top the fade is off, so the first section title stays whole, and it grows in over the first 24 points of scroll to full strength: opacity 100% at 24 below the list's top edge, 90% at 16, 82% at 8, 78% at 6, and 0% at the edge. The target fades over 0 to 88 below the panel top, 72% at the header's bottom edge, because its list runs on under the header; Helm's list stops at the header, so it matches the target below the header within 0.06 and fades out in its first 6 points instead of cutting a row off [V helm-vm2, 2026-11-20]. The same gradient mask |
| Row height | 38; 124 for the Translate, Calculator, and Color rows |
| Row radius | 10 |
| Row inner padding | 8 horizontal |
| Row icon | A 22 by 22 slot, gap 12 to the title. Tiles and symbols fill it; app and file icons draw at 27 by 27 on the same center, so their artwork, inside the icon's transparent margin, is as big as a tile |
| Running app | The type label reads "Running" instead of "Application", in `textSecondary`; no dot |
| Title | Inter 13 weight 400, `textPrimary`, letter spacing +0.1, single line with tail truncation |
| Subtitle | Inter 13 weight 400, `textSecondary` |
| Alias badge | Height 18, minimum width 18, padding 6, radius 6, `surfaceToken` fill, Inter 13 `textSecondary`; a space shows as "␣" |
| Hotkey keycaps | Shown on the selected row only; height 18, minimum width 18, font 10, padding 0 by 4, gap 2, 1-point inset border in `borderToken` |
| Type label | Right side, padding-left 16, Inter 13 `textSecondary`: "Application", "Command", or "Quicklink" |
| Hover | `selection5` fill on the one row under the pointer, never on a row behind a footer pill; it follows the pointer through a scroll, and fades back over 70 ms when the pointer leaves. An arrow key, new rows, or the panel hiding clear it |
| Selection | `selection10` fill |
| Disabled row | 30% opacity |
| Section header | 32 high: 13 above the 12-high title, 7 below it, Inter 11 `textSecondary`. The first header is 16 high, with no gap above, so its title starts 5 below the search bar and the first row 24 below it |
| Separator | 1 point, 8 above and below, `separator` |
| Empty state | Centered image 100 by 78, 24 gap, then "No Results" in Inter 13 `textSecondary` |
| Empty list | A list screen that holds no items at all (Search Snippets, Search Quicklinks) shows one `EmptyStateView` across the whole width instead, centered on the panel: a window shape (80 by 52, radius 4, `surface`) under a 40-point `magnifyingglass` in `textSecondary` with a `border` tint inside its ring, then 36 below it the title in Inter 13 medium `textSecondary` ("No Snippets Found"), 8 below a description in Inter 13 `textTertiary` on 16-point lines, and 22 below a create button (36 high, 17.5 padding, radius 10, `surface` fill with the 2-point `focusRing`, Inter 13 medium `textPrimary`). The header hides its field and drops typed keys, so the first Esc goes back. The footer shows only the create pill, such as **Create Snippet** ↵ or **Create Quicklink** ⌘N. ↵, the pill, or the button opens the create form [V helm-vm, 2026-11-21] |

### Footer and toasts

The footer is two floating glass pills, not a bar. The footer area is 44 high, absolutely positioned at the panel bottom, with 8 points of inset on the left, right, and bottom.

| Part | Token |
|---|---|
| Pill | Height 36, padding 4, fully rounded, minimum width 36; an empty pill is hidden |
| Left pill at root | A 28-point round button inside the 36-point pill. A click or ⇧⌘K opens the About menu: the ⌘K panel anchored 8 points inside the launcher's bottom-left corner, over the pill, with the header **Helm v<version>**, **Settings** (⌘,), and, after a separator, **Quit Helm**, which has no keys. ⇧⌘K or ⌘K closes it |
| Tooltip | Hovering the left button shows **About Menu** in Inter 11, then filled ⇧⌘K keycaps (`fg10`, no border, 2 apart) centered in a 147 by 30 popover-surface child window of the launcher with radius 10: text from x 10, keycaps from x 83 at y 6 to 24. It sits centered over the button with its bottom 2 points above the pill. It shows 266 ms after the hover starts and fades in over 150 ms on the default curve (0.25, 0.1, 0.25, 1), visibly from its first frame to 95% in about 100 ms; leaving or clicking hides it at once [V reference, 60 fps] |
| Left pill on a pushed screen | The screen's icon and navigation title |
| Right pill | The primary action's title and an ↵ keycap, then **Actions** and a ⌘K keycap. A form shows only its submit title and ⌘↵ keycaps, because ⌘K has no actions there. A click on either half runs its keys: the primary action, or ⌘K. The open action list covers the pill, and a click outside the list closes it. The later clicks of a double click run nothing. Each half is an accessibility button named by its title |
| Action button | Height 28, minimum width 28, padding 6, gap 4 (2 between keycaps), title Inter 12, icon 18 by 18, fully rounded; hover `fg5` and pressed `fg10`, each switched within one frame with no fade. A launcher that opens under a resting pointer hovers the button under it at once, and the left button then shows its tooltip |
| Toast | Replaces the left pill with the same pill shape; styles pending (spinner), success (green glow), and failure (red glow) |
| Toast timing | A toast that was hidden fades in while it slides 5 points down into place over 300 ms, ease-out, as the target does; one that replaces a showing toast swaps in one frame. Success and failure are gone 3 s after they show, the last 200 ms a fade; pending stays until replaced. Under Reduce Motion it shows at once. Every timing lives in `Motion` (App/Theme) |
| HUD | A pill in its own window at level 101, shown with `orderFrontRegardless` after the panel hides, centered horizontally on the panel's screen with the 36-point pill's bottom edge 158 points above the bottom of the screen frame. It stays fully visible 1.2 s, then fades out over about 1 s with an ease-out curve. Target, measured live on 2026-11-18: a 218x52 HUD window with its bottom 150 points above the screen frame's bottom, alpha 1 from 0.08 s to 1.27 s after ↵, alpha 0 at 2.25 s [V]. The 8-point shadow margin inside that window is inferred from 52 − 36 [I] |

### ⌘K action panel

| Property | Value |
|---|---|
| Window | `ActionPanelWindow`, an `NSPanel` child of the launcher panel, `canBecomeKey = true` |
| Width | 350 [V live] |
| Maximum height | 280; the panel fits its rows up to that height |
| Radius | 18 |
| Anchor | Its bottom-right corner sits 8 points inside the launcher panel's bottom-right corner [V live] |
| Search field | Height 40, padding 16, placeholder "Search for actions…"; "Search…" inside a submenu [V]; it sits at the bottom of the panel, under a 1-point hairline; the field is 350x40 and its bottom edge is the visible panel's bottom edge [V, measured live 2026-11-18] |
| Row height | 36, a 16-point symbol on the left (`ActionIcons`, by action id, in the title color or red for a destructive action), the title 24 points from the row's left edge, shortcut keycaps on the right; while any shown row has a symbol, every title keeps that column |
| Section title | 24 high (6 above the 11-point title, 6 below), so the first row starts 32 points below the panel's top |
| Rows | Rows span the panel less 8 points each side; the scroller is always the overlay kind, so it never takes a column from the rows |
| Surface | The popover tint of `PanelSurface`, a lighter fill than the launcher's, with a lit 1-point edge: white at 16% along the top and bottom and 2.5% at the sides in dark mode (80% and 15% in light mode), blending over 18 points [V helm-vm2] |
| Open and close | It takes the keyboard on its first frame and fades in over 70 ms, ease-out, starting the turn after it orders in, so the layout of its first frame does not eat the fade. Closing hands keys and clicks back to the launcher at once and fades it out over 120 ms. The target fades in over about 67 ms and out over about 100 ms [V reference, 60 fps]. AI Chat's ⌘K uses the same window and fades the same way; the Notes ⌘K fades in and closes in one frame, because closing resets its views. Under Reduce Motion both show and hide at once. Hiding the launcher hides it at once |
| Destructive actions | Red title, confirmation alert before running |
| Filtering | Fuzzy; while filtering, sections flatten into one list without titles |
| Pointer | Moving the pointer onto a row selects it, with the selection fill; there is no separate hover fill. Rows that scroll or open under a still pointer leave the selection alone. ↑ and ↓ go on from the selected row, and ↵ runs it |
| Arrows | When a scroll moved the selected row out of view, ↑ starts from the last fully visible row and ↓ from the first, instead of scrolling back to the selection |
| Scroll | The list opens, and starts each submenu and new filter, at its top; a trackpad or wheel scroll stops at its ends, with no bounce |
| Close | Esc clears its search first, then pops a submenu, bringing back the search text and scroll it had and selecting the row that opened it, then closes; a click outside, a resize, or deactivation closes it |

Opening ⌘K moves key focus to the child panel. The launcher's resign-key handler ignores a resign whose new key window is its own child, so the launcher stays visible, and it keeps its key look (see Material).

### Colors

Helm follows the system appearance. Opacity tokens are the foreground color at that alpha.

| Token | Dark | Light |
|---|---|---|
| Foreground | `#FFFFFF` | `#000000` |
| Accent | `#4FA3F8` | `#138AF2` |
| Red | `#FF6363` | `#B12424` |
| Orange | `#FF9217` | `#C75D07` |
| Yellow | `#FFC531` | `#F8A300` |
| Green | `#59D499` | `#006B4F` |
| Blue | `#56C2FF` | `#138AF2` |
| Purple | `#A485FF` | `#6A3DEC` |
| Magenta | `#CF2F98` | `#9A1B6E` |
| Window base | `#262626` | `#FFFFFF` |

`textPrimary` is fg 100%. `textSecondary` is fg 60%. `textTertiary` is fg 40%. `textPlaceholder` is fg 40%. `separator` is fg 10%. `borderToken` is fg 20%. `surfaceToken` is fg 10%. `selection5` is fg 5%. `selection10` is fg 10%. The focus ring is 2 points at fg 30%.

Every editable field on every screen but the launcher's forms (argument fields, the alias field, the hotkey recorder, AI Chat's search, folder and instructions, and the Settings text fields) uses one field look, `FieldBox`: a `selection5` fill, a 1-point `borderToken` edge, radius 8, and height 34 for one line (30 for argument fields in the search bar). While the focus is inside a field, its edge becomes the 2-point fg 30% focus ring. No field shows the system accent focus ring [V, measured on the target's chat settings fields: fill fg 5%, edge fg 20%, focused edge 2 points at fg 30%, radius 8, height 34]. Search fields (AI Chat's **Search chats**, Settings' **Search settings...** and **Search Commands**) are 34-point pills with a magnifier; they share the same fill, edge, and focus ring. AI Chat's input bar is a pill with the same fill and a fainter `separator` edge, which focus does not change (see AI chat). SwiftUI fields in Settings draw the look with `FieldBoxStyle`. The Commands table's alias and hotkey cells are bare text (the prompts **Alias** and **Add Hotkey** in `textPlaceholder`) that take a radius-6 `selection5` fill, 24 points tall, under the pointer, and add the focus ring while they edit or record. The General page's hotkey recorder is the one other exception: a filled pill, `selection10` with no edge until it records, 24 points tall (`compactFieldHeight`), spelling its keys as one line of text (such as ⌥ ␣) instead of keycaps and as wide as that text (at least 80), beside 24-point buttons of the same fill. Switches in Settings stay native; their dropdowns are the shared picker (`PickerField`). Under the pointer a Settings button or recorder pill takes the `border` fill, and a sidebar or fallback row the launcher's `selection5` row fill; the target shows a hover fill only on its dropdown triggers, but every Helm control answers the pointer.

A launcher form (Create and Edit Quicklink, Create and Edit Snippet, Edit Entry) uses the form look, `FieldBox.Style.form` [V helm-vm2, 2026-11-21, measured on the target's Create Quicklink]. Its fields are white at 5% in both appearances, with radius 13 and their text 14 points in from the edge. Placeholders are `textPlaceholder`. The fill sits inside the edge, so the 1-point edge reads fg 20% over the panel and the focused ring reads fg 30%. The ring is 2 points, half inside the field and half outside. The field column is 362 points wide and centers in the panel, except in the snippet form, which uses two columns (see Snippets). Labels are Inter 11 `textSecondary`, end 23 points left of the fields, and center on the field's first line. The first field starts 7 points under the header, and one-line fields sit 56 points apart. A field can carry a hint under it, in Inter 11 `textSecondary` with its `{placeholders}` in the link color, 7 points under the field. A long-text field, such as a quicklink's **Link**, is 102 points tall and wraps one value. ↵ never adds a line there, and its text starts where a one-line field's does. A text area's first line starts there too. Its caret is `textPrimary`, as in a one-line field. A form's dropdown fills its field. It shows the value in `textPrimary` and a small bold chevron 14 points from the right edge, and it has no fill of its own while open. The footer shows only the submit button.

### Typography and icons

Helm bundles Inter Variable (OFL 1.1, from the official Inter release) and registers it at launch with `CTFontManagerRegisterFontsForURL`. The scale is 24/600, 18/600, 18/400 (the search field uses 350), 16/400, 13/400, 13/500, 11/400, and 8/400. At 18 points, letter spacing is −0.1 at weight 400, −0.11 at 500, and −0.12 at 600. At 13 and 11 points it is +0.1, +0.11, and +0.12. Font features are `liga`, `calt`, `kern`, and `ss03`, with `calt` off in list titles. Code uses JetBrains Mono 13.

A built-in command's icon is a white SF Symbol (12 points, medium, filled where the symbol has a fill, scaled down when its symbol image is wider or taller than 18 points, and drawn in the light appearance so it reads the same in dark mode) on a 22 by 22 tile with radius 6, filled with a top-to-bottom gradient from the tile color mixed 15% with white to the tile color [I]. Every built-in command has a tile, and its color comes from the command's group (`TileGroup`) through one table in `TileIcon`: gray (`#3A3A3C` dark, `#8E8E93` light) for Helm's own commands and Search Menu Items, red (the Red token) for system commands, pink (`#E5384F`) for AI, blue (`#0A84FF` dark, `#007AFF` light) for Clipboard History and Search Files, orange (`#E07800` dark, `#D47500` light) for Snippets, coral (`#FF7A5C`) for Notes and Emoji, green (`#28A745`) for Quicklinks, indigo (`#5E5CE6` dark, `#5856D6` light) for window management, and purple (`#AF52DE` dark, `#A347D1` light) for Pick Color. A quicklink with no Open With app shows the Quicklinks tile. `TileIcon` draws every tile once per symbol and group and caches it, so a Settings page shows the same tile in the sidebar and on its root search command. Content rows (clipboard entries, snippets, menu items, windows) keep their plain symbols or app icons. App icons come from `NSWorkspace.icon(forFile:)`, drawn once at 54 by 54 pixels (27 points at 2x) and cached in an `NSCache` keyed by path and modification date. Icons load off the main thread for visible rows only.

## Behavior

### Show

1. The hotkey handler runs on the main thread. If the panel is visible and key, it hides the panel instead (toggle).
2. Helm records where the keyboard was: its own key window, such as the floating notes window, or else the frontmost application, skipping its own process. Hiding the panel and paste actions return there.
3. Helm resolves the screen under the mouse with `NSMouseInRect(NSEvent.mouseLocation, screen.frame, false)`. If no screen matches, it uses the first screen.
4. Helm sets the frame. If the panel was dragged on this screen before, it opens at that place (see Drag and remembered place). Otherwise the window is 750 by 475. It is centered horizontally on `screen.frame`. The top edge sits `0.27 × (screen.frame.height − 475)` points below `screen.frame.maxY`, rounded. This gives 137 points on a 1512 by 982 screen and 163 points on a 1920 by 1080 screen [V live]. The notch safe area is not subtracted [V live]. On a screen shorter than 855 points the gap is `0.46 × (height − 475)` [I, from code].
5. Helm sets `ignoresMouseEvents = false` and `alphaValue = 1`, then calls `makeKeyAndOrderFront(nil)`. It never calls `NSApp.activate`. The previous app keeps the menu bar.
6. The search field becomes first responder with its text selected.
7. Helm cancels the pop-to-root timer.

The panel is built once at launch and kept ordered out at alpha 0, so showing it does no layout work beyond the frame change. Keys typed right after the hotkey reach the search field because the panel becomes key inside the hotkey handler, before the next event is read [I, H01]. Keys that arrive less than about 5 ms after the hotkey reach the previous app instead [V, 2026-11-18]. No human types that fast. Catching them needs an always-on key tap, which waits for H17 ([#3](https://github.com/aljanshere/helm/issues/3), closed).

### Drag and remembered place

- A mouse-down in the search bar (the top 64 points) or the bottom bar (the bottom 44 points) moves the panel, unless the point is on something that takes a click: a button, an editable or selectable text field, a text view, a list row, or a grid item. Images, labels, and empty list space below the rows move the panel.
- `LauncherPanel.sendEvent` catches that mouse-down and Helm follows the pointer with its own event loop until the button comes up, so the window stays `isMovable = false`.
- While dragging, a borderless window at level `.floating` draws the vertical and horizontal center lines of the screen under the pointer, behind the panel. A line is drawn at 35 % accent color, and at full accent color while the panel's center sits on it.
- When the panel's center comes within 8 points of a center line, it snaps onto it.
- The panel always stays fully inside the screen's `visibleFrame`, so the menu bar and the Dock never cover it. A panel larger than that keeps its top and left edges in.
- On release, Helm saves the place for that screen in the `settings` table, key `panel_positions`: a JSON object from the display UUID (`CGDisplayCreateUUIDFromDisplayID`) to the panel's top-left corner as a distance from the screen's top-left corner. It survives relaunch, and a screen that moves in the arrangement keeps its place. A screen with no saved place opens the panel at the default place. A saved place is clamped into the screen on each open, so a screen that got smaller still shows the whole panel.
- The root command **Reset Panel Position** (`helm.reset-panel-position`) deletes every saved place and, when the panel shows, animates it back to the default place and shows the toast "Panel Position Reset".
- The pure math (`PanelFrame.frame(for:visible:saved:)`, `offset(of:on:)`, `clamped(_:to:)`, `dragged(_:screen:visible:)`) lives in `HelmCore`.

### Compact window mode

With **Window Mode** set to Compact, the panel is the search bar alone while root search is empty: 750 by 64, with the same corners, material, edge, and shadow as the full panel, and no hairline under the search bar. `PanelSize` in `HelmCore` is the one place that decides the height, from the window mode, the query, whether a screen is pushed, and whether ↑ or ↓ revealed the list: compact only when the mode is Compact, the query is empty, no screen is pushed, and the list is not revealed; the full 475 otherwise.

- The panel opens at the place the full panel would open (the default place or the remembered one), cut to 64 high, so its top-left corner is the full panel's.
- The first typed character grows it to 475 in one step, with no animation, keeping the top-left corner, so it grows downward. If growing would cross the bottom of the screen's `visibleFrame`, it moves up to stay inside. Clearing the query (Backspace, or Esc with text) shrinks it back in one step.
- ↑ or ↓ in the empty compact panel reveals the list with the first row selected, and the search bar shows the Quick AI hint. A query ends the reveal, and every show starts compact again.
- ⌘K and ⇧⌘K in the empty compact panel do nothing, because no footer shows. ↵ and ⌘1 to ⌘9 act on root search's rows as in the full panel, so they run the favorites in order. While the panel is compact the selection is the top row, so ↵ runs the first favorite and ↓ reveals the list with that row selected, whatever was selected before the panel hid. The selected row shows no argument fields while compact; they show once the panel grows, as in the full panel. Running a favorite quicklink whose required argument is empty (↵, its number key, or a click on its icon) grows the panel, selects its row, and puts the caret in its first argument field, so ↵ after typing the value opens it; a favorite with no required argument runs at once.
- A pushed screen shows the full panel. Coming back to root brings back the query the screen covered, so the panel stays full until that query is cleared.
- Esc in an empty compact panel hides it, as in root search. Showing it again opens it compact.
- The content view keeps the full panel's height, pinned to the top, so the resize is a frame change and no layout work; the list, footer, and toasts sit below the window's bottom edge while compact.
- With **Show Favorites in Compact Mode** on and at least one favorite, the right of the compact search bar shows the favorites as 26 by 26 icons in favorite order, in place of the Quick AI hint: 4 apart, 18 from the right edge, vertically centered, with no hover look. An app icon's margin leaves about 21 points of artwork every 30 points, ending about 20 points from the edge [V, helm-vm2]. At most five show; past five, the fifth place is an `ellipsis` whose tooltip lists the other favorites' titles, each with its number key up to ⌘9. Each icon's tooltip is its title and its number key, such as "TextEdit ⌘1", and a click runs the favorite's primary action, as ↵ on its row. The icons are rebuilt only when the favorites change, not on show.

### Hide triggers

| Trigger | Result |
|---|---|
| Hotkey while visible | Hide |
| Panel resigns key to anything but its own child window (click outside, ⌘Tab, another app activates, Space switch) | Hide |
| Esc | See the Escape table |
| ⌘W, ⌘Q | Hide with the default pop-to-root, also while ⌘K is open |
| A command or action that closes the window | Hide; the pop-to-root rule records that an action ran |

Hiding sets `ignoresMouseEvents = true` and `alphaValue = 0`, then calls `orderOut(nil)`. Helm never calls `NSApp.hide`. After `orderOut`, AppKit makes a floating notes window key if one shows, even when another app is active, so the hide then gives the keyboard back to the place recorded at show: Helm's window that was key, or the other app. Two hides leave the keyboard alone: a resign, because the user already sent it elsewhere, and a command that shows a Helm window (Helm Notes, Create Note, Search Notes, Settings), because that window takes it [V, helm-vm2].

### Escape and back

Helm evaluates these rows top to bottom and runs the first that applies.

| Context | Esc result |
|---|---|
| The ⌘K panel is open | The ⌘K rules apply |
| The search field has marked (IME) text | The input method handles the key |
| The search field has text | Clear the text and stay open [V live] |
| The screen was opened by its command hotkey | Hide and pop to root immediately |
| A pushed screen | Pop one screen |
| Root search with an empty field | Hide [V live] |

⌘Esc pops to root. Backspace in an empty search field pops one screen. ⌘[ does nothing in v1. macOS 27 takes ⌘Esc for its Games overlay before the panel sees the key [V, helm-vm], so Helm registers ⌘Esc as a Carbon hotkey only while the panel shows.

### Pop to root

When the panel hides, Helm schedules a pop to root. The delay starts as the timeout setting (default 90 s, choices 0, 5, 15, 30, 60, 90, 120, and 180). If an action ran less than 2 s before the hide, the delay is at most 15 s. At root search with no arguments, the delay is at least 5 s. Showing the panel cancels the timer. Pop to root clears the search text, empties the navigation stack, and selects the first row. A close with `.immediate` pops at once.

### Keyboard shortcuts

| Keys | Action |
|---|---|
| ⌥Space | Toggle the launcher (default, configurable) |
| ↵ | Primary action |
| ⌘↵ | Secondary action |
| ⇧⌘↵ | Third action, such as Paste and Keep Window Open |
| ⌥↵ | Paste as plain text |
| ↑, ↓, ⌃P, ⌃N | Previous or next row. When a scroll moved the selected row out of view, the key selects the hovered row, else the first fully visible row (↓) or the last (↑) |
| ⌘1 to ⌘9 | Select that result, counted from the top of the list or grid, and run its primary action. See Number hints |
| Click | Select the row or cell and run its primary action; a double click runs it once. While ⌘K shows, a click on the launcher only closes ⌘K |
| ←, → | Previous or next cell in a grid; elsewhere the field moves its cursor |
| ⌘↑, ⌘↓ | Previous or next section |
| Esc | See the Escape table |
| ⌘Esc | Pop to root |
| ⌘K | Toggle the action panel |
| ⇧⌘K | Toggle the About menu |
| ⌘, | Open Settings |
| ⌘W, ⌘Q | Close the launcher |
| ⇧⌘F | Add to or remove from Favorites |
| ⇧⌘↑, ⇧⌘↓ | Move a favorite up or down |
| ⇧⌘D | Disable the command |
| ⇧⌘C | Copy (a file path, an answer, a value, or an app's bundle identifier) |
| ⌘E | Edit |
| ⌘D | Duplicate |
| ⌘. | Pin |
| ⌃X | Delete |
| ⌃⇧X | Delete all |
| ⌘Y | Quick Look |
| ⌘P | Open the filter dropdown |
| ⌘O | Open Recent Files of an app |
| ⌥⌘I | Show Package Contents |
| ⌥⌘C, ⌃⌘C | Copy an app's path or name |
| ⇧⌘H | Hide an app |
| ⌃⇧Q, ⌃⌥⇧Q | Quit or force quit an app |
| ⌘R | Restart an app |
| ⌘N | Create Quicklink from Search Quicklinks, Create Snippet from Search Snippets |
| Tab | Complete the selected row's path while root search holds a typed path, else Quick AI from root search, or the next argument field |
| ⇧Tab | The previous argument field |

`LauncherPanel.performKeyEquivalent` and the search field's `control(_:textView:doCommandBy:)` read one shortcut table. Neither handles a key while the field editor `hasMarkedText()`, so Return, arrows, and Esc reach the input method during composition.

### Number hints

Holding ⌘ alone for 0.25 s shows which number opens which result. Each of the first nine results of the list or grid, counted from the top as ⌘1 to ⌘9 count them, shows a keycap with its number while it shows whole above the footer pills. Section headers get no number. A list row's keycap stands at the row's right end, where the type label ends, and the label fades out before it; a short or empty label leaves room for it, so the row's hotkey and menu shortcut keycaps move left. A grid cell's keycap stands in its top right corner. The numbers follow the rows when the list scrolls, so a numbered row scrolled out of view or under the footer hides its keycap, and ⌘ with that number still runs it. Any key, another modifier, ⌘'s release, or the launcher losing key hides them, so a chord such as ⌘K or ⌘↵ pressed within 0.25 s never shows them. The keycaps fade and scale in and out over 0.12 s, and appear at once under Reduce Motion.

## Root search

### Item sources

- **Applications.** The `AppIndex` actor scans `/Applications`, `/Applications/Utilities`, `/System/Applications`, `/System/Applications/Utilities`, `~/Applications`, and `/System/Library/CoreServices/Applications`. It also lists the single app `/System/Library/CoreServices/Finder.app`, because that folder holds system helper apps. It reads the bundle identifier, `CFBundleName`, and the localized display name. Duplicates by bundle identifier keep the first path. On each panel show it compares the modification dates of those folders and rescans only the ones that changed.
- **Commands.** Every enabled command in `CommandRegistry`.
- **Quicklinks.** Every quicklink from the database.
- **System Settings pages.** `SystemSettingsCatalog` reads the settings extensions of the running macOS in `/System/Library/ExtensionKit/Extensions` once at launch, off the main thread, so a new macOS brings its own pages. It keeps each extension of the `com.apple.Settings.extension.ui` point that opens by `x-apple.systempreferences:<bundle id>`, with its localized display name as the title and its `alt_name` as a keyword. An extension that names several sidebar pages, such as Battery and Energy, gives one row per name, and a scene, such as iCloud in Apple Account, gives a row with the id `<bundle id>:<scene>` that opens `<bundle id>?<anchor>`, such as `…AppleIDSettings?iCloud`; on a Mac with no Apple Account it shows the Apple Account sign-in page. Pages that only a hidden default shows, such as Game Controllers, and the setup reminders extension (`FollowUpSettings`) stay out. A row's subtitle is "System Settings", its accessory "System Setting", its icon the extension's own, and ↵ (**Open System Setting**) opens that page. Pages do not show in the empty-query lists. `scripts/verify/settings-pages.sh` opens every page in a VM and prints the window it reached. Pages for hardware or an account the Mac lacks, such as Trackpad on a Mac without one, open System Settings without moving to the page.
- **Files.** Once typing pauses for 100 ms, a typed query of at least 3 characters starts the Search Files query on `kMDItemFSName` (same predicates and scope) off the main thread, because a query on every keystroke slowed the keystrokes. A new keystroke stops the running search, and only the newest search's rows land. They land as the queries find them, the first ones a few milliseconds after the pause. When they land, the selection moves to the top row unless the user moved it since the last keystroke; a row the user picked stays selected and keeps its place on screen. Until the last rows land, the earlier results whose names still hold the query keep showing, so the section never empties or shrinks while rows arrive. App bundles are left out, because they are already Results rows, and so is anything inside a `node_modules` folder or `~/Library`.

### Matching

Helm matches with FuzzyMatch (ordo-one, 1.4.x). It lowercases and NFC-normalizes the query and trims leading spaces. Fields are tried in this order, and the best field wins: alias (exact or prefix only, never fuzzy), title, subtitle when it differs from the title, keywords, and the bundle identifier when the query contains a dot. The matching mode (Smith-Waterman or edit distance) and the minimum score are chosen in H02 by a fixture of query and expected-top-item pairs, such as "ftime" to FaceTime and "vsc" to Visual Studio Code.

### Frecency

Helm uses this model [V].

- An item stores one `frecencyDate` in seconds.
- Its score at time `now` is `max(1, 2^((frecencyDate − now) / 864000))`. The half-life is 10 days.
- A visit sets `d = max(frecencyDate, now)`, then `s = max(1, 2^((d − now) / 864000))`, then `frecencyDate = now + 864000 × log2(s + 100)`. Each visit adds 100 to the decayed score, so a first visit scores 101.
- Helm records a visit 100 ms after an item opens, with the search text at that moment. A launch from a per-command hotkey records no visit.
- An item keeps its last 3 unique search terms. A term counts only while the item's score is above 1 and the item was opened in the last 17 days. A term matches when it equals the query, starts with the query, or is a prefix of the query at most 3 characters shorter. This cap keeps a learned term from latching forever.
- **Reset Ranking** in ⌘K deletes the item's frecency row.

### Order for a typed query

`RankKey` compares these fields in order. The first difference decides.

1. Exact alias match.
2. Exact match of a stored search term.
3. Exact title match, ignoring case and diacritics.
4. Alias prefix match.
5. Stored search term prefix match.
6. Higher fuzzy score.
7. Higher frecency score.
8. Higher type priority (Application 5, Command 4, Quicklink 3, System Setting 2).
9. Title in localized, numeric collation order.

### Sections

With an empty query, the sections are **Favorites** (by favorite order), **Suggestions** (at most 5 items with a score above 1 that are neither favorites nor bound to a hotkey, by frecency), **Commands** (A to Z), and **Applications** (A to Z). No item shows twice.

With a typed query, the sections are the inline results (**Translate**, which a Calculator answer hides, then **Calculator**, then **Color** [U]; no query parses as both of the last two today), then **Results**, then **Files** (at most 8, a name equal to the query first, then the query plus an extension, shortest first, then by fuzzy score on the name, then by last use), then `Use “<term>” with…`, in curly quotes, with a gear after it that opens the Commands settings. A file row shows the name, the parent folder with `~`, and the file's icon; ↵ opens it and ⌘K has the Search Files actions. The fallback section lists every enabled fallback command, by fallback order, that is not already in Results. The Calculator row is hidden when a Results title or alias starts with the query.

A typed path shows **Files**, then `Use "<term>" with…`, and leaves out Results, Calculator, and Color. Its Files rows are the folder's children, and it starts no Spotlight query. See Typed paths.

A query with a `/` that is not a typed path is part of a path, as copied from a terminal, such as `out/preview.mp4`. A name never holds a `/` and Spotlight cannot query the path, so **Files** asks Spotlight for the text after the last `/` as the name, with the same rules and the same 3 letter minimum as any query, and keeps only the files whose folder ends with the text before it at a `/`, ignoring case and diacritics: `out/prev` keeps `~/proj/out/preview.mp4` and not `~/other/preview.mp4` or `~/checkout/preview.mp4`, and `proj/out/prev` works too. The folder is read as a terminal prints it: `.` and empty parts drop out, and `..` drops the part before it or, at the start, drops out, so `./out/prev` (as `find .` prints it), `../out/prev`, and `out//prev` keep the same files as `out/prev`, and `./prev` keeps any folder. The rows rank by the name. A query with an empty or short name, such as `out/` or `1/2`, starts no Spotlight query, so Calculator still answers `1/2`. Each query hands over at most 200 names before the folder filters them, so a name held by more files than that can miss the typed folder's file.

### Typed paths

- A query is a path when, after leading spaces, it is `~`, starts with `~/`, or starts with `/`. Spaces inside it are kept. `~user` and names without a leading `/` are not paths.
- The folder is the text through the last `/`, with `~` expanded to the home folder and `.` and `..` resolved. The text after the last `/` is the prefix; a lone `.` means the folder itself. `~` alone names the home folder inside its parent.
- **Files** lists the folder's children whose names start with the prefix, ignoring case and diacritics, hidden files included. The exact name comes first, then the newest modification date, then the name. It shows at most 12 rows, about ten show at once. An empty folder with no prefix shows one row for the folder itself, so ↵ opens it. A path that matches nothing, or a folder that is missing or unreadable, shows only the fallbacks.
- Row: file icon, name, and the parent folder with `~` for the home folder, as in File search.
- `PathListingCache` keeps the last folder's children, so typing within one folder ranks at once. A keystroke rereads the folder off the main thread, one read per folder, at most once a second while the folder stays the same, and **Move to Trash** rereads at once. The same thread sorts the children by date and name, folds their names, and compares them with the shown listing, so a key on the main thread only walks the sorted names until 12 match. A read redraws only when the listing changed, and only once no key came for 0.1 s; while keys keep coming, the next key shows it. A redraw between two keys delayed the next one by about 20 ms in helm-vm. Tab first redraws a landed listing. While the typed folder's read is still in flight, Tab waits for it without holding the main thread: the read redraws at once when it lands, and Tab then completes, unless the field changed meanwhile. A folder with a read in flight starts no second one, so a slow or unmounted volume never blocks the panel or the reads of other folders. Each read logs `path_list_ms` and its entry count.
- Actions are File search's, with **Open in Terminal** after **Open With…** for a folder. ↵ opens a folder in Finder and a file in its default app. **Move to Trash** refreshes the list.
- Tab sets the field to the selected row's path as typed plus its name, with a trailing `/` for a folder, so the next Tab steps into it. An app or other package completes without the `/`. Tab never opens Quick AI while the field holds a path, and the header hint reads **Complete ⇥** in place of **Quick AI ⇥**. Tab does nothing when the field already reads the completion, the row is the typed folder itself, the folder is missing or unreadable, or the folder's read never lands, as on a hung volume.

## Command configuration

- **Favorites.** ⇧⌘F toggles. ⇧⌘↑ and ⇧⌘↓ reorder. Favorite order is a fractional index.
- **Alias.** ⌘K, then **Configure Command**, then **Set Alias** opens a text field inside the action panel. The alias is lowercase letters, digits, and spaces. It matches by exact or prefix only. It shows as a badge after the title. Typing an alias that belongs to an item with arguments, then a space, moves focus to the first argument field.
- **Hotkey.** **Set Hotkey** opens a recorder inside the action panel. It shows the keys live, saves 1.5 s after the last key change or at once on ↵, and Backspace clears it. Esc drops the pending keys. When recording ends any other way before the 1.5 s pass (⌘W, a click away, the window closing), the pending keys save, because the recorder already shows them as the hotkey. This holds for every recorder, the Settings ones included. A combination that another Helm command owns shows in red with the owner's name and an **Overwrite** action. The launcher hotkey cannot be overwritten. Keys that an enabled macOS shortcut holds (read with `CopySymbolicHotKeys` each time) are refused the same way with no **Overwrite**, such as "⌘Space is used by Spotlight"; macOS would take them before Helm sees them. A Globe (fn) shortcut, such as fn+⌃F, never blocks the same keys without fn, because Helm hotkeys carry no fn; only keys that always carry fn (arrows, F-keys, Home, End, Page Up, Page Down, forward delete) match their fn shortcut, so ⌃↑ stays refused. While a recorder records, Helm turns macOS's own shortcuts off with `PushSymbolicHotKeyMode`, so ⌘Space reaches the recorder instead of opening Spotlight. In Settings (General and Commands pages) and in the action panel recorder the reason shows in red on a line under the recorder, which keeps showing the saved keys, and keys the recorder never takes (⌘Q, ⌘Tab, a bare letter) or that `RegisterEventHotKey` refuses say "<keys> cannot be a hotkey", or name Spotlight or macOS when a macOS shortcut holds them. Tab and ⇧Tab with no pending keys are not recorded; they move focus to the next or previous control. Helm registers each hotkey with Carbon `RegisterEventHotKey`. A command opened by its hotkey records no frecency visit, and Esc on its screen hides the panel.
- **Enable.** ⇧⌘D disables a command. Disabled commands leave root search, hotkeys, and fallbacks. Settings re-enables them.
- **Settings, Commands page.** Every root item, on one card per kind, with its alias, hotkey, fallback checkbox, and enabled checkbox. Fallback order is drag to reorder.

## Settings, menu bar, and login

- **Settings window.** An `NSWindowController` owns a normal resizable `NSWindow` (titled, closable, miniaturizable, full-size content, title hidden), 800×786 points at first and at least 760×532 (760×480 below the toolbar), centered on open. Its content is a SwiftUI `NavigationSplitView` in an `NSHostingController`, with no sidebar button. Both columns draw the launcher panel's surface (`PanelSurface`), as AI Chat's panes do: the sidebar shows it, and the page covers it with AI Chat's chat pane fill (`chatPaneFill`). The sidebar is 232 points wide, with a **Search settings...** field on top that filters pages by title or by a setting on the page and shows **No Results** when none match, then Helm's own pages (General, Theme, Commands, Hyper Key, Permissions), then, 16 points lower, one page per feature that has settings (AI, Clipboard History, Snippets). A row is 32 points tall on a 34-point pitch, 10 points in from each edge: its page's tile (see Typography and icons), gray for Helm's own pages and the feature's color for a feature page, then the title in Inter 13. The shown page's row has the launcher's `selection10` fill at radius 10, and the row under the pointer `selection5`; no row takes the accent color. Root search's **Settings** command shows the General tile, and each page command shows its page's tile. Back and forward buttons in the toolbar over the page step through the pages visited. Each visit builds the page from the saved settings.
- **Settings pages.** A page is a column of cards 16 points in from the window's edges, 16 apart, that scrolls as one. A card is a radius-12 fill of the text color at 2.5 % with a `selection5` hairline between rows, 12 points in. A row puts its title (Inter 13) and an optional line under it (Inter 11, `textSecondary`) on the left and its control on the right, centered on the title's line; a row is at least 46 points tall, and its switch is the mini native switch, and the control centers on the title line without adding to the row's height. A card can carry a section title (Inter 13) above it. A feature page (AI, Clipboard History, Snippets) opens with its tile at 54 points, its title in Inter 24 bold, and a one-line summary, centered over the cards; Helm's own pages start with their first card. The Commands page opens with the fallback order on a **Fallback Commands** card, then its search field, then one card per kind of root item (Applications, Commands, Quicklinks). A kind's card starts with a 44-point header (a gray symbol, the kind's name, and a chevron that folds the card; a search unfolds every card), then 11-point `textSecondary` column labels (Name, Alias, Hotkey, and Fallback when a row of that card takes the query), then one 46-point row per item: its icon and title, the alias cell (86 points), the hotkey cell (100), the fallback checkbox (64), and the enabled checkbox at the end. The columns keep their widths and the name takes the rest, so the table never scrolls sideways. The checkboxes are 16-point radius-4 boxes in the text color, not the accent, with a stronger edge under the pointer.
- **Root search.** **Settings** (subtitle Helm) opens the window at the page it showed last, as ⌘, does. One command per page, **General Settings**, **AI Settings**, and so on, opens the window at that page. The page commands end in "Settings", so a query such as "ai" or "clipboard history" keeps the feature's own command on top as an exact title match.
- **General page.** Launcher hotkey recorder with a reset button that puts back ⌥Space, **Launch at Login**, **Show Menu Bar Icon**, the pop-to-root timeout, **Window Mode** (Default or Compact, key `window_mode`), and **Show Favorites in Compact Mode** (on by default, key `show_favorites_in_compact_mode`, enabled only in Compact). See Compact window mode. A new launcher hotkey registers at once and is saved in the `settings` table, so it holds after a relaunch.
- **Theme page.** One look for every Helm window, so all of them always look the same. **Appearance** is System (the default, follows macOS), Light, or Dark, for all of Helm (`NSApp.appearance`; onboarding stays dark). **Glass** is Clear (the default) or Dark (see Material). **Accent Color** is System (the default, follows the macOS accent color), Blue, Purple, Pink, Orange, Green, or Graphite, the macOS system colors of those names. The accent colors the text selection in the launcher's fields, its ⌘K, and Notes, the Notes caret, the switches in Settings and in the Notes settings, and the Notes on buttons, list markers, and checked boxes. Each choice is saved in the `settings` table (`theme_appearance`, `theme_glass`, `theme_accent`), shows at once in every open Helm window, and holds after a relaunch. Clear is the default because it keeps the launcher pixel for pixel as before, and because Dark's top shade takes the top of a window down to 18 over a desktop that reads 81, where Clear reads 30; next to the launcher, Notes looked flat and almost black [V m1-vm2, 2026-11-24].
- **Permissions page.** One row per permission with its live status and a **Grant** button that opens the matching System Settings pane.
- **Menu bar item.** An `NSStatusItem` with **Open Helm**, **Toggle Notes**, **Settings…**, and **Quit Helm**.
- **⌘Q.** ⌘Q never quits Helm. In the launcher it hides the panel as ⌘W does. In Notes, AI Chat, or Settings it closes or hides that window, as ⌘W does. **Quit Helm** in the About menu and the menu bar item has no keys, and choosing it quits as before: the Hyper mapping is removed, a running reply stops, and notes are saved.
- **Launch at login.** `SMAppService.mainApp.register()` and `unregister()`. The switch reads `SMAppService.mainApp.status` each time the page opens, because the user can change it in System Settings.

## Onboarding

- **When it shows.** Once, at the first launch on a new data folder. `HelmDatabase.open` writes `show_onboarding=true` to the `settings` table only when the database had no applied migration before it opened, so a data folder from before onboarding has no row and never shows it. Finishing it (**Open Helm**, or the launcher hotkey on Try it now), the close button, ⌘W, and ⌘Q set it to `false`. Quitting Helm while it shows leaves it `true`, so the next launch shows it again. The root command **Show Onboarding** (`helm.show-onboarding`) opens it at any time; while it shows, the command starts it again at Welcome. `HELM_SKIP_ONBOARDING=1` keeps it from showing at launch for that process; `helmctl launch` sets it unless the lane passes its own value.
- **Window.** A titled `NSWindow`, 1280 × 760 pt, centered by `center()`, with a hidden transparent title bar and only the close button. It is always dark (`.darkAqua`), whatever the system appearance. The surface is opaque: base `#080908` with an elliptical glow to `#202021` at the center, measured on the saved shots. Its content is SwiftUI in Inter. It hides the launcher and comes to the front as Settings does, with no Dock icon and no Helm menus in the menu bar.
- **Type.** Headline Inter 36 pt, weight 500, white at 85 %. Body Inter 16 pt, white at 50 %, about 20 pt line pitch. On the two-column steps a tag chip (Inter 14 pt weight 500, white at 75 % on white at 10 %, 23 pt tall, 7 pt radius, 8 pt side padding) sits above the headline.
- **Layout.** Welcome and Try it now are one centered column. Core Features and Permissions have the text column at x 56, 392 pt wide, centered top to bottom, and the media column from x 528 to 1264.
- **Motion.** A step change fades the new step in from 12 pt below, ease-out 0.33 s, measured from the saved step-change recording (motion from frame 16 to about 35 at 60 fps). The feature cards rise 32 pt and fade in, ease-out 0.35 s, each row 0.05 s after the one above. Reduce Motion turns both off.
- **Bottom bar.** 8 pt from the window's bottom and side edges. From step 2 a round back button (40 pt, white at 7 % with a white 10 % edge, a 12 pt semibold chevron) sits at the left. Then one dash per step, 6 pt apart, 20 pt after the back button (24 pt from the edge on Welcome): 14 × 3 pt at white 16 %, the current one 52 × 3 pt at white 90 %. Each dash is a button ("Go to welcome", "Go to features", "Go to permissions", "Go to launch") that jumps to its step. At the right, a capsule primary button 38 pt tall (Inter 15 pt weight 600, 24 pt side padding, white at 11 % with a white 8 % edge) with a ↵ keycap where ↵ runs it, and the step's own secondary as plain Inter 14 pt text 29 pt before it. There is no global Skip and Esc does nothing; the close button and ⌘W skip. Tab and ⇧Tab move through the step's controls, and Space presses the focused one.
- **Steps.**
  1. Welcome, centered: the `helm` symbol about 156 pt tall in a white-to-70 % gradient, "Welcome to Helm", "Let's show you around, and get you set up.", and one line on what Helm does. **Get Started ↵**.
  2. Core Features, "Out of the box": what Helm does, and that typing a feature's name tries it. The media column is a scrolling grid of ten 360 × 200 pt cards, two columns 16 pt apart, one per Helm feature: App Launcher, File Search, Calculator, Emoji, Clipboard History, Snippets, Notes, Quicklinks, Window Management, and AI Chat. A card is white at 3 % with a white 8 % edge and a 13 pt radius. It shows the feature's own command tile (58 pt) or, for App Launcher, the Finder, Safari, and System Settings icons (64, 76, 64 pt), over faint launcher rows of that feature, and its name in Inter 20 pt weight 500 at the bottom. The grid runs under the bottom bar. **Continue ↵**.
  3. Permissions, "Turn on the extras": a 704 pt list of 108 pt rows with a 40 pt tile, a 16 pt title and a 13 pt use. **Open at Login** has a switch that reads and sets `SMAppService.mainApp`, as Settings does, and starts as macOS reports it. Accessibility (window commands, paste, menu bar search, Hyper key) and Input Monitoring (snippet keywords) each show a green **Granted**, or a 156 × 32 pt **Grant Access** button that opens the same Privacy & Security URL as the permission screen. The status is read every second while the step shows. Helm uses no other permission. The step comes before Try it now because the recorder can pause macOS shortcuts only with Accessibility; without it ⌘Space opens Spotlight instead of showing its refusal. **Continue ↵**.
  4. Try it now, centered: "Press ⌥ + Space to open Helm from anywhere.", the keys in white. The launcher hotkey shows as big keycaps 20 pt apart with a "+" between: a modifier is 96 × 96 pt (12 pt radius, a dark top-to-bottom gradient, a white 20 % to 10 % edge) with its glyph (22 pt) at the top left and its name ("option", Inter 17 pt) at the bottom left; Space is a blank 360 × 96 pt key; another key shows its glyph. A fresh data folder starts at ⌥Space, the default hotkey. A click on the keycaps, or **Record Another Hotkey**, opens a 318 × 169 pt popover above them, with the keycaps on a white 7 % panel (16 pt radius, 40 pt side and 44 pt top and bottom padding) while it shows. The popover holds the Settings recorder, focused, saved through the same path, and a footer "Helm … Close Esc or ↵". Refusals show under the keycaps as in Settings: "Used by <owner>", "⌘Space is used by Spotlight" while Spotlight's shortcut is on (macOS shortcuts are paused while the recorder records), or "<keys> cannot be a hotkey". **Use ⌘ Space**, an underlined Inter 12 pt link under the keycaps, saves ⌘Space through the same path and hides once it is the hotkey. Pressing the launcher hotkey on this step, with the popover closed, finishes onboarding instead of opening the launcher over it; **Open Helm** does the same. On the other steps the hotkey opens the launcher as usual.
- **Finish.** The window closes, the keyboard goes back to the app the user came from, the launcher opens as if the hotkey were pressed once Helm has resigned active (a panel shown earlier loses key and hides when Helm resigns), and then full-screen confetti falls for about 2 s: a `CAEmitterLayer` in a borderless, click-through window at `.screenSaver` level on the onboarding window's screen. A 0.25 s burst over the screen's top 40 % throws strips (6 × 20 pt), slivers (2.5 × 22 pt), squares (12 pt), circles (9 pt), ellipses (7 × 13 pt), and triangles (13 × 12 pt) in Helm's tile colors (pink, green, blue, coral, purple, orange), about 225 pieces, out in every direction at 220 ± 200 pt/s with 700 pt/s² gravity, so they cover the screen at once and fall through all of it, spinning and fading; the window closes after 2.2 s. The duration comes from the saved finish recording, where pieces fall for about 2 s. Reduce Motion skips the confetti.

## Features

### Applications

- Row: app icon, display name, type label "Application", or "Running" while the app runs.
- ↵ **Open Application** with `NSWorkspace.shared.openApplication(at:configuration:)`, then hide.
- ⌘↵ **Show in Finder**.
- ⌘K lists five sections, in this order [B, read from the other launcher's built-in action table]:
  1. Under the app's name: **Open Application** (↵), **New Application Window**, **Open Recent Files…** (⌘O, only for an app with a bundle identifier), **Show in Finder** (⌘↵), **Show Package Contents** (⌥⌘I).
  2. **Add to Favorites** (⇧⌘F), and **Move Up** and **Move Down in Favorites** for a favorite.
  3. **Copy Path** (⌥⌘C), **Copy Name** (⌃⌘C), **Copy Bundle Identifier** (⇧⌘C, only for an app with a bundle identifier). Each copies and shows the HUD "Copied path to clipboard", "Copied name to clipboard", or "Copied bundle identifier to clipboard".
  4. **Configure Command**, **Reset Ranking**.
  5. While the app runs: **Hide Application** (⇧⌘H), **Quit Application** (⌃⇧Q, HUD "Quit <App>"), **Force Quit Application** (⌃⌥⇧Q, HUD "Force quit <App>"), **Restart Application** (⌘R). Always: **Disable Command** (⇧⌘D). A failure shows "Failed hiding <App>", "Failed quitting <App>", "Failed force quitting <App>", or "Failed restarting <App>". If the app quit while ⌘K was open, each of the four shows "<App> is not running" and does nothing else.
- **Show Package Contents** selects the bundle's `Contents` folder in Finder.
- **Restart Application** quits the app, waits up to 10 s for it to end, opens it again, and shows "Restarted <App>".
- **Open Recent Files…** is a submenu of the files macOS lists under the app's File › Open Recent, most recent first, each opening in that app. It shows for every app with a bundle identifier. Helm reads the files from the app's shared file list (`~/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments/<bundle id>.sfl4`, `.sfl3` before macOS 27) only when the action runs, because reading them when ⌘K opened made ⌘K about 10 ms slower in the VM. Files that no longer exist are left out. With none left, the HUD reads "No Recent Files" [U]. ⌘O on the row opens ⌘K at the submenu.
- **New Application Window** opens an app that is not running. For a running app it activates the app and presses the item of its menu bar whose shortcut is ⌘N, so it needs Accessibility [U]; without it the HUD reads "Helm Needs Accessibility Access", and an app with no ⌘N item shows "No New Window Command" [U].
- The other launcher shows New Application Window and Open Recent Files only on Windows; on the Mac I kept their titles and gave Open Recent Files its ⌘O. New Application Window has no shortcut, because ⌘↵ is Show in Finder on the Mac.
- Not built from the other launcher's app panel: Show Info in Finder (⌘I), Configure Extension, Enable Auto Quit, and Uninstall Application.

### Quicklinks

- Commands: **Create Quicklink** (form) and **Search Quicklinks** (list).
- The form has **Link** (a long-text field that takes the focus, with a hint that names `{argument}` and `{clipboard}`), **Name**, and **Open With** (a dropdown of the default browser and installed browsers). ⌘↵ or **Save Quicklink** saves, on Create and on Edit. A missing name or link shows an error under the field on submit. Line breaks at either end of a link are trimmed on save.
- Each quicklink is a root item with the type label "Quicklink". ↵ opens it.
- A link is a URL, a file or folder path, or a deeplink. Placeholders: `{argument name="query"}` (also `{argument}`, up to 3 per link, with an optional `default="…"`), `{clipboard}`, `{date}`, `{time}`, `{datetime}`, `{day}`, and `{uuid}`. Argument values are percent-encoded in URL links.
- A quicklink with arguments shows inline argument fields in the search bar when it is selected. Tab and ⇧Tab move between fields. ↵ with an empty required field shakes the panel.
- A quicklink with exactly one argument can be a fallback. It receives the query as that argument.
- A fresh install seeds **Search Google** (`https://www.google.com/search?q={argument name="query"}`) as the only fallback.
- Search Quicklinks actions: **Open** (↵), **Edit** (⌘E), **Duplicate** (⌘D), **Delete** (⌃X, with confirmation).
- H06 picked these details [U, not measured live]: the Open With dropdown starts with **Default** (the link's default app), then the default browser, the other browsers, and every other installed app, because a file link needs an app such as TextEdit. The form hides the search field and shows the back button. An empty required field shows "<Field> is required". Create pops to root with the toast "Created Quicklink"; Edit pops one screen with "Saved Quicklink"; Duplicate shows "Duplicated Quicklink"; Delete asks "Delete Quicklink" / "Are you sure you want to delete “<name>”?" with a red **Delete** and **Cancel**, then shows "Deleted Quicklink". Search Quicklinks lists every quicklink under a **Quicklinks** section, A to Z, with the link as subtitle and the placeholder "Search…". With an empty query, root search lists quicklinks in the **Commands** section.

- H07 picked these details [U, not measured live]:
  - An argument field's placeholder is the argument's `name` as written, or "Argument" for a plain `{argument}`. A name used twice in one link is one argument; each plain `{argument}` is its own. An argument with `default="…"` is optional and takes its default when empty.
  - In a URL link every filled-in value (arguments, `{clipboard}`, dates, `{uuid}`) is percent-encoded with only the RFC 3986 unreserved characters left as is, so a space becomes `%20`. A path link (starting with `/` or `~`) gets the values as typed.
  - `{date}` is the medium date style, `{time}` the short time style, `{datetime}` both, and `{day}` the weekday name, all in the user's locale. `{uuid}` is uppercase.
  - With argument fields showing, the search field shrinks to its text and its placeholder becomes the item's title. The fields keep their values while the same item stays selected and clear after a run. Backspace in an empty argument field moves to the field before it. Tab on the last field stays there.
  - The shake moves the panel ±12 points and back over 0.3 s.
  - A quicklink run from its own hotkey opens with its argument defaults (empty when there is none), without asking.
  - Search Quicklinks shows the argument fields too. A link with an unclosed brace or more than 3 arguments does not save, and a failure toast says why.
  - The Commands page shows the fallback checkbox only for an item that takes the query, and lists the fallbacks on the card above the table, where a drag sets their order.

### Color picker

- **Pick Color** is a no-view command. Helm hides the panel and shows the system loupe with `NSColorSampler`. A pick copies the color as uppercase `#RRGGBB` and shows the HUD "Copied Color #RRGGBB". Esc in the loupe cancels with no change.
- In root search, a query that parses as `#RGB`, `#RRGGBB`, `#RRGGBBAA`, `rgb()`, `rgba()`, `hsl()`, or `hsla()` shows a 124-high **Color** row with a swatch and the hex, RGB, and HSL forms. ↵ copies the hex.
- Permissions: none. Measured on 2026-11-18 in `helm-vm` with a build that holds no Screen Recording grant: the pick read `#FF6363` and no permission alert showed. The loupe runs in AppKit's own `ColorSampler.xpc` process [V].
- H08 picked these details [U, not measured live]:
  - The Color row shows an 84-point swatch, then the hex in 20-point text over the RGB and HSL forms.
  - ↵ on the row hides the panel and shows the same HUD as a pick, "Copied Color <hex>". A translucent color copies as `#RRGGBBAA`.
  - ⌘K on the row lists only **Copy Hex**, because a typed color is not a saved item: no favorite, alias, hotkey, or ranking.
  - A pick reads the color in sRGB, and a wide-gamut channel clamps to the nearest byte. A pick with a NaN or infinite channel copies nothing, like Esc.
  - While the loupe shows, Helm's hotkeys do nothing, the launcher hotkey included, so a click never samples a Helm window. Once a pick or Esc ends the loupe, or the loupe window is gone because its process died, the next hotkey press works.
  - A typed value with `nan`, `inf`, an exponent, a sign, or a number out of range is not a color, so root search shows no Color row for it.
  - Pick Color run from its own hotkey shows the loupe without opening the panel.

### System commands

| Command | Mechanism | Confirmation |
|---|---|---|
| Lock Screen | `SACLockScreenImmediate` from the private `login.framework` | No |
| Sleep | Apple Event `sleep` to System Events | No |
| Sleep Displays | `pmset displaysleepnow` | No |
| Restart | Apple Event `kAERestart` to loginwindow | Yes |
| Shut Down | Apple Event `kAEShutDown` to loginwindow | Yes |
| Log Out | Apple Event `kAEReallyLogOut` to loginwindow | Yes |
| Start Screen Saver | Open `ScreenSaverEngine.app` | No |
| Empty Trash | Apple Event to Finder | Yes |
| Toggle System Appearance | Apple Event to System Events, `appearance preferences` | No |
| Toggle Mute | Core Audio mute property of the default output device | No |
| Open Trash | Open `~/.Trash`, which Finder shows as the Trash window | No |
| Play / Pause, Next Track, Previous Track | The keyboard's media key event (`NX_KEYTYPE_PLAY`, `NEXT`, `PREVIOUS`), which the system sends to the app that plays | No |
| Turn Volume Up, Turn Volume Down | Core Audio main volume of the default output device, 5 points up or down | No |
| Set Volume, Set Volume to 0%, 25%, 50%, 75%, 100% | The same volume property, set to the percent | No |
| Hide All Apps Except Frontmost, Unhide All Hidden Apps | `NSRunningApplication` hide and unhide of every regular app but Helm and the front app | No |
| Quit All Apps, Quit All Apps Except Frontmost | `NSRunningApplication` terminate of every regular app but Helm and Finder (and the front app) | Yes |
| Restart Frontmost App | Terminate the front app, wait up to 10 s for it to quit, then open it again | No |
| Show Desktop | Run `Mission Control.app` with the argument `1` | No |
| Toggle Hidden Files | Flip Finder's `AppleShowAllFiles` preference, then `killall Finder`, as Finder reads it only at launch | No |
| Toggle Stage Manager | Flip `com.apple.WindowManager` `GloballyEnabled`, which the Window Manager follows at once | No |
| Eject All Disks | `NSWorkspace.unmountAndEjectDevice` for every visible ejectable or removable volume | No |

The front app is the one in front when the command starts, before a confirmation alert, so Quit All Apps Except Frontmost keeps the app the user was in. Both quit commands ask in an alert titled "Quit All Apps": "Are you sure you want to quit all apps?" with the button "Quit All", and "Are you sure you want to quit all apps except <app>?" with "Quit All Except <app>". Set Volume shows one required inline argument field, "Volume (0-100)", like a quicklink argument, and it can be a fallback. It takes a number from 0 with an optional `%`, rounds it, and caps it at 100, however long the number is. ↵ with the field empty shakes the panel, and other text shows the failure toast "Invalid volume". Its hotkey opens the panel on the Set Volume row with the caret in the field. The volume commands show the HUD "Volume set to N%" with the volume read back from the device. Next Track and Previous Track show "Playing next track" and "Playing previous track", Toggle Hidden Files shows "Hidden files shown" or "Hidden files hidden", Restart Frontmost App shows "Restarted <app>", and Eject All Disks shows "Disks ejected", or "No disks to eject" when none is mounted. Eject All Disks tries every disk; when some stay, the HUD names each, such as "Could not eject V76A: in use", and the others are still ejected [V, 2026-11-22 in `helm-vm2`]. Every system command row has the subtitle "System Actions". Measured on 2026-11-22 in `m1-vm2`: each command did what it says (volume, hidden and front apps, process ids, the Finder preference and pid, the Stage Manager strip, the mounted volumes, the MediaRemote command log) [V]. Toggle Bluetooth and Dismiss Notifications are left out: setting the Bluetooth power needs a private API, and closing notifications needs scripting of Notification Center's private interface.

All are no-view commands. Each hides the panel and runs. A failure shows a failure toast with the error text. Because the panel is already hidden, that toast is the HUD pill, as for a quicklink that fails to open [U, not measured live]. The power and Empty Trash commands ask in the confirm alert, titled with the command and with a red button of the same name, and the quit commands use the alert text above, all also when run from their own hotkey, which shows the panel under the alert [U, not measured live]. Every system command's icon tile is red [U, not measured live]. Apple Events go through `/usr/bin/osascript` in a child process, so a slow Finder never blocks the main thread. Apple Events need the Automation permission, which macOS asks for on first use. `Info.plist` carries `NSAppleEventsUsageDescription`. Every mechanism is [U] on 27.2.1 until H09 runs it.

### Floating notes

Helm absorbs Aljan's standalone notes app as two library targets, `NotesCore` and `NotesUI`, with their tests. Its app-layer files (`NotesPanel.swift`, `ActionPanelWindow.swift`, `WindowAutoSizer.swift`, `EditMenu.swift`) move into `App/Notes/`. The notes window keeps its own behavior and settings. Commands: **Helm Notes** (root search also finds it as "toggle notes" and "floating notes"), **Create Note**, and **Search Notes**. The notes hotkey becomes Helm's per-command hotkey on **Helm Notes**, so the `KeyboardShortcuts` dependency leaves `NotesUI`. Notes stay in their own database file, `notes.sqlite`, in Helm's data folder.

Why absorb and not link: the standalone notes app has no commits, so a SwiftPM path dependency would build Helm from an unversioned folder outside its repository. Its window code lives in its app target, not in its library products, so linking would still mean duplicating `NotesPanel`. Two apps would also mean two menu bar items and two hotkey sets. The cost of absorbing is that Helm's notes code and the standalone app can drift. The standalone app stops being the place where notes change.

The notes window is the one place where a whole window's content is SwiftUI (`NotesView` in an `NSHostingView`).

The notes window stays with Aljan while he works in other apps. It is a non-activating `NSPanel` at level `.floating` with `hidesOnDeactivate = false` and collection behavior `.canJoinAllSpaces`, `.fullScreenAuxiliary`, and `.canJoinAllApplications`, so clicking another app, a browser, a full-screen app, or another Space never hides it [V, helm-vm2]. Only Esc (with the default Escape setting), ⌘W, ⌘Q, the close button, and Helm Notes hide it. Helm Notes (⌥N, root search, the menu bar item's **Toggle Notes**) hides the window only while it is focused, meaning the window or its ⌘K panel, popover, or sheet has the keyboard. A window on screen but unfocused comes back to the keyboard instead [V, helm-vm2].

The window is a glass panel with corners of radius 28 and no traffic lights. It is a titled window whose title bar and buttons are hidden and whose content fills the frame, because AppKit gives the resize band outside the frame and the corner handles only to titled windows. Its glass is the launcher's, as Settings › Theme picks it (see Material); the Dark glass's values were measured against the reference. Its soft, wide shadow is drawn by a child window 80 points larger on each side, not by the system. These values were measured against the reference over the same backdrop in the VM [V live]. At first use it is 440 points wide, centered on the pointer's screen, with its top 20 points below the menu bar. It shows and hides with a 0.07 s fade, the duration measured on the reference [V live]. The user resizes it from all four edges and corners, from 2 points inside to 3 points outside the edge, between 420 and 620 points wide and at least 180 points tall, the limits measured on the reference [V live]. Hiding it, ending a resize, and quitting Helm save its size with its position in `notes.sqlite`, so the next show and the next launch reuse both [V].

The window shows on the screen Aljan works on: the screen under the pointer, the same rule the launcher uses. Helm Notes, Create Note, and Search Notes check it each time the window shows or comes back to the keyboard. When the window's screen (the one holding most of it, as AppKit picks `NSWindow.screen`) is the pointer's screen, nothing moves. Otherwise the window moves to the same place relative to the two screens' visible frames: its top-left corner keeps its fraction of the old visible frame's width and height from the top-left. It keeps its size, shrinks only where it does not fit, and is clamped inside the new visible frame. A window on a screen that is no longer connected is centered on the pointer's screen. The move is saved as any other frame, on hide, resize end, and quit. `NotesFrame.placed` holds the rule, with unit tests; the VM has one screen, so Aljan checks multi-screen behavior on his Mac.

Dynamic height is on by default: the window's height follows the text, keeping the top edge, between 128 and 860 points, rounded up to whole points. An empty note or one line is 181 points tall. Each body paragraph adds 28.3 points (a 20.3-point line and 8 points after it), and each wrapped line 20.3. The dynamic height button in the bottom bar, the "Window Auto-Sizing" action, and a height change by hand turn it off; the button and the action show a "Dynamic height off" or "Dynamic height on" toast, a capsule centered in the window. With it off, the window keeps its height and the text scrolls.

Layout, top to bottom. The controls (the close button, both pills, and the bottom buttons) show only while the pointer is over the window, fading in and out over 0.12 s. Each is a 32-point glass circle or capsule, 14 points from the window's edges.

- **Title row**: the note's title centered, SF 13 medium, 30 points below the window's top. The close button (×) at the top left hides the window. At the top right, a glass pill with three buttons: ⌘ opens the actions panel (⌘K), the second opens Browse Notes (⌘P), and + makes a new note (⌘N).
- **Editor.** Text starts 84 points below the window's top and 29 points from its left. Body text is SF 14.5 regular; headings are semibold, 25.2, 20.5, and 16.25 points, with 12 points above levels 1 and 2, and 11 above and 6 below level 3. Levels 4 to 6 are semibold at body size; ⌥⌘1 to ⌥⌘6 set levels 1 to 6, because ⌘1 to ⌘9 open pinned notes. While the pointer is on a heading's line, a chevron fades in 22 points left of it (0.14 s); a click turns it to point right (0.2 s) and hides every paragraph under the heading up to the next heading of the same or a higher level. Folds are kept per note, keyed by the heading's text, so they survive switching notes and a relaunch. An empty note shows "Start writing…".
- **Bottom bar**, 76 points under the text. The character count (SF 12; it skips spaces and line breaks; a click switches to words) in the center. At the bottom left, a pill with Share… and Delete Note. At the bottom right, a pill with the dynamic height button (filled blue while on) and the format bar button (Aa). With the format bar on, its glass pill (heading, text style, link, inline code, code block, quote, and list) takes the count's place and the Aa button stays, filled blue. Heading, text style, and list open native menus: a check on the caret's format, an icon per row, and the shortcut in grey on the right. The editor has no images, so the format bar has no image button.

The actions panel and Browse Notes open as a child window 320 points × zoom wide, centered on the notes window, with the top edge 88 points below the window's top, under the title row. The panel stays 8 points above the window's bottom, and its list scrolls when the window is shorter. It never gets shorter than its search field and five rows (240 points × zoom): in a window too short for that, it hangs below the window, and in a narrower window it overhangs the sides. It always stays 8 points inside the screen's visible frame: near the screen's bottom it moves up over the window's title row, so the search field and every row stay on screen. The actions panel's search field reads "Search for actions…". Browse Notes has a "Search for notes…" field, and the selected row shows pin and delete buttons.

Notes Settings ("Open Notes Settings" in ⌘K, or ⌘,) opens as a view of the same panel, with the same width, placement, and screen clamp, never as a sheet. It shows a "Settings" title with a close button (×) at its top right, then the Escape Key Loses Focus toggle and the Zoom level. The close button, Esc, and a click outside close it, and the note takes the keyboard back.

A note's deeplink is `helm://notes/<note id>`. Helm registers the `helm` URL scheme, and opening a note's deeplink shows the notes window on that note. **Copy Deeplink** (⇧⌘D) copies it. **Create Quicklink**, after Copy Deeplink in ⌘K, opens the launcher on the Create Quicklink form with the note's title as the name and its deeplink as the link, so the saved quicklink, and a hotkey given to it, opens the note.

**Move List Item Up** (⌃⌘↑) and **Move List Item Down** (⌃⌘↓) move the list item at the caret, or the selected items, together with the items nested under them, past the item at the same level before or after them and that item's nested items, as one undoable edit. An item that is the first or last at its level under its parent does not move. Ordered items renumber from their new places.

### Calculator

- An inline **Calculator** row in root search, 124 high, with the expression on the left and the answer on the right.
- Grammar: numbers with `.` decimals, `+`, `-`, `*`, `x`, `/`, `^`, `%`, `mod`, `!` (factorial), parentheses, unary minus, the functions `sqrt`, `cbrt`, `abs`, `round`, `floor`, `ceil`, `sin`, `cos`, `tan`, `asin`/`arcsin`, `acos`/`arccos`, `atan`/`arctan`, `sinh`, `cosh`, `tanh`, `log`, `ln`, and `fact`/`factorial`, and the constants `pi` and `e`. `root 3 (27)` and `root 3 of 27` take an index, and `log 2 (8)` a base. A function needs its parentheses, so `sqrt 4` shows no row. Trig functions read an angle unit (`sin(90 deg)` is `1`), and inverse trig answers in radians (`asin(1)` is `1.57079632679 rad`).
- Word operators: `plus`, `minus`, `and` (addition), `times`, `multiplied by`, `divided by`, `divide by`, and `mod`. `or` is not an operator, so app names with "or" stay searches.
- Bitwise: `&`, `|`, `xor`, `<<`, and `>>`, on whole numbers up to 2^53 (otherwise "Undefined"). They bind looser than `+`, as in C: `1 + 1 << 2` is `8`.
- Number bases: `0b1010`, `0o17`, and `0xff` literals. A lone literal shows its decimal value (`0xff` is `255`). A whole result built from literals is written in the first literal's base: `0xff + 1` is `0x100`, `0b1010 + 0x0f` is `0b11001`. `in hex`, `in binary`, `in octal`, `in decimal`, and `in sci` (also `to` and `as`) convert: `255 in hex` is `0xFF`, `123456 in sci` is `1.23456e5`.
- Scales: `k` and `thousand`, `M` and `million` (`M` keeps its case), `billion`, and `trillion`: `1.5k + 200` is `1700`. `k` is kelvin when it meets a temperature (`0 c to k`).
- Percentages: `20% of 50`, `50 + 10%`, and `50 - 10%`. `-5% on 30` gives `28.5`, `-5% of 30` gives `-1.5`, and `-5% off 30` and `30 - -5%` both give `31.5`. A lone `5%` or `-5%` shows no row. A `%` followed by an operator, `of`, `on`, `off`, or the end is a percent.
- Modulo: `7 mod 3` and `7 % 3` give `1`. A `%` followed by a number, a constant, a function, or `(` is modulo. It binds like `×` and `÷`. The result takes the sign of the dividend (`-7 mod 3` is `-1`). `x mod 0` shows no row.
- Implicit multiplication: an operand followed directly by `(` or a constant multiplies, with the precedence of `×`: `2(3)`, `(2)(3)`, and `2 (3+1)` give `6`, `6`, and `8`; `2pi` gives `6.28318530718`. `3e` and `3 e` are 3 × e. A digit followed by `e` or `E`, an optional sign, and digits is scientific notation: `1e-20`, `1e5`, and `2E+3` are single numbers.
- Arithmetic runs in `Double`. Whole numbers are exact up to 2^53, so answers there show every digit. Past 2^53 a result is the nearest `Double`, so `2^53+1` shows `9007199254740992`. Larger numbers show 15 significant digits, and fractions show 12.
- Units: Helm's own unit table (`Units.swift`) covers length (mil, line, inch, hand, foot, yard, rod, chain, furlong, cable, mile, nautical mile, league, metric), mass (gram to tonne, carat, centner, pound, ounce, stone), volume (liters, pint, quart, gallon, cup, fl oz, tbsp, tsp, cubic lengths), area (square lengths, are, acre, hectare), temperature, speed, duration (milliseconds to weeks), data, data rate (`Mbps`, `MB/s`), energy (J, cal, kcal, Wh, kWh, eV, BTU), pressure (Pa, kPa, bar, atm, psi, Torr, mmHg), power (W, kW, hp), frequency (Hz to THz), and angle (rad, deg or `°`, grad). SI prefixes keep case (`mW` and `MW`); a prefixed name is matched in any case only when no other prefixed name shares its lowercase form. `sq`/`square` and `cu`/`cubic` (or a `2`/`3` suffix, `m2`) raise a length. Information units keep case: `Mb` is megabits, `MB` and `mb` are megabytes. The number in a unit or currency query may use scientific notation (`1e5 m in km`), and a result past the `Double` range shows "Too large".
- Unit arithmetic: `<expression> in|to|as <unit>` converts. Quantities of one kind add in the left unit (`5 km + 300 m` is `5.3 km`), and a run of quantities adds (`1 meter 20 cm` is `1.2 m`, `5 ft 3 in in cm` is `160.02 cm`). A quantity times or over a number keeps its unit; two quantities of one kind divide to a plain ratio. `<size> at <rate>` is a download time (`2 GB at 50 Mbps` is `5 min 20 s`), and `<size> / <rate>` gives seconds. Mixing kinds, or a unit inside `^`, a function, or a bitwise operator, shows "Units do not match". A plain number takes the target unit (`100 in m`).
- Durations: a sum of durations is written in days, hours, minutes, and seconds (`2h 30m + 45m` is `3 hours 15 min`; `m` is a minute next to a duration). A conversion keeps its unit (`90 min in hours` is `1.5 hours`).
- Time zones: `time in <place>`, `<place> time`, and `now in <place>` show the time there; `<clock> <place> in|to <place>` converts a clock time (`3pm London in Baku`, `10:30 PST to CET`), and with one place the other is local (`9am EST`, `3pm in Tokyo`). A clock is `3pm`, `3 pm`, `10:30`, `10:30 am`, `noon`, or `midnight`, on today's local date. A place is a city from the system's time zone list or a short alias table, or an abbreviation (`PST`, `CET`, `JST`). An abbreviation follows its region, so `PST` in July reads Pacific daylight time. The note line under the answer names the zone (`GMT+9`), the converted date and zone (`November 21 at 7:00 PM GMT+4`), or "Your time". A lone city stays a search.
- Dates: `today`, `tomorrow`, `yesterday`, `next Friday`, `last Monday`, `next week`, `Dec 25`, `1 Jan 2027`, and `2026-12-25` show the date with its weekday as the note. `+`, `-`, and `in` add calendar durations (`today + 3 weeks`, `tomorrow - 1 month`, `today in 3 weeks`), so a day across a DST change stays one day. `in 3 weeks`, `3 weeks from now`, and `3 days ago` count from now. `days until|since <date>` and `days between <date> and <date>` count days; a date with no year is the next one for `until` and the last one for `since`. `<date> - <date>` gives the span in years, months, weeks, and days. `workdays until <date>` and `workdays between|from <date> and|to <date>` count Monday to Friday, up to but not including the last day.
- Unix time: `unix` and `now to unix` give the current Unix time, `<date> to unix` a date's, and `<seconds> to date` or `fromunix(<seconds>)` the date and time.
- Dates and times read the clock, time zone, and locale `Calculator.evaluate` is given. The locale decides 12- or 24-hour clocks and date order.
- `in` is the inch unless a unit or format follows it and ends the query (`12 in to ft`, `5 ft 3 in in cm`). `pt` is a pint next to volumes and a typographic point next to lengths (`12 pt in px` is `16px`, `2 pt in ml` is `946.352946 mL`).
- Screen units: `px`, `em` and `rem` (16 px), `pt` (1/72 inch), and `dp` (1/160 inch), at 96 px per inch unless the query ends in `at <n> ppi` (`2 inch in px at 326 ppi` is `652px`). `@2x` and `@3x` multiply the value before them (`100 px @2x` is `200px`). Screen units and `°` follow the number with no space.
- A lone number or quantity shows no row, so "1" still finds 1Password and "12 pt" stays a search.
- ↵ **Copy Answer** with a HUD "Copied to Clipboard". ⇧⌘C **Copy Expression**. On an error row such as `1/0`, ↵ copies nothing, shows no HUD, and shakes the panel [U].
- The parser is Helm's own recursive-descent parser in `HelmCore`. `NSExpression` is not used, because it raises Objective-C exceptions on bad input.
- Currency: `<number> <code> in|to <code>` (ISO 4217, for example `100 usd in azn`). Rates come from a free, keyless exchange-rate API, fetched at most once a day and cached in the database. With no network, the last cached rates are used and the row says "rates from <date>". With no cache, the row is not shown. The API is ExchangeRate-API's open endpoint `https://open.er-api.com/v6/latest/USD`, whose terms require attribution. Currency and date rows show a 13-point secondary note line centered under the answer. On a currency row it reads "Rates by ExchangeRate-API", prefixed by "rates from <date> · " when the rates are a day old [U]. Helm fetches at launch, then from one timer that fires when the cached rates turn a day old. After a failed fetch, each panel show tries again, at most once an hour, until a fetch succeeds.

### Translate

- `<text> in <language>` or `<text> into <language>` in root search shows a **Translate** section on top, for a full language name, with one 124-high card, the Calculator row's look: the text and a chip with its detected language on the left, an arrow, and the translation and a chip with the target language on the right. A speaker at the card's top right reads the translation aloud with `AVSpeechSynthesizer`; it is hidden when macOS has no voice for the target, as for Azerbaijani. The rows under the card stay as they are.
- The query splits at the last ` in ` or ` into ` whose rest names a language. A language is its English name (`Locale`'s, for every ISO 639-1 code, plus Filipino, Traditional Chinese, and Farsi for Persian), matched ignoring case and diacritics: the whole name, or, while it is still being typed, a prefix of at least 3 letters (`jap` is Japanese; the shortest name wins, so `mal` is Malay). A country or region name (`japan`, `germany`) never matches, and a typo does not match. A code such as `de` never matches either, so `in`, `hello in`, `find in files`, `time in japan`, and `5 km in miles` show no card. A Calculator answer hides the card.
- A prefix may be a search as well, as in `hello world in java`, `ssh into mac`, or `notes in ice`, so its card shows last, under the fallbacks: the top row and ↵ stay as they are without the card. It never asks the Translate model; Apple translates an installed pair, and any other pair reads "Type the Full Language Name".
- The source language comes from `NLLanguageRecognizer`, except that text with `ə` is Azerbaijani, which the recognizer reads as Turkish. Text already in the target language shows no card.
- **Apple Translation** translates every pair whose languages are installed on this Mac, offline, with `TranslationSession(installedSource:target:preferredStrategy: .highFidelity)` and the same strategy for `LanguageAvailability`. Its answer lands as soon as it is ready, about 0.2 s once warm, and after 15 s the card shows "Apple Translation Timed Out". Each pair keeps one session for Helm's life, unless a translation on it times out, and one translation of an installed pair runs at launch, because the first one takes about 3 s; a translation waits for it, so no session translates twice at once. Norwegian goes to Apple and the voices as `nb`. The voice list loads off the main thread at launch.
- **The Translate model** translates every other pair: Azerbaijani, which Apple lacks, a pair Apple has not downloaded, and text in no language the recognizer knows. It is its own setting, **Translate › Model** on the AI page of Settings, picked from the Anthropic and OpenAI-compatible providers there (Claude Code is left out); unset, it is the first such model. The request waits for a 300 ms typing pause, and the next query cancels it. A request that fails before its reply starts is retried once.
- One translation runs at a time; when it lands, the newest query starts, so fast typing never queues stale work and never waits on a translation. Until its outcome lands, the card reads "Translating…" in `textTertiary`; a failure shows its message, such as "Add an AI Provider in Settings to Translate". Outcomes are cached by text and target (the newest 100), so typing back to an earlier query shows it at once. A query starts a translation only when it changes, so a failed one is tried again only when typed again (`TranslationQueue` in HelmCore).
- ↵ **Copy Translation** with the HUD "Copied to Clipboard". On a card with no translation yet, ↵ copies nothing and shakes the panel. ⌘K lists Copy Translation only.

### Window management

Commands act on the focused window of the frontmost app (the app that was frontmost before Helm showed, which is Helm itself when its Settings window was in front). The target rectangle is the window's screen `visibleFrame`, which excludes the menu bar and the Dock.

| Command | Frame in the visible frame `V` |
|---|---|
| Left Half, Right Half | Half the width, full height, left or right |
| Top Half, Bottom Half | Full width, half the height |
| First Third, Center Third, Last Third | One third of the width |
| First Two Thirds, Last Two Thirds | Two thirds of the width |
| Top Left, Top Right, Bottom Left, Bottom Right Quarter | Half by half |
| Center Half | Half the width, in the middle |
| Top Third, Middle Third, Bottom Third | One third of the height, full width |
| Top Two Thirds, Bottom Two Thirds | Two thirds of the height |
| Center Two Thirds | Two thirds of the width, in the middle (from 1/6 to 5/6) |
| Top Center Two Thirds, Bottom Center Two Thirds | Two thirds by two thirds, in the middle column, top or bottom |
| First, Second, Third, Last Fourth | One fourth of the width |
| First, Center, Last Three Fourths | Three fourths of the width; Center runs from 1/8 to 7/8 |
| Top First, Top Second, Top Third, Top Last Fourth | One fourth of the height, counted from the top |
| Top Three Fourths, Bottom Three Fourths | Three fourths of the height |
| Top Left, Top Center, Top Right, Bottom Left, Bottom Center, Bottom Right Sixth | One third of the width by half the height |
| Maximize | `V` |
| Almost Maximize | 90% of each side of `V`, centered |
| Maximize Height, Maximize Width | The full height (or width) of `V`; the other side and its position stay |
| Center | Current size, at most `V`, centered in `V` |
| Reasonable Size | 60% of `V`, at most 1025 by 900, centered |
| Make Larger, Make Smaller | Each edge moves out (or in) by 16 points around the same center. Larger stays inside `V`; Smaller leaves a side alone once it is 64 points or less |
| Move Left, Move Right, Move Up, Move Down | Same size, pushed to that edge of `V`; the other axis stays |
| Next Display, Previous Display | Same relative frame on the next or previous screen |
| Toggle Fullscreen | Flips the window's `AXFullScreen`; no frame, and Restore does not remember it |
| Restore | The frame before Helm's first change to this window |
| Minimize | Sets the window's `AXMinimized`; no frame |
| Minimize on This Display | Minimizes every window whose middle lies on the display that shows Helm's panel |
| Resize Window | Arguments **Width** and **Height**, in points; the top-left corner stays |
| Move Window | One argument with the placeholder "100,100": x and y in points from the top left of the display's visible frame, y down; the size stays |

Edges are rounded as offsets from the screen's origin, so tiles in one family share their edges with no gap and no overlap.

Resize Window and Move Window do not run while an argument is empty: ↵ moves to the empty field, or shakes. Their descriptions in the other launcher are "Resize focused window to an exact width and height." and "Move focused window to exact coordinates on its display." I did not see its Move Window run live, because its sign-in window took the screen, so the origin of Move is [U].

**Window Management settings.** A Settings page with three dropdowns, each saved at once [B, the other launcher's settings table]:

- **Window Gap**, "Gap between windows": None 0, Tiny 8, Small 16, Medium 32, Large 64, Extra Large 128. Default None. Each tile edge inside the visible frame moves in by half the gap, so two tiles have the full gap between them.
- **Screen Gap**, "Gap from windows to the screen edge": the same choices and default. Each tile edge on the visible frame's edge moves in by the gap. Maximize gets the screen gap too.
- **Cycling**, "What pressing a half command again does": None, "Cycle ½, ⅔, and ⅓", or "Move to the next display" (the default, because it is the behavior Aljan used every day; Helm's first version defaulted to size cycling).
  - With "Move to the next display", Left Half on a window already at the left half moves it to the right half of the nearest display wholly to the left, and Right Half on a window at the right half moves it to the left half of the nearest display wholly to the right. On that display the next press is a first press again, so repeated presses walk half by half across the displays. On the last display in that direction the press does nothing. A display arranged above or below never counts as beside. A window moved by hand between presses is not at the half, so the press starts over. Gaps apply on the new display. Only Left Half and Right Half cross displays, because only they point left or right; the other half commands keep their frame on a repeat, as with None.
  - With size cycling, running a half command on a window already at that half gives two thirds, then one third, then half again: Left Half goes to First Two Thirds and First Third, Right Half to Last Two Thirds and Last Third, Top and Bottom Half to their two thirds and third, and Center Half to Center Two Thirds and Center Third. A window counts as at a size when each edge is within 2 points. Measured live in the other launcher on a 1600-wide visible frame: Left Half gave widths 800, 1066, 533, 800, and Center Half gave 1066 at x 267. Helm gives 1067, because AX rounds the unrounded two-thirds width; the existing First Two Thirds does the same.

Gaps do not apply to window layouts yet. The other launcher's Cycle Displays choice and its Respect Stage Manager switch are not built.

The frames of the commands added in the window-layouts work were measured live from the other launcher on a TextEdit window in a 1600 by 1000 VM, and `WindowCommandTests.newCommandsMatchFramesMeasuredLive` holds each one. Two differ by one point: TextEdit stops at 887 for a full 888 height, and a center sixth read 533 wide where Helm keeps shared edges and gives 534.

Window commands Helm does not have yet, each a follow-up because it needs more than a frame:

- Move to Next Space and Move to Previous Space. macOS has no public API to move a window to another Space.
- Toggle Grid Overlay, an on-screen grid to drag a region. It is its own interactive window.

Each command hides the panel, then sets position and size through `AXUIElement`. Helm turns off the app's `AXEnhancedUserInterface` around the change and restores it, because that attribute makes some apps animate and land on the wrong frame. `Restore` frames live in memory and are lost when Helm quits. The frame math is a pure function in `HelmCore`.

Permission: Accessibility. When Helm is not trusted, the command pushes a permission screen with **Open System Settings**. Helm polls `AXIsProcessTrusted()` every 0.3 s while that screen shows and runs the command once trust arrives.

H12 ships these choices, each [U], not measured live:

- Command titles are "Left Half", "Top Left Quarter", "Next Display", and so on, with the subtitle "Window Management". The row icons are SF Symbols Helm picked, on indigo tiles.
- Restore applies the remembered frame once and forgets it, so a second Restore does nothing until Helm moves the window again.
- With no focused window in the frontmost app, the command shows the HUD "No Focused Window".
- When the window refuses the move, as a full-screen window does, the command shows the HUD "Could Not Move Window" and Restore keeps its earlier frame. Restore forgets the frame of a window that closed.
- The permission screen reads "Helm Needs Accessibility Access", and ↵ runs **Open System Settings**. On macOS 27 the button opens Privacy & Security at the "Device Control and Data Access" list.
- Settings has a Permissions tab with Accessibility's status, read again each time Helm becomes active rather than polled.
- The tiles of the added commands draw their region like the others. Almost Maximize draws Maximize's diagonal arrows 1.5 points shorter at each end. Maximize Height and Width draw a vertical or horizontal two-headed arrow, the moves a plain arrow, Make Larger and Smaller a plus and a minus, and Toggle Fullscreen two corner arrows.

### Window layouts

A layout places several apps' windows at once, each on its own display. Its data shape, in `HelmCore/Windows/WindowLayout.swift`:

```swift
public struct DisplayRef: Codable, Hashable, Sendable {
    public let uuid: String   // CGDisplayCreateUUIDFromDisplayID; survives display reordering
    public let name: String   // NSScreen.localizedName, for the editor and errors
}

public struct WindowLayout: Equatable, Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public var bundleID: String
        public var appName: String        // so an error can name an app that is gone
        public var region: WindowCommand  // a tiling command or Maximize
        public var display: DisplayRef
    }
    public let id: WindowLayoutID         // a ULID
    public var name: String
    public var entries: [Entry]           // in list order; the first ends frontmost
}
```

- **Storage.** A `window_layouts` table (migration `window_layouts_v1`) in the data folder: `id`, `name`, `entries` (the entries as a JSON blob), `created_at`, `updated_at`. `WindowLayoutsRepository` reads it once at launch and writes through, like quicklinks. An entry whose region is not a tiling command or Maximize does not decode.
- **Display matching.** An entry finds its display by UUID only, so rearranging displays or plugging them in another order keeps each app on its display. A display with another UUID is a different display, even with the same name.
- **Placement.** An entry's frame is `region.frame(window:screens:)` with the display's visible frame as the only screen, so it lands on exactly the frame the matching command gives there. Helm sets it through `AXWindow.setFrame`, then `AXWindow.place(given:screens:)`, so a window with a minimum or fixed size lands by the same share rule as a single command.
- **Root search.** **Create Window Layout** (subtitle "Window Management", indigo tile) opens the editor. Each saved layout is a root item with its name, the subtitle "Window Layout", and the same tile. ↵ **Apply Window Layout**; ⌘K adds **Edit Window Layout** (⌘E) and **Delete Window Layout** (⌃X, with a confirm alert), and favorites, alias, and hotkey through Configure Command.
- **Editor.** A form with **Name**, then five rows **Window 1** to **Window 5**. Each row is two half-width dropdowns: the app (**None**, then running apps, then the other installed apps, each with its icon) and the position (every tiling command and Maximize, each with its tile glyph). With more than one display, the position list repeats once per display, grouped, and each title ends in " · <display name>", so each app picks its display. A saved entry on a display that is not connected keeps its option. Rows set to **None** are left out; saving with none set shows "Pick at least one app" under Window 1. Five rows is what fits the 475-point panel.
- **Preview.** Right of the fields, a 140-point-tall map of the connected displays, in their arrangement, with each entry's tile in the system accent color at 25% with an accent edge and the app's icon in the middle. It redraws on every dropdown change. Its accessibility label lists each tile, such as "Preview: TextEdit Left Half, Chess Top Right Quarter".
- **Apply.** Without Accessibility, the permission screen shows and the layout applies once trust arrives. Otherwise the panel hides, Helm launches each app that is not running without activating it, then for each entry in list order waits up to 5 s for the app's focused window and places it. Then it activates and raises the placed windows last to first, so the first entry ends in front. Applying twice gives the same frames. An entry is skipped with a reason, and the others still apply: "<App> Is Not Installed", "<Display> Is Not Connected", "<App> Has No Window", or "Could Not Move <App>". The HUD shows the first reason, with "(+N More)" when there are more, or "Layout Applied". Helm logs `layout.applied` and `layout_apply_ms`.
- Two entries for one app both move its focused window; one entry per window of the same app waits for a request.
- **Save Current Layout** (subtitle "Window Management", keywords capture, snapshot, save layout, current windows) opens the editor as a new layout, filled from the windows on screen. Helm reads the on-screen, layer-0 windows of regular apps other than itself, front to back, and keeps each app's front window, up to five. Each entry takes the display that holds the window's middle and the region whose edges are closest in total to the window's. Nothing saves until **Save Window Layout**.

What the other launcher does, from its manual and changelog (its layout feature needs its paid plan, so it was not run live):

- **Create Layout** arranges up to eight app windows per display, each with its own size, offset, and position, in an editor whose Windows panel lists the entries. **Save Current Layout** fills a draft from the windows on screen.
- An entry can also carry what the app opens: a quicklink, a file or folder, a URL, or command-line arguments.
- **Other Windows**: None, Minimize Others, or Close Others.
- Layouts span several displays (each entry names its display) and get a hotkey like any command. Applying moves the windows to the current Space.
- In root search, it lists Create Layout and Save Current Layout with the subtitle "Window Management", and each saved layout as a command of its own (inferred from the manual's hotkey advice).

Aljan chose a preview and a display per app. The preview is a map beside the editor rather than an overlay on the real screens, because the map shows every display at once, needs no extra window, and leaves nothing behind when the editor closes. Left out for now: free size and offset per entry, what each app opens, Other Windows, and more than five entries. Each can follow once the base is in use. Aljan checks layouts across several displays by hand, because the VMs have one screen.

### Window switcher

- **Switch Windows** lists windows on the current Space in front-to-back order from `CGWindowListCopyWindowInfo` (layer 0), then the windows that are off screen on purpose: minimized windows and the windows of apps hidden with ⌘H. Each row is the window title with the app icon and the app name as subtitle.
- ↵ **Switch to Window** shows the window's app if it is hidden, unminimizes the window, raises it with `AXRaise`, sets it as the main window, and activates its app. The keyboard goes to that window, even when Helm's notes window is on screen.
- Other actions: **Minimize Window**, **Close Window**, **Quit Application**.
- Windows on other Spaces are not listed in v1.
- Permission: Accessibility.

### Kill Process

- **Kill Process** is a root search command with a red system tile and the keywords kill, process, pid, task, and force quit. It pushes a list of every process Helm can see. Each row has the app's icon (the outermost enclosing `.app` for a helper, else the executable's file icon, else a gear), the name (the running app's localized name, else the executable's file name, else the kernel's short name), the subtitle `PID 412`, plus ` · <App>` for a helper inside another app's bundle, and CPU and memory at the right, such as `12.3%   140 MB`. CPU is a share of one core, so it can pass 100%. Memory is the physical footprint.
- **Sort.** The header's shared picker, ⌘P or a click, sorts by **CPU** (default) or **Memory**, both descending. Unknown values sort last, ties by name and then PID. The choice stays for the app session.
- **Search.** The placeholder is "Search by name or PID…". Text matches the name and subtitle with the root search matcher, so a helper is found by its app's name too. An all-digit query, with or without a leading `PID`, lists the exact PID first, then PIDs that start with it, then name matches.
- **Actions.** ↵ **Kill Process** sends SIGTERM. ⌘↵ **Force Kill Process** sends SIGKILL. **Kill All “<name>”** sends SIGTERM to every process of my user with that name. ⇧⌘C **Copy Path**, **Show in Finder**, and **Copy PID** follow; a process with no readable path has no path actions.
- **Confirms.** Every kill asks first in the confirm alert, as the reference extension does by default, because with no arrow pressed the selection follows the top row, and a process that takes the top row just before ↵ must never end unasked. A plain kill asks **Kill <name>?** ("“sleep” (PID 412) gets a signal to quit and can save its work first.", red **Kill Process**). Force Kill asks too, because it loses unsaved work. Every one-process alert names the process and its PID. Kill All asks and names the count ("This sends a kill to 3 processes named “Helper”."). A kill of a system process says so in the alert, SIGTERM included. A system process belongs to another user, or its executable sits under `/System/`, `/usr/`, `/bin/`, `/sbin/`, or `/Library/Apple/`, outside the built-in apps in `/System/Applications/` and Safari's cryptex. The alert keeps the process it opened with, so a refresh while it shows never changes what it ends. A process that ended meanwhile shows **<name> Already Ended**, and nothing ends. The confirm alert, here and everywhere else, ignores keys for its first 250 ms, so the second ↵ of a quick double press that opened it never confirms it, even 150 ms apart; Esc and ↵ pressed later answer it.
- **Helm itself.** Helm never kills its own PID: the failure toast **Helm Cannot Kill Itself**. Kill All leaves Helm out.
- **Results.** EPERM shows **Not Permitted to Kill <name>** and ESRCH shows **<name> Already Ended**, as failure toasts. After SIGTERM, Helm checks off the main thread for up to 1 second whether the process ended: **Killed <name>** (success) or **<name> Is Still Running** (warning; ⌘↵ force kills). A force kill shows **Killed <name>** at once. The panel stays open and the list refreshes at once. The killed row stays selected while it is listed. Once it ends, no row is selected until I press an arrow or type, so a second ↵ ends nothing; an arrow starts from the rows that show. A key pressed after a kill and before that refreshed list shows runs nothing, and until then the footer names no action and ⌘K opens nothing. ↵, ⌘↵, the other action keys, a click on the footer's action, and ⌘K act only while the selected row shows, because a re-sort can move my process out of view; while it is out of view the footer names no action. Helm logs `process.kill signal=<term|kill> result=<ok|eperm|esrch|still_running>` at notice level, with no names.
- **Refresh.** The list samples again every 2 seconds while the screen is on top and the panel shows. The timer stops while the panel is hidden or the screen is left. The selection follows the top row until I move it, then stays on my process across refreshes; a sort switch selects the top row. When my process ends on its own, it is treated like a killed one: no row is selected until I press an arrow or type, so ↵ never reaches the row that took its place. After the first list a refresh never scrolls. The first open takes two samples 250 ms apart, so CPU shows in the first list, and "No Results" stays hidden until that list arrives [U, not measured live]. A keystroke only filters the last sample.
- **Mechanism.** libproc only, no `ps`: `proc_listallpids`, `proc_pidinfo` with `PROC_PIDT_SHORTBSDINFO` (uid, status, short name), `proc_pidpath`, and `proc_pid_rusage` v4 (user plus system time in Mach ticks, converted with `mach_timebase_info`, and `ri_phys_footprint`). CPU is the change in CPU time over the change in wall time against the previous sample of that PID. Another user's processes show name, path, and uid, but no CPU or memory, because macOS refuses their task info.
- **Measured** on the host (M4 Pro) [V]: one libproc pass over 693 processes took 3.6 ms, against 45 ms for `ps -axo`. In a release build of HelmCore at host load 9, a pass over 735 processes took 4.7 to 6.2 ms, and filtering them for one keystroke took 0.7 to 5 ms. Measured live in `helm-vm2` on 2026-11-22 [V]: about 350 rows, sorted by CPU and by Memory; a `sleep` and a test app found by name and by PID; ↵ on an app that ignores SIGTERM showed **<name> Is Still Running**, and ⌘↵ asked, then ended it; ↵ on `/bin/sleep` asked as a system process, then **Killed sleep**; ⌘↵ on Helm showed **Helm Cannot Kill Itself**. Typing on the screen: `keystroke_render_ms` p95 14.3 ms over 47 keystrokes. Hidden over the screen, Helm used 0.04% CPU and 2.1 wakeups per second over 20 s, so the refresh stops.
- Left out: elevation with sudo or Touch ID (EPERM explains instead), grouping by app, Restart, Force Kill All, a detail pane, and settings for the refresh interval or confirms.
- Permissions: none.

### Menu bar search

- **Search Menu Items** walks the menu bar of the frontmost app through Accessibility. Each enabled leaf item becomes a row with its path ("File › Export › PDF") and its shortcut in keycaps. Separators and disabled items are skipped.
- The walk runs off the main thread. The loading bar shows until it ends. Rows appear as each top-level menu finishes.
- ↵ hides the panel and runs `AXPress` on the item.
- Permission: Accessibility.

### Emoji and symbols

- **Search Emoji & Symbols** is a grid of 8 columns with sections by category and a **Frequently Used** section first, ordered by frecency. A pick updates it at once, while the grid shows, and the selected cell stays.
- On an emoji I used, in any section or in search results, ⌘K adds **Reset Ranking** in its own section, with no shortcut. It asks first (**Reset Ranking?**, **Cancel** and **Reset**, Return confirms), then deletes only that emoji's frecency record and shows the **Ranking Reset** toast. The emoji leaves Frequently Used at once and comes back only when I use it again, and the selection moves to the emoji that takes its place.
- Search matches the emoji name and its CLDR keywords. Emoji I used come first, by frecency. The rest rank by match: exact name, then a name match on one of the 100 most used emoji, then name prefix, exact keyword, name words, and keyword words; inside a match the more used emoji comes first.
- Actions: ↵ **Paste** into the previous app, ⌘↵ **Copy**, ⇧⌘↵ **Paste and Keep Window Open**. ⌘K lists the three for the selected cell, under its name, in the launcher's action list.
- Data: `Resources/emoji.json`, generated from Unicode `emoji-test.txt` and CLDR English annotations, with each emoji's `rank` from Unicode's emoji frequency list (2019), by `scripts/gen-emoji.swift` and committed. Symbols (arrows, math, currency, and the ⌘⌥⇧⌃ keys) come from a short committed list.
- The grid is an `NSCollectionView`. Helm draws one emoji at launch to load the emoji font, so the first grid open does not wait for font fallback.
- Look: every cell is a square tile (the foreground at 5 %, radius 10, continuous corners), 8 pt apart and 16 pt from the panel's sides, so a tile is about 83 pt wide in the 750 pt panel. The emoji is 41 pt system font (a 38 pt glyph), centered. The selected tile is a radial red tint (in dark mode `#5D2824` around a point 30 % down, darkening to `#432424` at the bottom corners; in light mode `#FFC4C0` at the middle, paling to `#FFD3D0` at the edges) inside a 2 pt border (`#FEAFA9` dark, `#7C2D28` light), with a 1 pt ring (`#1A1111` dark, `#F5EDEC` light) between them. Each section opens with a 24 pt band: its title at 16 pt from the panel's side in the section style, then its cell count in the tertiary text color; sections sit 8 pt apart. Rows fade out under the footer pills as list rows do.
- The search placeholder reads **Search Emoji & Symbols…**. A dropdown at the header's right, Helm's shared picker, reads **All Categories** with a 3 by 3 grid in a square as its icon and lists each category below it, each with an outline symbol of its own in the same size (`EmojiCategory.symbol`: a smiling face, a person, a paw print, a mug, an airplane, a game controller, a light bulb, a heart, a flag, two arrows, plus-slash-minus, a dollar sign in a circle, and the ⌘ sign). Picking a category keeps only its emoji in every section, Frequently Used and search results included, and drops the sections left empty. ⌘P opens and closes it, and the search field keeps the keyboard.
- No skin tone picker in v1.

**Paste into the previous app.** `PasteService` writes the value to the general pasteboard, hides the panel, gives the keyboard back to where it was before the panel showed, and posts ⌘V with `CGEvent`. That is a Helm window such as a note when one had the keyboard. For another app, Helm first takes the keyboard from any floating Helm window that got it back when the panel hid. Posting events needs Accessibility. Without it, Paste pushes the same permission screen as window management, and Copy still works. Every paste leaves the clipboard as it was: `PasteService` marks its write with `org.nspasteboard.TransientType` so clipboard history skips it, and restores the previous pasteboard contents 300 ms after ⌘V. It skips the restore when another write landed in between, so a newer copy is never lost. Paste and Keep Window Open shows the panel again after the restore, so the ⌘V reaches the previous app first.

**Paste names its target.** Every Paste action, in emoji, clipboard history, and snippets, says where it pastes. The ↵ action reads **Paste to <app>** with that app's 16 pt icon in the ⌘K list, or **Paste to <window title>** with Helm's icon when a Helm window such as **Notes** had the keyboard. An AI Chat window reads **Paste to AI Chat**, since its title is the chat's. With no target it stays **Paste**, with no icon. The other paste actions name the target the same way, with the same icon: **Paste to <app> as Plain Text** and the emoji grid's **Paste to <app> and Keep Window Open**. The icon is hidden from VoiceOver, because the row's label already names the app. When any row in the ⌘K list has an icon, every title moves right by the icon column, so the titles stay in one column. The footer pill shows the same title; a long app name truncates at 280 pt with "…", and the ↵ keycap stays whole. The title follows the target each time the panel shows.

### File search

- **Search Files** is its own command, not part of root search. It is also a fallback command.
- Each keystroke stops the running search and starts an `MDQuery` query off the main thread, scoped to the home folder and `/Applications`: `kMDItemFSName == "*<query>*"cd` (names that hold it). Once it has handed over 200 names, it stops and three narrower queries start at once: `kMDItemFSName == "<query>"cd || kMDItemFSName == "<query>.*"cd` (the name itself), `"<query>*"cd` (names that start with it), and `"<query>*"cdw` (names with a word that starts with it). Spotlight hands over names in no set order, so with thousands of matches only the narrower queries make sure the exact names and the names that start with the query arrive. They do not run for fewer matches, because four queries at once made a search with no match end about 40 ms later. A keystroke that only adds or removes spaces before or after the text, such as Space on an empty field, gives the same queries, so it starts no search, and the rows and the selected row stay.
- A query with a `/` is part of a path, as in root search (see Sections): the queries and the typo query use the text after the last `/`, and only the files whose folder ends with the text before it are listed. An empty name, such as `out/`, lists the recently used files in such a folder. In root search a `~/` or `/` query is a typed path that lists its folder's children; Search Files has no typed paths, so there the folder of such a query is the file's whole folder: `~/proj/out/prev` lists the files in `~/proj/out` whose names hold `prev`, as root lists the ones that start with it, and not `~/other/proj/out/preview.mp4`.
- The rows show as the queries find them (`MDQuerySetBatchingParameters`: the first 8 names or 10 ms, then 200 names or 100 ms), and rows that arrive later join the list. One batch can hold 20,000 names, so Helm reads at most 200 rows of a query, and the first 8 rows of a search show before the rest are read. A query stops once it has handed over 200 names, and the wider queries after it stop with it.
- `FileMatches` lists each file once and orders the rows: a name that is the query, the query plus an extension, names that start with it, names with a word that starts with it, then the rest. Within each of these, FuzzyMatch on the file name orders them, then `kMDItemLastUsedDate`. A row the user moved to stays selected and keeps its place on screen while rows join.
- Typos: `developre` finds `Developer`. Spotlight cannot match typos, so when the name queries end with fewer than 8 rows, one more query runs (`TypoMatch`), and its names join below all other rows, fewest edits first. An edit adds, drops, or changes one letter, or swaps two neighbor letters (optimal string alignment distance). A text under 5 letters allows no edit, 5 to 8 letters allow 1, and 9 or more allow 2, counted against the start of the name or of one of its words, with case and accents ignored. The query asks for the names that match the text with one letter pair (two pairs from 9 letters) replaced by `*`, at a word start, using its first 10 letters only, and reads only `kMDItemFSName` until a name passes. A typo anywhere, the first letter too, is found. On a 305k-name home folder [V] this query took 110 to 130 ms for 1 edit and 280 to 380 ms for 2, against 20 to 70 ms for a query on the first 3 letters, which misses `aplications`, and 0.3 to 1.1 s for names that hold a third of the text. It does not run in root search.
- With an empty query the list shows up to 50 files used in the last 7 days (`kMDItemLastUsedDate`) under **Recently Used**. The placeholder is "Search files…".
- Row: file icon, name, the parent path with `~` for the home folder.
- **Preview.** The list takes the left 38% of the screen, and the selected row's preview fills the right, laid out as Clipboard History's detail pane: a 216 point preview area over an **Information** list of Name, Kind, Size (files) or Items (folders), Modified, Created, and Where (the parent path with `~`); about four rows show above the footer and the rest scroll. A text file (any `public.text` type but rich text and HTML) shows its first 4 KB in the mono font, and a file whose first bytes hold a zero byte or are not UTF-8 counts as no text. A folder (not a package) lists its first 50 visible children by name, each with a folder or document symbol. Every other file, images, PDFs, and packages included, shows Quick Look's thumbnail (`QLThumbnailGenerator`, best representation), which is the file's icon when Quick Look draws no thumbnail, at its own size or smaller. The preview loads off the main thread on each selection change; moving on cancels the load in flight, including Quick Look's drawing, and only the newest selection's preview lands, so the previous preview shows until the new one is ready. The preview side is empty while no row is selected. Root search stays a plain list, and ⌘Y Quick Look works in both. Measured on 2026-11-24 in `helm-vm` against trunk and its A/A twin, 5 runs each [V]: `list_move_ms` pooled median 1.96 ms against 2.27 (twin 1.71); `file_results_ms` for develop, doc, and file within 3 ms of trunk; the footprint after 50 selections 104.8 MB against 91.6, about 13 MB more for Quick Look thumbnails and the SwiftUI pane, with CPU after them unchanged (0.05% against 0.07%).
- The type filter sits at the header's right end and is the shared picker: **All Types**, then Directory, File, Archive, Document, Image, Video, Audio, Text, and Other, each with its icon. A type adds a `kMDItemContentTypeTree` clause to the query, so it also filters the recent list: Directory is `public.folder`, File is anything but a folder, Archive is `public.archive`, Document is `public.composite-content` or `com.adobe.pdf`, Image, Video, and Audio are `public.image`, `public.movie`, and `public.audio`, Text is `public.text` or `public.source-code`, and Other is neither a folder nor any of those types. ⌘P or a click opens it. The picked type stays when Search Files opens again and after a relaunch.
- Actions: ↵ **Open**, ⌘↵ **Show in Finder**, **Open With…**, ⇧⌘C **Copy Path**, ⌘Y **Quick Look**, ⌃X **Move to Trash** (with confirmation).
- Measured on 2026-11-17 on 27.2.1 (M4 Pro) with the synchronous C API [V]: 13 to 35 ms for 1 or 2 letter queries, 100 to 250 ms for rarer names such as "read" or "package.json", and 1.6 s for the first cold query. `NSMetadataQuery` took 5.1 s for "re" and has no maximum count.
- Permissions: none. Spotlight returns only what Helm can read.

### Hyper key

- **Settings, Hyper Key page:** an on switch, and **Include Shift (⇧)** (default on).
- On enable, Helm maps Caps Lock (HID usage `0x700000039`) to F18 (`0x70000006D`) by setting `UserKeyMapping` on each keyboard service with `IOHIDServiceClientSetProperty`.
- An active `CGEventTap` sees F18. While F18 is down, the tap adds ⌃⌥⌘ (and ⇧ when **Include Shift** is on) to every key event and swallows the F18 events.
- A press and release of F18 shorter than 1 second, with no other key in between, toggles the real Caps Lock state. A longer press toggles nothing, so holding Hyper and giving up does not flip Caps Lock.
- On disable and on quit, Helm removes its mapping. At every launch Helm sets or removes the mapping to match the setting, so a crash leaves Caps Lock as F18 only until the next launch.
- During Secure Input (password fields) the tap gets no events, so the Hyper key does nothing there.
- Shortcut labels show the Hyper combination as "Hyper".
- Permission: Accessibility, for the active event tap.

### Mouse scrolling

- **Settings, Mouse Scrolling page** (a Helm page): a **Mouse Scrolling** switch (default off); **Smooth Vertical Scrolling** and **Smooth Horizontal Scrolling** (default on); **Reverse Vertical Scrolling** and **Reverse Horizontal Scrolling** (default off); **Step**, the least distance one wheel tick scrolls (1 to 100 points, default 40); **Speed**, a gain on the tick's own distance (1× to 10×, default 1×); **Duration**, the time a smooth scroll takes to cover 95% of its distance (100 to 1,000 ms, default 350 ms); the **Modifier Keys** pickers **Speed Up** (default Option), **No Smoothing** (default Command), and **Scroll Horizontally** (default Shift), each Control, Option, Shift, Command, or None; and **Applications**, a list with **Add Application…**.
- **Which events.** Only a notched mouse wheel: an event with no scroll phase, no momentum phase, and no continuous flag. Trackpad, Magic Mouse, and a scroll another machine already smoothed (a remote desktop) carry one of those and pass untouched, reverse included.
- **Smoothing.** Each tick's point distance times **Speed**, at least **Step**, times 3 while **Speed Up** is held, joins the distance still left on that axis. A tick the other way drops what was left on that axis. Every 1/120 s Helm posts a pixel scroll event that moves a fixed share of what is left, rounded to whole points with the remainder carried, so the scroll eases out. The first step posts from the tick itself. Holding **No Smoothing** passes the tick as it came, reverse still applied. Smoothing off for an axis passes that axis.
- **Reverse** flips the axis the user turns, for mouse wheel events only.
- **Scroll Horizontally** turns the vertical wheel into horizontal scrolling. The flags of the wheel the user turns apply, and Helm removes that key from the event, so the app does not turn it again.
- **Per-app rules.** Keyed by the bundle identifier of the app under the pointer, which the wheel event goes to (`eventTargetUnixProcessID`), not the frontmost app. A rule is a whole copy of the global smoothing, reverse, and tuning, made when the app is added, so the app gets its own values and others keep the global ones. Each row opens to the same switches and sliders, and **Remove**.
- **Stops.** A left click, or a tick aimed at another app, stops the running smooth scroll at once.
- **Commands.** **Toggle Smooth Scrolling** (`helm.toggle-smooth-scrolling`) and **Toggle Reverse Scrolling** (`helm.toggle-reverse-scrolling`) flip both wheels of the global profile, turn mouse scrolling on when they turn something on, and show the HUD "Smooth Scrolling On" or "Off" ("Reverse Scrolling …"). **Mouse Scrolling Settings** opens the page.
- **The tap.** An active `CGEventTap` at the annotated session tap, on the event-tap thread, sees scroll wheel and left mouse down events. Every event Helm posts carries `0x48454C4D` ("HELM") in `eventSourceUserData`, and the tap passes those first. A tap macOS turns off for a slow callback or for user input goes back on at once, Helm logs `scroll_tap.reenabled reason=timeout` or `reason=user_input`, and the running scroll stops. Helm logs `scroll_tap_us=<n>` per wheel event at the perf category. On quit Helm removes the tap.
- Permission: Accessibility, for the active event tap. Without it macOS refuses the tap and nothing changes. The setting stores only what is applied, so a launch without access saves mouse scrolling as off; the page then shows the switch off with the note "Helm needs Accessibility access", which shows whenever Helm lacks the access when the page opens. A toggle command that macOS refuses saves nothing and shows the HUD "Helm Needs Accessibility Access". A grant made while Helm runs did not reach the running Helm's tap in helm-vm2 (grant written to TCC.db, 2026-11-22): turning the switch on was still refused until Helm restarted, and after the restart it turned on.

### Clipboard history

- **Watcher.** A main run loop timer reads `NSPasteboard.general.changeCount` every 500 ms. On a change it reads the pasteboard on a background task.
- **Skipped copies.** Pasteboards with `org.nspasteboard.ConcealedType`, `org.nspasteboard.TransientType`, or `org.nspasteboard.AutoGeneratedType`, and copies made while an ignored app is frontmost (default: Passwords and Keychain Access).
- **Copies that look like secrets.** With **Skip Copies That Look Like Secrets** on (the default, in Clipboard settings), Helm does not store a text copy that is or holds something shaped like a credential: an API key or token with a known prefix (`sk-ant-` keys, `sk-` keys whose body mixes upper case, lower case, and digits, GitHub `ghp_`, `gho_`, `ghu_`, `ghs_`, `ghr_`, and `github_pat_` tokens, AWS `AKIA` and `ASIA` access key IDs, Slack `xoxa-`, `xoxb-`, `xoxp-`, `xoxr-`, and `xoxs-` tokens, Stripe `sk_live_` and `rk_live_` keys, Google `AIza` keys), a `-----BEGIN … PRIVATE KEY-----` block, a JWT whose header is JSON with `alg`, or a `.env` line whose upper-case key name has a `SECRET`, `TOKEN`, `PASSWORD`, `PASSWD`, `API_KEY`, or `APIKEY` part and a non-empty value. One secret anywhere in the copy skips the whole copy, so a 200-line log with one token in it is not stored. Helm reads only the first 64 KB of the text for this, and logs `clipboard.skipped reason=secret` with no text and no pattern. Detection is best effort: a secret with no known shape, or one past the first 64 KB, is stored. File copies and images are not checked.
- **Stored representations.** Plain text, RTF, HTML, PNG or TIFF (stored as a PNG file), and file URLs. An entry larger than 25 MB is skipped and logged.
- **Kinds.** Text, link (the text is one URL), email (the text is one address), color (the text parses as a color), image (titled with its size, such as "Image (64x32)"), file. Migration `clipboard_v2` adds the email kind; entries stored before it stay text.
- **Duplicates.** A copy whose content hash matches an entry moves that entry to the top and increments its copy count.
- **Clipboard History screen.** The search placeholder is "Type to filter entries…". A list (38% of the width) with a detail pane. Pinned entries show first under **Pinned**, then the rest under one section per day ("Today", "Yesterday", then the date). Each row's icon shows its content, 22 points with radius 6: the color's swatch for a color, the picture filling the square (cropped to its middle) for an image, the file's own icon for a file, and a 13-point semibold glyph in the text color on a tile of the text color at 10% for text (a page), links (no favicon: fetching one would tell the site what was copied), emails (@), and pinned entries. The detail pane rounds a picture by 12 points [V helm-vm2, 2026-11-21]. The detail pane shows a 216-point preview (the text in the monospaced font, the picture at its own size, or a color as a white card with the swatch and its value), then an **Information** list of 28-point rows on alternate fills: **Source** (the app's icon and name), **Type**, then **Characters** and **Words** for text, **Email**, **URL**, or **Path** for a file, **Dimensions** and **Size** for an image, **Size** for a file, and **Copied** ("Today at 1:45:58 PM"). A copied file whose first file is an image (by its extension, such as a screenshot copied as a file) also shows as the picture, read from the file when the pane opens. The type filter sits at the header's right end and is the shared picker: **All Types**, then Text, Images, Files, Links, Emails, and Colors Only, each with its icon. ⌘P or a click opens it.
- **Picker.** Helm's one dropdown (`PickerButton`, `PickerWindow`; the pure `PickerModel` in HelmCore). It opens 5 points left of and 9 under its trigger as a 188-point popover, at most 280 tall, on the launcher's surface material with a light tint, radius 18, the window shadow, and a 1-point inner edge in dark mode only. It holds a 40-point **Search…** field over a half-point line, with a caret in the text color, the options with semibold icons (Text Only and Images Only draw their own even 1.3-point outlines in a 16-point box: a T with end ticks and a foot, and a square frame with a sun and a hill), and a half-point line between groups, and shows no scroller. The trigger is the icon, the title in `textSecondary`, and a bold chevron, 125 wide for "All Types", with a radius-10 `selection5` fill while open and `selection10` under the pointer; the current value is the highlighted row, with no checkmark. It opens with a 150 ms ease-out fade and grow from 96 % toward its trigger and closes with a 150 ms fade, as a native menu fades out; with Reduce Motion it only fades. The target's dropdown shows and hides in one frame, and a native menu opens in one frame and fades out over about 150 ms [V helm-vm2, 60 fps screen recordings]. Typing filters the options (the popover shrinks to fit, "No Results" when none match), ↑↓ move the highlight, and so does a pointer move onto a row, with the same fill and no separate hover fill; rows that open or scroll under a still pointer keep the highlight where it is, and ↑↓ go on from the highlighted row. ↵ or a click picks, Esc clears the search first and then closes, ⌘P closes, and a click anywhere else closes it. Form dropdowns and the Settings dropdowns use it too, and take Tab focus; Space, ↵, or ↓ opens one. The AI model picker stays its own, because it shows provider headings and a detail card the shared picker does not have.
- **Actions.** ↵ **Paste** (moves the entry to the top), ⌘↵ **Copy to Clipboard**, ⌥↵ **Paste as Plain Text**, ⌘E **Edit**, ⌘. **Pin**, ⌃X **Delete**, ⌃⇧X **Delete All** (with confirmation).
- **Edit.** For text, links, emails, and colors. ⌘E pushes **Edit Entry**, a form with one **Content** text area holding the entry's text; ⌘↵ **Save** replaces the entry's text in place and returns to the list, Esc goes back unchanged. The entry keeps its source, times, copy count, and pin, takes the kind and title of the new text, and keeps only plain text (its rich text would no longer match). The pasteboard does not change. Text that another entry already holds merges into the edited entry. Measured on the target on 2026-11-20: ⌘E opens a "Content" text area with a **Save ⌘↵** footer, and saving shows the edited text in the same row at the top of **Today**.
- **Retention.** 1 day, 7 days, 1 month, 3 months (default), 1 year, or unlimited. Pinned entries never expire. Helm deletes expired entries at launch and every 24 hours.
- **Deleted means gone.** Delete, Delete All, and retention leave no copied text in the data folder. Every Helm connection runs with `PRAGMA secure_delete = ON`, so SQLite zeroes freed pages and cells. `clipboard_fts` has the FTS5 `secure-delete` option, so a delete removes its terms from the index instead of adding a tombstone. After each clipboard delete, a `wal_checkpoint(TRUNCATE)` moves the zeroed pages into `helm.sqlite` and empties the WAL.
- **Search.** FTS5 over the entry text.
- **Pasteboard privacy.** macOS 26 added `NSPasteboard.accessBehavior` and can alert when an app reads the pasteboard without a paste action. The terminal reads `alwaysAllow` on 27.2.1 [V]. Helm reads `alwaysAllow` too, and macOS shows no alert on its background reads (H18, `helm-vm` on 27.2, 2026-11-18) [V]. The Clipboard settings page shows the current access behavior, and how to allow Helm in System Settings when it is not allowed.
- **Helm's own writes.** A paste's write carries `org.nspasteboard.TransientType`, and the restore that follows is skipped by its `changeCount`, so neither enters the history. A copy that lands less than 500 ms before a Helm paste is overwritten before the watcher reads it, so it is not stored, though the restore puts it back on the pasteboard.
- **Permissions.** Accessibility for Paste. Copy works without it.

### Snippets

- Commands: **Create Snippet** (form with **Snippet**, **Name**, **Keyword**, and **Language**) and **Search Snippets** (list with a detail pane).
- **Form.** Create Snippet and Edit Snippet use the form look in two columns, each 309 points wide and 22 apart, with each label above its field, 1.5 points inside the field's edge. The **Snippet** text area fills the left column, 274 points tall, with the hint "Include {Dynamic Placeholders} for context like the copied text or the current date" under it. The right column stacks **Name** ("Snippet name"), **Keyword** ("Keyword"), and **Language**, 80 points apart. Snippet takes the focus when the form opens, and Tab goes Snippet, Name, Keyword, Language, then back to Snippet. The submit button reads **Save Snippet** on both. An error shows on its field's label row, right-aligned to the field's edge in the Red token at 11 points, so no field moves; the field's edge turns red at 40%, and its focus ring red at 60% [V, measured on the target's Create Snippet].
- A snippet is at most 65,536 characters. A keyword has 1 to 64 characters and no spaces, quotes, or backticks, because the typed-keyword buffer holds 64 characters.
- Placeholders: `{clipboard}`, `{date}`, `{time}`, `{datetime}`, `{day}`, `{uuid}`, and `{cursor}`. `{cursor}` puts the caret there after expansion by posting ← key events. The others fill as in a quicklink, with one `{uuid}` value per expansion. `{clipboard}` reads what the user copied, even while an earlier paste still waits to restore the pasteboard.
- **Highlighting.** The **Snippet** field in the form and the Search Snippets detail pane color the text as you see it; the saved and pasted text stays plain. Placeholders always get the accent color. The **Language** dropdown picks the code colors: **Plain Text** (the default), JSON, Shell, Swift, JavaScript, TypeScript, Python, SQL, or HTML. Helm does not guess the language. Code colors come from tree-sitter, a native C parser, with each language's own `highlights.scm` query; no JavaScript runs. With a language other than Plain Text, the text uses the monospaced font. Helm loads a language's grammar the first time a snippet needs it. Token colors are system colors, so they follow light and dark mode. Measured on 2026-11-18 on my Mac with a 65,536-character JSON snippet: parse and color take 12 ms p95. Guessing the language from the text did not work (plain sentences parsed as valid bash and HTML), which is why the field exists [V]. Aljan wants this feature.
- Search Snippets actions: ↵ **Paste**, ⌘↵ **Copy**, ⌘E **Edit**, ⌘D **Duplicate**, ⌃X **Delete** (with confirmation).
- **Expansion.** A listen-only `CGEventTap` on key-down events keeps the last 64 typed characters. A mouse click, an arrow key, a ⌘ or ⌃ combination, a caret jump or word delete (⌥⌫, Home, End, Page Up, Page Down), or an app switch clears the buffer. When the buffer ends with a keyword, Helm posts one Backspace per keyword character, then pastes the expansion through `PasteService` with pasteboard restore. Expansion never runs while one of Helm’s own windows is key or while secure input is on, as in a password field; those keys never reach the buffer, and Helm logs no typed text.
- **Settings, Snippets page:** an **Expand Keywords** switch (default on).
- Permissions: Input Monitoring for the listen-only tap, Accessibility for posting keys.

### AI chat

- **AI Chat** is one window, and everything in AI Chat happens inside it: no picker, sheet, or second window opens from it. Only **Open AI Settings** leaves it, for the Settings window's AI page.
  - **Surface.** The sidebar, Chat Settings, and the toolbar band draw the launcher panel's surface (`.popover` material under the same tint, see Material), so over the same backdrop they read the same values as the panel. Each pane carries its own copy of that surface over the system's sidebar and inspector materials. Every pane is nearly solid over its surface. The chat draws `chatPaneFill`, 17 over a black and 24 over a silver desktop in dark mode as the target's chat pane, and solid white in light mode. The sidebar and Chat Settings draw `chatSidePaneFill`, a step lighter (27 over a dark desktop, light gray in light mode), and a 1-point `separator` edge where they meet the chat. Text, selection, hover, and controls use the launcher's tokens.
  - **Sidebar.** A collapsible sidebar (the toolbar's sidebar button), 280 points wide as the window opens, holds **Search chats** 12 points under the toolbar and 8 points from the sidebar's edges, in line with the rows, which filters chat titles as you type, then **Recent** with the chats of the last 7 days newest first, **Last week** (7 to 14 days) and **Older** when they hold a chat, then **Archive**. A click on Archive shows or hides the archived chats; a search lists matching archived chats too. A right-click on a chat offers its chat actions. A search that matches no chat shows a "No Chats" row. Rows are 32 points tall inside an 8-point list padding, and Archive sits 10 points further down, apart from the chats, with the launcher row's fill: `selection10` when selected, `selection5` under the pointer, radius 10. Chat titles are 13 points, 21 points from the sidebar's edge; Recent and Archive show a 16-point icon at row size, and the date sections are 11-point `textSecondary` labels. Helm has no chat folders.
  - **Layout.** Whether the sidebar and Chat Settings show is saved in Helm's settings table, so it follows the data folder. A new data folder hides both, so the window opens as the chat alone, 750 × 600 pt. Chat Settings is 300 pt wide. Showing or hiding a side pane never changes the window's frame: the pane takes its room from the chat and slides in and out in the same animation. The chat keeps at least 340 pt, so a pane that opens hides the other side pane when the chat would be narrower beside both; that pane slides out first, then the new one slides in. A press during a slide (the sidebar button, ⇧⌘, or ⇧⌘M) lets the slide finish, and the panes then move to what the last press asks for; the model picker opens once Chat Settings is in place. Closed and opened again, the window takes back its last frame until Helm quits.
  - **Keyboard.** Tab and ⇧Tab cycle through Search chats, the chat list, the input bar, and the Chat Settings fields that show; in the input bar and Additional Instructions they move focus instead of typing a tab. Opening Chat Settings (⇧⌘, or the sliders button) focuses its first field, and closing it focuses the input bar.
  - **Toolbar.** The sidebar button sits after the window buttons and New Chat (⌘N) at the sidebar's right edge. Over the chat, the chat's title shows on one line (13 points, regular, `textSecondary`), 16 points after New Chat or the sidebar's edge; the model shows in Chat Settings, and the window keeps the chat's title as its own for the Window menu. The toolbar's glyphs are 12-point symbols on the system's glass buttons. On the right, ⌘ opens the actions list and the sliders button shows Chat Settings; while Chat Settings shows, the sliders button hides and the pane's close button takes its place.
  - **Input bar.** A 36-point glass pill (`NSGlassEffectView`), as the toolbar's buttons, 8 points from the chat's edges; focus does not change it. It reads "Ask anything…" in 13 points with its + inside on the left; Helm has no @ tools or / commands, so the placeholder names none. ↵ sends. ⇧↵ adds a line. The bar grows with its text up to six lines. The + opens the actions list. Helm has no dictation, so the bar shows no microphone. Replies stream in as they arrive. **Transcript.** As in Quick AI: your message is a bubble on the right (radius 12), the reply has no label, and each run of tool calls is one muted row: a 22-point tool tile, the tools' names in `textTertiary`, and a count badge. Chat text is 13 points. Right after ↵, a grey "Thinking…" row shows. While the model thinks, the row grows with its thinking text as it arrives. When the answer text starts or a tool call comes, the row collapses to one line, "▸ Thought for Ns", which a click opens again; it is saved with the chat, so a reopened chat shows it too. A model that sends no thinking text still shows the row while it thinks. Tool calls show as collapsed rows the same way. An empty chat shows the Helm mark, in the window a faint 60-point watermark (`textTertiary` at 25%).
  - **Chat Settings** is an inspector pane inside the window. Its header on the toolbar row reads "Chat Settings" (13 points, `textTertiary`, centered) with a 36-point glass close button 8 points from the right. Below it: **Model**, a dropdown that names the model and opens the model picker (its label's caps end 9 points above the box), **Working Folder** for Claude Code only (typed; a path that is no folder shows "No Such Folder" and is not saved), and **Additional Instructions**, saved per chat as you type and sent with every reply as the system prompt. A click anywhere in the box, its placeholder included, puts the caret in it. Helm has no extensions or tool toggles, so none show. The fields sit 16 points in from each side. The Model box sits 15 points in with its top 87 points under the window's top, is 34 tall, and has a radius-10 continuous corner, the `selection5` fill, and a form's edge and focus ring (`FieldBox.Style.dropdown`). It shows the model's symbol from the picker (14 points, centered 21 points in), the model's name (13 points, `textPrimary`, its first glyph 37 points in), and a 7-point bold chevron that ends 14 points from the right edge, all `textPrimary`.
  - **Model picker** is two glass cards (`NSGlassEffectView`, radius 18, the window shadow) under the Model button, with no arrow and no dimming; while they show, the Model button's chevron points up and its box shows the 2-point focus ring, half outside the box. The list card is 380 wide and at most 280 tall, its left edge 1 point left of the button's box and its top 8 under it, so it lines up with the open ring's left edge and sits 7 under its bottom. It holds a 39-point **Search…** field with an `info.circle` toggle 13 points from the right edge, a 1-point line under it, then 8 points of padding around every configured provider's models. The first provider's rows start right under the padding with no name; every later provider's rows follow a fading line in a 17-point gap and the provider's name (11 points, semibold, `textSecondary`, its first glyph 16 points in and its caps 15 points under its 32-point slot's top). A row is 36 points: the provider kind's symbol (`terminal` for Claude Code, `cpu` for the others) centered 24 points in, the model's first glyph 40 points in, and the provider's name right-aligned 17 points from the edge, all `textSecondary`; the highlight is a radius-8 `selection15` fill 8 points in from each edge. Helm has no tiers, so rows show no badge. The detail card, shown by default and hidden or shown again by the info toggle, is 200 wide, top-aligned 6 points right of the list card, and as tall as its content: the symbol at 40 points, then the title (13 points, semibold) 14 points under it and what runs the model and where (12 points, `textSecondary`) 10 under that, 12 points in from each side. A search with no hits shows "No Matching Models"; "No Models" shows only when no provider has a model. The list card may reach past the window's edge; both cards move left together so the detail card stays on the screen. ↑ and ↓ move from the field, a pointer move highlights the row under it, ↵ or a click picks, and picking saves the model and closes the picker. Esc clears the search and then closes. A click anywhere outside both cards only closes them. Another app taking the keyboard, closing the window, or the delete alert closes them too. Both cards fade in over 70 ms and out over 120 ms, easing out, and take the keyboard on the first frame; with Reduce Motion they show and hide at once.
  - **Actions (⌘K)** is the launcher's action list in its own layout: 500 points wide and at most 375 tall, radius 18, on system glass (`NSGlassEffectView`, which reads 46 over the chat with a lit top and bottom edge), centered on the window with its top edge 90 points below the window's; the window behind does not dim. The search sits on top, a 39-point row with no box or icon whose caret sits 16 points and text 18 points from the panel's edge, over a 1-point `separator` line across the panel. The rows follow, 8 points below the line, as in the launcher's list but with no section titles, a selection of radius 10, and keycaps of radius 5; groups are split by a 17-point gap (8, a 1-point line, 8) whose line fades out toward both panel edges, clear 4 points in and full from 48 points in. The list scrolls past 375 points, and as the search filters, the panel keeps its top edge and its bottom edge moves up. It fades in over 70 ms and out over 120 ms, ease-out, and takes the keyboard on its first frame; under Reduce Motion it shows and hides at once, and reopening it while it fades out fades it back in. It opens with its search field focused and closes on Esc, ⌘K, a second click on ⌘ or +, running an action, a click anywhere outside it (that click only closes it, as with the model picker), or when another app or window takes the keyboard. It offers Change Model… ⇧⌘M, Chat Settings… ⇧⌘,, Open AI Settings ⌥⌘,; then for the shown chat Archive Chat or Unarchive Chat, Stop Reply ⌘. while its reply streams, and Delete Chat ⌃X (with confirmation, an alert over the window; ⌃X has no text editing meaning in macOS, so it works from any field). The shortcuts also work without opening the list; pressed while the list shows, they close it first, as a click on a row does. Every other ⌘ key pressed in the list, such as ⌘N or ⌘,, also closes it first; ⌘K, ⌘W, and ⌘Q only close it, and the Edit keys (⌘Z, ⇧⌘Z, ⌘X, ⌘C, ⌘V, ⌘A) stay in its search field. Cancelling the delete alert puts focus back where it was, or in the input bar when that field is gone (the model picker closes as the alert shows). Deleting the shown chat clears the input bar. ⌘N always opens a new chat that is not archived; it reuses the shown chat only while that chat is empty and not archived. The new chat starts with an empty input bar, so a draft never carries over. Helm has no attachments or dictation, so the list offers neither.
- **Quick AI.** In root search, Tab pushes the Quick AI screen inside the launcher, with the query as the first message of a new chat when the query is not empty; with an empty query it shows the chat Quick AI showed last, or a new one. Root search is empty when the screen pops. The header always shows the hint on the right in root search, unless argument fields show: "Quick AI" (13 points, `textSecondary`) and a ⇥ keycap, 8 points apart.
  - **Screen.** It fills the panel at its normal size; the search bar and the footer pills hide under it. A 52-point header holds the back chevron, the chat's title (13 points, regular) over its model (11 points, `textSecondary`), and on the right **Open in AI Chat** (⌘O), a 16-point `textPrimary` symbol with a 1.5-point stroke. The screen draws no fill of its own, so the panel surface shows through as in root search. Below the header are the transcript, which scrolls, and a bottom bar 8 points from the edges: a round + (New Chat), the "Ask anything…" input, which grows up to four lines, and a round ⌘ that opens the action list, 8 points apart. The buttons are 36-point circles with a 15-point `textPrimary` glyph centered; the input is a 36-point pill with its text 16 points from its ends. All three have a field's `selection5` fill and a 1-point `separator` edge, and focus changes none of them. ↵ sends and ⇧↵ adds a line. Esc or the chevron goes back to root search and keeps the chat.
  - **Transcript.** The same in AI Chat. Text starts 16 points from the edges, in line with the header. No message carries a label.
    - **Your message.** A bubble on the right edge: 14-point body text, 12 points of padding at the sides and 8 above and below, corner radius 12, `selection5` fill. It hugs its text and is at most 70% of the transcript's width; a longer message wraps inside it, its lines left-aligned.
    - **Reply.** Plain 14-point body text from the left edge, one blank line below the bubble.
    - **Tool calls.** Each run of tool calls shows as one row: a 15-point tool symbol, 6 points, the tools' names (14 points, `textSecondary`), 4 points, and a count badge (a capsule at least 19 by 17 points, `selection10`, the count in 12-point medium `textSecondary`). A click opens it to the run's own tool rows.
  - **Actions (⌘K or ⌘).** Change Model… ⇧⌘M (the models under their provider's name, in the list itself, because a popover would take the keyboard and hide the launcher), New Chat ⌘N, Open in AI Chat ⌘O, Copy Last Reply ⇧⌘C once the chat has a reply; then Stop Reply ⌘. while its reply streams, and Open AI Settings ⌥⌘,. The shortcuts also work from the input. Archive and Delete stay in AI Chat.
  - **One chat, two places.** Quick AI is AI Chat's chat shown in the launcher: it is saved like any chat and listed in AI Chat's sidebar. A reply keeps streaming while the launcher hides or the screen pops. **Open in AI Chat** closes the launcher to root search and shows the same chat in the AI Chat window, its streaming reply included. Whichever of the two shows last draws the chat; closing the AI Chat window still stops the reply.
  - The **AI Chat** command still opens the window. Reopening the launcher follows the pop-to-root rules.
- **Ask AI** is a fallback command that does the same as Tab.
- Messages render Markdown through `AttributedString(markdown:)`. Code blocks use JetBrains Mono.
- **Provider-agnostic.** One `ChatProvider` protocol streams a reply as thinking deltas, text deltas, tool calls, a finish event, and error events. The model picker lists every model of every configured provider. Three provider kinds ship in v1.
  - **Anthropic.** The Messages API with streaming. Thinking blocks show as the thinking row when a reply has them; Helm does not turn extended thinking on.
  - **OpenAI-compatible.** A base URL, a key, and a model list. One kind covers OpenAI, OpenRouter, Ollama, and LM Studio.
  - **Claude Code.** Helm runs the local `claude` CLI as a subprocess in print mode with streaming JSON output, so chats use Aljan's Claude subscription and his Claude Code setup (tools, MCP, skills). Each Helm chat keeps the CLI session id and resumes it for the next message. A per-chat working folder is set in Chat Settings (default `~`). Tool-use events show as collapsed rows in the transcript. Helm runs `claude -p --output-format stream-json --verbose --include-partial-messages` and reads text and thinking from the `stream_event` deltas and tool calls from the `assistant` lines; a subagent's own lines (those with a `parent_tool_use_id`) stay out of the transcript. The H20 owner confirms the exact flags with `claude --help` and records them.
- API keys live in the Keychain and never in the database, the defaults, or a log. The Claude Code provider needs no key.
- Network errors retry once with a warning toast, then fail with a toast that names the status code and the provider. A 401 fails at once, because a retry cannot fix a wrong key. A Claude Code subprocess that exits non-zero fails with a toast that shows its last stderr line.

## Permissions summary

| Feature | Permission | Asked when | Without it |
|---|---|---|---|
| Core shell, applications, quicklinks, calculator, color picker, notes, file search | None | Never | Works |
| System commands | Automation for System Events and Finder | macOS asks on the first Apple Event | That command fails with a toast |
| Window management, window switcher, menu bar search | Accessibility | First run of the command | Permission screen |
| Paste in emoji, clipboard history, and snippets | Accessibility | First Paste | Permission screen; Copy still works |
| Snippet expansion | Input Monitoring and Accessibility | Turning on **Expand Keywords** | No expansion; the Snippets page shows why |
| Hyper key | Accessibility | Turning on the Hyper key | The switch stays off |
| Mouse scrolling | Accessibility | Turning on **Mouse Scrolling** or a toggle command | The switch stays off; scrolling is unchanged |
| Clipboard history | None; macOS allows background reads on 27.2 [V] | Never | See Clipboard history |
| AI chat | Network only | Never | Failure toast |

Helm is signed with one stable identity, so macOS keeps these grants across rebuilds. An ad-hoc signature changes on every build and macOS drops the grants each time.

## Storage

Helm keeps user data in SQLite through GRDB 7 and a `DatabasePool` in WAL mode. The data folder is `~/Library/Application Support/<bundle identifier>/`, or the `HELM_DATA_DIR` environment variable when it is set. Each migration is named `<feature>_v<n>`, such as `frecency_v1`, so sibling feature PRs never pick the same name. GRDB runs migrations in registration order, and a migration is never edited after it lands.

```sql
CREATE TABLE settings (
	key TEXT NOT NULL PRIMARY KEY,
	value TEXT NOT NULL
) STRICT, WITHOUT ROWID;

CREATE TABLE item_preferences (
	item_id TEXT NOT NULL PRIMARY KEY,
	alias TEXT,
	hotkey TEXT,                         -- canonical "ctrl+opt+cmd+k"
	favorite_order REAL,
	is_enabled INTEGER NOT NULL DEFAULT 1,
	fallback_order REAL
) STRICT, WITHOUT ROWID;
CREATE UNIQUE INDEX item_preferences_alias ON item_preferences(alias) WHERE alias IS NOT NULL;
CREATE UNIQUE INDEX item_preferences_hotkey ON item_preferences(hotkey) WHERE hotkey IS NOT NULL;

CREATE TABLE frecency (
	item_id TEXT NOT NULL PRIMARY KEY,   -- also "emoji:<value>"
	frecency_date REAL NOT NULL,
	search_terms TEXT NOT NULL,          -- JSON array, at most 3
	opened_at TEXT NOT NULL
) STRICT, WITHOUT ROWID;

CREATE TABLE quicklinks (
	id TEXT NOT NULL PRIMARY KEY,        -- ULID
	name TEXT NOT NULL,
	link TEXT NOT NULL,
	open_with TEXT,
	created_at TEXT NOT NULL,
	updated_at TEXT NOT NULL
) STRICT, WITHOUT ROWID;

CREATE TABLE clipboard_entries (
	id TEXT NOT NULL PRIMARY KEY,        -- ULID
	kind TEXT NOT NULL CHECK (kind IN ('text', 'link', 'color', 'image', 'file')),
	title TEXT,
	text TEXT,
	source_bundle_id TEXT,
	content_hash TEXT NOT NULL UNIQUE,
	first_copied_at TEXT NOT NULL,
	last_copied_at TEXT NOT NULL,
	copy_count INTEGER NOT NULL DEFAULT 1,
	pinned_position REAL
) STRICT;
CREATE INDEX clipboard_entries_last_copied_at ON clipboard_entries(last_copied_at);

CREATE TABLE clipboard_representations (
	entry_id TEXT NOT NULL REFERENCES clipboard_entries(id) ON DELETE CASCADE,
	uti TEXT NOT NULL,
	data BLOB,                           -- text, RTF, and HTML inline
	file_name TEXT,                      -- images under clipboard/<hash>.png
	PRIMARY KEY (entry_id, uti)
) STRICT, WITHOUT ROWID;

CREATE VIRTUAL TABLE clipboard_fts USING fts5(text, content='clipboard_entries', content_rowid='rowid');
INSERT INTO clipboard_fts(clipboard_fts, rank) VALUES ('secure-delete', 1);
-- Insert and delete triggers keep clipboard_fts in step; an entry's text never changes.
-- title holds the first line, the file name, or "Image", so the list never reads text.

CREATE TABLE snippets (
	id TEXT NOT NULL PRIMARY KEY,
	name TEXT NOT NULL,
	text TEXT NOT NULL,
	keyword TEXT UNIQUE,
	language TEXT NOT NULL DEFAULT 'plain' CHECK (language IN ('plain', 'json', 'shell', 'swift', 'javascript', 'typescript', 'python', 'sql', 'html')),
	created_at TEXT NOT NULL,
	updated_at TEXT NOT NULL
) STRICT, WITHOUT ROWID;

CREATE TABLE ai_chats (
	id TEXT NOT NULL PRIMARY KEY,
	title TEXT NOT NULL,
	session_id TEXT,
	folder TEXT NOT NULL,
	created_at TEXT NOT NULL,
	updated_at TEXT NOT NULL
) STRICT, WITHOUT ROWID;

CREATE TABLE ai_messages (
	id TEXT NOT NULL PRIMARY KEY,
	chat_id TEXT NOT NULL REFERENCES ai_chats(id) ON DELETE CASCADE,
	position INTEGER NOT NULL,
	role TEXT NOT NULL CHECK (role IN ('user', 'assistant', 'tool')),
	text TEXT NOT NULL,
	created_at TEXT NOT NULL,
	UNIQUE (chat_id, position)
) STRICT, WITHOUT ROWID;
```

Each table lands in the migration of the PR that first uses it. Notes keep the absorbed `notes` schema in `notes.sqlite`.

### Settings keys

`SettingKey` is an enum. Each case has a type and a default, so no code reads a raw string.

| Key | Default |
|---|---|
| `launcherHotkey` | `opt+space` |
| `popToRootTimeout` | `90` |
| `showMenuBarIcon` | `true` |
| `clipboardRetentionDays` | `90` (`0` means unlimited) |
| `clipboardIgnoredApps` | `["com.apple.Passwords", "com.apple.keychainaccess"]` |
| `snippetExpansionEnabled` | `true` |
| `hyperKeyEnabled` | `false` |
| `hyperKeyIncludeShift` | `true` |
| `mouseScrolling` (`mouse_scrolling`, sorted-keys JSON of `ScrollSettings`) | Off; smoothing on for both wheels, reverse off, step 40, speed 1, duration 0.35 s; keys Option, Command, Shift; no apps |
| `aiProviders` | `[{kind: "claudeCode"}]`; Anthropic and OpenAI-compatible entries are added in Settings |
| `aiDefaultModel` | The first model of the first provider |
| `translateModel` (`translate_model`) | The first model of the first Anthropic or OpenAI-compatible provider |
| `themeAppearance` (`theme_appearance`) | `system` |
| `themeGlass` (`theme_glass`) | `clear` |
| `themeAccent` (`theme_accent`) | `system` |

Launch at login is not stored. `SMAppService` is its only source of truth.

## Performance budgets

Each budget names the probe that measures it. `helmctl` is the verify driver in `scripts/verify/`. Perf log lines come from `Logger(subsystem: "com.aljan.helm", category: "perf")` at notice level, so `log show` can read them after the run.

| Budget | Limit | How it is measured |
|---|---|---|
| Hotkey to panel visible | p50 ≤ 25 ms, p95 ≤ 50 ms over 50 opens | `helmctl perf hotkey`: post the hotkey with `CGEvent`, poll `CGWindowListCopyWindowInfo` until the panel is on screen, record the poll cost with the result |
| Keystroke to results drawn, root search | p95 ≤ 16 ms over 100 keystrokes | Helm logs `keystroke_render_ms`, from the key event's `timestamp` to the end of `displayIfNeeded()` on the table |
| Keystroke to file results, Search Files, warm | p95 ≤ 300 ms | Helm logs `file_results_ms` from the key event to the first drawn result rows |
| Arrow key to selection drawn, any list | no slower than trunk (`perf-gate.swift --probe move`) | Helm logs `list_move_ms` from the key event to the end of `displayIfNeeded()` on the list; `helmctl perf move` |
| Launch to ready | ≤ 500 ms | Helm logs `launcher_ready_ms` from process start to the hotkey registered and the panel built |
| Idle memory | Core shell ≤ 50 MB; all v1 features ≤ 100 MB | `helmctl perf idle`: `phys_footprint` from `proc_pid_rusage`, 60 s after 10 open and close cycles, notes and AI windows closed |
| Idle CPU | ≤ 0.1% average | `helmctl perf idle`: change in user plus system CPU time over 120 s with the panel hidden |
| Idle wakeups | ≤ 3 per second | `helmctl perf idle`: change in `ri_pkg_idle_wkups` over 120 s |
| Copy to clipboard entry stored | ≤ 600 ms | Helm logs `clipboard_store_ms` from the change-count read to the committed row, plus the poll delay |
| Snippet keyword to expanded text | ≤ 150 ms | Helm logs `snippet_expand_ms`; `helmctl` reads the target text through Accessibility |
| Window command to new frame | ≤ 100 ms | Helm logs `window_command_ms` from the command to the frame read back |
| Menu Items, first rows | ≤ 300 ms for Safari | Helm logs `menu_first_rows_ms` |
| Switch Windows list | ≤ 100 ms | Helm logs `window_list_ms` |
| Emoji grid first frame | ≤ 50 ms | Helm logs `emoji_first_frame_ms` |
| Tab to Quick AI screen drawn | p95 ≤ 300 ms over 20 Quick AI runs | `helmctl perf ai`: `quick_ai_render_ms`, from Helm's `push_render_ms` lines for `helm.quick-ai` |
| Stub first chunk to first reply text drawn | p95 ≤ 50 ms | Helm logs `ai_first_token_ms` |

## Verification hooks

These hooks exist so the verify driver can run Helm without touching Aljan's own data or hotkeys.

- `HELM_DATA_DIR` moves the data folder, including `notes.sqlite` and clipboard image files.
- `HELM_LAUNCHER_HOTKEY` overrides the launcher hotkey for that process, with the same canonical format as the `launcherHotkey` setting. Verify runs use `ctrl+opt+cmd+f19`, because another app may own ⌥Space on Aljan's Mac.
- Every control the driver reads has an accessibility identifier: `helm.search`, `helm.results`, `helm.row.<n>`, `helm.footer.primary`, `helm.footer.actions`, `helm.toast`, `helm.actionPanel`, `helm.actionPanel.search`, `helm.actionPanel.section`, `helm.actionPanel.row`, and `helm.hud`.
- Helm logs `launcher.ready`, `panel.shown`, and `panel.hidden` at notice level.
- `HELM_DEBUG_HOOKS=1` makes Helm observe the distributed notification `com.aljan.helm.debug.block-main`, which sleeps the main thread for 2 s between the log lines `debug.block_main start` and `end`. `helmctl debug block-main` and `helmctl scroll --block-main` post it, so a lane shows that mouse scrolling keeps up while main is busy. Release builds have the hook too, because verify builds are Release; it does nothing without the variable.
- Verify builds use the bundle identifier `com.aljan.helm.verify`, so their defaults and permissions never mix with the daily app's `com.aljan.helm`.

## Decisions (Aljan, 2026-11-17)

1. **Forge.** The program creates a private GitHub repository for Helm under Aljan's account and pushes `main`. PRs and CI work normally.
2. **Signing identity.** The local self-signed certificate `Helm Dev` in the login keychain (created 2026-11-17, valid 10 years, trusted for code signing only). Aljan chose it over his company team certificates. Sign with `codesign -s "Helm Dev"`; there is no Team ID, so XcodeGen uses manual signing with `CODE_SIGN_IDENTITY = "Helm Dev"` and an empty `DEVELOPMENT_TEAM`. The VM does not have this certificate, so H00 grants VM permissions to the identity Helm is signed with.
3. **AI provider.** Provider-agnostic, with a Claude Code provider that runs the local `claude` CLI. See AI chat.
4. **Currency.** Yes, from a free keyless rate API with a daily cache. See Calculator.
5. **Standalone notes app.** It is retired. Helm starts with an empty `notes.sqlite` and imports nothing.
6. **Hotkey.** The daily Helm uses ⌥Space. Aljan frees ⌥Space in any other app before daily use. Verify runs keep `ctrl+opt+cmd+f19`.
