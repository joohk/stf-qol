# Roadmap

Every mod here has to work inside the game, with the game's own screens. Ideas are welcome on the [issue tracker](https://github.com/joohk/stf-qol/issues/new/choose).

## Next

Open: the next idea. A mod can change anything in the game's data: ships and components, crew jobs and talents, contacts and what they offer, missions, story events and their dialogs, and the galaxy maps (see [For Modders](For-Modders.md#how-mods-work)).

## Not possible in-game

These would need the game's code to change, which its mod system can't do:

- **Announcing faction conflicts** (researched 2026-12-13). The game writes a fixed log line when a conflict starts or ends, and nothing else: it runs no event from the game's data at that moment, and none of the conditions events can check looks at conflicts. A mod's `data.sql` also runs before any save is loaded, so it can't react to what happens in a campaign. And the game's pop-up text can't include names. So the game can't be made to show its own pop-up for a new war.
- **More lines in the planet tooltip.** Each line is a fixed sentence in the game's code with room for two or three ratings ("Trade Law: %d  Starport: %d"). The other ratings exist in the game's data, but the tooltip can't show them.
- **A scrollable event log.** How the bottom-right log behaves is part of the game's code.

Doing these anyway would mean patching or injecting code into the game, which this project doesn't do.

## Removed

- **Conflict Watch**, a Mac companion app that showed conflict toasts, a scrollable event log and zone details in its own windows, was removed on 2026-12-13: this project is in-game mods only. It's still in the repository's history.
