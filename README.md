# InShot

A World of Warcraft addon for the **WoW: Forever** client that marks units with whether they are within range of your ranged shot.

InShot puts a small marker above enemy nameplates and on the target frame portrait. The marker looks normal when the unit is in range. When the unit is out of range it turns red, the same way out-of-range action buttons do. An optional ring around the marker fills up over the last 8 yards as you close in, so you can tell how far off you are without reading any numbers.

## Features

- **Marker on nameplates and the target frame**, drawn with the game's own art. There are four styles:
  - **Shot Icon:** your shot's spell icon in a round frame
  - **Crosshair:** the game's targeting cursor, greyed out when out of range
  - **Tinted Crosshair:** a desaturated crosshair coloured by distance
  - **Gradient Orb:** the round frame filled with a vertical gradient coloured by distance

  "Coloured by distance" means red out of range, shading through orange to yellow over the last 8 yards, and green in range.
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
- **Arcane Explosion range** for mages (on by default, once you know the spell). Within about 15 yards a unit's marker switches from your shot's range to Arcane Explosion's: it shows the Arcane Explosion icon, red while the ring fills over the last 5 yards, and lights up once the unit is inside the 10-yard blast. It needs the game's 10-yard range check to answer for that unit; where it doesn't, the marker keeps showing your shot's range.
- **Melee Mode** for warriors and rogues (on by default). On those classes only your target gets a marker, and only while it is more than about 10 yards away, well clear of melee range. In melee range the marker hides. Other classes aren't affected.
- **Out of Ammo Warning.** If your shot fires a bow, gun or crossbow and you have no ammo left, or the ammo slot holds the wrong kind (arrows for a gun, bullets for a bow or crossbow), markers get a small red ammo badge in the corner. The range colours keep working underneath it.
- **Low Ammo Reminder.** It counts the arrows or bullets your weapon fires across all your bags and quivers. When the count drops below a threshold (200 by default, or 50 on warriors and rogues, who use far less), and again if it runs out, you get a message in your chat window, in the middle of the screen, or both. Only you see it: InShot never sends anything to chat channels or other players. Each time you walk into Stormwind, Ironforge, Darnassus, Orgrimmar, Thunder Bluff or Undercity while low, it reminds you to stock up there. Each reminder fires once and comes back after you restock and run low again.
- **Approach Ring.** When a unit is out of range but within 8 yards of it, a radial ring fills as you approach. It is full at shot range. See [How the approach ring measures distance](#how-the-approach-ring-measures-distance).
- **Settings tab** in Options > AddOns > InShot, built with the game's own Settings controls:
  - melee mode on/off
  - Arcane Explosion range on/off
  - marker style and size
  - nameplate position: above the name (default), or left or right of the health bar
  - target frame marker on/off
  - whether to keep showing markers on out-of-range units
  - out of ammo badge on/off
  - low ammo reminder: where it shows (chat window, middle of screen, both, or off), the threshold (with a separate one for warriors and rogues), and the major city reminder

Type `/inshot` to open the settings. `/inshot status` prints which spell InShot is measuring, how it is estimating distance and, for bows, guns and crossbows, whether you have ammo. `/inshot ladder` lists what every range step currently says about your target, which helps when the ring misbehaves on a particular mob. `/inshot ammo` shows the low ammo reminder straight away, so you can see how it looks.

## Which "shot" is measured

| Class | Range check |
| --- | --- |
| Hunter | Auto Shot |
| Warrior, Rogue | Shoot Bow / Gun / Crossbow, or Throw, depending on the equipped ranged weapon. Melee Mode uses Heroic Strike or Sinister Strike (or Attack) to tell when you're in melee range |
| Priest, Mage, Warlock | Wand Shoot. Without a wand: Smite, Fireball or Shadow Bolt. Mages switch to Arcane Explosion's 10-yard radius within 15 yards |
| Druid, Shaman | Wrath or Lightning Bolt |
| Paladin | No ranged shot, so InShot stays idle |

The range comes from the game's own spell data, so talents that extend it are included.

Only bows, guns and crossbows use ammo, so only they can trigger the out of ammo warning. Wands need none, and a thrown weapon is its own ammunition.

## How the approach ring measures distance

WoW: Forever runs on a modern engine that restricts what addons may learn about other units. Some unit APIs return *secret values* that addon code cannot compare. InShot checks what the client allows at runtime:

1. **Exact distance.** If the client reports a unit's position or distance to addons, the ring is exact.
2. **Range checks plus your own position.** WoW: Forever reports only the player's position to addons, and range checks only answer yes/no:
   - Range checks come from spells you know and from items with known ranges, which work in and out of combat on Forever. Together they cover 10 to 45 yards in 5-yard steps. Some items only answer for certain kinds of creature, so each step has several items to fall back on.
   - Each time a unit crosses one of those steps, InShot notes where you were standing at that moment. A few crossings are enough to place the unit.
   - From then on, the ring follows your real distance to it. It moves the right way when you walk in, back off or strafe, and it's always kept within what the range checks currently say.
   - If a unit crosses steps faster than your own movement explains, for example when it charges you, InShot carries its closing speed forward between steps.
   - Everything updates every frame. Between full checks of the whole ladder, only the two steps either side of the unit are asked, which keeps that cheap. The ring follows each frame's reading exactly and only glides when a range step corrects the estimate.
   - There are no range checks between 45 and 100 yards, so if your shot reaches past 37 yards (Hawk Eye, for example), the ring can only start once the unit is inside 45 yards.
3. If neither is available, the ring is not shown. The in/out-of-range marker always works.

## Installing

Copy or link this folder into `World of Warcraft\_forever_\Interface\AddOns\InShot`, then `/reload` or restart the game.

## About this project

InShot is an **independent, clean-room implementation**. It was written from a description of the desired behaviour and from Blizzard's own UI code and API documentation. It does not contain or derive from code of any other range addon.

## License

Dual-licensed under [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE), at your option.
