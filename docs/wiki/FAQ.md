# FAQ

## Does it work with the regular build?

No. The regular build of Star Traders: Frontiers encrypts its saves, and Conflict Watch doesn't try to get around that. The Mods build is the version the developers made open for modding: it keeps its data and saves as plain SQLite, which is what Conflict Watch reads. When you press Play in Steam, pick the Mods version.

## Can I move my regular-build campaign to the Mods build?

Not that we know of: the two builds keep separate save folders, and the regular build's saves are encrypted. Start a new campaign in the Mods build.

## Does the Mods build give achievements?

As far as we can tell, no: the Steam achievements code is only in the regular build. If achievements matter for a run, play that run in the regular build (without Conflict Watch).

## Do I need any Workshop mods?

No. The Mods build with no mods enabled plays like the regular game. Conflict Watch isn't a Workshop mod: it's a separate app that runs next to the game.

## Does it change my save, or the game?

No. It copies the save to a private temporary folder, reads the copy, and deletes it. It never opens the game's own files for writing, never holds a lock on them, and doesn't touch the game's install. It makes no network connections.

## The toasts don't show over the game

- Check the menu's status line says **Watching slot N**. If it doesn't, see [Getting Started](Getting-Started.md#first-run).
- Make sure **Mute toasts** is off, and try **Show a test toast** while the game is in front.
- Check **Toast options > Which factions** isn't hiding the conflict, and that the kind of change is ticked under **Toast me when**.
- Toasts are only for changes after Conflict Watch first read the campaign. Conflicts already running are under **Active conflicts**.

If the test toast shows but real ones don't, open an [issue](https://github.com/joohk/stf-qol/issues/new/choose) with **Copy diagnostics for a bug report**.

## A toast says "Conflict type 9"

The game used a conflict kind Conflict Watch hasn't seen named yet. It learns names from the game's log when a conflict starts ([Conflict kinds](Conflict-Watch.md#conflict-kinds)), so the next one will be named. Reporting it helps make the defaults right.

## Can the game's own tooltip or log be changed?

No. What the planet tooltip shows, and how the bottom-right log behaves, is fixed in the game's code; Workshop mods only change the game's data and art. Patching the game itself could break it, so Conflict Watch shows the same information in its own panel instead: [Zone Details](Zone-Details.md) and the [Event Log](Event-Log.md).

## The panel takes the keyboard from the game

Only when you click into a search field. Press Return or Esc (twice if there's a search) to give it back, or click the game. Scrolling, chips and menus never take it.

## Windows? Linux? Steam Deck?

Not yet. The save reading and conflict tracking are plain code that could run anywhere; the toasts are macOS windows. Ask on the [issue tracker](https://github.com/joohk/stf-qol/issues/new/choose) if you'd use another platform.

## Is this made by Trese Brothers?

No. It's a fan project, not affiliated with or endorsed by Trese Brothers Games. Please don't send them bug reports about it.
