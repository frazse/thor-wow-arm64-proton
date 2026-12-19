# ThorSplit: the game on both of the Thor's screens

ThorSplit is optional and for the AYN Thor under ArmadaOS only. The 3D view is on the top screen and the game's interface (unit frames, action bars, bags, map, menus) is on the bottom touch screen. Taps on the bottom screen act as mouse clicks in the game, and an on-screen keyboard is one tap away.

On any other device, skip this page: the [one-entry launcher](BUILD.md#6-steam) works without ThorSplit.

## How it works

- **The game** runs in a gamescope with no window of its own, drawing one wide picture: a 960×540 box for the 3D view and, beside it, a 620×540 box for the interface.
- **The ThorSplit addon** (a normal WoW interface addon) moves WoW's 3D view into the first box and the whole interface into the second, then fits WoW's windows to the bottom screen. It also draws a tiny marker so the viewer knows the split is on.
- **The viewer** (`viewer.py`) takes the picture once and shows the first box on the top screen and the second on the bottom screen. It passes your keys, clicks and taps back to the game, one for one. Before the marker shows, for example on the login and character screens, it shows the whole picture. While Battle.net is open, its window fills the top screen, and the bottom screen stays dark apart from the keyboard button.

## Install

1. Install this project first (`./install.sh`), add the Battle.net entry to Steam as in [BUILD.md, step 6](BUILD.md#6-steam), and install the game in Battle.net.
2. Run:

   ```sh
   scripts/install-thorsplit.sh
   ```

   It checks that this is a Thor with ArmadaOS and puts ThorSplit in `~/thorsplit`. If ArmadaOS does not have PipeWire's GStreamer plugin and `pw-dump`, it fetches them from Fedora's packages in a container named `thorsplit-helpers`. It also copies the addon into every WoW game folder it finds and installs the launcher. Run it again after installing another WoW game. To update ThorSplit, first run `git pull` in the project folder, then run the script again.
3. Start the Battle.net entry and press Play. At character select, open AddOns and make sure ThorSplit is enabled.
4. Turn on WoW's controller interface in the game's options. ThorSplit's layout and its menu bar are made for it. Then type `/thorsplit layout import` and then `/reload`. This adds ThorSplit's Edit Mode layout, named "ThorSplit", and switches to it. Your own layouts are not changed. You can switch between layouts in Edit Mode at any time. Quit the game with its **Exit Game** menu option afterwards: WoW keeps layouts on Blizzard's servers and sends them as it exits, so a game stopped another way can come back without the new layout.

Recommended:

- **Armada Control:** set the game's profile to **Balanced**. Performance mode pins the CPU and GPU at full speed and runs the Thor hot for little gain.
- **WoW:** cap the frame rate at 40 (Options > System > Graphics > Advanced > Max Foreground FPS). The game holds about 40 fps in split mode anyway; the cap keeps it steady and cooler.

## Using it

| To | Do this |
|---|---|
| Right-click | Hold still on the spot for half a second, until the controller buzzes. |
| Move a window | Drag an empty part of it, such as its title. |
| Resize a window | Drag its corner grabber at the top left. |
| Make a window fill the bottom screen | Double-tap an empty part of it. |
| Open the map full-screen | The map icon on the menu bar (the "!" icon opens it with the quest list). |
| Type | The keyboard button at the bottom right of the bottom screen. |
| Move or resize the chat (top screen) | WoW's own chat tab and its corner grabber. ThorSplit keeps the new place and size. |
| Move the backpack button or other bars | Edit Mode. |

Settings: on ThorSplit's options page (the gear at the bottom of the menu bar or on the minimap's edge, or Options > AddOns > ThorSplit), or typed in chat:

| Command | What it changes |
|---|---|
| `/thorsplit scale 1.3` | Size of the whole interface on the bottom screen. |
| `/thorsplit text 1.2` | Text size everywhere. |
| `/thorsplit menutext 1.4` | Text size in the settings window and the map's quest list. |
| `/thorsplit chat top` or `bottom` | Which screen the chat window is on. |
| `/thorsplit target top` or `bottom` | Which screen the target frame is on (top at first). On the top screen, move it there in Edit Mode. |
| `/thorsplit player top` or `bottom` | Which screen the player frame is on. On the top screen, move it there in Edit Mode. |
| `/thorsplit tooltip top` or `bottom` | Which screen WoW's tooltips at their usual place are on: the character or NPC you look at, the controller's soft target, action buttons. On the top screen (the default) they show at its right side. |
| `/thorsplit aim soft` or `wow` | Controller aiming. `soft` (the default): the controller's soft targeting picks what is in front of the camera, with its tooltips. `wow`: WoW's own aim point too, which on the Thor is right of the top screen's middle (it is the middle of the whole game picture). `soft` changes four WoW settings and puts your own values back with `wow` or `/thorsplit off`. |
| `/thorsplit gamemenu top` or `bottom` | Which screen the game menu (Escape) and the windows it opens (Options, Edit Mode, AddOns, Macros, Support) are on, with the questions they ask (such as the exit and logout countdowns). On the top screen (the default) they are made as big as fits; Edit Mode's window sits at the right, so frames on the top screen can still be moved. |
| `/thorsplit bagsize 1.5`, `bags one` or `all`, `bags reset` | The backpack button. |
| `/thorsplit radial 1.2` | Size of the controller's radial menu (1 = as big as fits the bottom screen). |
| `/thorsplit radialtext 1.3` | Text size in the radial menu. |
| `/thorsplit menubar on` or `off` | ThorSplit's menu bar with the controller interface on. |
| `/thorsplit xpbar above` or `game` | Experience bar above the menu bar, or where Edit Mode puts it. |
| `/thorsplit grips on` or `off` | Moving and resizing windows by touch. |
| `/thorsplit windows reset` | Every window fills the bottom screen again (forgetting sizes set by hand), and the chat and the top-screen unit frames go back to their first places. |
| `/thorsplit layout import` | Add and use ThorSplit's Edit Mode layout. |
| `/thorsplit options` | Open ThorSplit's options page. |
| `/thorsplit minimap on` or `off` | ThorSplit's button on the minimap's edge (drag it to slide it along the edge). |
| `/thorsplit off` or `on` | The split itself. |

**One screen again:** `echo normal > ~/thorsplit/mode`, then start the game. Use `echo split > ~/thorsplit/mode` to switch back.

## Safety and rules

- **Game rules:** ThorSplit uses only WoW's addon interface. It does not read the game's memory or analyse the picture beyond the addon's own marker. Each tap, click or key you make is passed to the game once and nothing is sent on its own.
- **Blocked actions:** the menu bar and backpack button are secure buttons that press WoW's own buttons, so WoW's windows open through WoW's own code. If WoW ever shows "ThorSplit has been blocked from an action", `/reload` clears it. Please report what you were doing.
- **Privacy:** the viewer never logs keys or taps.
- **Haptics:** the on-screen keyboard buzzes through the controller's motor (the virtual X-Box pad) with an explicit stop after each buzz. ThorSplit never uses the Thor's separate `qcom-hv-haptics` motor, which stays powered and gets hot once it has been used.

## Files and logs

- `~/thorsplit/`: `run` (called by the launcher), `split`, `viewer.py`, `mode`, and the logs `launch.log`, `split.log`, `gamescope.log` and `viewer.log`.
- `~/wow-arm64-work/logs/wow-launch.log`: what the launcher started.
- The addon's settings: `WTF/Account/<account>/SavedVariables/ThorSplit.lua` in the game folder.

## Uninstall

First, in the game, type `/thorsplit off` (or set **Controller aim** to **WoW** on ThorSplit's options page). That gives WoW's controller aiming and soft-target tooltip settings back their earlier values. Then:

```sh
scripts/uninstall-thorsplit.sh
```

It removes `~/thorsplit`, the addon and the `thorsplit-helpers` container, after asking first. The launcher stays and starts the game on one screen.

## Experimental selective layout

This fork adds an opt-in alternative to the original layout. Start the game using
the same ThorSplit launcher, leave combat and type `/thorsplit mode selective`.
The UI reloads. The world still renders in the top box, but UIParent remains
the full game window. Unlike classic ThorSplit, this does not automatically
move every UI frame, or install the legacy window-fitting, menu, aim or tooltip
hooks. An existing ThorSplit Edit Mode layout may not be suitable; select or
create a separate layout in WoW Edit Mode.

- `/thorsplit options` opens the placement panel. Enter a named frame, e.g.
  `PolestarGuideFrame`, or press **Pick** and hover the frame in four seconds.
  Pick selects the first eligible named frame under the cursor; it may be a
  child rather than the whole window, so naming the root is more reliable.
- Select Top or Bottom, choose normalized X/Y (0 = left/bottom,
  1 = right/top), and a scale relative to native scale. Oversized managed
  frames fit within the chosen screen. **Drag frame** moves an outline;
  release to save the position or right-click to cancel.
- **Native** relinquishes ownership of the frame. Unmanaged third-party
  addons can use their normal movers; the full-size UIParent should avoid
  the offset issue with Polestar's drag logic.
- Profiles store only explicit assignments. Enter a name and choose
  **Use / create** to select or create one.
- Protected Blizzard frames are deliberately not moved by the selective
  manager. Use native Edit Mode for the player, target, minimap and action bars.
  Native Edit Mode and unassigned windows can span the seam until you move
  them. Addon-owned frames can also reposition themselves after an assignment:
  ThorSplit does not fight them; use **Reapply** when needed.

Examples (outside combat):

    /thorsplit frame PolestarGuideFrame bottom 0.5 0.7 1
    /thorsplit frame PolestarNavArrow top 0.5 0.85 1
    /thorsplit frame PolestarGuideFrame native
    /thorsplit profile Questing
    /thorsplit list
    /thorsplit mode legacy

Returning to legacy reloads the UI and restores its previous on/off setting.
The selective mode is experimental and needs testing on the actual device.

## V2 alpha — primary HUD and a separate bottom canvas

Use the existing split launcher. Enter `/thorsplit mode v2` outside combat.
The UI reloads. V2 has a separate profile store and starts with no assigned
frames. Existing WoW Edit Mode positions still apply. Use a separate WoW
layout if your old one was designed for the bottom screen.

The viewer still crops a single image. A full-size invisible frame provides
stable coordinates for the marker and the 3D viewport. UIParent follows
the viewport. ThorSplitBottom spans the remainder. The bottom frame has
no mouse handler. Assigned windows retain their original parents.

Hardware smoke test:

1. Check that the normal HUD and red range warnings appear centered on the
   upper display. Use `/thorsplit status` for current dimensions.
2. Run `/thorsplit probe` and tap the bottom button. It should disappear and
   print a confirmation in chat. Repeat the command to hide it manually.
3. With the guide visible, try
   `/thorsplit pin PolestarGuideFrame bottom TOPRIGHT -10 -10 1`.
   Use `top` for the main screen. Offsets are signed UI units (+X right,
   +Y up) from the named anchor. Scale is relative to the original.
4. Type `/reload`, zone, and change guide steps. Check that the same corner
   stays pinned. `/thorsplit list` shows saved anchors and margins.
5. Use `/thorsplit frame PolestarGuideFrame native` to release the guide.
   Return to the previous implementation with `/thorsplit mode selective`
   or the original with `/thorsplit mode legacy`.

The options panel still accepts normalized center positions. Saving or
dragging selects the nearest screen region and converts the position to
a fixed anchor offset. Use pin for precise margins. Move managed frames
through ThorSplit, as it tries to restore positions after other addons
move them. Protected or forbidden frames are excluded. Outside-parent
hit testing, addon-specific clipping, and game elements that use physical
screen coordinates require device testing. A transient unsupported resolution
temporarily disables the split until the expected dimensions return.

## ThorCompanion 0.1 alpha (experimental)

An independent, opt-in WoW addon that draws its own touchscreen dashboard
inside ThorSplitBottom. Select v2 and enable both addons at character select,
then use `/thorcompanion on`. No new native process, game-memory access, data
export, automation, or changes to ControllerForever are introduced.

- Map: zone, player coordinates and the client-provided first map art layer
  when available. Map artwork and coordinates depend on the client APIs.
- Quests: paginated quest titles and objective summaries.
- Bags: read-only list of occupied slots in backpack and normal bags;
  ControllerForever still manages inventory actions.
- Character: basic character details, equipped items and money.
- Large tabs, Previous/Next buttons, and per-character last selected page.
- `/thorcompanion off` (or Hide) restores the empty bottom canvas; the
  preference survives reload. `/thorcompanion map|quests|bags|character`
  opens an individual page. Legacy and selective modes do not show it.

The dashboard occupies the bottom canvas. Keep other pinned windows outside
it. No automatic ControllerForever/Polestar reparenting, custom chat,
interactive bag actions or in-game keyboard was implemented in 0.1.
See the 0.2 notes for the new Guide tab. Do not import the
legacy bottom-screen Edit Mode layout for this design.

Hardware checks: first test `/thorsplit probe`, then turn the dashboard on.
Switch each tab by touch, check that controller actions and CF layout still
work, zone/reload, and ensure the dashboard remains on the bottom.
Test `/thorsplit off` and `/thorcompanion off` for recovery.

### V2 alpha.2 anchor-family fix

If chat showed `SetPoint would result in anchor family connection` from
`WorldFrame:SetPoint` and ThorCompanion was waiting for the canvas, update
ThorSplit. V2 now anchors the two Blizzard roots directly to the screen
rather than the measuring frame, and both bottom-canvas anchors use
UIParent's hierarchy. The old failure could leave the viewer in its
unsplit preview. If the split still fails, report `/thorsplit status`
and any layout error printed in chat.

## ThorCompanion 0.2 alpha — Polestar Guide tab

The standalone Map tab remains available. The new Guide tab uses the left
side for the active Polestar step, goal status/counters, nearby suggestions
and step navigation, and the right side for map artwork, live player
position, Polestar objective/route/spawn/nearby pins and area outlines.
It reads the installed Polestar engine and navigation layers; it does not
copy guides, generate routes or replace Polestar's engine.

- `/thorcompanion guide` or tap Guide. The Player button follows your zone;
  Objective selects the navigation target's map. Tapping a located goal
  selects that goal's map without changing the engine's active objective.
- Previous/Next below the left pane changes the Polestar step you are viewing;
  the dashboard footer pages through the current step's goals.
- When a compatible Polestar guide is active, ThorCompanion hides only
  PolestarGuideFrame by default. **Show PS** / **Hide PS**, in the dashboard's
  upper-right corner, toggles it in its existing location. The native
  frame's previous visibility is restored when the companion is disabled
  or the bottom canvas disappears. No saved Polestar settings are changed.
  Visibility changes wait until out of combat.
- The integration targets Polestar 0.5.0.3's existing Lua interfaces. It
  depends on what that installed version exposes and its map-layer settings.
  If Polestar has no guide open or the integration fails, the original
  guide is not suppressed. If route layers vanish while the native guide
  is hidden, disable Polestar's hide-pins-with-guide setting.
- This is not a full replacement for Polestar's map: it does not yet include
  map zoom/pan, every optional map overlay, interactive map pins or shaded
  polygon fills. Regions are outlined; long/dense geometry is bounded.

Reference: https://github.com/Polestar-Guides/polestar (0.5.0.3).

## ThorCompanion 0.3 alpha — map and guide usability

- Both map screens have + / - zoom buttons, wheel zoom, and left-button
  dragging (touch drag through the existing viewer). Map textures, route
  strokes, and pins are clipped mathematically to the visible map.
- The standalone Map tab follows the player's zone; Center resets the zoom
  and resumes following. The Guide tab offers Player (follow) and Objective
  (frame the active target and player if in the same map) modes. Selecting
  a located goal focuses that goal. Manual zoom/pan suspends automatic
  framing; choose Player or Objective to resume it.
- Expand / Back enlarges the Guide map without changing tabs. Split cycles
  three guide/map widths. These layout choices are session-local.
- Goal rows wrap, grow with their text, and scroll using the existing
  Previous/Next footer or mouse wheel. Nearby suggestions remain a summary.
- The player marker uses the client's facing value when available and
  falls back to a square when unavailable or next to a map edge. Guide
  areas have an approximate translucent band fill, and route strokes and
  pins are larger. The standalone map also reads Polestar's overlays.
- This remains an in-game addon using standard frame and map APIs and the
  installed Polestar's data. No changes were made to ControllerForever,
  the launcher/viewer or ThorSplit's tested geometry.

### 0.3 alpha.2 — live map tracking and explored terrain

The visible map updates the player marker and direction up to 30 times per
second independently of the 2 Hz guide/route refresh. Zoomed player-follow
viewport changes are limited to approximately 10 Hz; the 1x artwork remains
stationary. Stationary marker geometry is cached. This keeps guide and
route processing away from the fast update path.

Both maps draw the client's explored-area textures above the base terrain
using `C_MapExplorationInfo.GetExploredMapTextures`, with proper padding
and viewport clipping. `MAP_EXPLORATION_UPDATED` invalidates the overlay
cache without resetting zoom or pan. If the game does not expose exploration
textures, base artwork is retained. Mouseover-only overlays are omitted.

## ThorCompanion 0.4 alpha — inventory and guide header

- The Guide header now displays the loaded Polestar guide title. The left
  panel continues displaying the current step's own title and goals.
- Bags uses a continuous, six-column inventory grid with actual item icons,
  rarity borders, stack counts, empty slots, search and category tags.
  Swipe the inventory up/down (including over item icons), or use the mouse
  wheel. A scroll indicator shows the position; there are no bag pages.
  Tap a category to filter: All, Gear, Usable, Quest, Trade, Junk, Other,
  or Empty. Items are grouped by category by default. Cycle the sort button
  between Sections, Name, Quality and physical Bag order; sorting only changes
  the display. Tap an item to inspect its category and tooltip in the detail pane.
  While carrying an item, the view temporarily shows all physical slots in bag
  order. Swiping does not select or place items.
- Outside combat, select an item and tap Pick up, then tap a destination slot.
  Split chooses a quantity with +/- and picks up that partial stack; tap
  a destination or Cancel move to return it. The selected slot and target
  are re-read before actions to prevent stale-slot moves. Operations are
  explicit user clicks only. No sell, destroy, auto-use or automatic sorting
  is implemented.
- Game / CF bags opens the ordinary game bags; ControllerForever's optional
  Bags module follows the game bag window if enabled. Use that interface
  for protected use/equip actions, bank, vendor and other advanced features.
  No secure action frames are attached to the companion canvas and no
  ControllerForever files, bindings or settings are modified.
- Inventory filters use the client's item type IDs and may not recognize
  every custom Forever item. This is a backpack/normal bag inventory only.

## ThorCompanion 0.5 alpha.1 — Home and touch inventory

- Home is the initial tab for new settings. Existing characters can tap Home
  or use /thorcompanion home. Health, active class power, cast/channel progress
  and a thin XP bar are read from the game. The lower section shows the active
  Polestar objective and a zoomed, following zone-map preview (not a clone of
  the native minimap). Tap the preview to open Map or Open Guide for the guide.
- Dock CF is an explicit opt-in, outside combat. It selects ControllerForever's
  Trigger Bar / Compact Bar and second-row options through CF's own functions,
  then fits its ordinary ControllerForeverPadDisplay picture holder into Home.
  It never relocates secure action buttons or installs new bindings. The
  picture is hidden by the Home panel when another tab is selected, while
  the game's existing input paths remain unchanged. Actual CF layout and
  shoulder-button placement depend on the installed version and settings.
  Undock CF or /thorcompanion off restores the picture holder's native
  placement (deferred until combat ends if needed). The chosen CF compact
  settings remain in ControllerForever. This integration is experimental.
- Swipe scrolling has increased travel and bounded flick momentum. Wheel and
  new touch gestures interrupt momentum; a swiped slot cannot be clicked.
  Category chips show matching counts and a zero-result message. Quest flags
  take precedence over item class, and full item data/type-name fallbacks
  cover some clients where instant class IDs are absent. Unknown custom items
  still appear in Other, never disappearing from All.

### 0.5 alpha.2 — controller labels, resources and inventory categories

- The compact Trigger Bar now has ControllerForever's own button glyphs,
  empty slots and current page label enabled, with fade disabled. Its existing
  D-pad ordering is not changed. Before docking, ThorCompanion records the
  CF layout and the affected visual options; Undock CF restores them, including
  across reloads. No binding data is touched. Alpha.1 did not save its original
  settings: if affected, /thorcompanion cfreset compact selects CF's normal
  single-set compact layout, or /thorcompanion cfreset cross selects its
  Final Fantasy layout. Do this before docking again to save that layout.
- Native StatusBars and formatted font strings consume the game's health and
  power numbers directly, including secret values where the client permits
  rendering them. No attempt is made to inspect secret values.
- Inventory groups use the same game-provided class/subclass taxonomy
  inspected in KroGamepadBags 5.2.1: e.g. food, potions, bandages, herbs,
  cloth, metals, recipes and ammunition. Only weapon/armor classes count
  as equipment; generic non-equip strings are not evidence of equipment.
  The coarse filter chips remain touch-sized. Detailed sections and the
  item tag use the subtype. Native quest flags, quest binding and current
  quest-log item objectives supplement Polestar.API.IsItemNeeded, which can
  include future guide needs. Polestar.API.PaintBagButton draws its own
  marks if supported by the installed version. On older versions, a fallback
  quest mark indicates known needed items. No Kro code, custom rule sets or
  bundled quest database is redistributed; the taxonomy is independently
  implemented from client item metadata. Never use lack of a mark as proof
  that an item is safe to discard.

### 0.5 alpha.3 — headerless Home and native compact crosses

- Home no longer reserves the shared title strip. Its health/resource bars
  begin six layout units from the top of the dashboard; the reclaimed
  height enlarges the controller dock and local-map preview. Hide and
  Show/Hide PS remain available just above the bottom tabs. Other pages
  keep the original header and body dimensions.
- Dock CF distinguishes ControllerForever's Compact Mode ("On", one active
  set of D-pad and face-button crosses) from Compact Trigger Bar (two rows).
  It selects Compact Mode with Standard arrangement, measures the eight
  ordinary visual buttons in their parent coordinates, and fits the picture
  holder without touching the actual bindings. Stale Trigger Bar rowRect
  is not used. Existing enabled alpha.2 docks migrate on the next safe
  refresh. The separately secured shoulder/start/select buttons remain
  under ControllerForever's own layout control; they are not moved by
  this change.
- Undock restores the saved layout/arrangement/symbol preferences.
  /thorcompanion cfreset compact selects the two normal crosses;
  cfreset cross selects the four-set Final Fantasy layout instead.

### 0.5 alpha.4 — shoulder and menu icons on Home

- The six independent CF shoulder/stick/menu buttons are mirrored in a
  compact row under the native crosses: L3, LB, View, Start, RB, R3.
  The icons follow the live CF action artwork and readable cooldown timing.
- The original secure buttons stay where CF created them, with their
  bindings intact. While docked, only their visible presentation is
  suppressed and mouse interaction is disabled outside combat. The
  mirrors are display-only, not touch action buttons.
- Other companion pages hide the whole dock. Undock or disabling the
  companion restores the original visuals and mouse state outside combat.

### 0.5 alpha.5 — flat Home status bars

- Health takes its color from the player's native WoW class color.
  Resource colors remain tied to the active power type.
- Health, resource, cast and XP use solid flat fills with dark backgrounds.
  Value labels have an outline for readability on bright class colors.

### 0.5 alpha.6 — Home XP strip

- Hide and Show/Hide PS controls are omitted on Home only; they remain on
  other tabs and keep the existing Polestar guide visibility behavior.
- Home has a full-width flat XP bar just above the tabs with current level
  and percentage, rested XP/resting status, and pending completed-quest XP.
  The rested stripe and quest projection overlap rather than add together.
- The quest projection reads Polestar.QoL.QuestXP.total, including its
  quest exclusions, when its questXPOverlay option is on. Without this
  integration, earned and rested XP still work. No native XP frame or
  Polestar preferences are changed.

### 0.5 alpha.7 — Home auras, zoom and shared map POIs

- Home replaces Open Guide with room for the objective text. The map
  preview has translucent +/- buttons (1–24x, persisted per character)
  and remains centered on the player; a map tap still opens the Map tab.
- The preview shows read-only buffs at top left and debuffs at bottom
  left with compact icons, stacks and readable duration swipes; each
  group has 12 slots, with an overflow count if needed.
- The shared map renderer displays Polestar quest objectives, available
  quests and turn-ins, rare/treasure spawns, inns, flight paths, docks,
  dungeon entrances and services when their layers are present/enabled.
  Quest regions and guide lines retain the existing clipped rendering.
- It also reads native quest POIs, area POIs and vignettes if the client
  exposes the APIs. An optional read-only HereBeDragons-Pins 2.0 bridge
  mirrors registered addon pins with accessible art and coordinates.
- With a Polestar gathering guide's spawn markers enabled, its selected
  herb/ore/fishing node locations are read from Nodes.SpawnsIn, cached
  per zone and rendered using installed item icons. These are known spawn
  locations, not live tracking dots; the client does not expose the native
  minimap's rendered tracking dots as map coordinates. Other addons that
  do not publish pin coordinates are not automatically mirrored.
- The full Map tab can zoom to 24x too. Pin pools are bounded (192 Home,
  512 other views), with a cached zone subset for larger layers; no native
  minimap or aura frames are moved, and no new automation is introduced.

### 0.5 alpha.8 — tracking, actual route and native minimap trial

- Home, Map and Guide filter Polestar's known gathering locations by the
  active tracking spell (Find Herbs, Find Minerals or Find Fish), using
  the native tracking API. An unknown/off tracking type displays no
  corresponding Polestar gathering locations; toggles invalidate the
  selected-kind cache. Third-party pins are read only from their matching
  map or minimap registration, not a union of both surfaces.
- The guide path renderer now reads Polestar's actual positional route
  triples as well as older named-field adapters. It respects the
  per-surface route/pin switches and available route colors. Its custom
  stroke rendering is still an approximation of the native map styling.
- Experimental opt-in: /thorcompanion minimap native. This moves and scales
  the existing MinimapCluster into Home as a unit rather than duplicating
  its drawing. Native minimap zoom buttons remain native and the Home +/-
  buttons use the same zoom. It restores its original position, scale and
  visibility when the companion is disabled or /thorcompanion minimap custom
  is used. It refuses protected/forbidden descendants and combat moves;
  incompatible layouts leave the custom preview available. No game/addon
  map is replaced, and Map/Guide still use the custom world map.

### 0.5 alpha.9 — native minimap diagnostics and stable CF docking

- Native mode tries the ordinary MinimapCluster first, then the ordinary
  Minimap renderer alone when the cluster cannot be moved. Explicit native
  mode can temporarily show a previously hidden renderer; original visibility,
  alpha, scale, anchors and parent are restored on undock. Cluster-only
  controls are not transferred with the map-only fallback. Protected and
  forbidden frame trees are still refused; external reanchors/hides trigger
  a custom-preview fallback instead of a layout fight.
- Home shows the actual native docking state; /thorcompanion minimap status
  reports a specific failure reason or which frame was docked.
- ControllerForever's ordinary pad picture holder is reanchored synchronously
  after its SetPoint layout call rather than waiting for the next update.
  The guarded post-hook is inactive when undocked and does not change
  bindings or protected frames. Already-docked ordinary anchors may be
  corrected during combat; new docking/undocking is still deferred.

### 0.5 alpha.10 — native minimap footprint and druid mana

- Home fits the native minimap using the visible map and its child chrome
  in effective-scale coordinates, not only the cluster's nominal size.
  The fit preserves the skin and native pins, and reserves a lane for the
  companion zoom buttons. It rechecks geometry after layout/skin changes
  outside combat without overriding the user's native skin settings.
- Cat and Bear Form show a four-unit blue mana stripe inside the bottom
  of the energy/rage bar. It reads the underlying mana pool explicitly,
  uses native status bar setters (including secret values), and hides
  when the druid returns to mana or changes to another power type.

### 0.5 alpha.11 — native rectangular minimap

- Native mode directly sizes and centers the existing Minimap renderer
  inside the full Home map box (256 × 143 local units), translating both
  dimensions through the actual effective scale. Native masks and pins
  are unchanged. Where supported, the dock clips overflowing cluster
  chrome; the companion's zoom buttons remain overlaid and accessible.
- The previous aspect-preserving layout is available with
  /thorcompanion minimap fit. If another skin repeatedly reasserts the
  renderer's size, native mode restores the old geometry and falls back
  to aspect fitting. /thorcompanion minimap native retries the rectangle;
  /thorcompanion minimap status reports the active mode and its dimensions.
- The renderer's original dimensions and anchors are restored before
  switching mode or undocking. No changes to the mana overlay.

### 0.5 alpha.12 — borderless native rectangle

- Rectangular native mode sets the stock opaque WHITE8X8 mask on the
  actual minimap renderer and suppresses only known decorative compass,
  border and ControllerForever border/XP ring artwork. It does not hide
  or redraw tracking dots, quest pins, areas or guide routes.
- The ordinary day/night indicator is placed inside the top-right corner.
  The original anchors and decorative alpha values are restored on undock
  or aspect fallback. The mask is restored from its getter if available,
  otherwise the latest observed SetMaskTexture request, CF's configured
  mask, or the client's round fallback. CF settings are not changed.
- A guarded mask observer records external skin changes, and native mode
  reapplies its own mask outside combat. Status reports whether the mask
  setter succeeded. The rectangle and renderer dimensions are unchanged.

### 0.5 alpha.13 — native docking recovery

- The native renderer is docked and resized first; optional mask and
  border cleanup runs on a later update. A cosmetic error restores the
  original artwork and keeps the native map available. Ancestor frames
  of the renderer cannot be suppressed by the border cleanup; day/night
  anchor changes are deferred pending device validation.
- /thorcompanion minimap plain uses the alpha.11 native rectangle without
  any mask, border, or day/night modifications, while native still tries
  borderless mode. The Home status line displays the actual failure
  reason or plain/rectangle mode even when chat is hidden.
- A bounded retry handles late initialization and reanchors rather than
  permanently falling back after one failed attempt. Safety checks remain
  in place; never move protected or forbidden frame trees.

### 0.5 alpha.14 — native world map trial and Objective default

- Guide starts in Objective mode, centering the current step/selected goal
  (when possible, framing player and goal together). Player explicitly
  selects the current zone/player. Native zoom and panning are retained
  between refreshes; a new step, objective or explicit mode selection
  refocuses the map.
- Guide and Map try the real Blizzard WorldMapFrame and its existing
  ScrollContainer/providers instead of rebuilding map art and markers.
  A clipped dock fits the actual map canvas; the original window is
  closed/restored when leaving either tab. Home's native minimap is unchanged.
- /thorcompanion worldmap custom disables the trial for both tabs;
  /thorcompanion worldmap native retries. The map legend reports failures.
  Protected/forbidden frame trees and combat layout changes are refused.
- This is experimental: the native world-map OnShow/OnHide lifecycle
  remains intact. ControllerForever recognizes WorldMapFrame as a game
  window, so controller focus/bindings may change while it is displayed.
  Verify gameplay input and switch to custom mode if necessary.

### 0.5 alpha.15 — native map viewport and combat Home

- Native Map and Guide size the actual ScrollContainer to the available
  viewport in effective-scale units, recalculate native zoom levels when
  resized, and restore its original size/anchors on undock. Objective
  and Player pans use native normalized map coordinates.
- Only the docked world map is removed from the movement fade manager;
  the global mapFade setting is untouched. Its ordinary window behavior
  resumes when opened normally.
- Home hides the cropped day/night badge using reversible alpha, also
  in plain and fit modes, without hiding native map pins.
- Combat Home is on by default. Entering combat from another tab
  temporarily displays Home; leaving combat returns to the previous
  tab without changing the saved selection. Manual tab navigation
  overrides this automatic return. Use /thorcompanion combat off or
  /thorcompanion combat on to disable or enable it.
  Home and other panels use independent fixed geometry, and native
  frame reparenting/restoration remains deferred until out of combat.

### 0.5 alpha.16 — negotiate native map layout / optional OpenMap

- Let Blizzard finish WorldMapFrame's opening layout using its original
  parent before docking it. Fit both its buffered outer window and its
  ScrollContainer, temporarily disable screen clamping, and restore the
  original size, scale, clamping and anchors on release.
- Correct late reanchors/resizes instead of immediately switching to the
  custom map. A bounded repair budget still falls back when another
  layout owner continuously fights the dock. The map legend gives the
  reason when the native trial cannot continue.
- Optional OpenMap integration through its public OpenMapAPI.HoldWindow
  (version 6+). The addon remains separately installed and its settings
  are unchanged. Where its stitched map is visible, WorldFromMap and
  ShowWorld handle Guide focus and zoom. Its separate controller view
  has no public focus/zoom setter, so that view retains its own touch
  controls instead of showing nonfunctional companion map controls.
- No changes to the marker database or minimap; Map and Guide use the
  providers present on the real map. OpenMap adds its own optional
  layers according to its settings, not ThorCompanion's.
- Reference: https://github.com/openmap-world/openmap/blob/main/docs/api.md

### 0.5 alpha.17 — framebuffer trial and separate OpenMap addons

- The native WorldMapFrame is declared as a framebuffer. Disable its
  offscreen compositing for the duration of a dock, if the client exposes
  IsFrameBuffer and SetIsFrameBuffer; restore the original flag when
  undocked. This tests whether the separate framebuffer causes the
  small, displaced map on ThorSplit's second viewport.
- /thorcompanion worldmap debug toggles an on-screen readout of physical
  slot/window/canvas sizes, scales, centers and framebuffer flag.
- Experimental /thorcompanion minimap openmap detects the loaded
  OpenMap MiniMap addon's live painted body by the native minimap's
  anchor. It docks that body and its cluster without changing native
  terrain opacity, texture masks or the user's OpenMap settings.
  Home's zoom controls call the body's wheel handler. Set its shape and
  optional historical gathering overlays in /omm. Use /thorcompanion
  minimap plain to switch back after disabling OpenMap MiniMap.
- Install the two separately downloaded addon ZIPs from a desktop:
  `bash scripts/install-openmap-remote.sh` (defaults to the attached
  versions in ~/Downloads and host armada@azuATM). Supply explicit ZIP
  arguments or THOR_HOST / THOR_WOW_DIR overrides as needed. Existing
  addon folders are backed up outside AddOns; SavedVariables are left
  alone. Neither third-party addon is bundled in this repository.

### 0.5 alpha.18 — persistent Home minimap and clean Guide map

- Keep the docked cluster visible when ControllerForever applies its
  normal/combat minimap opacity. Preserve CF's latest requested opacity
  on release. OpenMap MiniMap retains its own transparent native terrain.
- Repair late minimap anchors in place after combat rather than
  immediately abandoning the dock; never reparent or resize in combat.
- Guide hides the native navigation controls and OpenMap's menu/favorite
  toolbars while retaining map providers, pins and touch panning. Restore
  controls for the full Map tab and normal map. The OpenMap controller
  viewport also gains the space previously reserved for Guide map controls.

### 0.5 alpha.19 — Home tab lifecycle and separate map cameras

- OpenMap MiniMap hides its painted body on an inherited minimap OnHide.
  Keep a hidden Home dock alive instead of treating this as a failed map;
  repair ordinary anchors out of combat and restore body visibility when
  Home opens (including automatic combat Home).
- Map opens on the centre of the current zone, at its fitted zoom, and
  refits on zone changes. Manual panning persists within the zone; Center
  returns to the zone.
- Guide follows player movement in half-percentage-point increments.
  Objective mode fits both player and objective into the view when their
  world coordinates are available; player mode centres near the player.
  Touch pan while stationary is retained until movement/step changes.
- OpenMap 0.8.19.1 Forever's controller view exposes ShowNow, FitZoom and
  ViewHalfExtents on its worldmap module. Use those guarded internal
  methods only for the actual controller view; do not navigate the hidden
  Blizzard gamepad map. Other versions can still use their manual map.
- Hide the controller crosshair's lines, map toolbar controls and a
  detected Quest spawns legend on Guide only; restore them on release.
  No settings or pin providers in third-party addons are modified.

### 0.5 alpha.20 — touch input regression isolation

- Give the dashboard tab buttons independent high-strata mouse targets,
  keeping the map's own interactive canvas beneath them. Disable only
  the docked world map's outer draggable shell's mouse capture and narrow
  its hit rectangle to the viewport; restore the original settings on
  undock.
- Defer actual map opening on a tab tap to the regular update, and queue
  OpenMap controller camera changes for a subsequent update rather than
  calling its view code in the click handler. Discard pending camera
  moves on tab exit.
- The experimental OpenMap controller automatic camera is off by default
  in this build while isolating a touch-input regression. Enable it with
  /thorcompanion worldmap follow on; turn it off with /thorcompanion
  worldmap follow off. The map and its original touch navigation remain
  available in both modes. /thorcompanion home is an independent way to
  leave the map; /thorcompanion worldmap custom switches to the fallback.

### 0.5 alpha.21 — restore working map path and recover the compact actionbar

- Restore the Map/Guide docking, controls and navigation from alpha.18
  (the last hardware-confirmed working map). The alpha.19 internal
  auto-follow camera, expanded chrome suppression and alpha.20 hit-layer
  changes are temporarily removed rather than stacking speculative fixes
  onto a touch-input regression. Home's minimap lifecycle fixes remain.
- Ask ControllerForever to redraw its own compact presentation when
  Home opens, on combat transitions, and for bounded retries when its
  picture is invisible. Its existing showBarNow safety helper may recover
  a hidden original actionbar out of combat when no game window is open.
- While Home is visible, prevent its detached ordinary picture holder
  from inheriting zero opacity from Blizzard's original gamepad actionbar.
  Respect gamepad-off/pause state; restore the requested alpha on undock.
  Do not alter action bindings or secure buttons.
- If touch still fails, /thorcompanion worldmap custom and /thorcompanion
  home distinguish the live world map from the native bottom input path.

### 0.5 alpha.22 — Guide follow and map border artwork

- Guide's OpenMap controller view now follows the player's position and
  fits the active Polestar objective and player together when both can be
  projected into OpenMap's stitched coordinates. If the goal is unknown,
  follow the player instead. Update the camera when the player moves or
  the objective changes rather than constantly resetting stationary pans.
- Use OpenMap's own camera methods on the next regular update, not in a
  touch handler or on the hidden Blizzard canvas. Leave the full Map tab's
  camera and all map input handlers unchanged. Disable Guide auto-follow
  with `/thorcompanion worldmap follow off`, enable with `... follow on`.
- Hide decorative Blizzard world-map title/border textures in Guide only
  (including the likely source of the horizontal separator). Restore the
  artwork when undocking or switching to the full Map tab; no pin or
  route provider changes.

### 0.5 alpha.23 — keep Guide map free of toolbar and legend

- Restore Guide-only suppression of fixed edge map controls and the
  "Quest spawns" overlay, including controls that return after redraw.
  Exclude the moving OpenMap/native canvases and known data-provider
  pins. Restore controls when leaving Guide; leave the Map tab alone.
- Run the known OpenMap toolbar cleanup before optional skin artwork
  detection so a skin's region error cannot skip that cleanup. Keep the
  alpha.22 camera and horizontal-border fix unchanged.

### 0.5 alpha.24 — larger Map, Home dock recovery and custom markers

- The OpenMap controller view fills 576 × 396 dashboard units. Its own
  footer supplies the zone and coordinates. Other renderers retain the
  controls they need. The live Guide layout and camera are unchanged.
- Home detects the painted OpenMap MiniMap body in native/plain mode,
  repairs its anchor even when Home is hidden outside combat and retries
  a failed dock at a slower rate after the initial attempts. Explicit
  `/thorcompanion minimap openmap` still requests the provider directly.
- Try the custom Home renderer with `/thorcompanion minimap custom`.
  It reads Questie's shared world icons on world views, alternate
  HereBeDragons registries, available quests, group positions, waypoints
  and visible saved OpenMap pins. Minimap registrations stay separate
  from world registrations. Artwork is read from the installed addons.
  Unrecognized markers use a generic ping. The custom renderer cannot
  reproduce every provider overlay or identify live resource blips.
  Polestar gathering data represents known locations filtered by tracking.
- `/thorcompanion worldmap custom` switches both Map and Guide. Use
  `/thorcompanion worldmap native` to restore the live map on those tabs.
