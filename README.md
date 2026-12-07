# Ortodos

A simple native Mac to-do app built on [attodo](https://github.com/orta/todos.at): the open to-do format on atproto. Sign in with an atproto account, such as a Bluesky one, and your to-dos sync through it.

![The Ortodos window, showing the Logbook: to-dos grouped under Today, Yesterday and Earlier, with the sidebar's lists on the left](docs/screenshot.png)

Built as a reference native Mac app.

Ortodos uses attodo's Swift package, [`orta/attodo-swift`](https://github.com/orta/attodo-swift), and its two libraries: `Attodo`, the sync engine, and `AttodoAtproto`, which signs in and syncs over atproto. The package comes with the engine already built, so Ortodos needs no Rust and no checkout of todos.at.

## Run it

Open `Ortodos.xcodeproj` in Xcode 26 and run. Xcode fetches the attodo package the first time, as it would any Swift package. Or, from the terminal:

```sh
xcodebuild -project Ortodos.xcodeproj -scheme Ortodos -derivedDataPath build/DerivedData build
open build/DerivedData/Build/Products/Debug/Ortodos.app
```

It needs macOS 14 or later.

Builds are signed with Puzzmo's Developer ID, team `D42P65B227`. With a stable signature, macOS sees each build as the same app, so it doesn't ask for your password before Ortodos can read the session it saved in the Keychain. Without that certificate, choose your own team in the target's Signing & Capabilities, or sign ad hoc and expect the password prompt after each rebuild:

```sh
xcodebuild -project Ortodos.xcodeproj -scheme Ortodos -derivedDataPath build/DerivedData build CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=
```

### Changing attodo at the same time

To work on attodo and Ortodos together, build the engine in a todos.at checkout, which needs Rust:

```sh
../todos.at/swift/build-xcframework.sh
```

Then, in the project's Package Dependencies, remove `attodo-swift` and add the checkout's `swift` folder with Add Local…. Switch back before committing.

### The demo

```sh
open build/DerivedData/Build/Products/Debug/Ortodos.app --args --demo
```

The demo runs on the engine's in-memory network (`SimNetwork`). A simulated friend, Sam, shares two lists with you, Groceries and Flat. Every so often Sam adds or completes something, and Ortodos syncs it in. Nothing in the demo is saved. In Xcode, add `--demo` under Scheme › Run › Arguments.

## What's there

| | |
| --- | --- |
| Lists | Inbox, Today (with This Evening), Upcoming, Anytime, Someday, Logbook and Trash, from the engine's lists (SPEC §6) |
| Shared lists | The attodo spaces you share with an Atmosphere Group |
| Grouping | Upcoming by day, the Logbook by date |
| Completing | A completed to-do stays put for a moment, then moves to the Logbook |
| Cards | Double-click a to-do to open it as a card: title, notes, When, Trash. Return or Esc closes it |
| The When popover | Today, This Evening, Tomorrow, Anytime, Someday, Inbox |
| Drag and drop | Drag to-dos onto a list in the sidebar: Today, Upcoming, Anytime, Someday, Inbox, Logbook (completes), Trash |
| Quick Find | ⌘F, across lists and to-dos |
| Undo | Complete, When, Trash, title and notes |
| Dark mode | Yes |

### Keys

| | |
| --- | --- |
| ⌘N, Space | new to-do in this list |
| ↑ ↓, ⇧↑ ⇧↓ | move, extend the selection |
| Return | open the selected to-do |
| ⌘K | complete or reopen |
| ⌘T ⌘E ⌘R ⌘O | Today, This Evening, Anytime, Someday |
| ⌘S | When… |
| ⌫, ⌘⌫ | move to the Trash |
| ⌘1–⌘6 | Inbox, Today, Upcoming, Anytime, Someday, Logbook |
| ⌘F | Quick Find |
| ⌃⌘S | sync now |

## Signing in

Sign In is in the sidebar footer and in Settings. Type a handle, then either:

- **Sign In** opens your server's sign-in page in a sheet over the window.
- **Use a Browser** opens it in a browser you pick, such as your default one, where you may already be signed in. When you're done, the browser sends you back to Ortodos through the `io.orta:` URL scheme (`Info.plist`).

`AttodoAtproto` does the rest. It resolves the handle, runs OAuth, keeps the session in the Keychain, and refreshes it. It also finds your personal space, making it the first time, and the shared spaces you've joined, then syncs them all. If your server ends the session, the footer says so and offers to sign in again, and your changes wait until you do.

Ortodos is an OAuth client whose ID is `https://orta.io/ortodos/oauth-client-metadata.json`. Your server fetches that file to learn about Ortodos. It's `oauth-client-metadata.json` in this repository, which GitHub Pages serves at that URL, so pushing to `main` updates it. It comes from `AppModel.client.metadataJSON(clientName: "Ortodos")`: regenerate it if the client or its scope changes.

### Signing in without the hosted file

Debug builds can sign in as a loopback client, which atproto servers accept for development with nothing hosted. Turn on "Sign in as a loopback client" in Settings, or pass `-loopbackSignIn YES`, and relaunch. The sign-in page then opens in your browser and comes back to a server Ortodos runs on `127.0.0.1`, which is why Debug builds have the incoming-connections entitlement. Servers may keep loopback sessions short, so expect to sign in again more often.

## Where to-dos live

Signed in, Ortodos keeps a device for your account in `~/Library/Containers/io.orta.ortodos/Data/Library/Application Support/Ortodos/account-<did>.json`, and syncs it. Signed out, it keeps one for a local identity (`did:local:…`) in `device.json`, next to it. The engine holds every edit as unsent until it can send it, the same as it would offline.

A device belongs to one DID, so signing in can't simply take over the local to-dos. Instead, Ortodos offers to move the open ones into your account: each is copied into your personal space, with its notes and When, and `device.json` is renamed so they aren't offered twice. To-dos scheduled for a later date become Anytime, because the engine can't set a date yet. Signing out goes back to the local to-dos and keeps the account's device, with any unsent changes, for next time.

## What's missing, and why

**What the engine can't edit yet.** `attodo-swift` 0.3 can add a to-do and change its title, notes, done state, When and Trash state. It can't create areas, projects, headings, tags or checklists. It can't set a deadline or a specific date, and it can't reorder to-dos or move them between lists. Ortodos shows projects and deadlines made by other apps, but can't make them. These need new methods in `rust/attodo-ffi` and the Swift wrapper first.

## How it's built

| Path | What it is |
| --- | --- |
| `Ortodos/Store/Account.swift` | `AppModel`: who's signed in, signing in and out, and moving to-dos from this Mac |
| `Ortodos/Store/Backend.swift` | Where the device lives: on disk for this Mac or an account (with its transport and spaces), or the demo network with its simulated friend |
| `Ortodos/Store/Store.swift` | The app's state: the lists as rows, selection, edits with undo, the sync loop |
| `Ortodos/Store/ListID.swift` | The sidebar's lists, and how each splits into sections |
| `Ortodos/Store/LocalDay.swift` | The engine's `YYYY-MM-DD` days, as headings and deadlines |
| `Ortodos/Views/` | SwiftUI: sidebar, list, row, card, When popover, Quick Find, sign-in |
| `Info.plist` | The `io.orta:` URL scheme, for signing in through a browser |
| `oauth-client-metadata.json` | Ortodos as an OAuth client, to host at its client ID |
| `Ortodos/App/DebugLaunch.swift` | Debug-only launch arguments that open a given state, for screenshots |
| `scripts/make-icon.swift` | Draws the app icon |

The project uses Xcode's synchronized folders, so new files under `Ortodos/` are picked up without editing the project.

### Opening a given state

Debug builds take arguments that open the app in a given state, so a screen can be checked without clicking through to it:

```sh
build/DerivedData/Build/Products/Debug/Ortodos.app/Contents/MacOS/Ortodos --demo -list today -open 3
build/DerivedData/Build/Products/Debug/Ortodos.app/Contents/MacOS/Ortodos --demo -list anytime -select 2 -when YES
build/DerivedData/Build/Products/Debug/Ortodos.app/Contents/MacOS/Ortodos --demo -find milk -appearance dark
```

`DebugLaunch.swift` lists them all.
