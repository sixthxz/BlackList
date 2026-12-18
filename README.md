# BlackList

*cya loser, wouldn't wanna be ya.*

A blacklist for World of Warcraft: Legion (7.3.5). Unlike the game's ignore list, people on it are
gone for good: you don't see them, they can't reach you, and you can't invite them by mistake.

## What it does

- **Hides everything they send**: whispers, say, yell, party, raid, instance, guild and every chat
  channel, plus emotes.
- **Declines them for you**: group invites, duels, trades, guild invites and pet battle duels, with
  no popup.
- **Stops your own mistakes**: inviting a blacklisted player (right-click menu, `/inv` or the group
  finder) is cancelled with a warning on screen.
- **Group finder**: applicants on your list show with a red row; their tooltip says when and where
  you blocked them. Groups led by someone on your list are marked too.
- **Tells your group**: when a blacklisted player joins your group, or applies to it while you are
  not the leader, a fixed message goes to group chat:
  `[BlackList] Blacklisted player detected in group: Name-Realm`
- **Remembers why**: every block keeps the date, the place, the group you were in, who they were
  (class, race, level, guild) and their last 10 messages. Blocks from chat keep the channel instead
  of your location.
- **Blocks expire**: 7 days, 30 days, 90 days or permanent. A block that runs its full course and
  gets added again moves one step up. Releasing someone early doesn't count against them.
- **One list for all your characters.**

## Install

1. Download the zip from Releases (or the repository as a zip).
2. Put the `BlackList` folder in `World of Warcraft\Interface\AddOns\`.
3. Make sure the folder is named exactly `BlackList`.

## Use

| Command | |
|---|---|
| `/bl` | Open the list |
| `/bl add Name-Realm` | Block someone (no name: your target) |
| `/bl remove Name-Realm` | Release someone |
| `/bl config` | Settings |
| `/bl seen Name-Realm` | Show the messages remembered from someone |

You can also right-click a player (portrait, group, or a name in chat) and pick
**Add to BlackList**. In chat menus it takes the place of Ignore.

Left-click the minimap button to open the list, right-click it for settings, drag it to move it.

## Settings

- Default block duration
- Quick block: skip the duration prompt and use the default
- Cancel my invites to blacklisted players, with or without sound
- Mark blacklisted players in Premade Groups
- Announce to group
- Ignore global channels: don't remember messages from General, Trade and world channels
- Minimap button
- How long expired entries are kept

## License

MIT
