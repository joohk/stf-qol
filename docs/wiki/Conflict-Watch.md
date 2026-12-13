# Conflict Watch

The galaxy's factions are always feuding: Trade Wars, Trade Bans, Spy Wars, Solar Wars, Duels of Assassins, and alliances too. The game announces a new one with a single line in the event log, and the details sit behind a menu. Conflict Watch puts a toast over the game the moment one starts or ends.

## The toasts

**A conflict starts.** Who against whom, the kind of conflict, roughly how long it will run, the quadrant it centres on (and whether you're in it), a contact tied to it, your ties to both sides, and the game's own line about it.

![A new Solar War](images/toast-conflict-started.png)

**A conflict ends.** Who came out ahead, by the final scores, how long it lasted, what your own actions added to either side, and your ties to both.

![A Trade War is over](images/toast-conflict-ended.png)

**Alliances** form and dissolve the same way, in green.

![A new Trade Alliance](images/toast-alliance.png)

**Compact** toasts keep only the headline and one line:

![A compact toast](images/toast-compact.png)

The edge colour says what kind of conflict it is:

| Colour | Kinds |
|---|---|
| Red | Solar War |
| Amber | Trade War, Trade Ban |
| Violet | Spy War, Duel of Assassins, Blood Feud |
| Green | Alliance, Trade Alliance |
| Grey | Anything Conflict Watch doesn't know yet |
| Blue | Summaries ("5 more conflict changes") |

Click a toast to dismiss it. Hovering over one pauses its timer. Toasts float over the full-screen game on every Space and never take the keyboard or mouse focus from the game.

### "Your ties" line

`You: Rank 4, Rep 140 with De Valtos Syndicate · Wanted by Cadar Syndicate (Rep -30)` lists, for each side, your military rank, trade permit tier, edict tier and reputation with that faction, and whether it wants you. A side you have nothing with is left out, and so is the line when you have nothing with either.

### "Ends in about N days"

Counted from the day the change was seen to the day the game has set for the conflict to end. The game can push that day back; Conflict Watch can toast when it does (off by default). Some conflicts have no set end.

## The menu

| Item | What it does |
|---|---|
| Status line | What Conflict Watch sees: the save slot, the game day and how many conflicts are active, or why it can't read anything |
| **Active conflicts** | Every conflict and alliance running now, soonest to end first. Click one for a toast with its current score |
| **Recent** | The last 30 changes, including those your options filtered out. Click one to see its toast again |
| **Event log...** (⌃⌥L) | The whole campaign's log in the companion panel: see [Event Log](Event-Log.md) |
| **Zone details...** | Every zone's ratings and what you know there: see [Zone Details](Zone-Details.md) |
| **Mute toasts** | Stops toasts until you unmute. Changes still go to Recent |
| **Show a test toast** | Three sample toasts, with your galaxy's faction names |
| **Dismiss all toasts** | Clears the screen and the queue |
| **Toast options** | See below |
| **Open the save folder** | Opens `~/Library/StarTradersFrontiers_Mods` in Finder |
| **Use another save folder...** | For saves somewhere else |
| **Copy diagnostics for a bug report** | Copies what Conflict Watch could read (no save contents, no user name) |
| **Help (wiki)** | This page |

## Options

| Option | Choices | Default |
|---|---|---|
| Show for | 5, 8, 12, 20 or 30 seconds, or until clicked | 12 seconds |
| Position | Top center, top right, top left, bottom right, bottom left | Top center |
| Sound | None, Glass, Ping, Submarine, Hero, Purr, Tink (one sound per batch) | Glass |
| At most on screen | 1, 2, 3 or 5 (the rest wait their turn) | 3 |
| Detail | Full or compact | Full |
| Toast me when | A conflict starts · a conflict ends · alliances form or end · a conflict's end is pushed back | All but the last |
| Which factions | All factions, or only factions you have rank, a permit or an edict with, or are wanted by | All |
| Quote the game's log line | On or off | On |
| ⌃⌥L shows and hides the panel | On or off | On |
| Hide the panel when the game isn't in front | On or off | On |
| Panel opacity | 100%, 90%, 80%, 70% | 100% |

When many things change at once (after a long jump, say), Conflict Watch shows the first few and folds the rest into one blue summary toast; all of them are under **Recent**.

## Conflict kinds

The save stores each conflict's kind as a number: 1 Trade Ban, 2 Trade War, 3 Spy War, 4 Solar War, 5 Alliance, 6 Trade Alliance, 7 Duel of Assassins. Conflict Watch knows the game's numbering, and it also reads the names the game's log gives ("X and Y have begun a Trade War Conflict.") for every conflict in your save, so a kind it didn't know is named as soon as one appears. **Toast options > Forget conflict names learned from the log** resets that. If a toast ever says "Conflict type 9", the game used a number Conflict Watch hasn't seen named yet; it will learn it from the next start, and an [issue](https://github.com/joohk/stf-qol/issues/new/choose) with the diagnostics helps.

## Known limits

- macOS only, for now.
- The game's regular build encrypts its saves, so only the Mods build works ([FAQ](FAQ.md#does-it-work-with-the-regular-build)).
- Changes are seen when the game saves, which it does often, so a toast can come a moment after the game's own log line.
- The winner of an ended conflict is the side with the higher score the last time Conflict Watch read the save. The game's own line, quoted below it, has the final word.
