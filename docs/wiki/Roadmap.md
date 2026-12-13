# Roadmap

Every mod here has to work inside the game, with the game's own screens. Ideas are welcome on the [issue tracker](https://github.com/joohk/stf-qol/issues/new/choose).

## Researching: faction conflicts you can't miss

A conflict starting or ending today is one line in the bottom-right event log. The goal is for the game itself to make it obvious: one of its own story pop-ups when a war starts or ends, saying who is fighting, what kind of conflict it is and who won.

What's being checked first:

- how the game's Mods build loads a mod's `data.sql` and when it runs;
- how the game's story events ("blocks") are triggered, and whether one can fire when a conflict starts or ends;
- whether the game's pop-ups can show the names involved, or only fixed text.

## Not possible in-game

These are fixed in the game's code rather than its data, so the game's mod system can't change them:

- **More lines in the planet tooltip.** Each line is a fixed sentence in the game's code with room for two or three ratings ("Trade Law: %d  Starport: %d"). The other ratings exist in the game's data, but the tooltip can't show them.
- **A scrollable event log.** How the bottom-right log behaves is part of the game's code.

Doing these anyway would mean patching or injecting code into the game, which this project doesn't do.

## Removed

- **Conflict Watch**, a Mac companion app that showed conflict toasts, a scrollable event log and zone details in its own windows, was removed on 2026-12-13: this project is in-game mods only. It's still in the repository's history.
