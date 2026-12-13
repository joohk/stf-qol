# stf-qol

Quality-of-life mods and companion tools for **Star Traders: Frontiers**.

**[The wiki](https://github.com/joohk/stf-qol/wiki)** · [Getting started](docs/wiki/Getting-Started.md) · [Releases](https://github.com/joohk/stf-qol/releases) · [FAQ](docs/wiki/FAQ.md)

## Conflict Watch

Faction conflicts start and end with one line in the event log, easy to miss mid-jump. **Conflict Watch** is a small Mac menu-bar app that pops a toast over the game the moment a conflict or alliance starts or ends: who is fighting, what kind of conflict, where, how long it will run, who won, and what it means for you (your rank, permits, edicts and warrants with each side).

![A new Solar War](docs/wiki/images/toast-conflict-started.png)

![A Trade War is over](docs/wiki/images/toast-conflict-ended.png)

- Toasts float over the full-screen game without taking focus, and stack at the corner you pick.
- Options: how long they stay up (or until clicked), position, sound, how many at once, full or compact, which events, and whether to show every faction or only the ones you have ties to.
- The menu lists every active conflict with the days left, and the recent changes, so a missed toast is one click away.
- **Event log** (⌃⌥L): the whole campaign's log, which the game's own can't scroll back through, coloured by kind, with filters, search and "new since you last looked". See [Event Log](docs/wiki/Event-Log.md).
- **Zone details**: every rating of every zone (the game's tooltip shows two or three), compared with the rest of the galaxy, plus your standing, conflicts, rumors and contacts there. See [Zone Details](docs/wiki/Zone-Details.md).
- It reads copies of your save and never changes it. Nothing goes over the network.

It needs **macOS 13 or later** and the game's **Mods build** (the moddable version of Star Traders: Frontiers that Steam offers next to the regular one): the regular build encrypts its saves. See [Getting started](docs/wiki/Getting-Started.md).

![The event log](docs/wiki/images/panel-event-log.png)

**Coming next** ([roadmap](docs/wiki/Roadmap.md)): a conflicts pane in the same panel, so every conflict and your standing is on screen at a glance.

## Install

1. Download `ConflictWatch-<version>.zip` from the [latest release](https://github.com/joohk/stf-qol/releases/latest), unzip it and move **Conflict Watch** to Applications.
2. The app isn't notarized, so the first time, right-click it and choose **Open**, then **Open** again.
3. Start the game's Mods build and load or start a campaign. The menu bar's crossed-flags icon says "Watching slot N" once it has found your save.

Or build it yourself: `tools/build.sh` (needs only the Command Line Tools: `xcode-select --install`).

## Bugs and feedback

Open an [issue](https://github.com/joohk/stf-qol/issues/new/choose). For a bug, choose **Copy diagnostics for a bug report** in the Conflict Watch menu and paste it in: it says what the app could read, without your save or your user name.

## For modders

| Path | What |
|---|---|
| `conflict-watch/Sources/Core/` | Save reading, the diffing of conflicts, toast wording, filters and settings (Foundation only) |
| `conflict-watch/Sources/App/` | The menu-bar app and the toast panels (AppKit) |
| `conflict-watch/Tests/` | Self-tests against fixture saves (`tools/test.sh`) |
| `tools/build.sh` | Builds `dist/Conflict Watch.app` (Apple silicon and Intel); `--zip` for a release |
| `tools/publish_wiki.sh` | Publishes `docs/wiki/` to the Wiki tab |
| `tools/check_public.sh`, `tools/install_hooks.sh` | A pre-commit and pre-push check that keeps personal details out of this public repo |
| `docs/wiki/` | The wiki's source |

The wiki's [For Modders](docs/wiki/For-Modders.md) page covers building, testing, the save format Conflict Watch reads, and publishing.

## License

All rights reserved, with permission to download, use and read the source; ask before modifying or forking. See [LICENSE.md](LICENSE.md).

Star Traders: Frontiers is the work of Trese Brothers Games. This project contains none of the game's files and isn't affiliated with or endorsed by Trese Brothers Games.
