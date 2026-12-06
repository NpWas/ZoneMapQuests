# ZoneMapQuests

Questie's quest markers on the Shift+M zone map, for WoW Forever.

Questie puts its markers on the world map and the minimap, but not on the small zone map that Shift+M
opens (Blizzard's battlefield map). ZoneMapQuests copies the world-map markers for the zone you're in onto it:

- the same icons, colours and fades as on the world map, and markers Questie hides stay hidden;
- stacked as Questie stacks them: turn-ins in front, then quests on offer, objectives, and townsfolk at
  the back, all under your party's icons and your own arrow;
- hover a marker for Questie's own tooltip, listing every quest under the cursor;
- they follow Questie as it adds, removes, fades and recolours markers.

## Requirements

- **WoW Forever** (Interface 16001).
- **[Questie](https://www.curseforge.com/wow/addons/questie)**, installed separately. It is not included.
  ZoneMapQuests was written against Questie 12.11.1. Without Questie it does nothing, and the zone map works
  as usual.

## Installation

1. Install Questie, if you don't have it yet.
2. Download `ZoneMapQuests-<version>.zip` from this repository's **Releases** page. Take the attached zip,
   not GitHub's "Source code" archives: those unpack to a folder with the wrong name.
3. Unzip it into your add-ons folder:

   ```
   World of Warcraft/_forever_/Interface/AddOns/
   ```

   You should end up with `Interface/AddOns/ZoneMapQuests/ZoneMapQuests.toc`.
4. Restart the game. A `/reload` does not pick up a newly installed add-on.
5. On the character screen, open **AddOns** and check that both ZoneMapQuests and Questie are ticked.

With git instead of the zip, clone this repository into the add-ons folder as `ZoneMapQuests`:

```
git clone <this repository's URL> ZoneMapQuests
```

**Updating:** replace the `ZoneMapQuests` folder with the one from the new release, then restart the game.

**Removing:** delete the `ZoneMapQuests` folder. Its settings are in
`WTF/Account/<account>/SavedVariables/ZoneMapQuests.lua`.

## Use

Open the zone map with its key, **Shift+M** by default. Questie's markers for your current zone are on it.
There is nothing to set up.

| Command | What it does |
|---|---|
| `/zmq` | Turns the markers off, or back on |
| `/zmq on`, `/zmq off` | Turns them on or off |
| `/zmq size 1.5` | Sets the marker size, from 0.5 to 2 (1 is the size on the world map) |

`/zonemapquests` works in place of `/zmq`. Settings are saved for the whole account.

What shows is decided in Questie: a marker you turn off or hide in Questie's options goes from the zone map
as well.

## Optional: Leatrix Maps

[Leatrix Maps](https://www.curseforge.com/wow/addons/leatrix-maps) (not included) makes the zone map
movable, sets its opacity and icon sizes, and shows unexplored areas on it. In its options (`/ltm`) tick
**Enhance battlefield map**, then reload. ZoneMapQuests works with or without it.

## Troubleshooting

- **No markers at all.** Check that Questie is enabled and shows markers on the world map (M), and that
  `/zmq on` reports the markers as on.
- **A marker is on the world map but not on the zone map.** The zone map only covers the zone you are
  standing in. A marker in another zone appears once you are there.
- **"ZoneMapQuests steps aside".** Something else, most likely a newer Questie, now draws markers on the zone
  map itself. ZoneMapQuests has switched itself off and can be removed.

## How it works

ZoneMapQuests reads Questie's list of world-map markers (its HereBeDragons pins) and draws a copy of each one
that falls on the zone map. Questie's own markers are not moved or changed.

Because it reads Questie's internals, a Questie update that reorganises them can stop the markers showing
until ZoneMapQuests is updated. The zone map itself keeps working.
