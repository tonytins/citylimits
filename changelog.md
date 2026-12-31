# City Limits Changelog

## 1.1.123

- **The game is called City Limits now**, with a space, wherever you read its name. Your cities, settings, and folders stay where they are.
- **The title screen has a town's road sign**, like the one in Milestones, with the menu between its posts.
- **For modders:** [`sign`](docs/modding/README.md#a-sign-of-your-own) in `mod.xml` hangs an image of yours under the game's sign. [`order`](docs/modding/README.md#how-mods-are-applied), from `MOD1` to `MOD999`, says where your mod comes among the others. Mods that don't say still go by id.

## 1.1.117

- **The stadium, the seaport, and the airport unlock as your city grows**: the stadium at 8,000 people, the seaport at 9,000, and the airport at 12,000. Milestones, on the bar, shows how near you are, and the town's sign comes in when you get there. Each opens before your city needs one to go on growing.
- **What you've built stays yours.** A city that already has one can build more, and a city that already has the people unlocks the rest in its first month.
- **Challenges have nothing locked**, and neither does a region begun before this version, until its host presses Use My Mods.
- **Nobody demands a stadium, a seaport, or an airport on the ticker any more.** When growth is waiting on one, an advisor says so.
- **A mayor the residents like gets a grant.** Keep your rating at 35 or more from one new year to the next, and the city is paid $10 for every 1,000 people. The budget's Income page has a line for it, which says whether the year is on its way to one. A region begun before this version has none, until its host presses Use My Mods.
- **TPaw's warehouse costs 10 points of your rating for as long as it stands.** It used to cost 6, which residents forgot in time. Knock it down and they forgive you, slowly. One that already stands in your city counts from now on.
- **TPaw's warehouse has a new look**, with TPaw's name on the roof and trucks at the docks.
- **Draxon Tigerpaw no longer talks over your residents.** An offer you hadn't answered kept their petitions waiting. Now both come.
- **The bar is a panel in the middle of the screen**, with every button on it, and the map goes on to either side. The news is over the city's name and figures, and beside them are bigger buttons for pause, play, and each speed. The demand meter lies on its side, and the camera is over Help. Point at the year's balance to be told that's what it is.
- **The mini map is gone**, for more of the city itself. The map in Data Views still shows the whole city, and a click or a drag on it moves the view.
- **"Simulation Paused" has the whole ticker while the city is paused**, but for the game's own notices, such as `Autosaved Joffburg`. It comes on behind the news, and the news comes on behind it when you play on. What came up while you were paused waits until then, a fire's headline too.
- **A disaster's headline comes on behind the news** instead of clearing the ticker, so nothing on it jumps.
- **Milo is on the ticker.** He's a lynx with a lot of questions about how your city works, and he takes over from Ishard. Some other stories end differently now that Ishard has gone.
- **For modders:** a deal's [`rating`](docs/modding/tuning.md#deals) lasts as long as its building stands. [`<grant>`](docs/modding/tuning.md#a-grant-for-the-rating) changes the rating a year takes and what it pays. [`<unlock when="always"/>`](docs/modding/tuning.md#unlocks) takes one of the game's locks away. The messages `needStadium`, `needSeaport`, and `needAirport` are gone, so new words for them are ignored. The story `ishard` is now `milo`, and lines a mod added to `ishard` are told as a story of their own.

## 1.0.718

- **Power is only traded over a line that's joined to a power plant.** One tile of line at the edge of the map, joined to nothing, was enough to sell power to a neighbour, or to another city in a region. A deal you already have over a loose line stands, but earns nothing until you join it up. When a loose line is why a neighbour won't deal, its mayor says so.

## 1.0.715

- **Each neighbour deals in its own way.** Some pay more for your power, and some sell theirs for less. Break a deal, and some get over it in two years, while others take ten. Neighbours shows what each pays and charges.
- **Their mayors have something to say**, and it's a hint at what they're like to deal with.
- **For modders:** [`<neighbour>`](docs/modding/tuning.md#neighbours) changes the towns next door, with their prices, and their mayors' names, portraits, and words, or adds towns of your own. A city keeps the neighbours it began with.

## 1.0.710

- **You can start a deal with a neighbour.** Choose one on the Neighbours map, then Discuss a Deal: buy or sell power, pick how much, and see what it comes to in a year and what your advisor makes of it. A neighbour that won't deal says why. You need 2,000 people and a power line to them.
- **You can answer an offer with other terms.** Offers open in the same window, so you can move the slider before you agree.
- **Neighbours ask to renew** in a deal's last year. The new ten years start when the old ones end, and the new terms start at once.
- **Neighbours take turns making offers**, where the one to the north used to go first.
- **A deal is paid for all of its power.** Selling 250 earned what 200 did. Deals you already have stay as they were.
- **You can't agree to sell power you no longer have to spare.** The offer stands until it runs out.
- **For the console and servers**, a new command: `deal east sell 100`. Mods' scripts hear in `on_offer` whether it `renews` a deal.

## 1.0.709

- **A new city to look around**: Gingerbread Village, a young town of 7,220 beside a river, which runs on solar panels. It's in Load Game with Bridgeport.

## 1.0.708

- **Neighbours slides in from the left**, and the city goes on beside it. Choose a neighbour on the map for its people, what joins it to your city, and its deal: what's bought or sold, what it comes to in a year, and when it ends.
- **Your neighbours have towns.** Each is on the map, and grows with its people, and your roads, rail, and power lines run on to it.
- **An offer and a deal are easier to spot on the map.** A neighbour with an offer says so under its name, and one with a deal has a bolt beside it.

## 1.0.707

- **A new [cheat](docs/console.md#cheats)**: `autorenew true` has your deals with the neighbours start again by themselves when their ten years are up.

## 1.0.706

- **Milestones slides in from the left**, and the city goes on beside it. It's the town's sign now, with a plate for each thing you can earn. Click a plate for what it takes and what it costs. It opens from a button beside the Neighbours map's, or from the population, when there's something to earn.
- **When your city grows into something new, the sign comes in by itself**, with the new plate dropping into place, and no longer pauses the game. It waits until you've finished drawing and your tools are closed, and it does the same in a region. Building something, or opening your tools, puts it away.
- **Sliding menus**, in the settings' Display tab, turns the sliding off.
- **Windows open above the tools**, and can't be dragged down behind the bar.

## 1.0.705

- **Tabs and sidebars work from the keyboard.** Tab stops at them before the rest of a window. Left and Right switch tabs, Up and Down switch a sidebar's pages, such as those in Settings, and Home and End go to the first and last.

## 1.0.704

- **Every building is on one shelf.** The tools are down to five buttons: Query, Bulldozer, Lines, Zones, and Buildings. Buildings opens a shelf beside the mini map with a tab for each kind, such as Power and Safety, and it stays open while you build. Mods' buildings are on it with the game's own, under their public service, in place of Civic.
- **Power lines are under Lines**, with the roads and rail.
- **For modders:** a reward that's part of no public service is under Landmarks, and other buildings under Other.

## 1.0.703

- **For modders: scripts hear of what a city earns**, in [`on_unlocked`](docs/modding/scripts.md#what-it-hears), and can read whether something is unlocked, such as `unlocked:college`.
- **For modders: there's a guide to [making a building to earn](docs/modding/tuning.md#making-one-to-earn).** The [education example](docs/modding/examples/education/README.md) has a script that puts its college in the news, and asks for schools that reach half the city, not 60% of it.

## 1.0.702

- **Growing pays.** Your city receives $500 when it first reaches 2,000 people, $1,000 at 10,000, and $2,500 at 50,000. A city you've already grown is paid for what it reaches next.
- **Your advisors tell you why growth has stopped.** When homes, shops, or factories are waiting on a stadium, an airport, or a seaport, Zack Casey or Ciara Bellum says so, and what to do about it.
- **For modders: buildings can be [rewards](docs/modding/tuning.md#unlocks)**, free to place once they're earned, and one to a city. You can change [what growing pays](docs/modding/tuning.md#cash-for-growing), and wait for `needsStadium`, `needsAirport`, or `needsSeaport`.
- **The [education example](docs/modding/examples/education/README.md) has a college to earn.** It takes 10,000 people, and a year of schools that reach most of them. The school and the library are for sale from the start, as they were. If you have the example installed, copy the new one over it.

## 1.0.701

- **See what your city can earn.** A mod's locked building is grey with a padlock, and tells you what it needs and how far along you are. Click the population for Milestones, which has them all.
- **The town's sign goes up** when growth unlocks something, with the city paused behind it. It waits until you've finished drawing, and Build hands you the tool without spending anything. What you earn by doing well is a headline to click, and in a region it's always a headline.
- **A new [cheat](docs/console.md#cheats)**: `unlock`, and the name of a building.
- **For modders: write your own [plate](docs/modding/tuning.md#unlocks)** for the sign, such as `A Year Of Very Little Crime`.

## 1.0.700

- **For modders: buildings can be [earned](docs/modding/tuning.md#unlocks).** Say what a city has to be before it can build one, such as 5,000 people and a year of little crime. It stays unlocked after that. The game's own buildings are as open as they were.

## 1.0.611

- **Zack Casey is your Community Advisor.** He looks after the fire department and the demand for homes and shops, as well as the roads and rail. The police and crime are Ciara Bellum's now, and power is Scott Yates'.
- **Ask an Advisor gets to the point.** You hear from whoever looks after the matter. Next Advisor is only there when someone else has a stake in it, such as Zack Casey when it changes the traffic.
- **Your advisors go back a while.** When one has nothing to report, they may mention something from before your time. They'd rather not explain.
- **For modders: advisors have [departments](docs/modding/tuning.md#departments)**, such as `environment` or `education`. Give yours one, and they have its topics and petitions. Topics can name a department in place of an advisor, and mods that name an advisor still work.
- **For modders: advisors can say things [in passing](docs/modding/tuning.md#what-they-say-in-passing)** too, and an opinion you write for an advisor is always heard.

## 1.0.610

- **Two of your advisors have new names.** Scott Yates looks after the money, and Ciara Bellum plans the city. They're who Kit Welsh and Ciara Diamond were, with the same jobs and portraits.
- **Ciara speaks for herself.** She's drier now, and has seen how these things go. What she recommends hasn't changed.

## 1.0.607

- **Mods can have settings of their own.** Open a mod's card in Settings, under Mods, and press Settings. A change waits for the next city you open, and a region keeps its host's.
- **You can see who's asking.** A mod's question or window can have the portrait and the name of a petitioner or an advisor beside the words.
- **For modders: a script can be in [several files](docs/modding/scripts.md#several-files)**, called in with `require`. How to add [settings](docs/modding/scripts.md#settings) and [say who's speaking](docs/modding/scripts.md#whos-speaking) is in the guide too. A script that uses any of these needs this version.

## 1.0.605

- **Mods can speak up.** One with a script can put its own headlines on the ticker, ask you a question, and have a window of its own with figures and buttons.
- **Meet has them all**, under Appointments, which was Petitions. A mod's questions are listed with the petitions, and wait there until you answer, even after you save and leave. Mods' windows come after them in the same list. None opens by itself.
- **In a region**, you have the windows of the host's mods for your own city, and hear the headlines of the city you're looking at. Questions are for cities you play alone.
- **For modders: [headlines, questions, and windows](docs/modding/scripts.md#headlines)** are in the guide, with an example of each.

## 1.0.604

- **For modders: [scripts can have things going in a city](docs/modding/scripts.md#effects)**, such as a festival that brings shoppers and traffic for three months. One can change what an ordinance can, for a time or until it's lifted, and isn't a cheat.
- **What a mod earns or costs has its own line in the budget**, by the name the mod gives it.
- **Your city keeps them when the mod is gone**, waiting for it to come back. Remove from City lifts them, and so does switching off Scripts.

## 1.0.603

- **For modders: [scripts](docs/modding/scripts.md) see more of the city.** They can read its name and year, its jobs, how many are leaving, each topic of the mayor's rating, any ordinance and its level, how many there are of anything built, and what's on a tile.
- **Scripts hear more of it too:** the city opening, zones and buildings placed, bulldozed, or lost to a disaster, population milestones, and blackouts.
- **What's on that page stays**, so a script goes on working as the game is updated. A script that uses any of these needs this version.

## 1.0.602

- **The game opens even when some of its own files are gone.** It used to stop at launch if a whole folder was missing. Now the main menu says what's missing, and you can still play your cities. If the copy in `common` beside your settings is from the same version, it stands in for them. Without it, a city runs on Micropolis' numbers, with no ordinances, advisors, or news. Whatever your city had of those is kept, and comes back with the files. Scenarios and Online are closed until then.
- **If its text or its windows are missing**, it says so on a plain screen.

## 1.0.600

- **The game is laid out like a mod.** Its zones, plants, ordinances, advisors, news, and the rest are each a folder of XML, art, and words you can read, in `common` beside your settings. Copy one into `Mods` and change it to [make the game your own](docs/modding/README.md#the-base-games-files): the copy stays when the game updates, and has a switch in the settings like any mod. Nothing plays differently.
- **A spec file of your own in `common` isn't read any more.** Put it in a mod instead. The log names any it finds.
- **If the game's own files are damaged**, it says which on the main menu, and opens no city until they're put right.

## 1.0.506

- **Solar panels.** They're with the power tools, $200 and $4 a year each, and one powers 50 tiles with no smoke. Drag to lay a whole farm. Fourteen make as much power as a coal plant for a little less money, on a lot more land.
- **They power whatever touches them**, each other included, and a road or a power line takes it further, as from any plant.
- **For modders:** a building can make [power](docs/modding/tuning.md#buildings), and can be small, 2 by 2 and placed by dragging.
- **Opening a city with solar panels in an earlier version** shows power lines in their place, which make no power. Save it there, and the panels are gone. Regions you already have get panels once you press Use My Mods, and players joining need this version then.

## 1.0.505

- **An example of a script to start from: [Relief Fund](docs/modding/examples/relief-fund/README.md)**, a mod that gives a city short of money $2,500 after a disaster, once a year at most.
- **[Scripts](docs/modding/scripts.md) says more**: how to try one out, and short ones to start from, for offers, petitions, borrowing, and what's done every few months.

## 1.0.504

- **The Mods page is easier to look over.** Each mod is a line with its switch and how it's doing. Click it for who made it, what it adds, and what's wrong with it.
- **Switch all mods off at once, or only their scripts.** Both are at the top of the page, and each mod keeps its own switch for when they're back on.
- **Open Mods Folder** takes you straight to the folder. Mods you add are listed when you come back to the game.
- **Settings that are on or off are checkboxes now**, on every page.
- **For modders:** a mod can't ask for scripts with `requires="scripts"` any more, and one that does is skipped. A `script.lua` beside its `mod.xml` is all it takes.

## 1.0.503

- **Mods' scripts run in regions.** The host runs them, for every city there, and nobody who joins needs anything. When one cheats, everyone reads in the chat which mod did, and where. A region takes the scripts its mods have when it begins; for one you already have, press Use My Mods.
- **Scripts hear what crosses the border**: money from the city next door, and power contracts with it.

## 1.0.502

- **Mods' scripts hear more.** Disasters, petitions, ordinances, neighbours' offers, deals, and loans, and what a script ordered that the city refused, with why.
- **They can cheat.** The developer console's `funds`, `rating`, `disaster`, and `run` are theirs too, with no `testingcheats` first.
- **What a script prints is in the developer console**, with its mod's name.

## 1.0.501

- **Mods can bring a script.** It's a file of Lua, `script.lua`, that hears of each new month and year, reads how the city is doing, and gives it orders, such as a new tax rate. What it remembers is saved with the city. [Scripts](docs/modding/scripts.md) says how to write one.
- **Settings says which mods have a script.** It's on with its mod, in a city played alone. One that goes wrong is stopped and the city goes on: the ticker names it, and Settings, under Mods, says why.

## 1.0.500

- **A city remembers its mods.** When one isn't installed, or is switched off, the ticker names it. What it added is kept until the mod is back, however often you save.
- **Remove from City.** Settings, under Mods, lists the mods missing from the city you're in, with what each left there. Remove from City clears its buildings and forgets the rest, for when the mod isn't coming back.

## 1.0.403

- **See what the game's own buildings would reach too.** Hold a fire or police station, and the map outlines how far it would go, with how many residents that is beside the pointer.
- **See where the smoke would go.** A coal plant, a seaport, or an airport shows where it would pollute, in red, and a stadium where it would raise land value. So do TPaw's warehouse and buildings from mods, for pollution, crime, or land value.

## 1.0.402

- **Services from mods are in the budget.** Each has a line of its own under Police, with a slider for its funding.
- **They're in the data views and Query too.** A service has a map of how well it covers the city, and one of its buildings says how it's funded and how many residents the service reaches.
- **Query's Budget button opens on the page the money is on**: Expenses for what costs, and Income for a building that earns.
- **See what a building would reach before you place it.** While you hold one, the map outlines how far its service would go and tints what's new, and the pointer says how many residents that is.
- **Education is an example mod**, with a school, a library, and a college. It's in the source, in `docs/modding/examples`, to play with or to make a service of your own from.

## 1.0.401

- **Buildings from mods can be bought from the tools.** When a mod puts a building up for sale, there's a Civic button after Safety. Its row shows the buildings as they look on the map, by the service they're part of, such as Education, and how many residents that reaches. Pointing at one gives its price and what it costs a year. With no such mod, the tools are as they were.
- **A mod's building can have its own look.** One with no drawing looks like a hospital, with its first letter on the button.

## 1.0.305

- **The interface can be larger.** Size, on the Display page of the settings, draws the windows, the bar, the tools, the ticker, and the main menu at 100%, 125%, 150%, or 200%. The city stays the size it was, and so do your photos of it.
- **Each size needs a window with room for it**: 1000 by 720 for 125%, 1200 by 864 for 150%, and 1600 by 1152 for 200%. In a smaller one the game uses the largest that fits, and goes back to your choice when there's room.

## 1.0.304

- **The main menu works from the keyboard.** The arrow keys or Tab go from item to item, and Enter or Space opens the one with the ring. Closing a window brings you back to the item you opened it from.

## 1.0.302

- **Enter and Escape press a window's own buttons.** Escape is Cancel, No, or Back, and Enter is the way on, such as Resume or Open. Enter never answers a question that would delete, spend, or agree to something. Once you've used the keyboard, the buttons show their keys.
- **Tab works in the windows beside the map too**, such as Meet, the neighbours map, and the land you're shaping. Escape gives the keys back to the city.
- **Ctrl+Tab goes to a window's next tab or page**, and Shift+Ctrl+Tab to the one before.
- **An advisor's word on a loan is no longer cut off at the bottom.**

## 1.0.301

- **An ordinance's levels open in a list as wide as its words**, past the window's edge if it has to. The arrow keys and Enter pick from it, and Escape closes it.
- **The pages in Settings scroll smoothly**, rather than a row at a time, and Tab brings a setting that's out of view onto the page.

## 1.0.300

- **Windows look sharper.** The tab you're on is filled in, and so are ticked boxes. Sliders and scroll bars are slimmer, and a window's shadow falls below it, with the ones behind faded.
- **Tab moves between the controls of a window that holds the city**, such as the budget or the menu, and Space or Enter presses a button.
- **Lists work with the arrow keys** once you've clicked in one, and the map stays put meanwhile. Click the map to have the arrows move it again; W, A, S, and D always do.

## 1.0.202

- **Mods can give their ordinances levels**, up to five each. [Tuning mods](docs/modding/tuning.md#levels) says how, and bike lanes in the [Bylaws](docs/modding/examples/bylaws/README.md) example have three.
- **A mod that changes an ordinance's money or effects takes its levels away**, unless it gives its own. One that makes Neighbourhood Watch cost more no longer leaves Night patrols cheaper.

## 1.0.201

- **Some ordinances have levels to pick from**, in the city panel's Ordinances tab. Each has its own cost and effects, and can be picked before the ordinance is enacted.
  - Neighbourhood Watch goes from `Volunteers` to `Night patrols` to `Round the clock`, for less crime at a higher cost.
  - Pollution Controls go from `Filters` to `Inspections` to `Strict limits`, for less pollution, but also less demand for industry.
  - Cities that have them on start at the first level, which is what they had before.
- **Changing the level of an ordinance that's on makes the news.**

## 1.0.109

- **People leaving count against your mayor rating**, once more than 5% of residents have gone in a year. Taxing most of a city away used to end in a good rating, as those who stayed had less crime, traffic, and pollution. A challenge that asks for a rating is harder in a shrinking city.

## 1.0.108

- **A developer console**, for trying things out: Ctrl+Shift+C, or Cmd+Shift+C on a Mac, in a city you play or host. Type `help` for its commands and `status` for how the city is. After `testingcheats true`, you can set the funds and the mayor rating, start a disaster, or run the city on for months at once. [Its page](docs/console.md) has them all.
- **Everyone in a region reads in the chat when the host cheats.** Only the host can.

## 1.0.107

- **The bar is redrawn.** Its figures spread out with the window, the tools stand on its edge with the map showing between them, and Help is at its right end.
- **The demand meter is bigger, with an R, C, and I under its bars.**
- **What the year comes to is beside the funds**, such as `+$222 a year`, in red when the city is losing money.
- **A face beside the city's name shows how residents feel about you.** Point at it for your mayor rating, or click it for what's behind it.

## 1.0.106

- **Data views run from dark to bright**, blue for low to pale yellow for high, so they can be read without telling red from green. The power map's colours differ in lightness too.

## 1.0.105

- **Click a disaster's headline to go to it.** The map moves to the monster or the tornado wherever it is by then, to the nearest tile still burning or flooded, or to where the ground shook or something crashed.
- **The budget opens by itself only when things get worse**: the first year that goes badly, then only for a worse reason, from overspending to a missed loan payment to running out of money. Another year as bad is a line on the ticker, which opens the budget.
- **`+` and `-` zoom**, in a city and while shaping land.
- **News you can click holds still under the pointer.**
- **Settings that couldn't be read are kept**, in a copy beside the new file, and the main menu says what it's called.
- **Quitting painted land is `Quit`**, not `Quit Without Saving`, since land can't be saved.

## 1.0.104

- **Help is sorted by topic**, picked in a sidebar: getting started, building, the map and time, the bar, the city, disasters, neighbours, the scenario editor, and every tip. Getting Started is new, for a first city.
- **A tip with the first city you open**, once each time the game starts, and a way to read the others. The city waits while you read. A challenge or a region opens without one.
- **Turn tips off** in the settings, on the Game page: the tip window, the tips on the ticker, or both.

## 1.0.102

- **Ctrl+Z undoes what you built or bulldozed**, and gives the money back, one stroke at a time. Ctrl+Y or Ctrl+Shift+Z does it again. On a Mac it's Cmd. It works until time moves, so pause to plan. A stroke that takes or ends a deal can't be undone, and nothing can in a region.

## 1.0.101

- **Cmd+S and Cmd+O work on a Mac**, to save the city and open another. Cmd+S used to move the map instead. Ctrl still works, and Help shows the Mac's keys on a Mac.

## 1.0.100

- **The news ticker says "Simulation Paused" while the city is paused.** It used to stop. Now the news runs on, so you can still open what's on it, and see notices such as `Autosaved Joffburg` as they come.
- **Autosave counts paused time.** What you build while the city is paused is saved every 15 minutes too.
- **Quitting while you shape land says what you'd lose**, once you've painted on it.
- **The main menu says when settings couldn't be read** and are back to their defaults.

## 0.9.931

- **The news follows your mayor rating.** The ticker has a headline as it climbs to 25, 50, or 75, or falls to the same below zero, and stories of a mayor who's liked, or isn't.
- **The Planning Advisor speaks for your residents.** When your rating is below -25, Ciara Diamond tells you what they mind the most and what to do about it, and when it's above 50, what they like.
- **For modders**: advisors' topics `unpopular` and `popular`, with [placeholders](docs/modding/tuning.md#advisors) for what's behind the rating, and [headline sets](docs/modding/tuning.md#the-news-ticker) for it.

## 0.9.930

- **A challenge can ask for a mayor rating.** It's one of the measures in a scenario's goals. Older versions can't open a challenge that has it.
- **For modders**: petitions, advisors' topics, and the news can wait for a [`mayorRating`](docs/modding/tuning.md#when-residents-ask-for-one).

## 0.9.929

- **Your residents rate you, from -100 to 100.** The city panel's Overview has the mayor rating, which way it's going, and what's behind it: jobs, services, power, taxes, traffic, crime, and pollution, and the petitions you've refused, deals with neighbours you've broken, and loan payments you've missed. It moves a little each month, and residents forgive in time. Every city starts at 0, and a low rating doesn't end the game.
- **A petition says what an answer costs your rating.** Residents mind when you turn theirs down. With Draxon Tigerpaw's deal, they mind when you take it.
- **For modders**: a `<deal>` can say what taking it does to the [mayor's rating](docs/modding/tuning.md#deals).

## 0.9.927

- **What people say to you is easier to read.** Petitions, advisors, replies, and the word before a loan have it on a pale panel.
- **A petition says what a yes comes to in figures**: what it does, what it earns in green, and what it costs in red. A loan shows what you'd pay back and for how long.

## 0.9.926

- **For modders**: the game's advisors go by their jobs, `finance`, `planning`, and `transport`, rather than `kit`, `ciara`, and `zack`. Mods with the old ids still work.

## 0.9.925

- **Hosting a region has two tabs**, Players and Rules, in a window that covers less of your city.
- **Online has two tabs**, Regions and Invite, and the one that's open is the one you join or host from. Ctrl+V on Regions opens Invite when what you copied is one.
- **A scenario's details have tabs** for its details, goals, and disasters. A problem opens the tab it's on, and a goal with no numbers is named by its row.

## 0.9.924

- **Meet has room for more advisors.** It's one size however many petitions there are, with larger portraits, seven to a row. Point at one to see who they are.
- **Query puts a building's own facts first**, over how things are around it. No power or no road is in red.
- **Advisors, petitions, and replies stay the same size** from one to the next, with their buttons in the same place.
- **For modders**: an advisor's portrait is cut a little at the sides in Meet, and a mod's readings are over a building's surroundings in the Query window.

## 0.9.923

- **The city panel is redrawn, and stays one size.** Overview has the city's people and demand by zone, and its money, with gains in green and losses in red.
- **Ordinances are checkboxes.** Under them is what the ones you've enacted come to a year, or what the one you're pointing at does.
- **A challenge's goals have a tab of their own**, with its disasters to come. In the scenario editor the city panel opens there.
- **The budget's pages are tinted, green for income and red for expenses**, each with its own total. Your funds, this year, and last year are in one line under every page.
- **This year's figure is the same in the city panel as in the budget**: what the year comes to by its end.

## 0.9.922

- **Windows are easier to read at a glance.** Headings and values are in bold, and labels aren't.
- **Dark teal words can be clicked**, and nothing else is that colour but what's chosen. Red is for problems and money going out.
- **Demand, the neighbours map, and a region's quarters** have their facts on a pale panel.

## 0.9.921

- **Your city can borrow money.** The budget has a Loans tab with three lenders, for $1,000, $2,500, or $5,000, each paid back with a fifth more over ten years. You can have one from each at a time, and pay one off early for all that's owed.
- **Payments come last in the budget, once a year**, starting at the end of the next full year. A year without the money for one misses it: what's missed is carried over with a late fee, and nobody lends to you until you've caught up. **Miss two years running, and the lenders get up to half your income before the roads** and everything else, until you have.
- **Kit Welsh has a word with you first**, and lets you know when a payment looks out of reach.
- **Your city is backed up before its first loan**, whether or not autosaves are on. Load Game has the backup, marked `before its first loan`. There's none in a region.
- **A challenge's funds goal counts what you owe against you**, so borrowing doesn't win one.
- **The budget's pages are tabs in its title bar** now.
- **For modders**: `<lender>` in `<economy>` changes a lender, `loanTrouble` is something new to wait for, and an advisor's words can say `{payment}` and `{short}`. See [Lenders](docs/modding/tuning.md#lenders).

## 0.9.920

- **The budget is redrawn, with a page for income and one for expenses.** Each line has what it's come to so far this year and what it comes to by the year's end, and the totals say what you'll have in the bank by then.
- **Taxes and funding are sliders**, and the figures follow as you drag. Funding moves by 5% at a time, where it moved by 10%.
- **A button at the right end of the tool strip opens the budget**, in place of the one for the settings, which are in the Escape menu. B and the funds still open it too.

## 0.9.919

- **What you build costs money to keep.** Each year a coal plant costs $60, a nuclear plant $100, a stadium or a seaport $50, an airport $150, and parks $5 for every ten tiles. The budget has a line for them, and the Query window says what each costs, parks aside. **Your cities pay it from now on, so one that was just getting by may lose money** until you raise taxes or cut something.
- **New cities start with more**: $25,000, $12,500, or $6,250.
- **When the money runs out, roads, fire, and police are paid first.** A power plant or a park the city can't pay for carries on.
- **Regions already begun keep their own prices**, with no upkeep for these, until you give them your rules with Use My Mods.
- **Bridgeport's taxes are 9%**, up from 8%, to cover its upkeep.
- **For modders**: `upkeep` on `<plant>`, `<facility>`, and the park's `<infrastructure>`. See [Power plants](docs/modding/tuning.md#power-plants).

## 0.9.917

- **FNN is on in every city**, where it was only in a region. It covers your neighbours as they grow, and each one your city passes, and fills the rest of the day as best it can. Mods' lines for FNN are told there too.

## 0.9.916

- **FNN's helicopter flies past the main menu's tower** now and then, and off into the sky. It stays away with **Moving skyline** off in Settings.

## 0.9.915

- **The main menu's skyline carries on into Online**, behind a region's windows until there's a city on the screen, in place of plain blue. **Moving skyline** in Settings holds it still there too.

## 0.9.914

- **Buttons, menus, and window titles are in title case** throughout, such as `Start Over` and `Load a City`, where some were and some weren't.

## 0.9.913

- **Advisors argue their case.** What they think of a petition starts with what they care about and ends with where they stand, where it used to open with "For" or "Against".

## 0.9.912

- **The news ticker's colours say who's talking.** Tips and the game's own notices are amber, what's wrong in the city is yellow, disasters are red, and anything you can click is blue and underlined.
- **Tips are plain sentences**, such as `Press Space to pause or resume.`
- **Disasters say more**, such as `Tornado Touches Down; Residents Told To Take Shelter`, and ten headlines that told the same joke as a newer one are gone.

## 0.9.911

- **Quitting asks first**, from the menu or the window's close button, and offers to save if there's anything to save. Leaving a city for the menu or for another one offers it too.
- **A save that fails opens a window** that says why, instead of a line on the news ticker. So does an autosave or an export.

## 0.9.909

- **About CityLimits**, on the main menu: the version and the licence, the people and the AI models that worked on it, and the work it's built with, each with its licence to read.

## 0.9.908

- **Ships know where they're going.** A ship comes in from the edge of the map, sails to your seaport, stays about a month, and leaves again. It finds another way if you build in front of it, and none comes to a port it can't get to.
- **Bridges open only for a ship on its way through**, and close behind it. Before, one could stay up for years while a ship went round in circles nearby.
- **Shipwrecks are rare.** A ship that sails close to shore may run aground now and then, instead of whenever it lost its way.

## 0.9.907

- **Escape puts the tool down** before it opens the menu.

## 0.9.906

- **See where a building fits before you click.** With a tool held, the map outlines what a click would build on, in red where it can't.

## 0.9.905

- **A tool says why it does nothing.** Holding one down over a spot it can't use gives the reason, such as `Already there`, `Nothing to clear`, or `Can't build here`, instead of `Nothing to do here`, and a refused spot is outlined in red.
- **The held tool's name is off the strip.** Its button stays ringed, and pointing at it gives the name and price.

## 0.9.903

- **A city that wasn't saved is offered again.** When the game closes with changes that are only in an autosave, in a crash or by the window's close button, the main menu offers to open it next time.

## 0.9.902

- **An advisor's window has their advice, and nothing else to press but OK.** It has the headline over the advice, and the advisor on the right. The list of headlines is gone, and so are the buttons to the budget, demand, and the map. From the ticker it opens on what the headline said, and from Meet on the first thing on their mind.
- **Meet keeps its list of petitions** when there are none, empty.

## 0.9.901

- **Bridges open for ships.** A bridge goes up in the middle while a ship is near, and the ship goes through there. Before, ships could sail along the road, get stuck, or run aground at a bridge with a tunnel or a power line beside it. While it's up, nobody drives across.
## 0.9.801

- **Regions of nine cities.** A new region has room for 4 or 9, as you choose when you name it, with a mayor for each. Regions you already have stay as they are, and one of nine doesn't open in an earlier CityLimits.
- **Less to send in a region**: the Neighbours map gets each city whole once, and after that only what's changed.

## 0.9.704

- **A button for the host's window**, beside the Neighbours map's on the tool strip while you host a region. It opens the window, and puts it away.

## 0.9.703

- **Online on the main menu** takes the place of Regions and Join Region. Your own regions and the ones you've joined are in one list: pick one to host or join it, or paste an invite.
- **Host and you're in.** Found a city and play while you wait for others, with the invites and players in a window beside it. It no longer stops you playing while it's open.
- **Regions are for playing online.** One you've played alone can still be hosted. A city on its own plays as it always has.

## 0.9.702

- **The Neighbours map takes over from the region view.** Its button is at the left end of the tool strip, where the Region and City switch was, and in every kind of game. The tools have their room back in a small window.
- **Join a region with no city**, as a new mayor or a spectator, and its four quarters open in a window: found your city there, visit the others, chat, or leave.

## 0.9.701

- **A region's cities are on the Neighbours map**, as they stand, with their mayors and whether they're there. Visit one, play another of yours when you're alone, go back to your own, or found a city in an empty quarter, all from the map. The chat opens from it too.

## 0.9.700

- **The Neighbours map**: your city in the middle and its four neighbours around it, from a new button on the right of the tool strip. Click a neighbour for its deals, and to answer an offer. In a region it's where you trade power and send money too. It takes the place of the city panel's Neighbours tab, and the city keeps running while it's open.

## 0.9.603

- **Shape a region's land too**: a new region opens the same screen, with all four quarters on it. Regions you already have keep their land. One made from now on doesn't open in an earlier CityLimits.

## 0.9.602

- **Shape the land before your city is on it**: New City's Next opens the whole of it. Choose which sides are sea, whether there's a river, a lake, or neither in the middle, and how much water and how many trees, and paint water, trees, and clear land by hand. New scenarios start there too.

## 0.9.600

- **New City asks how hard and when**: start with $20,000, $10,000, or $5,000, in 1900, 1950, or 2000. With a mod that changes the starting money, Medium is half of it and Hard a quarter.

## 0.9.506

- **Petitioners answer back**: agree to a petition or turn it down, and whoever brought it has a last word. A mod's can too.

## 0.9.505

- **Petitioners speak for somebody**: each brings a group's case, such as Otis Mole's Residents Below Ground Level, with its name under theirs, and has a new plea. A mod's can too.

## 0.9.504

- **The advisors brief you properly**: what's happening and why, then the choices and what each costs, on all 15 of their topics. Their opinions on petitions are plainer too.
- What a mod's advisors and petitioners say can have paragraphs.

## 0.9.503

- **Mods can change when the game's own news is told, and how often**: the city's headlines, stories, tips, flavour, and FNN. The game's own are in `common/ticker.xml`. See [Changing the game's news](docs/modding/tuning.md#changing-the-games-news).
- **An example mod for the ticker**, [Night Edition](docs/modding/examples/night-edition/README.md).
- Headlines about heavy traffic go by the city's average, and no longer by a single packed road.
- Headlines about stations, nuclear power, and buildings with no power no longer drop out for part of every count the city makes of itself.

## 0.9.502

- **Mods can say when something is news**, by the city's numbers and several of them at once, such as a winter with more than 2,000 people. See [News of its own](docs/modding/tuning.md#news-of-its-own).
- Petitions, advisors, and news from mods can go by the city's money, the month, its power plants and stations, and buildings with no power, and wait for any of a few numbers.

## 0.9.501

- **Mods can write the news**: headlines, tips, running stories, and FNN's lines, beside the game's or in place of them, and the city's messages in their own words. See [The news ticker](docs/modding/tuning.md#the-news-ticker).
- Opening a saved city says when a mod was left out for a mistake, as a new city does.

## 0.9.500

- **Mods can keep all their words in tables**: names, descriptions, headlines, and what advisors and petitioners say, where only ordinances' could be. See [Words in tables](docs/modding/tuning.md#words-in-tables).

## 0.9.404

- **More to read on the news ticker**: over 40 new headlines, longer ones from the advisors and the city, and a new running story about accordions.

## 0.9.403

- **Meet lists every petition** in a list that scrolls, under the advisors' portraits, and says so when there are none.
- **An advisor's news on the ticker is the headline alone**, such as `Shoppers Seek Shops`. Click it to hear from whoever said it.

## 0.9.402

- **An advisor opens in a window of their own**, from their portrait in Meet or straight from the news ticker, with a larger portrait. Their headlines open into advice where they are, and clicking one again closes it.
- **Meet is only the way in now**: the advisors' portraits over the petitions, each of which opens beside it.
- **A window that grows while it's open**, as an advisor's does when there's more to say, moves up rather than running off the screen.

## 0.9.401

- **Choosing a place for a deal's building** minimizes Meet as well as the petition.

## 0.9.400

- **A petition opens in a window of its own**, from Meet or the news ticker, with a larger portrait. It closes once you've answered, or after you've placed the building of a deal. If the city stops asking while you're reading, it stays open with its answers dimmed.
- **Ask an Advisor opens their opinion over the petition**, starting with whoever looks after the issue. Next Advisor goes through the rest, a mod's too.
- **An answer that doesn't go through says why** on the news ticker.
- **For modders:** a petitioner's portrait, and an advisor's beside their opinion, is drawn at 100 by 100 pixels, so one of that size looks sharpest.

## 0.9.304

- **Write a caption under a photo** in the Photo Album, up to 300 characters. It's saved when you go to another photo or close the album, and stays inside the picture with the rest of what it says.
- **Delete a photo from the album.** The game asks first, since it can't be undone.

## 0.9.303

- **In a small window, the held tool keeps its whole name**, such as `Industrial`, and leaves out the price rather than cutting both short. Point at it for the price.
- **The names over the tools' buttons** look like the text Query shows beside the pointer.

## 0.9.302

- **A gear for the settings**, at the right end of the tools, opens them in one click. It's there in your own city, in a region played alone, and in the scenario editor.
- **The camera opens a row with Take A Photo and Photo Album.** P still takes a photo right away.

## 0.9.301

- **Look through your photos in the Photo Album**, on the main menu. Each city has an album, oldest photo first by the city's date, with its mayor, date, population, and funds beside each photo. Clicking `Saved a photo of Bridgeport` on the news ticker opens that photo.
- **Pictures that don't say whose city they are**, such as a photo cropped in another program, are under Other Photos.

## 0.9.300

- **Take photos of your city.** The camera at the right end of the tools, or P, saves what you're looking at, without the windows and the bar, in a folder for each city in `Documents/CityLimits/Photos`. It works on a city you're visiting too.
- **A photo knows its city.** The city's name, date, population, and funds, and the mayor's name if they have one, are [kept inside the picture](docs/saving.md#photos), so anyone you send the file to can read them.

## 0.9.209

- **Sending money names the mayor too**, yours or the one next door.

## 0.9.208

- **Headlines name the mayor for what the mayor did**, such as enacting an ordinance, turning down a neighbour's offer, or breaking a power deal. In a region, the mayor next door gets the same treatment.

## 0.9.206

- **Draxon Tigerpaw has a deal for you.** When your city loses money, TPaw may offer to put a warehouse in it. It costs nothing, clears its own ground, and pays $250 a year while it has power. Crime and pollution go up around it. Read the terms in the Meet window, ask your advisors, and choose a place for it, or turn it down.
- **Backing out costs $500.** Bulldoze the warehouse, or choose Back Out in its Query window, and the game asks before it takes the money. A disaster that destroys it ends the deal for free.
- **For modders:** [`<deal>`](docs/modding/tuning.md#deals) has somebody offer a building of yours, and a petitioner no longer needs an issue.

## 0.9.205

- **For modders:** [`<building>`](docs/modding/tuning.md#buildings) adds a building with a name, a price, money it earns or costs each year, and effects on the land, crime, and pollution around it. The Query window tells of it. There's no button to place one yet; a scenario can, with the `Building` tool. A city keeps its buildings when their mod is gone, and an older CityLimits shows them as hospitals.

## 0.9.204

- **Doris Goose would like lower taxes.** With taxes at 9% or more, residents may petition you to take two points off. The Meet window says what that does for demand and what it costs a year, and the advisors have views. Once they're at 7%, nobody asks for less. Agree, and the subject rests for a year of play, as it does when you say no.
- **For modders:** [`<taxCut>`](docs/modding/tuning.md#economy) changes when they ask. `taxCut` is no longer free to be an ordinance's id.

## 0.9.203

- **Ask an advisor about a petition.** With one open in the Meet window, choose Ask an Advisor, or pick a portrait, and they say whether they're for it or against. Kit Welsh counts the money, Ciara Diamond looks at the whole city, and Zack Casey would sooner talk about trains.
- **For modders:** [`<opinions>`](docs/modding/tuning.md#what-they-think-of-a-petition) give an advisor's views on ordinances, the game's or a mod's. Without any, the game's three judge a mod's ordinance by what it does.

## 0.9.202

- **An autosave only replaces its own city's.** Two cities with one name, such as a Bridgeport of yours and the game's, used to write over each other's. The second now has a number of its own, and saving a city opened from an autosave asks before it replaces another city's file.

## 0.9.201

- **Bridgeport comes with the game.** Load Game lists it after your own cities: a harbour city of 40,000 from 2197, with its budget in order, to look around or take over. What you do with it is saved with your cities, and Bridgeport is there as it was the next time.

## 0.9.200

- **Meet the petitioners.** When residents ask for an ordinance, click the line on the ticker, or open the Meet window, to hear who's asking. You see what it does and what it earns or costs your city in a year, and enact it or turn it down there. Each issue has someone of its own: Otis Mole for power, Margo Heron for crime, Dr. Priya Salamander for pollution, Fern Hedgehog for fires, Clement Magpie for money, Rosa Otter for business, and Hank Moose for industry. They're silhouettes for now.
- **No means no, for a year.** Residents you turn down don't ask again for about three minutes of play, a year at normal speed, and whoever's next in line is heard instead. It's saved with your city.
- **Mods can add petitioners**, or change the game's, with [`<petitioner>`](docs/modding/tuning.md#petitioners).

## 0.9.102

- **Mods can bring advisors to life**, with a portrait, a role, and words of their own, and give them topics of their own to raise. Their words can tell any of the city's numbers. The new [Parks Advisor example](docs/modding/examples/parks-advisor/README.md) adds Moss, a tortoise, to copy and change, and [Tuning mods](docs/modding/tuning.md#advisors) has the rest. In a region, players get them from the host.
- A new `<topic>` in a mod now needs a headline and advice.
- CityLimits' own art is now in the public domain, under CC0: the icons of the tools along the bottom, the game's icon, and Moss, beside the portraits. Micropolis' art stays under the GPL.

## 0.9.101

- **Your advisors have advice.** When something in the city has gone on for half a minute of play, whoever it concerns asks to be heard on the ticker. Click the line, or anyone with a dot on their portrait in the Meet window, to read what they have to say, with the city's own figures. A button opens the budget or demand, or shows the spot on the map. What you've put right drops off the list.
- **Good news, too**, in a city of 5,000 or more: little crime, clean air, or clear roads.
- **Smaller portraits**, so up to 16 advisors fit in the Meet window.
- **Mods can hold a topic back until a city has grown**, with `people` on a [`<topic>`](docs/modding/tuning.md#advisors).
- The advisors' portraits are now in the public domain, under CC0.

## 0.9.100

- **Meet your advisors.** The people button, beside the data views, opens a window with their portraits: Kit Welsh on the city's money, Ciara Diamond on its planning, and Zack Casey on its roads and rail. Pick one to hear who they are. They don't give advice yet. An advisor a mod adds is there too, as a silhouette.

## 0.8.603

- **Time to answer at any speed.** A neighbour's offer stands for two minutes of play, where at the fastest speed it was gone in a second. Pausing stops the count. After an answer, it's at least a minute before you're told of another offer. In a region it waits for you while you're away, too.
- **A calmer ticker at high speed.** Residents ask for the same ordinance at most every two minutes, and a warning isn't repeated for about three.
- **Disasters bring the game back to normal speed.** Slow for disasters, on the settings' Game page, turns it off. In a shared region the speed stays the host's.

## 0.8.602

- **Mods can say more in the Query window.** A `<description>` and up to four `<readings>` for a zone, a zone type, a building, a road, rail, a power line, or a park: words of their own, a number for each level a building grows to, or one of the city's own numbers. The [tourism example](docs/modding/examples/tourism/README.md)'s hotels have some, and [Tuning mods](docs/modding/tuning.md#what-the-query-window-says) covers the rest.

## 0.8.601

- **The Query window says more about each building.** A zone's growth and people, what a power plant supplies and the city uses, a station's upkeep, funding, and cover, the traffic on a road, and what a stadium, seaport, or airport is for. Roads, rail, and stations have a button to the budget.
- **Tips on the ticker.** Now and then a headline says how the game works, and oftener in a city nobody lives in yet.
- **No more dots between the news.**
- **Pointing at a zone counts its people as the city does.** A small factory said `population 1` where the bar counted 160.

## 0.8.600

- **Inspect is now Query, and it opens a window.** Click a zone, a building, a road, rail, a power line, or a park to see its picture, its power, its land value, the crime and pollution there, and who its architect was. Pointing at a tile still says what it is.
- **Petitions can wait for more.** A mod's `<petition>` can be about traffic, or how well roads, fire stations, or police stations are funded.

## 0.8.503

- **The ticker is quieter.** A neighbour's offer that goes unanswered, and a power deal being signed, are no longer news.

## 0.8.502

- **Enter does what a window's main button does**, in every window with a field: starting a city, founding one, sending money, making an offer, joining a region, and making an invite.

## 0.8.500

- **You're the mayor.** New City asks for your name, and the city panel changes it. Residents petition you now, not City Hall, and some headlines name you too. A city from before, or a Micropolis city, has a mayor with no name until you give one.
- **Mods' headlines can name the mayor**, with `{mayor}`. [Bylaws](docs/modding/examples/bylaws/README.md)' cyclists ask for their lane that way.

## 0.8.402

- **Mods have a page in Settings.** It lists what's installed, who made it, and what's wrong with any that were skipped, with a switch for each. A switch takes effect from the next city opened.

## 0.8.401

- **Restore Defaults**, in Settings, puts every page's settings back, after asking.

## 0.8.400

- **Settings has pages.** Game, Display, and Disasters are down its side, what each setting does is under it, and a page too long for the window scrolls.

## 0.8.308

- **Micropolis cities open with your mods.** They used to need saving and opening again first.

## 0.8.307

- **Another example mod.** [Bylaws](docs/modding/examples/bylaws/README.md) adds bike lanes and a night market to the ordinances. Copy it into your `Mods` folder to play it, or to start one of your own.

## 0.8.306

- **Mods can write their ordinances' own headlines and descriptions.** The city panel shows a description when you point at its ordinance.

## 0.8.305

- **Mods can decide when residents ask for an ordinance**, for their own and the game's. The game's are asked for as before.

## 0.8.300

- **Mods can add ordinances.** The city panel's list scrolls when there are more than fit.
- **A city keeps ordinances from missing mods.** They're off until the mod is back, and the ticker says which.

## 0.8.204

- **Regions have cable news.** FNN, the Furry News Network, tells of cities founded, renamed, and outgrowing each other, and has a great deal of time to fill.

## 0.8.203

- **The ticker drops hints.** Any disaster can have its omens now, from the risks your city is running or a challenge's plans for it. Some of them are nothing.

## 0.8.202

- **Shorter headlines.** The ticker leaves more to the imagination.

## 0.8.201

- **The ticker tells stories**, a headline at a time. Keep an eye on the toilet paper.
- **An empty city is quiet.** It no longer reports families queueing for homes before anyone has moved in.

## 0.8.200

- **The city has two newspapers**, the Pawprint Press and the Scratching Post, and a raccoon with a column. The locals turn out to be animals.

## 0.8.112

- **The ticker reads like a newspaper.** The city's messages, disasters, ordinances, and deals with neighbours are headlines now, with a few new ones to watch for.
- **Windows, tools, and settings say less.** Hints such as why a tile can't be built on are down to a few words.

For scripts and agents: a headless run's log tells the city's messages in the new words.

## 0.8.109

- **The main menu makes an entrance.** Keep an eye on the loading screen. A click hurries it along.
- **Skip intro**, on the settings' Game tab, goes straight to the menu once the game has loaded.

## 0.8.108

- **The loading screen loads the game.** It comes up sooner, and the game no longer pauses before the main menu when you have a lot of saved cities. A click still skips it, once everything's ready.

## 0.8.107

- **A new main menu.** A city skyline scrolls by behind it, with the icon's tower on the right and the options on the left. The loading screen has the same skyline.
- **Moving skyline**, on the settings' Game tab, holds the city still when it's off.

## 0.8.106

- **A new icon.** The tower has grown into a landmark, with a water tower on its roof and a city behind it.

## 0.8.103

- **BREAKING:** Cities, challenges, and regions from 0.6 and 0.7 have to be moved before this version opens them. `citylimits-converter` does it, a file or a whole folder at a time, and leaves the originals alone. Close a region in its old version first. It's built from the source for now; [how to move your cities](docs/saving.md#cities-from-06-and-07) has the steps.
- **BREAKING:** 0.7 can't open a city this version has saved.
- **An old file is never lost.** Load Game lists the ones that need moving and says so when you pick one, and saving over a city, an autosave, or a challenge from before keeps a copy in `Old saves`.
- **A city from a newer version keeps all of it.** What a newer CityLimits adds is still there after you save the city in an older one, from this version on.

## 0.8.102

- **BREAKING:** Close your region in the version you played it in, with no city in a disaster, before you open it in this one. If it wasn't closed properly, after a crash say, this version can't read what happened after its last save. Open and close it once more in the old version first.
- Resetting a test in the scenario editor keeps anything a newer version left in the city's file. It used to be lost.

## 0.8.101

- **Converting city files is a program of its own**, `citylimits-converter`, which needs no game. It writes a city or a challenge as JSON, back again, or as a `.cty` for Micropolis. It's built from the source for now; [its guide](docs/saving.md#a-city-as-json) has the rest.
- **BREAKING:** `citylimits convert` is gone. Making a challenge of a scenario in XML is now `citylimits challenge`. To turn a `.cty` into a CityLimits city, open it in the game and save it.
- **Load Game lists every city file it can't open**, damaged ones and those from a newer version too, and says why when you pick one. Saving over one keeps a copy in `Old saves`.

## 0.7.148

- **Invite spectators and agents from the game.** The host's window has who the next invite is for, and what agents may do: stay out, watch, or watch and chat. [Hosting a region](docs/hosting.md#spectators-and-agents) has the rest.
- **See who's who.** A bust goes before the name of anyone who plays or watches, and a robot before an agent's, in the host's list, the region, the chat, and the news. Nobody can fake one.
- A spectator is no longer asked to pick a quarter for a city.

## 0.7.147

- **Let an AI model watch your region.** `citylimits-agent mcp` gives a model that speaks MCP five tools: to read the region, a city, its map, and the news, and to say a line if the host lets agents talk. It can't join a region itself or change anything there. [The agent's guide](docs/agent.md#for-an-ai-model) has the setup, and what to think of first.

## 0.7.146

- **Have a program watch your region.** `citylimits-agent` joins with an agent's invite and prints the region, a city, its map, or the news as JSON, for scripts and AI models. It's built from the source for now; [its guide](docs/agent.md) has the rest.

## 0.7.144

- **Invite spectators to a region you run with the server.** They see every city, visit any of them, and chat, and they can't change anything, take a mayor's place, or keep the clock running. [Programs that watch](docs/server.md#spectators-and-agents), such as an AI model's, need your leave first, and everyone sees what they are. Inviting them from the game comes later.

## 0.7.142

- **Give a region your mods from the game.** In Regions, pick one and press Mods to see what it runs on beside what you have, and Use my mods to swap them. It takes your version's prices and balance too.
- **See what a region runs on while you're in it**, and who made each mod: Mods is in the menu Escape opens, and in the host's window.

## 0.7.141

- **Join a modded region without its mods.** Your game gets the region's rules and zone art from its host as you join, and keeps the art for next time. Your own mods wait until you leave, and nothing is put in your Mods folder. Only the version has to match now.

## 0.7.140

- **A region keeps its mods.** It takes the ones you have when it begins, or the first time you open it in this version, and stays on them whatever you install, update, or remove later. Before, a region whose mods had changed could refuse to open. Newer versions' numbers don't reach it by themselves either. To give it other mods, [open it with the server](docs/server.md#the-regions-rules) once.
- **Modders can sign their work**, with `author` in `mod.xml`.

## 0.7.139

Power for the neighbours.

- **Buy power from a city next door in your region, or sell it some.** Power on the Neighbours tab makes an offer: how much, for how much a year, and for how long. The other mayor accepts or declines it, and between your own cities it's agreed at once. The power lines have to meet at the border.
- **Contracts are paid each month for what arrives.** If less does, or a city can't pay, the news says so. Breaking one costs a year's money, paid to the other city. The budget has what your contracts come to in a year.
- **The city at each edge of the map has its name there**, with an arrow where your roads, rail, and power lines leave. A grey one stops at the border.
- **A blue line about a neighbour opens that neighbour's offer**, not whichever offer is open.

## 0.7.137

- **The bar's figures are in the middle**, with the help button beside them.
- **The frame rate is off the bar.** It was only ever for working on the game.

## 0.7.136

Money for the neighbours.

- **Send money to a city next door in your region**, as much as you have, with the Send button on the Neighbours tab. It gets there at once, and the news on both sides says so. The tab has what you've sent and received in all.

## 0.7.134

The neighbours are real.

- **In a region, the cities next door are your neighbours.** The Neighbours tab has each one's name, people, and mayor, as of this month, and what joins you. A road, rail, or power line that only comes up to the border says so.
- **Sides with no city** still have the made-up neighbours you know, with their power deals. A deal with one runs to its end when a real city moves in, but there are no new ones on that side.

## 0.7.133

A region of your own, one city at a time.

- **Playing a region alone, only the city you're in moves on.** The others wait for you, each at its own date, and a new city begins when the region does.
- **Hosting a region with cities at different dates** asks first, then brings the ones behind up to the latest with no mayor and no disasters. The region as it was is kept beside it.
- **Windows over the region work again** while you have a city open. In 0.7.132 you couldn't found a second city.
- **A click on the start menu counts once.** It could also press a button of whatever opened next, such as Cancel.

## 0.7.132

The interface, tidied up.

- **Windows come back onto the screen** when the game's window gets smaller, and when you open one again that hung past the edge. You can still drag one partly off.
- **Every zone a mod adds fits on the screen.** With a lot of them, there are more to a line, and then smaller buttons.
- **In the power view, blue has power and red has none.** It was the other way around.
- **Help** covers the groups of tools, the data views, the region, and chat.
- **A new region's land** has Play as its button when you're playing alone, and Host when you're hosting.

## 0.7.131

A clear view of the city.

- **A mini map** sits at the bottom right and takes the place of the big overview. Click or drag on it to move around.
- **Data views** is a window for power, fire, police, crime, land value, people, traffic, and pollution, with what the colours mean. Open it with the map button above the help button. It can stay open beside the city.

## 0.7.130

The region is a click away.

- **Region and City**, at the bottom left while you're in a region, switch between the two. They take the place of The region on the menu, and of the region's button back to your city.

## 0.7.129

The tools move to the bottom.

- **The tools are in groups along the bottom**: roads, zones, power, safety, leisure, and ports, with Inspect and the bulldozer on their own. Click a group to open its tools above it. They stay open while you build, until you click the group again or press Escape. The zones mods add are with the other zones.
- **The left side of the map is clear.** Minimized windows wait at the bottom right now.
- **The map's south edge comes out from behind the bar**, so you can build on its last rows.

## 0.7.127

A whole region to yourself.

- **Play a region alone.** Pick Regions on the start menu, name one, and press Play. All four cities can be yours: found them on the region, and click one to play it. They all run on one clock, which waits while you have a menu open, and only the city you're in has disasters.
- **Host it later.** The same region can be opened to other mayors with Host, and you can elect them to the cities you aren't playing. One you've hosted can be played alone, too, with the other mayors' cities left as they are.
- **Regions** takes the place of Host Region on the start menu.

## 0.7.126

Drop in on the neighbours.

- **Visit another mayor's city.** Click it in the region. Look around, inspect what's there, and read its news, its budget, and its ordinances. Only its mayor can change it.
- **Your own city runs on while you're out**, with no disasters until you're back. Click it in the region to go home.

## 0.7.125

See the whole region at once.

- **The region view.** All four cities on their one land, with what's built there, their mayors, and their people. Pick The region from the menu over your city, and click your city to go back. Your city's bar and its news stay along the bottom while you look.
- **A green edge means a mayor is here** right now. Mayors who aren't are marked as away.
- **Found your city on the region itself.** Click an empty quarter and name it. You can chat before you've founded one, too.

## 0.7.123

The cities of a region share one land.

- **A region is one map, four cities big.** Rivers run on from one city into the next. Pick the land when you make a region, or keep pressing Generate until you like it.
- **Found your city in a quarter of it.** The window shows the region's land, and who already has what.
- **Regions you've already made move to new land.** The game asks first. Your mayors, their cities' names, and their funds, taxes, and ordinances go with you, and a poor city is topped up to $20,000. What was built doesn't, so the old region is kept beside the new one.

## 0.7.120

Host a region yourself, and talk to the mayors in it.

- **Host Region**, on the start menu. Name a region, copy an invite, and send it to a friend. You decide who comes in, the speed, and whether there are disasters. Play a city of your own in it, or only keep the doors open. Closing the region saves every city, and it opens again from the same menu.
- **Chat.** Press T, or pick Chat from the menu. What's said shows on the ticker while the window is closed.
- **Elections.** When a city's mayor has gone, or lost the key that showed who they were, the host can have another mayor elected to it. The whole region reads of it in the news.
- **The news keeps moving** behind a window while you play in a region.
- **You're told when a host closes the region** or removes you. Sometimes the game only said the connection broke, and kept trying.

## 0.7.114

Play a city in somebody else's region. Regions are run by [the server](docs/server.md) for now; hosting from the game comes later.

- **Join Region**, on the start menu. Paste the invite the host sent you, say what to call you, Mayor, and wait for them to let you in. Then found a city that only you can change. Regions you've been in are listed, and need no second invite.
- **A small window shows how far joining has come.** If the connection breaks while you play, your city stands still and the game keeps trying to get you back.
- **The host has the clock and the saves**, so you can't pause, save, or open another city. The region goes on while you read your budget.
- **Enter in New City works.** Pressing it after typing a name did nothing, and after a seed it started a random city.

## 0.7.100

Yokohama begins, the milestone that brings online play. This first step clears out the old file formats.

- **Cities, scenarios, and mods from 0.5 don't open any more.** Nor do cities saved by 0.6 before 0.6.302. Open them in 0.6 and save them there, and they open here. A 0.5 mod has to be [moved to XML](docs/modding/tuning.md#older-files).
- **Nothing goes missing without a word.** Load Game still lists an old city, marked too old to open, and says what to do about it. An old scenario or mod is named with the reason too. Saving over an old city still keeps the old file in `Old saves`.

## 0.6.311

The interface has a new look, after the later SimCity games.

- **New colours and a new font.** Slate-blue windows with navy text, and Figtree in place of the old pixel font, from the start menu to the status bar.
- **A disaster takes over the news.** While the city burns or floods, or a monster or a tornado is about, the strip shows only that, in red. Your news comes back where it left off once it's over.
- **News you can click is underlined**, such as a petition or a neighbour's offer.
- **A sharper icon** on the Mac, where it used to be blurry.

## 0.6.303

- **A challenge is one file.** The scenario editor saves a `.scn` with the city inside it, where it used to save two files side by side, so there's only one to share. **Earlier versions can't open it.** Your older scenarios still open, and their files stay where they are when you save one again.
- **The editor won't save a city that's on fire or flooded**, as the game won't.
- `citylimits convert my-town.xml my-town.scn` makes a challenge of an older scenario.

## 0.6.302

Cities have a file format of their own: a Micropolis city, with CityLimits' parts after it.

- **Cities are saved in a new format.** Cities from 0.5 and earlier 0.6 versions still open, but **those versions can't open a city saved by this one**. The first time you save over an older city, the old file is kept in `Old saves`, beside your cities. Autosaves are replaced without a copy.
- **Export for Micropolis**, in the Escape menu, writes your city as a `.cty` file that Micropolis opens, in `Documents/CityLimits/Exports`. Micropolis has no ordinances, neighbours, or mods' zones, so those stay behind.
- **Micropolis' cities arrive as they were left**, fires and floods included. A city with broken buildings used to be refused; now they become bare ground, and the game says how many tiles it cleared.
- **`.ctyf` cities are saved as `.ctyx`.** The text format is now for debugging: `citylimits convert city.ctyx city.ctyf` writes one, and back again.

## 0.6.300

Hakone begins, the milestone that gives cities and scenarios file formats of their own, built on Micropolis'. This first step is groundwork, and your saves are written as before.

- **Fire burns radiation away.** Radioactive ground that catches fire, as it can after a meltdown, is no longer radioactive, as in Micropolis. Before, it was both at once.

## 0.6.226

- **The game has a new voice.** Messages, alerts, and windows are shorter and drier. The city says what's going on and leaves what to do about it to you: "The city has no fire station", "The air has developed a flavour".
- **Pointing at a tile says what's there, and no more.** What can be built on, what crosses water, and how damage is repaired are on a new City tab in Help.
- **New headlines**, and the ticker's hints of fire risk are now told as news.

For scripts and agents: a headless run's log tells the city's messages in the new words. All the game's text is now in `.cst` tables; see [Game text](docs/text.md).

## 0.6.219

- **No more save alert when a disaster strikes.** The game now says it can't save only when you try to, in a window rather than on the news ticker. Leaving a city mid-disaster no longer suggests Ctrl+S, which wouldn't work.

## 0.6.218

- **An example mod.** [Tourism](docs/modding/examples/tourism/README.md) adds a zone of hotels with buildings and a palette button of their own. Copy it into your `Mods` folder to play with it, or change it to make your own. It completes Kobe.

## 0.6.216

- **Mods can add zone types.** A mod can add its own kinds of residential, commercial, or industrial zone, such as hotels, each with a name, a price, and a palette button, and, if you like, buildings and an icon you drew. See [Tuning mods](docs/modding/tuning.md#zone-types).
- **Mods and scenarios are written in XML.** They're shorter to write, and can hold comments. Mods and scenarios in JSON still work, until online play arrives. The scenario editor saves XML, and saving a JSON scenario leaves the old file where it was.
- **Scenarios can bring their own rules.** A scenario file can hold the same changes a mod can, zone types included, for that scenario alone.
- **A mod written for a later version can still work.** In XML, anything the game doesn't know is ignored and named in the log, rather than skipping the mod.

For scripts and agents: the built-in scenarios are XML, and keep their ids, results, and reports. `--file` takes either format, by the file's extension. In XML a misspelt name is a warning in the log, not a refusal, so check a file against `docs/schemas/scenario.v1.xsd` to catch one. 0.5 can't read XML; a mod can keep its `mod.json` and JSON files beside its `mod.xml` for it. The files in `common/` are now XML, and the JSON ones there are removed.

## 0.6.215

- **City files have new names.** A saved city is now a `.ctyx` file, instead of `.cl`, and the flat, readable kind is `.ctyf`, instead of `.fcl`. Your saved cities still open. Saving one writes it under the new name and leaves the old file where it was, so Load Game lists both until you delete one.

For scripts and agents: only the names changed; both are still city format 2.0. Autosaves and the scenario editor's cities use the new names too. Earlier versions look only for the old names, so rename a file to open it there.

## 0.6.204

- **Scroll bars.** The lists of challenges and saved cities, and a challenge's briefing, show a scroll bar when they hold more than fits.

For developers: building on macOS now needs macOS 15, as raylib-swift and Hudini do. Linux is unchanged.

## 0.6.200

Kobe begins, the milestone that makes zone types data a mod can add. This first step is groundwork, and nothing changes in play.

For scripts and agents: the command line now runs on Apple's swift-argument-parser. Its options, its exit codes, the headless run's log, and a scenario's report are as they were, and `--headless` and `--ticks` may come before or after `scenario`. Its help and its refusals read differently: a refusal starts with `Error:` and shows the usage, and `citylimits help scenario` shows a command's help. The game's own messages, such as which city it opened, now go to stderr with a time and a level.

For developers: the command line is its own target, `CityLimitsCommands`. The core logs through swift-log's API, and `CITYLIMITS_LOG_LEVEL` sets how much the log says, from `trace` to `critical`, read through swift-configuration; `AGENTS.md` lists the debug switches.

## 0.6.118

- **Linux packages again.** The game can be packaged as an AppImage and a `.tar.gz` that carry the Swift runtime and the game's art, interface, and scenarios, so they run without Swift installed. They need the glibc of the machine that built them, or newer.

## 0.6.116

CityLimits is now written in Swift, with raylib-swift and Hudini, rather than C#. It plays as 0.5 did, and this entry covers 0.6 so far. For now it runs on Linux, and isn't packaged yet: build it from source, as the README says. 0.5, the C# build, stays on the `legacy/csharp` branch, and still runs on Linux, Windows, and macOS.

- **Saving waits out a disaster.** While anything burns or is flooded, or a monster or a tornado is about, the city isn't saved, by Ctrl+S or by an autosave, and the news ticker says `Saving disabled`. An autosave that falls due waits until the disaster is over.
- **The 0.5 formats only.** 0.6 opens cities saved as format 2.0 and scenarios in 3.0, as 0.5 writes them. A city or scenario from 0.4 or before opens in 0.5, which saves it again for 0.6. Save for 0.4 is gone from the settings; 0.6 leaves its value in `settings.json` for 0.5.
- **Settings** has two tabs: Game, with fullscreen, autosave, and disasters, and Disasters, with each disaster's switch.
- **Windows** are drawn solid, so the map no longer shows through, and the Demand and Help windows minimize to buttons above the bar.
- **The scenario editor** keeps its place in the game, from the Scenarios list's New and Edit. Its Escape menu's Reset is now called Reset the test, and Help's Editing scenarios page is its Editing tab.
- **Disasters** are named in words in the city panel and the scenario details, such as "Plane crash".

For modders and scenario writers: the files are unchanged, and every mod, scenario, and save 0.5 writes opens in 0.6. The JSON schemas in `docs/schemas/` are 0.5's.

For developers: the code is a Swift package, `CityLimitsCore`, with no engine, and the `citylimits` game; see `AGENTS.md`. Settings, saves, scenarios, and the command line behave as 0.5's, and the simulation matches 0.5's step for step for the same seed and strokes.

## Before 0.6

0.1 to 0.5, the C# build, are in [their own changelog](docs/archive/changelog-0.5.md).
