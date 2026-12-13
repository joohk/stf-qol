# Event Log

The game's event log in the bottom right shows only its latest lines and can't be scrolled back. Conflict Watch's event log has the whole campaign, from day one: grouped by day, coloured by what each line is about, with filters, search and a marker for what's new since you last looked.

Open it from the menu-bar icon (**Event log...**) or with **⌃⌥L** from anywhere, the full-screen game included. The same key hides it.

![The event log, showing wars and alliances](images/panel-event-log.png)

## Reading it

Each line has an icon and a colour for what it's about, and a weight for how much it matters:

| | Lines | Look |
|---|---|---|
| **Conflicts** | A conflict or alliance starts or ends | A card, like the toasts: red Solar War, amber trade wars and bans, violet spy wars and duels, green alliances |
| **Story** | Galaxy-wide story events, story meetings | Blue |
| **Rumors** | A rumor has ended | Slate, thin edge |
| **Moves** | Contacts' moves: spice festivals, embargoes, shortages | Slate, thin edge |
| **Influence** | A contact's influence grows | Dimmed, no edge (and hidden in the Headlines view: they're about 40% of the log) |
| **Career** | Your trade permits and promotions | Teal |
| **Crew** | Recruits, dismissals, new traits | Teal |
| **Travels** | First world-falls | Dimmed teal |
| **Other** | A kind of line Conflict Watch doesn't know yet | Labelled with the game's own number ("Galaxy news · type 11"), never dropped |

Colour is kept for meaning: red, amber, violet and green appear only on conflicts, blue is the story, teal is you, slate is the galaxy's background chatter.

- **Conflict cards** read like the toasts: "New conflict: Spy War", "Clan Alta Mesa vs Cadar Syndicate", then the days left and the live score while it runs. An end says who won, in the game's own words, and links back to the start: "Began day 39 · lasted 455 days". A start whose conflict is over links forward: "Ended day 494 · Steel Song Clan won over Clan Javat".
- **Gaps are filled.** Conflicts that started before the log did (the campaign's opening ones) or without a line still get a card, marked "from the save". A conflict end Conflict Watch saw while running, with no line in the game's log, gets one marked "seen by Conflict Watch".
- **Faction names** are in bold, and in teal when you hold rank, a permit or an edict with that faction, or it wants you. A small teal diamond in the margin marks lines about your factions and your own captain.
- **Day headers** stay at the top as you scroll, with how long ago that was.
- Hovering a line shows its day, and for conflict cards the game's original sentence, in the footer.

## What's new

When you open the log, a yellow **"N new since you last looked"** divider sits before the first line you haven't seen, and new lines get a yellow dot. Lines count as read once you've been at the newest end for two seconds, or when you close the log. The **Event log** tab and the menu item show how many are new.

If new lines arrive while you're scrolled back, the log stays put and a **↓ N new** button appears; it never jumps under you.

## Filters

| Control | What it does |
|---|---|
| **View** (first pop-up) | One-click views: **Headlines** (everything but Influence, the default), **Since I last looked**, **Wars & alliances**, **My captain**, **My factions**, **Everything**. Any change makes it a "Custom view" |
| **Search** | Every word must match, ignoring case and accents. Matches are highlighted |
| **Kind chips** | Click to show or hide a kind; **⌥-click** shows only that kind (⌥-click again for all). A number on a chip counts its new lines |
| **Factions** | Any, factions you have ties to, or one faction |
| **Days** | All, or the last 7, 30 or 100 days |

The footer always says what's filtered ("54 of 91 lines · Influence hidden"), with **Clear filters** and **Newest ↓**. The filters are remembered; the search isn't, so the log never reopens on a forgotten search.

Right-click a line to copy it (or every visible line), show its conflict as a toast, show only or hide its kind, or show only lines about one of its factions. Double-click a conflict card to see it as a toast with its current score.

## Next to the game

- The panel floats just above the full-screen game, on every Space. Scrolling, clicking chips and menus never take the keyboard from the game.
- Only clicking into a search field does. **Return** keeps the search and gives the keyboard back to the game; **Esc** clears the search, and a second Esc gives the keyboard back. **⌘F** jumps to the search.
- When you switch from the game to another app, the panel hides, and comes back with the game (**Toast options > Hide it when the game isn't in front**). It remembers its size and place.
- **Toast options** also has the **⌃⌥L** shortcut (on by default; turn it off if it clashes with something) and the panel's opacity.

## What it keeps

The log is read from the save each time the game saves, so a restored save shows exactly what that save holds. Conflict Watch keeps one small file per campaign in `~/Library/Application Support/Conflict Watch/Campaigns`: where you've read up to, and the conflict ends it saw. It holds no log text and no names.
