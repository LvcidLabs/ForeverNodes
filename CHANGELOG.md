## 1.5.10

**New**

- "Close the panel with the map" (Settings > Interface > Panel, off by default). With it on, closing the world map also closes the panel, so the map next opens on your quests, or on just the map if you keep the quest log closed. Thanks to dd33b for the idea.

**Changes**

- New herb and vein spots are saved more precisely.

**Fixes**

- Pressing L with the panel open switches to the quest log without the whole map reloading.
- Looting a creature right after starting to mine or pick a herb no longer adds the creature to your list as a new node. Fake herbs and veins already added this way are removed the next time you log in. Thanks to liljahyskaris for the report.

**Known issue**

- With OpenMap, the world map icons don't show on OpenMap's map while you're in combat (it switches to its own view then). They're back as soon as the fight ends. A fix is on the way.

## 1.5.9

**New**

- The Settings page works with a controller (Gamepad UI). The D-pad moves through every control: A ticks boxes, presses buttons and opens sections, and on a list of choices A steps to the next one. For a slider or number box, A takes it, left and right change it, and A again is done.

**Changes**

- The minimap button's right-click menu and the dropdowns in Settings are Forever Nodes' own menus now. They look and work like the game's.
- Color swatches open Forever Nodes' own color picker, laid out like the game's, with a dark look for EllesmereUI and the Dark theme.

**Fixes**

- With the Gamepad UI, the "AddOn 'ForeverNodes' tried to call the protected function" popup no longer comes up after leaving the world map. It came from the game's own menus and color picker being opened from Forever Nodes. Thanks to crisoliv and alziIIa for the error logs.
- With Nearby set to Difficulty colors, the nearby circle no longer throws a Lua error. Thanks to UnicornVibing for the fix.

**Known issue**

- With OpenMap, the world map icons don't show on OpenMap's map while you're in combat (it switches to its own view then). They're back as soon as the fight ends. A fix is on the way.

## 1.5.8

**New**

- Gamepad UI support. With the game's Gamepad UI on, the panel opens beside the world map and works with a controller:
  - RT opens and closes the panel while the map is open, LT closes it. The Forever Nodes button sits just outside the map's top right corner, with RT's picture beside it (and beside the panel's close button while it's open).
  - D-pad right from a quest moves into the panel (or onto the Forever Nodes button while it's closed, where A opens it). The D-pad moves around the panel (hold it to keep moving), A selects, and D-pad left from the start of a row goes back to the quest log. It returns to where you left off.
  - X sorts, Y opens or closes the trainers, LB and RB switch tabs and the right stick scrolls the list, each with its button's picture on what it works. The Settings page is coming to the controller soon.
  - The quest log and its button prompts dim while you're in the panel, and the hovered quest's tooltip moves beside the panel instead of over it.
- A key binding to open or close the panel: Key Bindings, AddOns, Forever Nodes.

**Changes**

- World map icons are drawn on their own layer. Zooming the map and opening or closing the quest log are much faster in zones with lots of nodes. The icons look the same.

**Fixes**

- With the Gamepad UI, the game no longer blames Forever Nodes for blocked actions after using the world map (an "AddOn tried to call the protected function" popup naming Forever Nodes).
- OpenMap's Forever Nodes button lights up again when the panel comes back after the quest log was shown.

**Known issue**

- With OpenMap, the world map icons don't show on OpenMap's map while you're in combat (it switches to its own view then). They're back as soon as the fight ends. A fix is on the way.

## 1.5.7

**New**

- Stonescale Eel Swarm is in the Fishing list, with spots along the Stranglethorn, Feralas, Tanaris and Azshara coasts and in Riverglades. Characters that track fishing pools get it ticked.

**Changes**

- More fishing pool spots: Greater Sagefish School in Alterac Mountains and Riverglades, Oily Blackmouth School and Floating Wreckage in Desolace, and Floating Wreckage in Alterac Mountains.
- Five more Copper Vein spots on Zephras Isle.
- Picking Circle or Dot in the style picker (/fn style) now only changes the marker's shape and keeps your colors. Its previews show each node type's own color.
- The default nearby marker is now a thin circle in each node type's own color, with no borders. If yours was still on the old default Circle, it switches to the new one; a marker you changed, or one on Dot or a custom mix, stays as it is. World map dots stay on profession colors.
- Iron Deposit's default node color is a little lighter.

**Fixes**

- The Mining tab's background picture no longer shows up blank for a moment when switching to it.
- Gathering in combat no longer records a made-up node type named after whatever tooltip was last shown, and one already recorded that way is removed.
- Fishing pools are recorded under their real names when another addon lists them by its own label (like Forever Fishing's "Floating Debris & Wreckage"). Spots already recorded under such a label move to the right pool.

## 1.5.6

**Fixes**

- The node list's background picture no longer stretches when the panel is tall (a tall map): it keeps its shape, with more of its plain paper above the illustration.

## 1.5.5

**Changes**

- Fish pools are listed schools first (Firefin, Oily Blackmouth, Sagefish, Greater Sagefish), then the floating pools: in the Fishing list, and in Node Colors with the schools on the left and the floating pools on the right.

## 1.5.4

**New**

- Color by node type: dots and the nearby marker can take each node's own color (copper orange, tin silver and so on), with every herb, ore and fish pool's color changeable in a Node Colors list. Thanks to a CurseForge commenter for the idea.
- The nearby marker can also be colored by Difficulty, and world map dots by a Custom color of their own.
- The color picker has a Default button that puts a color back to its default.

**Changes**

- Settings revamp: four sections instead of six.
  - Look & Feel has World Map, Minimap and Nearby tabs.
  - Behavior Tweaks holds the showing rules, the nearby range, the panel list options and discovery.
  - Tooltips and Interface (formerly Advanced) follow the same clean layout.
- The open settings section's header (and Look & Feel's tabs and preview) stays at the top while you scroll it.
- Dynamic mode's zoomed-out dots follow the chosen dot colors instead of always using the profession color.
- Long node names show in full when hovered.
- The login message has a short "New" line after an update.

**Fixes**

- Picking a color for one node and then clicking another no longer changes the first one.

## 1.5.3

**New**

- OpenMap tray button: star Forever Nodes in OpenMap's menu to put it on the map's button tray. Left click opens or closes the panel, right click turns the world map icons on or off, and it has a gold edge while the panel is open. While it's on the tray, the Forever Nodes map button steps aside. The right click needs OpenMap v0.8.14 or newer.
- Added Greater Sagefish School, with spots on the lake in Alterac Mountains. If you recorded it yourself before, those spots join the bundled ones.
- `/fn version` shows the version line again.

**Changes**

- Forever Nodes chat messages now start with the addon's logo, and the login line has new colors.
- Fishing's Artisan rank from Nat Pagle now asks for 225 Fishing (and level 35), as the game does.
- New spots: Firefin Snapper School in Desolace, Peacebloom in Durotar and Sagefish School in Silverpine Forest.

**Fixes**

- Removed a Floating Wreckage spot that is now inside Dalaran.

## 1.5.2

**New**

- Added Marefoil on Mount Hyjal (skill 300). It comes ticked for characters that already track herbs.
- Hovering a trainer that teaches through an item, like the Expert Fishing book, shows that item's tooltip.
- Nat Pagle now shows "Quest" instead of a price, with a quest icon that follows your progress: available, in progress, or ready to hand in.

**Changes**

- Demonsage has many more spots on Mount Hyjal and its own icon.
- A new herb or ore type you record yourself is ticked straight away. If you recorded Demonsage or Marefoil before, those spots join the bundled ones.

**Fixes**

- The Forever Nodes panel no longer covers other addons' windows opened over the world map.
- Dynamic mode now sizes nodes on zones the map library has no size for, instead of hiding them.

## 1.5.1

**Fixes**

- Fixed "ForeverNodes has been blocked from an action only available to the Blizzard UI" in the game's Settings, and the Settings options flickering while hovered (most noticeable on the Social and Nameplates options).
- Clicking a quest in your quest tracker now opens the map straight to the quest log, instead of showing the Forever Nodes panel first.

## 1.5.0

**New**

- World map styles in Settings > Maps & Icons > World map:
  - *Normal:* node icons, as before.
  - *Dot:* small dots, colored by profession or by difficulty for your skill, with an optional dark border.
  - *Dynamic:* dots when zoomed out, growing into icons as you zoom in. Nodes near your cursor grow a little so the ones you point at are easy to read.
- OpenMap support: with OpenMap installed, the world map uses Dynamic mode automatically. Untick "Auto-set Dynamic mode for OpenMap" to pick a style yourself. Your choice with and without OpenMap is remembered separately.
- Added a Nearby Node Style picker. New players get it after the welcome popup, and anyone can open it with `/fn style`. Pick Circle, Dot or a custom mix, each with a preview.

**Changes**

- The nearby node marker now defaults to a circle for new installs. Your current settings are kept.
- The marker previews now show the game's gold node dot underneath, to scale.
- Icon size can now go all the way down to 1.
- The Brown theme is now called Native.
- The nearby node range note now reads ~185-190 yds, which is closer to when nodes really appear.

**Fixes**

- Fixed the welcome popup's arrow not pointing at the map button when it's in the top row of the map.

## 1.4.1

**Changes**

- You can drag the world map button whenever you like now, anywhere left of the quest log, including up in the zone menu row.
  - "Lock the world map button" in Settings > Advanced is now off by default, and just stops it from being dragged.
- Turning the panel off now brings the quest log back if your map normally opens with it, so you can tell which map mode you're in.
- With OpenMap installed, the world map button starts in the map's top right corner instead of hiding behind OpenMap's buttons.
- With OpenMap installed, the tutorial popup now waits until you've picked your OpenMap map style, so the two don't cover each other.

**Fixes**

- Fixed "Interface action failed because of an AddOn" when opening or closing the world map in combat with the panel in use.
- Fixed the same error showing up in combat after closing and reopening the panel, pinning a trainer, or opening the map with `/fn`.
  - A couple of small map setup steps (right-click on map icons, controller navigation in the quest log) now wait until combat ends instead.
- `/fn` in combat opens the floating window, since addons can't open the map mid-fight.
- Fixed the world map button's tooltip disappearing after clicking it.

## 1.4.0

**New**

- Added a quick tutorial that walks you through the panel. It shows once when you open your world map after updating, and `/fn help` brings it back anytime.
- Added a theme switcher. Forever Nodes still matches your UI automatically, but you can pick between the different colorways manually now (Native Brown or EUI Dark) in Settings > Advanced.
- You can now move the world map button anywhere on the map.
  - Untick "Lock the world map button" in Settings > Advanced, drag it where you like, and it locks again when you close the map.
  - Added a Reset position button, and an option to hide the button altogether.

**Changes**

- The panel now remembers whether it was open for each character, instead of across your whole account.
- New characters start with the panel closed and nothing ticked.
- Professions you haven't learned can always be opened, and now have a dimmed look with the same gold highlights as the others.
  - "Allow access to unlearned professions" is now "Allow tracking unlearned professions". It controls whether you can tick their nodes.
- Reorganized the Window settings into a new Advanced section.
  - The docked panel and floating window scales are now shown together, with a Reset scaling button.
- The skill bar no longer hides the level text after you click it, so you can watch big number get bigger. Move the mouse off the bar and back to see "View trainers" or "Hide trainers" again.
- Trainer sections for other continents now start unfolded, so a trainer or book that's far away is never hidden by accident.
- The fishing pole note is clickable now, and links straight to the setting that controls it.
- The login message now tells you more accurately how to open the panel.

**Fixes**

- Fixed "Hide trainers" looking dim when hovered.
- Fixed the "(doesn't affect tooltips)" note being cut off in the docked panel.
