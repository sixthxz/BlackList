# Vetted

*Mythic+ group finder companion.*

An addon for World of Warcraft: Legion (7.3.5) on Tauri. It shows every player's Mythic+ record
where you pick your groups, makes listing your key a single click, and keeps a BlackList of the
people you never want to play with again.

## Mythic+

- **Leagues.** Your score adds up your best key in each dungeon this season and puts you in a
  league: Fresh, Casual (706+), Pugger (1000+), Pumper (1200+), Pusher (1400+) and Top 200. From
  Pumper up, names glow; Pushers burn and the Top 200 get a legendary forge.
- **Stars.** One to five stars rate a player's last 40 keys: their chests against what the server
  usually gets in the same dungeon at the same level. Score says how far they got; stars say how
  they play now.
- **Premade Groups.** Every group shows its leader with their stars and league, the dungeon and the
  key level read from the title, and the class icon of each member. Hover a group to see each
  member's class and role.
- **Applicants.** Stars, league, score and their best key in that dungeon, on every applicant.
- **Tooltips.** A short summary when you hover someone; hold Shift for their best key in every
  dungeon.
- **Friends list.** Stars and league on each friend, the summary on hover.
- **List My Key.** First in Premade Groups: lists your keystone in one click, with the item level
  that fits its level. In a group you can list anyone's key, and keys whispered to you are offered
  for half an hour.
- **Cleaner group finder.** It starts showing Mythic+ and mythic dungeon groups, and Legion raids.
  Bring back heroic and normal dungeon groups, or any other category, in Settings > Mythic+ >
  Group finder.
- **Languages.** English, Spanish, Portuguese and Russian. It follows your game's language, or choose
  one at the foot of Settings. Group titles and messages to your group are always in English, so
  everyone can read them. It works in clients of any other language too, with its texts in English.

The data comes from Tauri's Mythic+ records and is updated every hour (see *Updates* below).

## BlackList

Unlike the game's ignore list, people on it are gone: you don't see them, they can't reach you, and
you can't invite them by mistake.

- **Hides everything they send**: whispers, say, yell, party, raid, instance, guild, channels and
  emotes.
- **Declines them for you**: group invites, duels, trades, guild invites and pet battle duels, with
  no popup.
- **Stops your own mistakes**: inviting a blacklisted player is cancelled, with a warning on screen.
- **Warns you**: when one joins your group or applies to it, and on their row in Premade Groups.
  You can also tell your group: `[Vetted] Blacklisted player detected in group: Name-Realm`
- **Remembers why**: each block keeps the date, the place, the key, the group you were in, who they
  were (class, race, level, guild) and what they said. Missing details fill in the next time you
  see them.
- **Blocks expire**: 7 days, 30 days, 90 days or permanent. A block that runs its full course and
  gets added again moves one step up. Releasing someone early doesn't count against them.
- **One list for all your characters.**

### Privacy

Vetted only remembers what players say in your group, in instances and to you, plus system lines
about them (joined, left the group). It keeps at most 10 lines per player, in memory only, and
forgets them after 30 minutes or at any loading screen (relogging, `/reload`, entering or leaving an
instance). They are saved only when you block that player, as the reason for the block. Guild chat
and public channels are never kept.

## Install

> **Download from the links below, not from GitHub's green "Code" button.** That button gives you
> the project's source, which WoW does not load as Vetted.

There are two ways. Both give you the same addon and the same hourly update.

### Option 1: by hand (recommended, no warnings)

**[⬇️ Download Vetted-addon.zip](https://github.com/sixthxz/Vetted/releases/latest/download/Vetted-addon.zip)**

1. Open the zip and drag the `Vetted` folder into `Interface\AddOns` in your WoW folder
   (for example `...\Legion\Interface\AddOns\Vetted`).
2. Open that `Vetted` folder and double-click `Vetted Updater.cmd`. Choose **1**: every hour it
   updates the Mythic+ data (stars, leagues, scores) and installs new versions of Vetted.
   You do this once; it keeps working after restarting your PC.
3. Restart WoW and type `/vt`.

### Option 2: installer (one double-click, may show a virus warning)

**[⬇️ Download Vetted.zip](https://github.com/sixthxz/Vetted/releases/latest/download/Vetted.zip)**

1. Open WoW (the login screen is enough): the installer finds it that way, wherever it is.
2. Open the zip and double-click `Install Vetted.cmd`. It puts Vetted in `Interface\AddOns` and
   turns on the hourly update.
3. Restart WoW and type `/vt`.

**About the warning.** Your browser or Windows may say *"Virus detected"*, *"Unknown publisher"* or
show a blue SmartScreen box. It is a false positive: the installer downloads Vetted from GitHub and
runs a script, the same steps some viruses take, and it has no paid digital signature. Every line
of it is in this repository. If you'd rather not deal with it, use Option 1: it is the same addon.
For SmartScreen: **More info → Run anyway**.

### Mac and Linux (WoW through CrossOver, Whisky, Wine, Lutris, Bottles or Steam)

1. Put the `Vetted` folder from
   [Vetted-addon.zip](https://github.com/sixthxz/Vetted/releases/latest/download/Vetted-addon.zip)
   in `Interface/AddOns` in your WoW folder.
2. In a terminal, from that folder: `bash vetted-updater.sh`, and pick the hourly update.

## Updates

The Mythic+ data changes every hour. The updater downloads it in the background, checks it against
its published SHA-256 and only replaces your copy with a complete, newer one. `/reload` in WoW (or
log in again) to load new data.

- Windows: `Vetted Updater.cmd` in the addon folder (turn the hourly update on or off, or update now).
- Mac and Linux: `bash vetted-updater.sh`.

**New versions of Vetted** install themselves in the same hourly update, with WoW open or closed:
restart WoW to load one. You can also download the newest `Vetted.zip` from
[Releases](https://github.com/sixthxz/Vetted/releases/latest) and run `Install Vetted.cmd` again; it
keeps your settings and BlackList.

Vetted warns you at login when its data is more than two days old.

## Use

| Command | |
|---|---|
| `/vt` | Open or close Vetted (also `/vetted`) |
| `/vt bl` | Open your BlackList |
| `/vt add [Name-Realm]` | Block someone (no name: your target) |
| `/vt remove Name-Realm` | Release someone |
| `/vt key` | List your keystone |
| `/vt guide` | Open the guide |
| `/vt config` | Settings |

You can also right-click a player (portrait, group, or a name in chat) and pick
**Add to BlackList**.

The minimap button: left-click opens Vetted, right-click opens Settings, drag to move it.

## License

MIT
