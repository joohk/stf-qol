# Getting Started

## What you need

- **macOS 13 (Ventura) or later**, on Apple silicon or Intel.
- **Star Traders: Frontiers, Mods build.** The game ships two versions: the regular one and a moddable one. When you press Play in Steam, pick the Mods version. Conflict Watch reads the Mods build's saves; the regular build encrypts its saves, so Conflict Watch can't read those (see the [FAQ](FAQ.md#does-it-work-with-the-regular-build)).

The two builds keep **separate saves**: the Mods build's are in `~/Library/StarTradersFrontiers_Mods`, the regular build's in `~/Library/StarTradersFrontiers`. A campaign started in the regular build doesn't appear in the Mods build. You don't need any Workshop mods enabled: the Mods build with no mods plays like the regular game.

## Install

1. Download `ConflictWatch-<version>.zip` from the [latest release](https://github.com/joohk/stf-qol/releases/latest).
2. Unzip it and move **Conflict Watch** into your Applications folder.
3. Open it. The app isn't notarized by Apple, so the first time macOS will refuse: right-click the app, choose **Open**, then **Open** again. (Or open it once, then go to System Settings > Privacy & Security and click **Open Anyway**.)

A crossed-flags icon appears in the menu bar. There is no Dock icon and no window: everything is in that menu.

To start it with your Mac, add it in System Settings > General > Login Items.

### Building it yourself

With the Command Line Tools installed (`xcode-select --install`), from a clone of the repo:

```bash
tools/build.sh
```

The app lands in `dist/Conflict Watch.app`. See [For Modders](For-Modders.md).

## First run

1. Start the game's Mods build and load or start a campaign.
2. Click the menu-bar icon. The second line says what Conflict Watch sees:
   - **Watching slot 2, day 35: 2 active**: all set. The first read is the baseline: you get toasts for changes from now on, not for conflicts already running. They're under **Active conflicts** in the menu.
   - **No save yet in ~/Library/StarTradersFrontiers_Mods**: the Mods build hasn't saved a campaign yet. Play a little, or check you launched the Mods version.
   - **...encrypted (a regular-build save)**: you're watching the regular build's folder. Use **Use the Mods build's save folder**.
3. Choose **Show a test toast** to see what toasts look like over the game, and set them up under **Toast options** (see [Conflict Watch](Conflict-Watch.md#options)).

Conflict Watch follows the save the game wrote last, so switching campaigns or slots needs nothing from you.

## Uninstall

Quit it from its menu and delete the app. Its options are in `~/Library/Preferences/io.github.joohk.conflictwatch.plist`; delete that too if you like.
