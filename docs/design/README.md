# Design

Mock-ups of how CityLimits should look, kept beside the code so the intent behind the interface is on record.

## The look

Tony Bark picked the look from four drawn side by side: a mix of the later SimCity games rather than a copy of any one.

- **Windows, the tools, and the bar** are slate blue with navy text. The button that carries a window on is filled with the accent, a deep blue.
- **The news strip** is black, so the colours of its lines stand out.
- **What stands out** is what matters. A window's one big figure is 20 pixels and bold, headings and values are 14 and bold, labels and running text are 14 and medium, and notes are 12. The accent is only on what can be clicked or is chosen, and red is only a problem or money going out. A window's facts sit on pale panels, and the slate is its frame. A window keeps its size from one tab or one thing it says to the next, with its buttons at the same place, and only grows for words longer than the game's own, such as a mod's.
- **The font** is Figtree, in medium and bold, at 12, 14, 16, and 20 pixels, with two characters of CityLimits' own: a bust for players and a robot for agents, beside their names. After changing `player.svg` or `agent.svg` in `icons/`, run `uv run docs/design/icons/add_to_font.py` to draw them into both.
- **The town's sign**, on the main menu and in Milestones, is in Overpass Bold, which was drawn after the lettering on highway signs. It's by Delve Fonts, under the SIL Open Font License.

It's kept in `src/citylimits-client/Sources/CityLimits/Resources/Interface/appearance.xml`, which every window reads: change a colour or a style there and it changes everywhere. The colours of what isn't a window, such as the map and the news, are in `Rendering/Palette.swift`.

## The loading screen, the main menu, and the game

`citylimits.figcraft` shows the game's three stages in order, as frames linked like a prototype: **Loading**, then the **Start Menu**, then the **Game**. It shows where things go; sizes come from the game and its art. The first two have since been redrawn, as [the main menu](#the-main-menu) says.

- **Loading:** a strip of text scrolling along the bottom, as the news ticker does. Clicking moves on.
- **Start Menu**, now the main menu: New Game, Load Game, and the rest, and the version in the bottom right.
- **Game:** the city, with the bar along the bottom and a news strip under it. The bar has its controls and figures as [The bar](#the-bar) lists them. The tools stand on its edge. The frame rate is in red at the top right, over everything, as an aid for debugging.

### The main menu

The game's name is on a road sign on the left, the one Milestones has, with the options between its posts, and the tower from `icon.svg` stands on the right, the one thing in full colour. Behind it and in front of it, a skyline scrolls by in three rows of plain shapes, darker and faster the nearer they are, with a light on here and there. The option under the pointer is the yellow of the lit windows.

The loading screen is the same skyline without the tower, and its phrases run along the nearest rooftops, which keep a strip clear of windows for them.

The menu comes in from the right behind one of those phrases, the title and options first and then the tower, with the skyline going by faster while it does. That phrase (`tow` in `_32_loading.cst`) is in among the others, with two more after it, and nothing points it out: it's a joke for whoever catches it. It isn't in the set the others are picked from, so it never goes by without the menu behind it. A key or a click while loading starts the tow early, and another puts the menu in its place.

FNN's helicopter flies past now and then: in from above on the right, across the front of the tower, and away into the sky short of the title. Tony Bark drew it (`fnn-helicopter.png`, from `fnn-helicopter.anicraft`, an AniCraft project), and `fnn-helicopter.svg` is that redrawn in the icon's colours for the game, without the rotors' blades, which `Shell/NewsHelicopter.swift` turns.

The rows are laid out for a window 800 pixels high and scale with it. `Shell/Skyline.swift` picks the buildings from a seed, so it's the same city every time. **Moving skyline** in the settings holds it still, and the menu then appears in its place rather than being towed. **Skip intro** brings the menu up as soon as the game has loaded.

### Solar panels

Tony Bark drew the panel (`citylimits-solar.png`, from `citylimits-solar.pxo`, a Pixelorama project). The one in the game, `solar-panels/art/solar-panel.png` in the [base game's folders](../../src/citylimits-content/Sources/CityLimitsContent/Resources/Common/README.md), is that redrawn at 32 by 32 pixels, in the tile sheet's colours and on its bare ground, so it sits among the other buildings. It keeps the lean, the white frame, and the box behind with its lamp, and stands on legs, tilted a little to face the sun.

### TPaw's warehouse

Tony Bark drew the warehouse (`tpaw-warehouse.png`, from `tpaw-warehouse.pxo`, a Pixelorama project) at 48 by 48 pixels, over the shadow from [the building templates](../modding/templates/buildings). TPaw's name is on the roof, trucks wait at the docks, and a fence runs around the yard. The one in the game is a refinement of it, in the map's own colours, with a row of skylights, the trucks out in a paved yard, a thinner fence, and bare ground.

### The tools

The tools stand across the bar's top edge, and the map shows, and can be clicked, between them. There are five: Query, the bulldozer, Lines, Zones, and Buildings. Lines, for roads, rail, and power lines, and Zones open their tools in a row above the button. Buildings opens the building shelf.

Pointing at a button says what it is, in the black on yellow Query uses for a tile (`Play/HoverText.swift`), and names the tool held from it, with its price.

At the right end are the four that aren't tools: the camera, Meet, for the advisors, the data views, and the budget. The camera opens a row of its own, to take a photo or open the album. Meet isn't there in a city that's only visited or edited, and the camera isn't in the scenario editor. The settings are in the menu Escape opens.

At the left end is what's beyond the city: Neighbours' button, in every kind of game, then the one for Milestones, when there's something to earn, and the one for the host's window, while hosting a region. Each opens its own and puts it away.

Mods can add zone types, which go under the game's own zones, eight to a line. When there are too many for the screen, the lines get longer, and then the buttons smaller, so nothing has to scroll.

**The building shelf** has everything that's placed whole, the game's own and what mods bring, over the bar (`Play/BuildingShelf.swift`, laid out by `Play/ShelfLayout.swift`). It's one row tall however much is on it, so the smallest window keeps most of its map, and it's as wide as its buildings need, up to the room there is. What doesn't fit scrolls into view a row at a time, with the wheel or the bar at its right.

A tab for each kind runs along the top: All, Power, Safety, one for each public service, Leisure, Ports, Landmarks for rewards that are part of no service, and Other. A tab with nothing under it isn't there, and when there are too many, an arrow at either end brings in the rest. Pointing at a service's tab says how many residents it reaches.

A building has a card with its picture and price, and pointing at it gives its name and what it costs or earns a year. One with no drawing of its own looks like what it stands in for, with its first letter in the corner. One that's locked keeps its place, greyed with a padlock, and says what it needs.

The shelf stays open while buildings are placed, until its button, its ×, or Escape closes it, and opens again at the tab it was left at. Minimized windows wait above it.

The buttons are round, each with a plain icon in one colour, which the game tints: navy, or white on the accent while a group is open or a tool is held. A group is ringed while one of its tools is held and it's closed. The icons' sources are the SVGs in `icons/`, where those of the groups the shelf took the place of, such as `power.svg`, are kept too. After changing one, export it at 96 by 96 pixels to `src/citylimits-client/Sources/CityLimits/Resources/Assets/groups/`:

```sh
rsvg-convert -w 96 -h 96 docs/design/icons/lines.svg -o src/citylimits-client/Sources/CityLimits/Resources/Assets/groups/lines.png
```

### The news ticker and the help window

The second version of `citylimits.figcraft` moves the bar to the bottom and puts a news ticker under it. The ticker is for everything the game has to say, and for headlines from the city's own world. Its colours say what a line is:

- **White:** a headline, as filler from the city's world, or news of how the city is doing.
- **Yellow:** the game's notices, such as saving, autosaving, and warnings, and the city's own messages.
- **Red:** a disaster.
- **Blue, underlined:** an ordinance or a neighbour, which opens its window when clicked, or that neighbour's offer while it has one. The game added this one; it isn't in the mock-up.

The key bindings move from the bottom of the screen into a help window of their own, opened from the green question mark. The mock-up isn't to scale.

### Where the game differs (the second version)

- **The ticker never runs dry:** there is always news scrolling by, and headlines fill the gaps between notices. It stays where it is, under the bar, and never moves.
- **A disaster interrupts the news.** While anything burns or floods, or a monster or a tornado is about, its red lines go round alone. The other news waits, and picks up where it was cut off once the disaster is over. Only the game's own notices, such as why the city can't be saved, still come through.
- **Build hints** (what a stroke costs, why it can't be built, and what it came to) show beside the pointer, in black on yellow, rather than on the ticker, so they come at once.
- **The tile readout** is the Query tool's hint beside the pointer, rather than a panel above the bar.
- **The ticker stands still while the city is paused.**
- **The help window** moves like the budget and demand panels, keeps the city running, and F1 opens it too.
- **The loading screen's phrases** scroll by one after another, in the manner of a loading screen, starting with "Reticulating splines".

### Where the game differs

- **The loading screen loads the game**, and shows for at least 2.5 seconds, since it's often done in under one. A key or a click skips what's left once it's loaded. Files are read in the background and images handed over a few a frame, so the skyline keeps moving.
- **Quit** joins the main menu, and **Load Game** is dimmed until cities can be saved.
- **New Game** opens a panel for the city's name and a seed, which the mock-up doesn't show.
- **The play and pause button** is blue, as the mock-up has it, in both states, so it doubles as a sign the city is running.

### The map's edges

The city beyond each edge has its name there while that edge is in sight. An arrow on the edge shows where a road, rail, or power line leaves the map: yellow, or grey where it stops at the border of a region's city with nothing to meet it. They're in every city, not only a region's.

### The bar

It's laid out for the smallest window, 800 wide, and its figures widen with the window. Demand stays beside the tools, and is as tall as the bar and a little more. Left to right:

- a pause and play button
- the date, as a month and a year (`MM/YYYY`), since the calendar counts quarters of a month and not days
- three speed buttons that double as a meter: one lit is Normal, two Fast, three Super fast
- a face for the [mayor rating](../archive/roadmap-0.9.md#09-the-advisors-and-the-petitioners), whose mouth changes as well as its colour. Pointing at it gives the rating, and a click opens the city panel
- the city's name, which opens the city panel: an overview, the ordinances, and a challenge's goals, on tabs in one size of window
- the funds, and what the year comes to if nothing changes, green for a gain and red for a loss; they open the budget, as its button at the right end does
- a residential, commercial, and industrial demand meter, with a letter under each bar, in the zones' own colours, whose bars rise above or fall below a middle line; it opens the demand chart
- the population
- a green question mark, which opens Help

Its first mock-up, as a strip along the top, is in [the archive](../archive/design/README.md).

### The data views

The simulation's maps, such as crime and land value, are in a window of their own, opened by a round button at the right end of the strip. It shows the whole city, with what's on the screen outlined, and a press or a drag on it moves the view there. It takes the place of the mock-up's overview, so nothing is over the top of the city. There was a mini map as well until 1.1.

The data views' colours run from low to high with no figures, since the simulation's scores have no unit. They go from dark to bright, so they can be read without telling the hues apart. A mod's public service has a button after the game's own, and its map leaves out where the service doesn't reach. While a building is held, the city itself is outlined as far as its service would go, a station's too, and tinted where that's new. One that provides none is outlined where it would change pollution, crime, or land value, the first of those it does, in red where that's harm, and the pointer names them all. Power is pale blue where there is some and red where there's none.

### Milestones

What a city can earn is on the town's sign, in a drawer that slides in from the left (`Windows/MilestonesDrawer.swift`), while the city goes on beside it. The sign, its posts, and the road stay put, and the plates scroll. What's on the way is a dark plate with a dashed edge and a bar, and what's earned is a white one with a button to build it. One plate is open at a time, and says the rest.

When growth earns something, the drawer comes in by itself: the population turns over, the new plate drops in at the top, and a car drives past. It only comes in when the player's hands are free, and it never comes in over the tools: they share that part of a small screen, so opening either puts the other away. With Sliding menus off in the settings, it's there at once and nothing on it moves.

### Neighbours

The first button at the left end of the strip slides in the city among its neighbours, in a drawer (`Windows/NeighboursDrawer.swift`), while the city goes on beside it. It's in the same place as Milestones, so opening either puts the other away, and so do the tools. The town's sign waits while it's open.

The map has the city in the middle, and each neighbour a third of the map across. The land past the border is made up to suit the city's own. Each made-up neighbour has a town on it that grows with its people, and the city's roads, rail, and power lines run on to it. It's all only for show.

The neighbour chosen is outlined, with its people, what joins it to the city, and any deal below: what's bought or sold, what it comes to in a year, and when it ends. One that has made an offer says so on the map, in place of its people, and one with a deal has a bolt beside its name.

Discuss a Deal opens a window with the neighbour's mayor (`Windows/DiscussWindow.swift`), whoever starts it: what they say, whether to buy or sell, a slider for how much, what it comes to, and what the advisor for power makes of it. An offer opens on its own terms, and moving anything asks for others. When there's no deal to be had, the mayor says why, and Make Deal is grey. A line has to be joined to a power plant, not only reach the edge of the map. Each town's mayor has a greeting of their own, and some have words for a deal that was broken. Without a name or a portrait, which a mod can give one, they're `Mayor of` their town, and a silhouette, as all the game's are for now. With no deal, Neighbours shows what the town pays and charges, to compare them by. A region's real city has contracts instead, in a window of their own.

In a region, the other cities are on it as they stand, inside an outline of the region's own land: one beside each inner side, and one past the corner. A bright border marks a mayor who's in the region now. The buttons below go to the city chosen, found one where there's none, and open the chat.

A player with no city on the screen, such as a new mayor or a spectator, has the region's four quarters in a window of the same size, with the same ways to its cities, and one out of the region.

### Windows

A window opens in the middle of the room above the tools. It can be dragged partly off the screen, and stays there, but its title bar can't go behind the bar. It's brought back whole when it's opened again or the game's window changes size. Minimized windows wait at the bottom right, above the tools. Every window fits at 800 by 600, the smallest the game's window goes.

## Credits

The look mixes SimCity 4's slate panels, SimCity 3000's black news strip, and the navy of SimCity (2013). Figtree is by Erik Kennedy, under the SIL Open Font License. The loading and news concepts draw on SimCity 3000. The loading screen phrases draw on The Sims. The streamlined top bar follows the direction of Cities: Skylines, and the round buttons SimCity (2013).
