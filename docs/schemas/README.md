# Schemas

A schema describes a file's shape: what it may hold, and the kind of each value. Name one in a file, and an editor such as VS Code checks the file and suggests what can go in it. The game's own checks go further, and they decide what opens.

| Schema | What it describes |
|---|---|
| [`scenario.v1.xsd`](./scenario.v1.xsd) | A test script, and the XML in a `.scn`. See [Scenarios](../scenarios.md#the-xml-version-1) |
| [`mod.v1.xsd`](./mod.v1.xsd) | A mod's `mod.xml`. See [Modding](../modding/README.md) |
| [`definitions.v1.xsd`](./definitions.v1.xsd) | A mod's spec files, `common/`, and a scenario's `<definitions>`. See [Tuning mods](../modding/tuning.md) |
| [`rules.v1.xsd`](./rules.v1.xsd) | A region's `rules.xml`. See [The server](../server.md#the-regions-rules) |
| [`city-file.v1.schema.json`](./city-file.v1.schema.json) | A city or a challenge as JSON, `.ctyf`, with every box's fields. See [The city file](../city-file.md#as-json) |

The XSD schemas are stricter than the game, which ignores an element or attribute it doesn't know, so they catch a misspelling. `CitySchemaTests` keeps the city file's schema the same as the code, and `ScenarioTests` checks the game's own XML files against the XSD ones.

The other JSON schemas are for [older files](../archive/README.md), one a version, and don't change. They stay here because those files name them by this address.
