# For Modders

## The game's data

The Mods build keeps the game's content as plain SQLite: on a Mac, `data.mp3` (game data) and `map_1.mp3`/`map_2.mp3` (galaxy maps) inside `StarTradersFrontiers_Mods.app/Contents/Resources`, and `datag.mp3`, the save schema as SQL text. Saves are SQLite too, in `~/Library/StarTradersFrontiers_Mods/game_<slot>.db`. The regular build encrypts its data and saves; work with the Mods build.

Never commit the game's files or saves to this repo: they're Trese Brothers' work, and saves hold your captain. `.gitignore` refuses `*.mp3`, `*.db` and `extracted/`.

How mods are loaded and what they can change is being researched; this page will cover it once the first mod is built.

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
