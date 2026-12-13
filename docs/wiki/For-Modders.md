# For Modders

## Layout

| Path | What |
|---|---|
| `conflict-watch/Sources/Core/` | Foundation only: `SQLiteDB` (a thin SQLite wrapper), `SaveFiles` (finding and safely copying saves), `SnapshotReader`, `ConflictDiff`, `ConflictTypes`, `Presentation` (toast wording, filters, batching), `Settings`, `Watcher` (the polling loop), `GameNames` (the game's names and rating words by number), `LogModel` and `LogFilter` (the event log: kinds, parsing, linking, filters, read markers, the per-campaign file), `Places` and `PlaceCards` (the galaxy, zone ratings compared with the galaxy, what you know about places) |
| `conflict-watch/Sources/App/` | AppKit: `main.swift` (command-line modes), `AppController` (menu-bar item, menu, settings, wiring), `ToastCenter` and `ToastView` (the toasts), `CompanionPanel` (the floating panel, following the game, giving the keyboard back), `LogView`, `PlacesView`, `HotKey` (⌃⌥L through Carbon), `Theme` |
| `conflict-watch/Tests/main.swift` | Self-tests and fixture commands |
| `conflict-watch/Info.plist`, `VERSION` | The bundle's info; the version is filled in at build time |
| `tools/` | Build, test, privacy check, wiki publishing |
| `docs/wiki/` | This wiki's source |

There is no Xcode project or Swift package: `tools/build.sh` calls `swiftc` directly, so the Command Line Tools are enough. Some Command Line Tools installs ship a newer macOS SDK than their compiler understands; the build scripts try each installed SDK, newest first, and use the first that works. Set `SDKROOT` to pick one.

## Build and test

```bash
tools/test.sh
```

```bash
tools/build.sh
```

`tools/test.sh` builds the core with the self-tests and runs them against fixture saves in a temporary folder. When the Mods build is installed, fixtures use the game's own save schema (`datag.mp3`, plain SQL in the Mods build), and the tests check that every column Conflict Watch reads exists in it and that the installed map has its factions and quadrants. `STF_MODS_RESOURCES` points them at another install.

`tools/build.sh --host` builds for this Mac only (faster); `--zip` also makes the release zip.

## Command-line modes

Run the binary inside the app (`"dist/Conflict Watch.app/Contents/MacOS/ConflictWatch"`) with:

| Option | What |
|---|---|
| `--print-status` | Reads the save once, prints the status and the active conflicts with their kind numbers, and quits. Nothing appears on screen |
| `--print-log` | Prints the event log as the panel builds it (kind, tier, parsed conflict cards, factions found) |
| `--render-panel DIR` | Draws the panel's two tabs into PNG files from your save, off screen. `--render-filter wars` picks a view first |
| `--render-sample DIR` | Draws the sample toasts into PNG files in `DIR` and quits (the wiki's pictures). `--names-from SAVEDIR` takes faction names from that folder's map, or the installed game's |
| `--save-dir DIR` | Watches another folder |
| `--demo` | Shows the sample toasts at launch |
| `--open-panel [zones]` | Opens the event log (or zone details) at launch |

To see real toasts without playing, make a fixture save and change it step by step:

```bash
dist/build/selftest --make-fixture /tmp/cw-fixture
```

```bash
"dist/Conflict Watch.app/Contents/MacOS/ConflictWatch" --save-dir /tmp/cw-fixture
```

```bash
dist/build/selftest --fixture-step /tmp/cw-fixture 1
```

Step 1 starts a Solar War, 2 ends it, 3 starts an alliance, 4 pushes conflicts' end days back.

## The save format

See [How It Works](How-It-Works.md#what-it-reads) for the tables and columns read. Things worth knowing:

- The Mods build's saves, data and maps are plain SQLite (`SQLite format 3` header). The regular build's are encrypted; Conflict Watch only reports that and moves on.
- The game commits often and uses a rollback journal in persist mode: `game_N.db-journal` usually exists with a zeroed header. A non-zero header means a write is in progress.
- Conflicts and alliances share `GameConflict`. A row is deleted when its conflict ends. `turnEnding` is -1 when there's no set end.
- `GameConflict.regionId` matches `MapQuadrant.regionId` of an active quadrant (`active = 1`).
- Conflict kinds are 1 Trade Ban, 2 Trade War, 3 Spy War, 4 Solar War, 5 Alliance, 6 Trade Alliance, 7 Duel of Assassins; zone types 1 Population, 2 Farming, 3 Mining, 4 Refinery, 5 Industrial, 6 High Tech Industrial, 7 Luxury Population, 8 Tradeway, 9 Wilderness, 10 Orbital Station. `GameNames` has these, the rumor names, planet descriptions and the words for each rating level.
- A log category means different things in each table: `SystemLog` 4 is a conflict end, `CaptainsLog` 4 a first world-fall. Key on (table, `entryTypeId`).
- The log flips or drops faction title words: "Clan Moklumnue" for Moklumnue Clan, "Steel Song" for Steel Song Clan. `Names.variants` covers both, plus the game's short names ("Coalition").
- Conflict starts and ends go to `SystemLog`, with `entryTypeId` 3 (begun) and 4 (ended). The log may write a faction's name without its title word ("Steel Song" for "Steel Song Clan").
- The save keeps the whole log (`SystemLog` for galaxy news, `CaptainsLog` for your own); `ShipsLog` and `CrewLog` were empty in a 650-day campaign. The categories seen so far are listed on the [Roadmap](Roadmap.md#the-event-logs-data).

## Privacy guard

This repo is public. Run once per clone:

```bash
tools/install_hooks.sh
```

It installs a pre-commit and a pre-push hook that run `tools/check_public.sh`: home-folder paths with a user name in them, and commits not authored with a GitHub noreply email, are refused. Put anything else that must never be published (your real name, personal email, local user names) in `.git/info/private-patterns`, one case-insensitive regular expression per line; that file is never committed. `tools/check_public.sh all` checks the whole history.

## Publishing the wiki

The Wiki tab is a separate git repo. GitHub only creates it when its first page is saved in the web UI, and that commit is authored with the name and email on your GitHub account. So, once:

1. Open the repo's **Wiki** tab, click **Create the first page**, and save it as it is.
2. Right away, run `tools/publish_wiki.sh --scrub`. It replaces the wiki's whole history with one commit of `docs/wiki/`, authored as this checkout's noreply identity, and lists the authors left (only that one).

After that, `tools/publish_wiki.sh` publishes `docs/wiki/` as a new commit, and `tools/publish_wiki.sh --check` lists the wiki's commit authors and flags any that aren't anonymous. Links between pages are written `Page.md` so they work in the repo; the script turns them into wiki links.

## Releases

1. Bump `conflict-watch/VERSION` and add a [Changelog](Changelog.md) entry.
2. `tools/test.sh`, then `tools/build.sh --zip`.
3. Create a GitHub release with `dist/ConflictWatch-<version>.zip`.
