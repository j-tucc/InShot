# InShot

A World of Warcraft addon for the **WoW: Forever** client that marks units with whether they are within range of your ranged shot.

InShot puts a small marker above enemy nameplates and on the target frame portrait. The marker looks normal when the unit is in range. When the unit is out of range it turns red, the same way out-of-range action buttons do. An optional ring around the marker fills up over the last 5 yards as you close in, so you can tell how far off you are without reading any numbers.

## Features

- **Marker on nameplates and the target frame.** It is drawn with the game's own art, either your shot's spell icon in a round frame or the game's targeting-cursor crosshair.
- **Three states:**
  - in range: normal colours
  - out of range: tinted red
  - too close: tinted orange, for the hunter dead zone inside the shot's minimum range
- **Show On** dropdown with left/right arrows, like the built-in NPC Names setting:
  - **Target Only**
  - **Target, Combat, and Quest Units**: your target, enemies fighting you or your pet, and enemies you still need for a quest objective
  - **Hostile Units**
  - **All Attackable Units**
  - **None**
- **Approach Ring.** When a unit is out of range but within 5 yards of it, a radial ring fills as you approach. It is full at shot range. See [How the approach ring measures distance](#how-the-approach-ring-measures-distance).
- **Settings tab** in Options > AddOns > InShot, built with the game's own Settings controls:
  - marker style and size
  - nameplate position: above the name (default), or left or right of the health bar
  - target frame marker on/off
  - whether to keep showing markers on out-of-range units

Type `/inshot` to open the settings. `/inshot status` prints which spell InShot is measuring and how it is estimating distance.

## Which "shot" is measured

| Class | Range check |
| --- | --- |
| Hunter | Auto Shot |
| Warrior, Rogue | Shoot Bow / Gun / Crossbow, or Throw, depending on the equipped ranged weapon |
| Priest, Mage, Warlock | Wand Shoot. Without a wand: Smite, Fireball or Shadow Bolt |
| Druid, Shaman | Wrath or Lightning Bolt |
| Paladin | No ranged shot, so InShot stays idle |

The range comes from the game's own spell data, so talents that extend it are included.

## How the approach ring measures distance

WoW: Forever runs on a modern engine that restricts what addons may learn about other units. Some unit APIs return *secret values* that addon code cannot compare. InShot checks what the client allows at runtime:

1. **Exact distance.** If the client reports a unit's position or distance to addons, the ring is exact.
2. **Range-check ladder.** Otherwise InShot brackets the unit's distance with the game's yes/no range checks:
   - spells you know, which work in combat
   - items with known ranges and the interact distances, which are only used out of combat
   
   Between two steps, it slides the estimate using your own movement speed, so the ring fills smoothly instead of jumping.
3. If neither is available, the ring is not shown. The in/out-of-range marker always works.

## Installing

Copy or link this folder into `World of Warcraft\_forever_\Interface\AddOns\InShot`, then `/reload` or restart the game.

## About this project

InShot is an **independent, clean-room implementation**. It was written from a description of the desired behaviour and from Blizzard's own UI code and API documentation. It does not contain or derive from code of any other range addon.

## License

Dual-licensed under [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE), at your option.
