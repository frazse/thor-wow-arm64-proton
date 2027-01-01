# Working on ThorCompanion (ThorSplit v2)

Notes for Claude (or anyone) picking up work on the dual-screen WoW addon in
this fork. Branch: `thorsplit-v2`. The addon lives in
`thorsplit/addon/ThorCompanion`.

## What it is

ThorCompanion runs on the AYN Thor's second (bottom) screen while WoW Forever
runs on the main one, with the game's controller UI. The goal is to replace
the game's on-screen UI with the second screen: pads with our own binds,
cards beside them, and pages that follow the game's windows.

There must be no dependency on ControllerForever (CF), OpenMap or
OpenMap_MiniMap. Polestar is allowed as an optional dependency, and so is
Forever Leveling BiS (FLB).

## Rules

- **Write our own code.** The repo is MIT. CF is "All rights reserved",
  KroGamepadBags, Polestar and DS-Forever are GPL-3, and FLB is "all rights
  reserved". Read them for behaviour or public API only, and never copy
  their code or data into the repo.
- **Polestar and FLB only at run time.** Calling their functions while the
  game runs is fine, and so is pointing at Polestar's logo texture by path.
- **Don't redistribute FLB.** Never add it to the repo or to an install
  script; the user installs it himself.
- **Every change bumps the version:** `## Version: 0.5.0-alpha.N` in
  `ThorCompanion.toc`. It was alpha.159 when this file was written.
- **Check syntax before committing:** every edited Lua file must load.
  `load()` through lupa works:
  `python3 -I -c "from lupa import LuaRuntime; L=LuaRuntime(); c=L.eval('function(s) local f,e=load(s) return e end'); print(c(open('X.lua').read()) or 'OK')"`
- **Commit as frazse:**
  `git -c user.name=frazse -c user.email=djozyff@gmail.com commit`
- **Push:** run `git ls-remote origin refs/heads/thorsplit-v2` first, then
  `git -c push.negotiate=true push origin HEAD:thorsplit-v2`.
- **Install on the Thor (the user does this):**
  `cd ~/thor-wow-arm64-proton; git pull; ./scripts/install-thorsplit.sh`,
  then `/reload` in the game.

## The Thor

- Host `armada@azuATM`, at 192.168.1.115.
- SavedVariables with the debug log:
  `.../_forever_/WTF/Account/GOKU91/SavedVariables/ThorCompanion.lua`.
  The `ThorCompanionAccountDB.log` table is written on `/reload`.
- Taint log: `_forever_/Logs/taint.log`. Turn it on with
  `/console taintLog 1`; it's written on `/reload`.

## What this client does (learned the hard way)

- **Secret values in combat.** Use `C.readable`, `C.number` and `pcall`.
  An unreadable number can still be passed straight to
  `StatusBar:SetValue`, but not to `Cooldown:SetCooldown` (it errors from an
  addon). Spells and action slots: `C.spellCooldown(cd,id)` and
  `C.slotCooldown(cd,slot)` in Core.lua, which use duration objects
  (alpha.227). The API docs for this client: the `forever` branch of
  github.com/Gethe/wow-ui-source.
- **Auras are closed in combat.** Every aura API errors there:
  `GetAuraDataByIndex`, `GetUnitAuraInstanceIDs` ("Auras cannot be accessed
  when secret while tainted"). The target card therefore times your own
  casts instead, from each spell's description ("over 18 sec").
- **But the game's aura containers work in combat.** A frame made out of
  combat with `CreateFrame("AuraContainer",nil,nil,"CustomAuraContainerTemplate")`
  (made with no parent, then `SetParent`), `SetUnit(unit)` and
  `AddAuraGroup(key,"HELPFUL|PLAYER",{maxFrameCount=,sortMethod=,candidateFilters={includeSpellIDs=,excludeSpellIDs=,includeDispelTypes=},layout={...},initializeFrame=fn})`
  is filled, timed and emptied by the game, in combat too. Our code never
  reads what it shows. In `initializeFrame`, the slot takes `SetIcon(texture)`
  and `SetDurationCooldown(cooldown)`; give it `slot:SetSize(w,h)` there too: the
  layout's elementWidth / elementHeight never reach it, and a 0-wide slot
  shows nothing (alpha.182). The party rows use it (Cards.lua
  `buildRowAuras`): HoT orbs, your buffs, and the dispel edge (one
  `HARMFUL|RAID` group per debuff type). Learned from how ControllerForever
  4.0.1 behaves. No code was taken from it.
- **Talents are a trait tree.** `GetNumTalents` / `GetTalentInfo` answer
  nothing; the talents are `C_Traits` (config from
  `C_SpecializationInfo.GetCombatConfigIDForSpecGroup`, tree from
  `GetConfigInfo(config).treeIDs[1]`, the three spec trees as
  `GetGroupDisplayInfoByTreeID` groups, nodes placed by posX / posY).
  `PurchaseRank` only stages a rank; `C_ClassTalents.CommitConfig` applies
  (Windows.lua, alpha.178). Learned from how XE and Polestar read it.
- **Functions moved to C_*.** `C_Spell.IsAutoRepeatSpell`,
  `C_Spell.IsCurrentSpell`, `C_Item.IsEquippedItemType`;
  `GetItemSubClassInfo` returns nil here, so English names are the
  fallback. The combat log (CLEU) isn't available to addons.
- **Taint.** Never assign globals such as `StaticPopupDialogs`, never call
  `CloseAllBags`, and never write fields onto Blizzard frames; keep state in
  local tables. `hooksecurefunc` and `HookScript` are fine.
- **Hiding the game's frames.** Only alpha 0, held by a `SetAlpha` hook
  (Hide.lua). The minimap's arrows ignore alpha, so the minimap itself is
  hidden out of combat while it isn't docked on Home.
- **The game's swing bars** (`SwingTimer*Frame`, `showSwingTimer` CVar) are
  mirrored on Home. The game times nothing for wands, so the wand bar is our
  own, from each Shoot that goes off and `UnitRangedDamage`.
- **State driver values may arrive as numbers.** `RegisterStateDriver(h,"x","[swimming] 1; 0")`
  can hand `_onstate-x` the number 1, so `newstate=="1"` never matches.
  Compare with `tostring(newstate)=="1"`.
- **Holding a game button through ours.** A press of our button can be
  split: `/click <game button> LeftButton 1` on the key's down, and
  `... 0` on its up (with `useOnKeyDown` false for the up). Start / Select
  and A (Jump, so swimming and flying up work, alpha.177) do this.
- **Input stack.** "Is a game window open" is read from
  `GamepadSharedUtility.InputBindingManager` (Pad.lua `gameWindowOpen`). Our
  binds stand aside then, through the header's `pad-ui` attribute.

## Files (load order in the .toc)

- Core: pages (`C.register(id,title,panel,hidden)`), `C.selectPage`, the
  Polestar logo button, slash commands. Window mode (alpha.161): without
  ThorSplit (or `/thorcompanion window on`) the dashboard is a movable
  window on the main screen, and Hide.lua and the cast bar leave the
  game's frames alone. Handy for testing on a desktop.
- Pad, PadView: binds (sets, layers, holds), the pads drawn on the second
  screen, range and power tints, flash and glow.
- Cards: the cards beside the pads (pet, target, party, raid, cooldowns,
  status, buffs, tick, totems), plus overlays that come and go: Rolls, Chat
  and Group requests, each with a pulsing strip on its side. A middle chat
  moves the side cards aside.
- Binds, Settings: the bind editor, and Settings with General | Main
  screen | Binds.
- Shop, Auction, Windows, NPC, Professions: pages that follow the game's
  windows — vendor, trainer, auction house, mail, trade, spellbook,
  talents, Talk (gossip and quests), Loot, Flights, Professions.
- Auction (alpha.160): `C_AuctionHouse` (the retail API, which this client
  has). Bids, buys, posts and cancels run only inside a real tap, so each
  is called straight from a button's OnClick, one per tap. Searches can
  be sent from anywhere.
- Keyboard (alpha.226): `C.showKeyboard(box,opts)`, letters (with å ä ö)
  put into an EditBox from the dashboard; used by the chat line, the bag
  search and the auction search. Settings > General > Touch keyboard.
- Inventory gestures (alpha.226): hold an item for its tooltip, move on to
  carry it (down: use / equip / the open window, left: split, right:
  destroy, another slot: move). Use and equip need a second tap, on a
  secure button (`ThorCompanionBagQuick`): the game blocks both from ours.
- Chat (alpha.189): the Chat tab, every kind of message kept for the
  session with filters, tap a line to whisper; the Chat card stays the alert.
- Friends (alpha.191, the Chat page's Friends button): friends, Battle.net
  friends in WoW, and the guild, with Whisper and Invite.
- Death (alpha.190; since 198 with a map of you and your corpse on a
  WorldCanvas with routeOnly: Polestar's route, no pins): opens on death, an arrow and distance to the corpse,
  Release / Retrieve / the spirit healer's Accept, then Find repair
  (`C.findKind("repair")`) for worn gear.
- Find, Guide, Dungeon: Polestar at run time — Find, Training and Guides;
  the guide; the dungeon view and Dungeon card.
- Desktop: the loose layout for one screen (alpha.391).
- Side: Home's big map on a wide second screen (alpha.423).
- Quests, Inventory, Character, Home, Hide, Radar, MinimapDock, MapMarkers,
  WorldMapDock and the others: as their names say.

## Still to do

- Controller (D-pad) navigation in the Binds editor.
- A review of wasted space on every tab, once the user sends photos.

## Waiting for the user to test

- alpha.425: a quest ready to turn in is shown where its taker stands, also in another zone than the log
  files it under (`turnIn` in Quests.lua, from `Polestar.QuestDB` at run time; else the game's marks in
  every zone). On the wide Quests map and for "Show on map" (so on the Thor too). The talent guide's
  timeline has two columns on a wide screen.
  The user confirmed it on the PC on 2027-01-01.
- alpha.424: Talents on a wide screen shows all three trees beside each other (`self.all` in Windows.lua).
- alpha.423: a wide second screen (16:9, the Retroid add-on under the RedMagic tablet): every page is
  `C.pageExtra()` (316) wider and builds itself that way, so the shape is fixed at the first build and a
  change needs /reload. Home: the guide's map over the full height instead of the minimap (Side.lua; the
  minimap itself is docked there where that map is empty, as in a dungeon). Quests: a map of the selected
  quest (`C.newPlaceMap`). Bags: two columns of sections. Character: a model of you (`DressUpModel`, wears
  the item you look at), all stats at once, reputation and skills beside each other. Chat, Settings, Binds
  and the vendor, spellbook, auction and other window pages are wider. With no extra width (the Thor)
  every page is as in alpha.421, checked frame by frame in a mock.
  Preview on a PC: `/thorcompanion window wide`, then /reload.
  ThorSplit 2.0.0-alpha.4 knows more screen pairs (`SHAPES` in V2.lua, `/thorsplit screens`);
  only the sum of both shapes can be read from the picture. The pages were seen on the PC (preview); ThorSplit's part not in game yet.
- alpha.421: a pad button with an item macro (Hearthstone is `/use item:6948`; also an item's name or
  an equipment slot) shows the item's cooldown (`macroItem` in PadView.lua). Plain items already did.
  The user confirmed it on the Thor on 2027-01-01.
- alpha.420: what NPCs say, yell and emote is on the Chat page (All and Say; a tap doesn't whisper
  them). Settings > Main screen has "Speech bubbles" (the game's `chatBubbles` / `chatBubblesParty`,
  which were both off on the user's account).
  The user confirmed it on the Thor on 2027-01-01.
- alpha.419: applying talents no longer shows "Unable to learn talent" (they were learned anyway):
  `C_ClassTalents.CommitConfig` takes a saved loadout's ID, not the active config, and Forever has no
  loadouts, so it gets nil. Learn is hidden without points; a second tap on Apply waits for the first.
  The touch keyboard is on FULLSCREEN, over Home's buffs and debuffs (they showed through it).
  The game's tracking button (a small magnifying glass) is hidden on Home's minimap.
  The user confirmed the keyboard and the tracking button on the Thor on 2027-01-01; the talent fix
  waits for the next level.
- alpha.418: when Polestar's way starts with the Hearthstone or a teleport, the Guide's step list
  starts with a gold row: "Hearth to Auberdine", below it "saves 3 min" or "Hearthstone ready in 4:12"
  (`C.guideCast`, from `Nav.travel.CurrentLeg`). Before, the only sign was a map without a route.
- alpha.417: opening Home docks the minimap with its square look at once (`selectPage` does both
  `syncMinimapDock` passes). Since alpha.361 it's undocked on every other tab, as the maps ask it
  whether you're indoors (`C.peekMinimap`), so each return to Home showed the change.
  The user confirmed it on the Thor on 2026-12-31, also when combat forces Home.
- alpha.416: Settings > Cooldowns has "On cooldown": in the row only while you wait for it
  (`cdRunning` in Cards.lua). In combat from `isActive` and `isOnGCD` of `C_Spell.GetSpellCooldown`
  (never secret by the API docs), and your own casts during a global cooldown. The user confirmed
  it in a fight on the Thor on 2026-12-31.
- alpha.415: the map round an indoor floor plan or an underground city is no longer darkened
  (`caveDim` is gone); the plan is drawn solid on top as before.
- alpha.414: the Objective view fits you and the one area Polestar leads to (the region drawn
  round the goal), not the goal's other areas nearby.
- alpha.413: the Objective view holds all of the area drawn round the goal, alternative
  places in it too ("A Baying of Gnolls" in Redridge was cut off).
- alpha.412: maps show the terrain unless a whole zone is in view (`terrain` in WorldCanvas.lua);
  zooming in never goes back to the painted map (it flipped at borders on a flight). Up to
  150 tiles in view (was 64): watch the frame rate on the Thor.
- alpha.411: faded, the map draws the terrain alone, without the painted zone and continent below it
  (`canvas.single`): its names shone through ("SENTINEL HILL"). `SetIsFrameBuffer` doesn't fade
  a frame as one picture here, and is gone again.
- alpha.410: only the map's picture is faded as one, the text beside it (`m:fade`): coordinates
  and ETA blinked at every change of either (taken to be `SetIsFrameBuffer` with text in it).
- alpha.409: how solid that map is, out of combat and in it (`C.desktopMapSolid`; 0 hides it,
  solid while the mouse is over it; faded as one picture with `SetIsFrameBuffer`, unseen in game).
- alpha.408: the desktop layout has the guide's map as a piece (`C.newGuideMap` in Guide.lua:
  the Guide page's own `worldMap` on a canvas of its own; coordinates, ETA, buttons while the
  mouse is over it; hidden in dungeons). No step list there: the user has Polestar's window.
- alpha.407: with the goal on another continent, Guide's Objective view stays on yours and
  shows you and where you leave it (`C.routeCrossing`: dock, tower, portal), not the goal.
- alpha.406: a form's version of a spell in the cooldown row counts too when its own cooldown
  is under 20 s (Feral Charge: bear 15 s, cat 30 s), so the picture follows the form.
- alpha.405: the attack button and the swing timer show claws in bear and cat form
  (`C.meleeIcon`, the icons of the game's SpellShapeshiftForm table), not the weapon.
- alpha.404: a spell with a version per form (Feral Charge, Feral Charge (Cat)) is one icon
  and one line in the cooldown row and its settings, with the picture for your form (`cdFamily`).
- alpha.403: Settings > Cooldowns: every spell of yours with a cooldown of 20 s or more
  (`C.cooldownChoices`, pads first, then the spellbook) and when it shows in the row: always,
  in combat, out of combat, never (`db.cdWhen` by name, per character; without a choice:
  always if on a pad, else never).
- alpha.402: the cooldown row keeps the spells of every form (Feral Charge went away on
  leaving bear); a macro for a spell with a rank shows that spell's picture.
- alpha.401: Guide's Objective view fits you and the objective's area (`spotArea`): the
  place the arrow leads to and those near it (200 yards apart, 1200 across), also when
  Polestar has only exact points; it was one camp, or one point.
- alpha.400: no Lua error from the rez radar on a character without a rez spell (`spellIcon(false)`;
  it also stopped the dispel, quest and food radars there).
- alpha.399: the cooldown row keeps its spells whatever you target (it followed the
  friendly / hostile bind sets, so a running cooldown went away with the target).
- alpha.398: the desktop's cast bar shows the swing timers too, as on Home (`buildSwing`,
  `castRow` in Home.lua, shared): in its place while you fight and don't cast, a thin strip
  under a cast. The game's own are hidden then (Pieces > Swing timers).
- alpha.397, the desktop layout: an XP bar along the lower edge of the screen (`C.xpBar`,
  shared with Home; the game's XP and reputation bars are hidden with it, unless
  "The game's XP" is unlit, and stay at the highest level); how solid buttons with
  nothing on them are (`C.desktopEmpty`, 30 %, also party places with nobody); the L3 - R3
  row as big as the other buttons.
- alpha.396: "Three groups" for the loose pads (`/thorcompanion desktop three`): LT / LB,
  plain, RT / RB, where the plain ones give their place to LT+RT / LB+RB while held.
- alpha.395: tooltips on the loose pads (`syncTip`, `tipOf` in PadView.lua): the game's
  own for the spell, item or party member the button has now, and its keys. Hovering
  only: clicks go through to the game, empty places don't take the mouse.
- alpha.394: the hidden controller bar no longer answers the mouse (tooltips and
  clicks on buttons you can't see; `syncBarMouse` in Hide.lua), on the Thor too.
- alpha.393: portraits on the pads have a texture of their own and are painted only
  when the unit or its looks changed (`portrait` in PadView.lua). WoW crashed on the PC
  (ACCESS_VIOLATION on a background thread) as LB showed them; that this was the cause is
  a guess, the report names no job.
- alpha.392: the loose pads show one set, four groups (LT / LB, plain, RT / RB, LT+RT /
  LB+RB: a bumper's set takes the trigger's place while held) or all seven
  (`C.newPadView(dock,row,true,group)`, `C.setDesktopPads`, `/thorcompanion desktop four`).
  The Main screen tab shows only what counts there; a page in the game's Options > AddOns.
- alpha.391: the desktop layout (Desktop.lua, `/thorcompanion desktop on`, Settings >
  Main screen > Layout), only in window mode: pads (`C.newPadView(..,true)`: no cards,
  nothing secure), cast bar (`C.castBar`, shared with Home), procs, cooldowns and toasts
  stand loose; the game's controller bar and cast bar are hidden, the rest of its UI is
  left alone. Moved and sized while the game's Edit Mode is open (`EventRegistry`
  `EditMode.Enter` / `.Exit`), with our own handles, kept in
  `ThorCompanionAccountDB.desktop`. The window opens with `/thorcompanion`.
- alpha.390: before that view, the whole trip for 3 seconds (`C.routeOverview`): once
  per flight, again on a tap on Objective. Also when the goal is on another continent.
- alpha.389: with a flight on the way, Guide's Objective view shows you and the
  flight master (`C.routeBoard`) until you're in the air, then the flight.
- alpha.388: the maps swap between indoors and outdoors faster (`canvas:inside`):
  the hidden minimap is asked at once when something changed and each second
  while you walk on a floor plan (was every 5 s), and the swap is drawn straight
  away (`canvas:live`), not at the next refresh.
- alpha.387: grey on the Target and Nearby cards starts where the game's
  nameplates start it (`C_QuestLog.GetTrivialRange`): a level 14 at 20 is green.
- alpha.386: skill toasts say "Skill up: Wands 97 / 110" (`skillToast`; the cap of
  weapon skills from the skill list, `C.skillCap`), with a picture per weapon.
- alpha.385: in flight, Guide's map draws the way flown (`flightWay`, `hops`:
  Polestar's `CharState().flightNow` and `FlightTracks`, at run time) instead of
  its leftover walk, and the ETA places say "Flight 0:28" (`Maps.GetFlight`; "~" for
  an estimate). Planned flights are drawn along their curves too.
- alpha.384: close up, cities show the minimap terrain and floor plan instead of
  Blizzard's parchment city map (`canvas:draw`; Zoom detail Off keeps the old).
- alpha.383: that view stays clear of the buttons on the map (`canvas.pads`,
  `canvas:frameBox`); the route joins your arrow up to 80 yards off it.
- alpha.382: the Objective view (and Death) keeps the whole way ahead in view
  (`C.routeBox`); the route has its own lines, drawn ten times a second from
  where you are, without the part behind you (`routeOf`, `drawRoute`).
- alpha.382: "ETA 1:20" to the current objective on Home's minimap (lower left)
  and Guide's step line (`C.guideEta`): what Polestar's arrow says, else from
  its `Nav.Sample` and `Nav.travel.Remaining`, in flight too.
- alpha.381: those toasts a quarter bigger (`MAIN_SCALE` in Core.lua).
- alpha.380: toasts show low in the middle of the main screen, under the procs
  and cooldowns (`C.toastsOnMain`, `db.toastPlace="second"` for the dashboard;
  Settings > Toasts > Screen). On the dashboard while Professions is open. The
  gear upgrade question stays on the dashboard, since it's tapped.
- alpha.379: the rez and dispel radars show when they can be used
  (`C.radar.ready(name)`): the spell's picture at the right end of Home's health
  bar, a toast (kinds `rez`, `dispel`), and the pad glows, grey with nobody to
  act on. In combat nobody can be picked ahead, so those go; your own removable
  debuff still gets an edge round the health bar, drawn by an aura container
  (`C.healthDispel`, `HARMFUL|RAID` like the party rows).
  Also: level colours on the Target and Nearby cards by the mob bands (yellow
  within 2, was the quest function's 4 below; friendly targets gold).
- alpha.378: Junk has two steps: once (`"once"`, silver coin, ours only, gone when
  the last one leaves the bags) and always (`true`, gold coin, shared with
  Polestar).
- alpha.377: Junk mark in Bags beside Keep (`db.junkItems`, by item id and
  suffix), sold when a vendor opens (Settings > Sell junk: by hand, marked,
  marked + grey). `UseContainerItem` uses the item without a vendor, so
  `vendorUp()` is checked before each one. Keep and Junk are shared with
  Polestar's marks (`Polestar.QoL.Marks`), which sells greys and its own junk;
  what it's selling itself (`QoL.Vendor.JunkAt`) is left to it.
- alpha.376: quest timers (`C_QuestLog.GetQuestTimers`, Quests.lua): time left
  on Home and Guide (the soonest) and on the quest's row in Quests; toasts at 5
  and 1 minute. The game's own `QuestTimerFrame` is a child of the quest
  tracker, so hiding the tracker hides it.
- alpha.375: guide lines with an apostrophe ("Collect Bingles' Wrench") find
  their own quest count (were showing all four: 0/1 0/1 0/1 0/1).
- alpha.374: more toasts (end of Inventory.lua): quest count on a looted quest
  item, level, reputation, mail, rested used up, worn gear, friends online.
  Settings > Toasts switches each kind (`C.TOASTS`, `C.toastOn(kind)`,
  `db.toasts`; worn gear and friends start off) and shows examples. It replaces
  "Loot alerts" (`db.lootAlerts` is still read until a switch is used).
- alpha.373: Create right after `/reload`. Logged on the Thor: the game opens a
  profession within the tap, its list comes 0.06 s later, and `CraftRecipe`
  outside a tap is `ADDON_ACTION_BLOCKED`. So `prof:act` crafts the saved recipe
  in the opening tap (seen working). `ThorCompanionAccountDB.craftLog` tells (written on `/reload`).
- alpha.372: when combat forces Home, the docked minimap gets its square look
  straight away (docking takes two `syncMinimapDock` passes; the second runs in
  `PLAYER_REGEN_DISABLED` too, before the lockdown).
- alpha.371: Polestar's pins for the coming guide steps (`nav.upcoming`) show
  their step number on a coloured disc (`paintNumber` in Guide.lua).
- alpha.370: map pins without a picture are round dots in their own colour (were
  the minimap ping's art, a black square with four arrows).
- alpha.369: money in the colours of its coins everywhere, one `C.money`
  (Core.lua) for all pages.
- alpha.368: Polestar's logo button on Guide only; the window's gold line along
  the top only; scroll markers follow the theme.
- alpha.367: a third theme, Celestial (`db.theme="night"`, `nightPaint`,
  `nightTone`): our own drawing of the look of Polestar's theme; only its star
  picture is used, by path from the installed Polestar.
- alpha.366: the Warcraft theme's panels are brown on every page: `C.fill`
  turns the dark blue greys into browns (`warmTone`), other colours stay. The
  title bar and window edges are hidden on Home.
- alpha.365: the Warcraft theme's buttons wear the game's own art (`C.dress`
  in Core.lua, atlases by name: red for actions, dark for tabs, choices and
  keys, gold-edged when chosen). A page's plain `SetColorTexture` on a dressed
  background is read for its meaning; use role "choice" / "active" for toggles.
  Without the atlases it falls back to the flat colours.
- alpha.364: Create at the first tap. `OpenTradeSkill` and `CraftRecipe` seem
  to work only inside a tap (from a timer or an event nothing happens), so the
  Professions button opens the profession itself (`C.openProfession`).
- alpha.363, styling: tabs sized by their names with a line on the open one,
  button text by button height (`C.button`), a press colour, `danger` for
  Destroy, clearer map buttons, quiet frames on plain items, bright class
  colours toned down on the health bar.
- alpha.362: the Guide's indoor map in tunnels you can ride through
  (`canvas:inside`: the minimap's own indoor zoom, since `IsIndoors` is false
  there; the hidden minimap is shown for a moment to read it, which is the
  unproven part: `/thorcompanion indoor` logs what it sees); skill-ups in the
  toasts. (Pads that look pressed and the Bag slots page: seen working.)
- Smart attack on a warrior or rogue: ranged when out of melee range, with
  the icon and name switching to match.
- The controller UI's swing circle gone from the main screen.
- Find, Training, Guides, Talk, Loot, Flights, Rolls, Chat, Group card,
  Professions, and the dungeon view and Dungeon card in a run.
- The Auction House page (alpha.160): search, buy an item (two taps),
  buy an amount of a commodity (the house quotes, then Pay), Sell from
  your bags (undercut price, deposit, Post / Confirm), Yours with Cancel.
  Whole-silver prices and the 12/24/48 h durations are guesses.
- The big test batch (alpha.173-192), on the CachyOS desktop in window mode:
  guide list scrolling; swim / fly up with A and LB+A in water; talents
  (trait tree, per-rank text, Learn / Apply / Undo); target card on a friend
  (green bar, your buffs without tracking / forms), target of target and
  threat; party rows' HoT orbs and buffs (slots sized in alpha.182); the
  Cooldowns card one icon a spell; procs and pad cooldowns on the main
  screen; gear swap details and compare; Find Herbs / Minerals on
  Professions; the Chat tab; Friends; the Death page; tap the pads to
  cast (alpha.193, crosses fixed in combat while on); hold LB and tap a party row to dispel anything (both dispels in turn), RB and tap
  for the second alone (alpha.194, 196); the Nearby card (alpha.195);
  party members' pets beside their rows (alpha.197).
- Cooldown swipes on the pads in combat (alpha.227, 228). Seen on alpha.226
  (screen recording): Judgement on cooldown shows nothing in combat, also
  after RT is pressed again, and its swipe appears the moment combat ends.
- Spells you can't use now are grey on the pads (alpha.229): Judgement
  without a seal. Before, `readable and v or nil` lost every `false`.
- Destroying by drag (alpha.230): `DeleteCursorItem` is forbidden to addons
  (seen in game), so `C_Item.ConfirmDeleteItem(guid)` opens the game's own
  question; if that is closed too (`ThorCompanionAccountDB.noDeleteBox`), the
  item goes on the cursor to be dropped on the world. Which one works in game
  is not known yet.
- The touch keyboard and the bag gestures (alpha.226), above all destroying
  an item, selling by dropping it, and a tap to equip.
- Settings > Main screen: each toggle hides the game's version. Frames that
  still show can be found with `/thorcompanion frames <text>`.

## Debug commands

`/thorcompanion` followed by `window on|off|auto|reset`, `procs on|off`, `cooldowns on|off`, `tapcast on|off`, `smart`, `targetauras`, `frames <text>`,
`pad windows`, `pad swim` (A's binding and jump state for 30 s), `bagcheck`, `indoor`, `hide <group> on|off`, `card <left|right|center>
<id|none>`. Most write to the log in SavedVariables, so `/reload` before
copying the file off the Thor.
