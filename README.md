# stf-qol

Quality-of-life mods for **Star Traders: Frontiers**, made to run inside the game: through the game's own mod support (its Mods build and Steam Workshop), using the game's own screens, pop-ups and log. No overlays, no external apps, no patched game files.

**[The wiki](https://github.com/joohk/stf-qol/wiki)** · [Roadmap](docs/wiki/Roadmap.md) · [FAQ](docs/wiki/FAQ.md)

## Status

Nothing to install yet. The first mod being worked out: **making faction conflicts hard to miss**. Today a war starting or ending is one line in the event log, easily lost. The question being researched is how far the game's own mod system can go, for example having the game announce a new conflict with one of its own story pop-ups. See the [Roadmap](docs/wiki/Roadmap.md).

Some things can't be done in-game, because they're fixed in the game's code rather than its data: adding lines to the planet tooltip, or making the bottom-right event log scroll. The [FAQ](docs/wiki/FAQ.md) explains.

## Ideas and bugs

Open an [issue](https://github.com/joohk/stf-qol/issues/new/choose).

## For modders

| Path | What |
|---|---|
| `docs/wiki/` | The wiki's source, published to the Wiki tab with `tools/publish_wiki.sh` |
| `tools/check_public.sh`, `tools/install_hooks.sh` | A pre-commit and pre-push check that keeps personal details out of this public repo |

See [For Modders](docs/wiki/For-Modders.md).

## License

All rights reserved, with permission to download, use and read the source; ask before modifying or forking. See [LICENSE.md](LICENSE.md).

Star Traders: Frontiers is the work of Trese Brothers Games. This project contains none of the game's files and isn't affiliated with or endorsed by Trese Brothers Games.
