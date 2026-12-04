local _, ns = ...

-- English strings. Other locales can override entries below by checking GetLocale().
local L = setmetatable({}, { __index = function(_, key) return key end })
ns.L = L

L.ADDON_TITLE = "InShot"

L.SECTION_MARKERS = "Markers"
L.SECTION_APPROACH = "Approach Ring"

L.SHOW_ON = "Show On"
L.SHOW_ON_TOOLTIP = "Choose which units get an InShot marker on their nameplate. Your target always gets one unless this is set to None."
L.SHOW_ON_TARGET = "Target Only"
L.SHOW_ON_TARGET_TOOLTIP = "Only your current target's nameplate is marked."
L.SHOW_ON_SMART = "Target, Combat, and Quest Units"
L.SHOW_ON_SMART_TOOLTIP = "Marks your target, enemies that are in combat with you or your pet, and enemies you still need for a quest objective."
L.SHOW_ON_HOSTILE = "Hostile Units"
L.SHOW_ON_HOSTILE_TOOLTIP = "Marks every hostile (red) unit, plus anything you are fighting or need for a quest."
L.SHOW_ON_ALL = "All Attackable Units"
L.SHOW_ON_ALL_TOOLTIP = "Marks every unit you can attack, including neutral (yellow) units."
L.SHOW_ON_NONE = "None"
L.SHOW_ON_NONE_TOOLTIP = "No nameplate markers. The target frame marker has its own setting."

L.TARGET_FRAME = "Target Frame Marker"
L.TARGET_FRAME_TOOLTIP = "Show the marker on the target frame portrait as well."

L.SHOW_OUT_OF_RANGE = "Show When Out of Range"
L.SHOW_OUT_OF_RANGE_TOOLTIP = "Keep showing the marker (tinted red, like an action button) when a unit is out of range. When unchecked, markers only appear once a unit is in range or inside the approach ring."

L.MARKER_STYLE = "Marker Style"
L.MARKER_STYLE_TOOLTIP = "Choose how the marker looks."
L.STYLE_ICON = "Shot Icon"
L.STYLE_ICON_TOOLTIP = "Your shot's spell icon in a round frame. Turns red when out of range, like an action button."
L.STYLE_CROSSHAIR = "Crosshair"
L.STYLE_CROSSHAIR_TOOLTIP = "The game's targeting cursor art. Greys out when out of range."
L.STYLE_CROSSHAIR_TINT = "Tinted Crosshair"
L.STYLE_CROSSHAIR_TINT_TOOLTIP = "A desaturated crosshair coloured by distance: red when out of range, shading through orange to yellow over the last 5 yards, green in range."
L.STYLE_ORB = "Gradient Orb"
L.STYLE_ORB_TOOLTIP = "The round frame of the Shot Icon style, filled with a vertical gradient coloured by distance instead of the spell icon."

L.POSITION = "Nameplate Position"
L.POSITION_TOOLTIP = "Where the marker sits on the nameplate."
L.POSITION_LEFT = "Left of Health Bar"
L.POSITION_RIGHT = "Right of Health Bar"
L.POSITION_TOP = "Above Name"

L.MARKER_SIZE = "Marker Size"
L.MARKER_SIZE_TOOLTIP = "Scale of the marker on nameplates and the target frame."

L.APPROACH_RING = "Approach Ring"
L.APPROACH_RING_TOOLTIP = "When a unit is out of range but within 5 yards of it, a ring around the marker fills up as you close in. It is full when you reach shot range."
L.APPROACH_EXACT = "Distance source on this client: exact unit distance."
L.APPROACH_ESTIMATED = "Distance source on this client: estimated from the game's item and spell range checks, so the ring moves in steps that are smoothed using your movement speed."
L.APPROACH_UNAVAILABLE = "This client does not give addons a usable distance for enemies right now, so the ring can't be shown."

L.NO_SHOT = "InShot: your class or equipped weapon has no ranged shot to measure."
L.STATUS_SPELL = "Range spell: %s (%s yd)"
L.STATUS_NONE = "Range spell: none"
L.STATUS_DISTANCE = "Distance source: %s"
L.DIST_EXACT = "exact"
L.DIST_LADDER = "range-check ladder (%d steps)"
L.DIST_NONE = "none"
L.SLASH_HELP = "/inshot opens the settings. /inshot status prints what InShot is measuring."
