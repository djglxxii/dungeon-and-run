# Programmatic Generation of Cohesive, Non-Random Dungeon Mazes for Video Games

## Executive Summary

The strongest pattern across academic work, shipped games, and mature procedural-generation tools is that **good procedural dungeons are rarely generated as geometry in one pass**. Systems that feel authored usually separate at least three concerns: a **gameplay or mission topology**, a **spatial realization of that topology**, and a **presentation/decorative layer**. Joris Dormans formalized this distinction as generating “missions” and “spaces” separately; Dead Cells independently describes a closely related production workflow in which a hand-designed world structure and biome-specific concept graphs are populated by hand-authored room chunks; Dungeon Architect exposes a similar separation through flow graphs, builders, and themes. citeturn277275search7turn527437view0turn527437view1turn766810search0

For a commercial or indie game whose dungeons should look *designed rather than randomized*, the most dependable starting architecture is therefore:

**semantic graph → graph validation → geometric layout → authored room/module selection → encounter/pacing pass → biome/art dressing → automated validation/repair**.

This architecture gives designers control over properties that matter perceptually—critical-path length, branching, loops, mandatory encounters, shortcuts, shops, landmarks, key/lock dependencies and biome transitions—without forcing them to hand-author every final arrangement. Graph-based systems such as Edgar expose exactly this kind of control, while research on dungeon generation has repeatedly identified richer gameplay-level control, rather than raw generation speed, as the central unsolved problem. citeturn304655view3turn277275search0

A useful distinction is between a **maze generator** and a **dungeon generator**. A maze algorithm primarily answers “which cells or corridors connect?” A dungeon generator must additionally answer “why would the player go there?”, “what happens there?”, “what visual language does this area use?”, “how difficult is the route?”, and “what information does the player need to navigate it?”. Constructive techniques such as BSP, diggers and cellular automata are excellent geometry producers, but by themselves they generally have weaker control over mission structure than graph-, grammar-, or constraint-driven approaches. Dormans' mission/space work and the dungeon-generation survey both make this broader semantic-control problem explicit. citeturn277275search7turn437527search3turn878286search22

For most projects, the best options are:

| Project type | Recommended core |
|---|---|
| Traditional roguelike / grid dungeon | Graph-first topology + simple room/corridor realization; BSP or room placement can be the geometric backend. |
| Action roguelite | Authored room modules + constrained graph assembly + pacing/encounter pass, similar in spirit to Dead Cells, Hades, Warframe or Spelunky. |
| Metroidvania / key-and-lock exploration | Mission graph or graph grammar first; explicitly encode gates, dependencies, shortcuts and return loops before geometry. |
| Organic caves | Authored cave primitives or cellular automata/noise for local form, driven by a higher-level graph that guarantees routes and landmarks. Deep Rock Galactic is an especially strong precedent. |
| 3D modular interiors | Socketed authored modules combined by recursive/backtracking search or a graph solver; Warframe and commercial tools such as DunGen and Dungeon Architect follow this pattern. |
| Highly regular architectural tiling | WFC or a constraint solver, preferably with global connectivity/count constraints layered over local adjacency rules. |
| Designer-heavy production | Mixed-initiative/editor-driven graph systems where procedural generation fills gaps rather than replacing level design. |

The most important production principle is **constrain randomness at the level where the player perceives design**. Let randomness decide among several acceptable combat rooms, decoration variants or branches; do not let it independently decide whether the level has coherent progression, whether a key appears behind its own lock, whether every route looks equally important, or whether a supposedly memorable landmark is buried in a dead-end. Dead Cells deliberately restricts the generator's role, while Deep Rock Galactic uses hand-designed cave-room templates and then lets the procedural system distort, connect and dress them. citeturn304655view0turn527437view3

A second major finding is that **authored chunks are not an admission of procedural failure; they are one of the most successful procedural techniques**. Spelunky builds levels from room templates after first constructing a traversable route through a 4×4 room grid; Warframe joins designer-made blocks through compatible portals; Deep Rock Galactic uses more than one hundred authored cavern templates; Hades ultimately found that making more hand-authored rooms was often preferable to making individual rooms excessively modular. citeturn493145search5turn304655view2turn527437view3turn493145search10

Finally, evaluation should be treated as part of generation rather than as QA performed afterward. Automated tests can check reachability, topology, key/lock feasibility, path-length ranges, loop count, dead-end count, traversal cost and generation failure rate. Warframe's developers report batch-generating thousands of layouts to identify impossible or rollback-heavy module sets, while academic PCG research uses expressive-range analysis, path redundancy, linearity, leniency and agent-based simulation to characterize generators rather than evaluating only a few attractive seeds. citeturn304655view2turn437527search1turn437527academia6

## Algorithmic Techniques

The techniques below are best understood as **layers with different responsibilities**, not mutually exclusive alternatives. A production-quality generator commonly uses three or four of them at once.

| Technique | Primary strength | Main weakness | Designer control | Runtime suitability |
|---|---|---|---|---|
| Maze algorithms | Guaranteed corridor connectivity; cheap | Little semantic or room-level intent | Low–medium | Excellent |
| BSP | Predictable non-overlapping spatial organization | Rectangular/repetitive look unless post-processed | Medium | Excellent |
| Cellular automata | Organic caves and irregular boundaries | Connectivity and mission flow need repair or supervision | Low–medium | Excellent |
| Digger/agent systems | Organic connected carving; easy to extend behaviorally | Harder to predict global shape | Medium, but parameter effects can be opaque | Excellent |
| Graph-first rooms | Explicit topology, progression and semantic rooms | Geometric embedding can become difficult | Very high | Excellent for modest graphs |
| Generative grammars | Hierarchical gameplay and spatial structure | Rule authoring/debugging can become complex | Very high | Good |
| WFC | Strong local visual/module consistency | Local adjacency alone does not guarantee good global gameplay | Medium–high with added constraints | Good |
| General constraint solver / search | Can guarantee hard structural rules | Worst-case search cost and failure debugging | Very high | Good if problem size is bounded |
| Evolutionary / search-based PCG | Can optimize multiple soft goals | Less deterministic, more computation and tuning | High but indirect | Usually generation-time rather than per-frame |
| ML/RL PCG | Can learn complex generation policies | Data/training/verification burden; weak designer transparency | Low–medium unless carefully conditioned | Trained model may generate quickly |

### Maze algorithms

Classical depth-first-search, Prim- or Kruskal-style maze generators are useful when the desired output is chiefly a **network of navigable passages**. A spanning-tree maze gives total connectivity and, by definition, no loops; additional edges can be inserted afterward to create cycles and shortcuts. For dungeon games, these algorithms are usually better used as a substrate—for example to carve corridors among rooms—than as the complete level-design system. The PCG literature on constructive dungeon generation treats maze/corridor creation as one part of a larger family of spatial generators rather than a substitute for gameplay-level structure. citeturn878286search22turn878286search13

A practical graph formulation makes control simple. Begin with a connected spanning graph. Add `k` non-tree edges to set an approximate loop budget. Restrict degree-one nodes to control dead ends. Select two nodes at sufficient graph distance as entrance and exit. Assign critical content only after computing shortest paths or centrality. This is computationally cheap and easier to validate than trying to infer these properties after arbitrary geometry has already been carved.

### Binary space partitioning

BSP recursively divides an area into non-overlapping regions, usually placing rooms within leaf partitions and connecting related partitions afterward. Its major advantage is **spatial regularity and collision avoidance**: the algorithm naturally keeps rooms separated and gives each room a bounded construction region. BSP remains a common technique in practical dungeon generators and research. citeturn878286search0turn878286search22

The weakness is that BSP's strongest guarantee is geometric, not experiential. A tree of rectangles does not tell you where the boss should be, whether the optional treasure branch should reconnect, or whether a shortcut should open after a lock. For designed-feeling results, treat the BSP tree as the **geometry layer underneath a separately generated semantic graph**. The semantic graph can choose which BSP leaves are occupied and which connections are mandatory; extra corridors can then be added deliberately to hit a desired cycle count rather than randomly.

BSP is attractive for real-time generation because the splitting pass is inexpensive and predictable. It is especially suitable for top-down dungeon crawlers, tactical games, interior floor plans and games whose art direction tolerates orthogonal rooms. Post-processing—merging partitions, introducing irregular room masks, varying corridor width and inserting authored set pieces—greatly reduces its recognizable “BSP dungeon” signature.

### Cellular automata

Cellular automata are particularly effective for **cave-like free space**. A common approach begins with a random binary grid and repeatedly applies neighborhood rules that turn local noise into large connected-looking regions. Research has demonstrated cellular-automata cave generation with low enough computational cost for real-time use. citeturn878286search2turn878286search24

The major limitation is that visually plausible cave morphology does not automatically imply gameplay-valid connectivity. A production implementation should therefore treat connectivity as a separate pass: flood-fill walkable components, retain or rank them, connect required components with carved tunnels, or generate the high-level route first and constrain the cellular automaton around that skeleton.

A particularly effective hybrid is:

`mission graph → corridor/cavern skeleton → local CA smoothing → connectivity repair → biome dressing`.

This preserves the irregular cave silhouette while making entrances, exits, mandatory paths and landmark chambers deterministic.

### Digger and agent algorithms

Digger systems model a tunneling agent that moves through solid space and probabilistically changes direction, creates rooms, widens passages or responds to environmental state. A single carving agent is naturally biased toward connected output because each new tile is carved from an already visited region. Their greatest strength is **organic spatial rhythm**: corridor length, branching, room frequency and curvature can be influenced by behavioral rules rather than imposed by a rectangular decomposition. citeturn878286search22

Their weakness is controllability. Liapis notes that the effect of behavior parameters on final dungeon appearance may be difficult to anticipate without extensive trials. citeturn878286search22 A useful production adaptation is therefore to make the digger subordinate to a goal graph: agents dig *toward required semantic anchors*, with stochastic movement only within a bounded envelope. Another option is a two-agent system: a structural agent satisfies required connectivity, then secondary diggers produce optional branches and irregularity.

### Graph-first room-and-corridor systems

Graph-first generation is the most straightforward way to encode **gameplay intent before spatial randomness**. Each node represents a room or function—spawn, combat, recovery, merchant, treasure, boss, puzzle—and each edge represents an allowed transition. Geometry is generated only after the topology is accepted.

Edgar for .NET is a clear implementation of this philosophy: the designer specifies room count and exact connectivity, assigns handmade templates to room types, and the solver finds a valid spatial arrangement. The project explicitly supports cycles and key/lock structures through the supplied connectivity graph. It also warns that difficult graphs increase solver complexity and recommends relatively modest room counts. citeturn304655view3

Graph-first generation makes several otherwise difficult properties almost trivial to express:

**Connectivity** is guaranteed by constructing or validating a connected graph before embedding. **Loops** are explicit cycles or added non-tree edges. **Dead ends** are degree-one nodes whose count and semantic role can be controlled. **Critical paths** are designated graph paths or paths satisfying a target length. **Landmarks** become tagged nodes that receive special modules. **Gating** becomes an ordered dependency relationship between node or edge tags.

For lock-and-key progression, a robust implementation should validate not just geometric reachability but *state-dependent reachability*: simulate the acquisition of keys or abilities and repeatedly recompute which edges become traversable. The 2021–2022 evolutionary dungeon work on barrier mechanics uses constraints and ordered regions precisely because key/lock placement introduces dependency conditions beyond ordinary connectivity. citeturn437527search1turn437527search2

### Generative grammars and cyclic generation

Generative grammars operate one abstraction level above most constructive algorithms. A rule can expand a concept such as `Quest` into structures like:

`Entrance → Challenge → Key → LockedGate → Reward → Exit`

and later rewrite those semantic nodes into spatial arrangements.

Dormans argues that action-adventure generation benefits from generating a **mission structure first and a spatial structure second**, using different grammars because those structures solve different problems. citeturn277275search7 This is especially applicable to Zelda-like, metroidvania and adventure dungeons in which the order of discoveries matters more than raw geometric novelty.

Dormans' later work on **cyclic dungeon generation**, used in Unexplored, emphasizes cycles rather than simple branching trees. Cycles naturally support patterns such as locks that send the player around another route, loops that later become shortcuts, and alternative approaches that reconnect. The developer explicitly describes Unexplored's system as multi-stage and modeled after human level-design practice. citeturn493145search6turn493145youtube11turn493145search7

Cyclic generation is particularly valuable because tree-heavy procedural levels tend to create repeated “walk to dead end, reverse direction” behavior. A cycle can transform backtracking into continued forward traversal.

### Wave Function Collapse

WFC is best understood as a **local compatibility solver**. The original implementation learns or accepts local patterns and repeatedly selects a low-entropy cell, chooses an allowed state, and propagates adjacency restrictions. The reference implementation generates outputs whose local patterns resemble the input, and its software is MIT-licensed. citeturn277275search5turn277275search4

Its greatest value for dungeon production is visual or modular consistency: walls meet floors correctly, doors attach to valid door frames, roofs line up, architectural pieces obey orientation rules, and the generator can infer or encode a large adjacency vocabulary without writing a bespoke placement procedure.

The common mistake is expecting local adjacency rules to produce a strong global dungeon. A WFC level can be locally valid yet have undesirable macrostructure. DeBroglie addresses part of this problem by adding backtracking and **non-local constraints**, including connectivity-oriented constraints, while still describing itself as optimized primarily for local constraints. citeturn304655view4turn523882search10

Accordingly, WFC works best in one of three roles:

1. **Inside authored semantic regions**: the graph determines “boss wing”; WFC fills its architecture.
2. **After a route has been pinned**: required entrance, exit and critical cells are fixed first, then WFC completes the remaining tiles.
3. **As a decorative pass**: the gameplay layout is complete and WFC chooses compatible wall, trim or environmental modules.

This reduces the risk of asking one algorithm to solve both aesthetic adjacency and game progression.

### Constraint, search-based and ML-assisted generation

General constraint programming allows the generator to encode statements such as “the entrance and boss are connected,” “the key is reachable before the lock,” “exactly two treasure rooms exist,” or “this landmark appears once and not adjacent to spawn.” Research on the Dungeon Variations Problem models dungeon alternatives with graph constraints, including cycles. citeturn437527search4

Constraint solvers are particularly attractive for **small or medium semantic layouts** because they can reject invalid structures before expensive geometry or art is built. The main production issue is solver complexity: highly coupled constraints can produce long searches, repeated backtracking or no solution. This is why constraint-driven tools need good diagnostics—unsatisfied rule reporting, seed replay, search statistics and partial visualization.

Search-based PCG, including evolutionary algorithms, is useful when the targets are soft rather than binary: optimize for target linearity, redundancy, encounter distribution, room counts or exploration requirements. Research has generated key/lock dungeon structures while optimizing measures such as map linearity, mission linearity, leniency and path redundancy. citeturn437527search1turn437527search2

Quality-diversity methods extend this idea by searching for **many high-quality solutions occupying different behavioral niches**, rather than collapsing toward one optimum. This is promising for authoring tools where a designer wants to browse substantially different valid layouts. citeturn437527search5

ML-based generation is technically viable but is not yet the default recommendation for commercial dungeon topology. PCGRL frames level generation as a reinforcement-learning task; once trained, the generator can produce content quickly. citeturn277275academia8 The practical weakness is that learned policies make guarantees, iteration and designer debugging harder than an explicit graph or constraint model. For a shipping dungeon system, ML is currently most compelling as a **proposal or tuning layer**—ranking layouts, adapting pacing, estimating difficulty, or generating candidates offline—while deterministic rules still enforce feasibility.

## Cohesion and Design Strategies

The “procedural look” is usually caused less by randomness itself than by **independent randomness at too many levels**. If topology, room shape, encounter type, lighting, prop density and landmarks are all independently sampled, no higher-level pattern emerges. Cohesive systems instead establish a hierarchy of decisions.

A useful production hierarchy is:

`campaign/world → biome → mission graph → room role → room module → encounter → dressing → micro-variation`.

Higher layers constrain the vocabulary available to lower layers. Dead Cells, for example, uses different graph structures and room pools for different biomes, so the ramparts can remain more linear while the sewers are more labyrinthine; room modules are also authored for specific purposes such as treasure or merchant spaces. citeturn527437view0turn527437view1

### Spatial grammar and rhythm

Human-designed levels often exhibit recognizable rhythm: compression followed by release, combat followed by respite, a landmark after a confusing branch, or escalating encounter pressure toward a climax. Dead Cells explicitly describes designing its generation around dramatic peaks and relaxing breaks rather than simply distributing rooms uniformly. citeturn304655view0

This can be encoded as a sequence of **room-role beats**:

`safe → traversal → combat-light → traversal → combat-heavy → reward → landmark → climax`

The geometry generator should satisfy this role sequence, not invent it. Different seeds can still choose different modules, branch shapes, enemy sets and props.

A stronger version models pacing numerically. Attach desired intensity to each graph node, then score candidate layouts for the slope and spacing of peaks. If encounter difficulty depends on player state, separate *structural pacing* from *runtime pacing*: the dungeon establishes likely peaks, while a director system adjusts spawns or resources based on actual play.

Warframe follows this pattern. Its procedural templates define block types and segment composition, while an AI Director uses generated-level structure, player progress and combat intensity to control enemy spawning at runtime because fixed trigger scripting is not reliable in a procedurally arranged environment. citeturn304655view2

### Authored modules and controlled recombination

Modules are among the highest-value techniques for hiding procedurality because designers can guarantee local composition, sightlines, cover, traversal and artistic detail once, then reuse the room under many global layouts.

Warframe connects designer-authored blocks through compatible portals. Its generator categorizes blocks as Start, Connector, Intermediate, Objective or Exit, then performs recursive placement and backtracking to find a non-overlapping arrangement. Designers also author procedural templates specifying segment length, composition and branching depth. citeturn304655view2

Deep Rock Galactic uses a conceptually similar but more organic system. Its cave system connects hand-built cavern templates with procedural tunnels; room templates are made from primitive volumes, contain optional randomizer elements and exits, and are later distorted and dressed by biome-specific surface noise, hazards, flora and debris. Ghost Ship describes traversal, natural wayfinding and dramatic experience as explicit design criteria for individual cave rooms. citeturn527437view3

The key production rule is to make module variation **semantic rather than merely cosmetic**. For example, produce several distinct “two-exit medium combat” rooms rather than twenty visually different generic rooms. The generator can then select by role without sacrificing quality.

### Visual hierarchy and readability

A generated level needs a reliable visual information hierarchy. Dead Cells documents a strong hierarchy: backgrounds are deliberately subordinate, traversable/collision geometry is more legible, interactive traversal objects stand out further, and immediate threats receive the strongest saturation, contrast and brightness. It also reuses a consistent visual language for recurring gameplay elements across biomes. citeturn527437view2

The general lesson is that **the procedural dressing system should know gameplay semantics**. A designer should be able to express rules such as:

- landmarks use a unique silhouette or light profile;
- exits receive stronger directional framing than optional doors;
- hazards cannot visually merge into decorative clutter;
- a recovery room gets lower visual noise than a combat arena;
- shops and safe rooms share recognizable materials or lighting;
- critical-path doors and optional doors have different framing.

Dead Cells also places decorative features under contextual rules—for example, decoration placement can depend on nearby architectural structures rather than being uniformly scattered. citeturn527437view2

This is preferable to generic “scatter N props randomly” decoration.

### Narrative and progression

For progression-heavy games, build the progression graph before the spatial graph or treat progression as a labeled graph layered on top of it.

For a simple lock-and-key structure:

`Start → A → Key → B → LockedDoor → Boss`

the validator should verify that the key remains reachable when the locked edge is treated as closed. For multiple abilities or keys, simulate progression as state transitions. This is essentially a reachability problem over `(room, inventory-state)` rather than merely over rooms.

Graph grammars make richer patterns reusable. A rule such as:

`LockedLoop → [Gate, Detour, Key, Shortcut]`

can generate a recognizable designed motif without fixing its exact geometry. Cyclic dungeon generation is valuable here because the detour can reconnect rather than forcing a literal out-and-back branch. citeturn493145youtube11turn493145search7

### Surprise versus predictability

Replayability does not require every parameter to vary. In fact, keeping some elements fixed often improves player comprehension.

Dead Cells keeps the overall world/biome sequence hand-authored while proceduralizing layouts inside those biomes. Its artists also use fixed biome identity and designed transitions so the world remains geographically believable even though individual levels are generated. citeturn527437view0turn527437view2

A useful design budget is therefore:

**predictable:** progression rules, visual language, biome identity, objective semantics, navigation cues.

**variable:** local route shape, optional branches, encounters, loot, module selection, prop dressing and microgeometry.

Players can then learn the *language* of the game without memorizing the map.

### Player-experience metrics

The most practical metrics for dungeon generation are graph- and traversal-based rather than purely visual.

Useful metrics include critical-path length, optional-path fraction, node-degree distribution, dead-end count, cycle count, shortest-path redundancy, average distance to nearest landmark, percentage of rooms visited by the optimal route, expected backtracking distance, encounter-intensity sequence and state-dependent reachability.

Research on barrier-mechanic dungeons explicitly evaluates linearity, mission linearity, leniency and path redundancy. citeturn437527search1 Simulation-based research has also proposed comparing agent action trajectories to measure level diversity and using A* search expansion as a proxy for difficulty/exploration. citeturn437527academia6

The key distinction is between **structural diversity** and **perceived diversity**. Two seeds may look geometrically different yet produce the same player decisions. Agent trajectories, room-role sequences and encounter patterns can expose this false variety better than tile-by-tile difference.

## Tools and Libraries

The status below reflects publicly available information checked through December 19, 2026. “Open source” means the generator code itself carries a permissive/open license; marketplace assets distributed under an engine store EULA are listed separately.

| Tool | Engine / language | Model | License / status | Assessment |
|---|---|---|---|---|
| **Dungeon Architect** | Unreal Engine, Unity; UE side extensible through C++/Blueprint | Flow graphs, authored modules, grid/cell/snap builders, themes, keys/locks | Commercial; vendor reports Unreal 3.7.0 and Unity 1.23.0 current in 2026, full source included to purchasers | Most complete designer-facing option here; especially strong for visual flow authoring and topology/art separation. citeturn766810search0turn766810search1turn766810search8 |
| **DunGen** | Unity | Authored prefab “tiles” with doorways; main path + branches | Commercial Unity Asset Store extension; v2.19.14 released Oct. 4, 2026 | Mature and focused. Excellent if the intended style is modular rooms/corridors rather than arbitrary geometry. citeturn766810search5turn766810search6turn609589search7 |
| **Edgar for .NET** | C# / .NET Standard 2.0 | Exact room graph + handmade templates; graph-based layout | MIT; repository currently warns that the library is being refactored | Excellent reference or foundation for 2D graph-first generation; strongest when graphs stay relatively small. citeturn304655view3 |
| **Edgar for Unity** | Unity / C# | Unity integration of Edgar-style graph generation | MIT core repository | Useful if graph-first 2D layout is the requirement; verify current Unity compatibility in your target project before committing. citeturn582543search2turn582543search3 |
| **Edgar.Godot** | Godot 4.5+, GDScript; C# edition also available | Visual room graph + template scenes/Tiled maps | MIT; Godot Asset Library GDScript edition 0.6.0 submitted Dec. 15, 2026 | Especially interesting current Godot option because it exposes a visual graph authoring workflow instead of only an algorithm API. citeturn766810search4 |
| **UE-ProceduralDungeon / ProceduralDungeonUnreal** | Unreal Engine 4/5, C++/Blueprint workflows | Hand-authored Unreal levels assembled as rooms | MIT in the maintained public fork/repository | Lightweight open-source alternative for modular room assembly; less comprehensive than Dungeon Architect but easier to inspect and customize. citeturn523882search4turn523882search5 |
| **DeBroglie** | C#/.NET; usable from Unity | WFC with 2D/3D/hex support, backtracking and non-local constraints | MIT; current public repository has 430 commits | Strong low-level WFC/CSP foundation when you want source-level control rather than a designer-facing editor. citeturn304655view4turn523882search1 |
| **Tessera** | Unity | 3D WFC over authored prefabs and connectors | Commercial Unity Asset Store extension; 6.4.1 released Mar. 1, 2026 | Strong Unity choice for modular architecture and local adjacency; pair with a graph layer if macro progression matters. citeturn523882search2turn523882search3 |
| **Godot Constraint Solving / WFC** | Godot 4 | WFC/CSP with backtracking, multithreading, sample learning | MIT; Godot Asset Library 1.7 | Useful low-level constraint engine for 2D/3D Godot procedural tiling; not a complete dungeon-design framework. citeturn523882search6turn523882search8 |
| **libtcod / python-tcod ecosystem** | C/C++ with Python bindings/ecosystem | Roguelike infrastructure: pathfinding, FOV, noise, utilities | BSD-3-Clause; copyright notice current through 2026 | Excellent infrastructure for traditional roguelikes, prototyping and validation; dungeon semantics remain your responsibility. citeturn582543search0turn582543search1 |
| **rot.js** | TypeScript / JavaScript | Roguelike toolkit including dungeon-related facilities | BSD-3-Clause | Mature browser/Node toolkit; useful for prototypes and web roguelikes rather than engine-integrated AAA workflows. citeturn582543search4turn582543search5 |
| **Unreal PCG Framework** | Unreal Engine | General node-graph procedural framework, editor/runtime generation, shape grammar and extensibility | Built into Unreal ecosystem | Not dungeon-specific, but highly useful as the **decoration/world-population layer** around a dedicated dungeon topology generator. citeturn582543search6turn582543search9 |

### Dungeon Architect

Dungeon Architect is currently the most feature-complete off-the-shelf option in this survey for teams that want designers rather than programmers to own procedural rules. Its flow-graph approach supports paths, key/lock relationships and semantic room types; its theme system separates level structure from art; and recent Unreal versions add manual blockout workflows and integration with Unreal's PCG ecosystem. The vendor reports continuous development since 2015 and 123 Unreal releases through the current 2026 generation. citeturn766810search0turn766810search1

It is commercial rather than open source in the licensing sense, although purchasers receive source code. The vendor demonstrates integration with Epic's Lyra sample, but that is best treated as a compatibility demonstration rather than evidence that a specific commercial title shipped with the plugin. citeturn609589search35

### DunGen

DunGen's model is straightforward and production-friendly: build ordinary Unity prefabs as rooms, define doorway positions, then let the system connect them. It also supports weighted prop randomization and exposes full source to customers. citeturn766810search6

Its strength is precisely its restraint. If a team already knows how it wants rooms to look and mostly needs runtime recombination, DunGen avoids introducing a more elaborate grammar/solver architecture. Its PlayMaker integration can also expose generation to visual scripting. citeturn609589search41

### Edgar

Edgar is the strongest open-source reference in this list for “**designer specifies the graph; system solves the geometry**.” It is particularly well suited to 2D roguelikes, room-based puzzle games and dungeon prototypes where exact topology matters. The .NET implementation explicitly states that some difficult graphs can challenge the solver and recommends fewer than roughly 30 rooms, making it less appropriate as a monolithic solution for hundreds of tightly constrained rooms. citeturn304655view3

The newly updated Godot port is noteworthy because it combines graph-first procedural generation with a visual editor and scene/Tiled templates, a workflow closer to what technical designers usually want than a purely code-level library. citeturn766810search4

### DeBroglie and Tessera

DeBroglie is preferable when the team wants **WFC as an algorithmic component**. Tessera is preferable when the team wants **WFC as a Unity authoring workflow**.

DeBroglie adds backtracking and non-local constraints to the original WFC idea and supports 2D tiles, 3D voxels and hex grids. citeturn304655view4 Tessera adds prefab-facing Unity tooling, painted connectors, tile weighting, multiple passes and scene constraints; its documentation specifically supports placing an authored set piece and allowing procedural generation to fill the neighboring space, a strong mixed-initiative pattern. citeturn523882search2turn609589search14

For dungeon generation, this combination is strongest below the mission-graph layer. Do not rely on WFC alone to invent progression unless the project also implements strong global constraints.

### Unreal's built-in PCG Framework

Epic's PCG framework is a general procedural-content graph, not a dungeon generator. It can run in the editor and at runtime and includes filtering, control-flow, spatial processing and shape-grammar capabilities. citeturn582543search6turn582543search9

For a dungeon project, its ideal role is downstream of topology: scatter props, produce biome-specific environmental dressing, generate rubble or foliage, create encounter-support geometry and implement contextual placement around rooms generated by another system. Using a dungeon-specific solver for macrostructure and Unreal PCG for dressing mirrors the broader layered architecture recommended by the case studies.

## Case Studies and Precedents

### Spelunky

Spelunky is one of the clearest examples of “controlled randomness with authored local design.” Public descriptions of its generator show a 4×4 arrangement of room cells. A route is established from the top of the level toward the bottom; rooms on that route receive appropriate template types, after which room templates are selected and populated with randomized obstacles, treasure and enemies. citeturn493145search5turn493145search0

The lesson is that **solution-path generation precedes micro-randomization**. The game is not asking random tiles to discover a meaningful route; the route is a structural constraint and templates supply local variation.

### Dead Cells

Dead Cells' developers explicitly describe moving away from both fully handmade and unrestricted procedural level design because unrestricted generation produced layouts that felt chaotic and inconsistent. Their solution was intentionally hybrid. citeturn304655view0

The overall world structure is fixed. Individual levels use hand-designed chunks with defined purposes and entrances/exits. Each biome has a concept graph describing such properties as length, special rooms and degree of labyrinthine structure. The same procedural philosophy continues into art: biome identity is strongly controlled, recurring gameplay objects share a consistent visual language, and decoration uses contextual placement rules. citeturn527437view0turn527437view1turn527437view2

This is arguably the most useful precedent for a small-to-medium action-game team because it demonstrates how much can remain authored without sacrificing run-to-run variety.

### Hades

Hades represents an even more conservative form of procedural geometry. During development, Supergiant investigated greater modularity inside rooms but found that making the rooms sufficiently modular could cost more effort than simply authoring additional rooms; much of the replay variation therefore comes from encounters, enemies and room sequencing rather than deeply randomized room geometry. citeturn493145search10

The lesson is commercially important: **proceduralize only where proceduralization creates valuable variation**. For a game whose painterly composition and combat readability depend on carefully composed arenas, room-selection procedurality may produce a better cost/quality ratio than runtime geometry synthesis.

### Warframe

Warframe's procedural missions are assembled from designer-authored blocks that expose typed portals. Blocks are categorized by gameplay function; designers configure templates controlling segment composition and branching depth; the generator performs recursive placement with backtracking to avoid invalid overlap. citeturn304655view2

Warframe is also notable for treating *pacing* separately from *layout*. Its AI Director understands the generated map and adjusts enemy spawning using player progress and local intensity, solving a problem that fixed trigger volumes would handle in a fully authored level. citeturn304655view2

Its production tooling includes automated batch generation. The developers report generating thousands of layouts to identify templates with high failure or rollback rates, then modifying portal placement, block shapes or module pools. citeturn304655view2 This is an excellent model for procedural QA.

### Deep Rock Galactic

Deep Rock Galactic demonstrates how to produce organic environments without sacrificing authored playability. Ghost Ship describes caves as strings of authored cavern templates connected with procedural tunnels. Each template uses simple spatial primitives and controlled randomizers; the resulting volume receives biome-specific distortion, debris, hazards and environmental features. citeturn527437view3

The September 2024 developer article describes more than one hundred hand-authored cave templates, with templates further warped, mirrored or overlapped during generation. Designers explicitly evaluate traversal, wayfinding and dramatic effect, playtesting new rooms across different character classes before releasing them into the generator. citeturn527437view3

This is strong evidence for a general rule: authored templates can define **player-scale experience**, while procedural systems operate on **arrangement and transformation**.

### Unexplored

Unexplored is the most direct precedent for grammar/cycle-driven dungeon design. Joris Dormans' cyclic generation builds around gameplay structures that can be transformed before being translated into physical space. Cycles support locks, alternative routes, shortcuts and reconnections more naturally than a purely branching tree. citeturn493145youtube11turn493145search7

Its successor's developers describe level generation as a multi-stage process intended to approximate the reasoning of a human level designer. citeturn493145search6

For a team building exploration-heavy dungeons rather than straightforward combat arenas, this is one of the most relevant architectural precedents.

### Path of Exile

Grinding Gear Games has publicly discussed Path of Exile's procedural world generation as a major replayability system and described a substantial custom tooling pipeline: C++ terrain tools, tile markup with connection points, a room editor for assembling tiles and decorations, and tools capable of generating full areas for inspection. citeturn827285youtube12turn827285search6

The most reusable lesson is not a specific algorithm but the investment in **authoring and debugging tools around the generator**. Procedural content at ARPG scale is not just an algorithm; it is a content-production pipeline.

## Implementation Guidance and Pitfalls

A robust production architecture should make **semantic intent explicit in data**.

A room should not merely know that it is rectangle `R17`. It should carry tags such as:

`Biome=Sewer`  
`Role=CombatMedium`  
`Traversal=Vertical`  
`Entrances=2`  
`Intensity=0.65`  
`SupportsElite=true`  
`LandmarkWeight=0`  
`MinGraphDepth=3`

Edges should likewise contain semantics such as `Normal`, `Locked(KeyBlue)`, `OneWay`, `Drop`, `Secret`, `Shortcut` or `AbilityGate(DoubleJump)`.

This enables generation, art dressing, encounter selection, minimap rendering and validation to share one consistent semantic model.

A strong implementation sequence is:

1. Create a **mission graph** from authored patterns or grammar rules.
2. Validate graph connectivity and progression-state reachability.
3. Assign room roles and critical landmarks.
4. Solve the graph into physical space.
5. Select authored modules compatible with each role and edge configuration.
6. Add corridors, transitions and shortcuts.
7. Run geometry/pathfinding validation.
8. Populate encounters according to pacing and room role.
9. Apply biome-specific architectural rules.
10. Apply contextual props, lighting, decals and microvariation.
11. Run automated metrics and reject/repair out-of-range seeds.
12. Persist the seed plus generator version for reproducibility.

The production advantages are substantial: failures become attributable to a particular pass, designers can inspect intermediate states, and geometry can be regenerated without losing the authored mission intent.

### Failure mode: unreadable branching

Randomly adding branches creates apparent choice without meaningful choice and increases map-memory burden. Control branch count explicitly and distinguish optional branches visually. Add loops or shortcuts so optional exploration does not always require reverse traversal.

A useful metric is **backtracking burden**: distance traversed on already visited edges divided by total traversal distance under representative player policies. This can be measured with simulated agents rather than guessed.

### Failure mode: technically connected, experientially confusing

Graph connectivity guarantees only that a route exists. It says nothing about whether the player understands it. Deep Rock Galactic's designers explicitly distinguish navigability from “feeling like a maze,” and design individual chambers to funnel players toward meaningful exits. citeturn527437view3

Use landmarks, directional lighting, silhouette differentiation and hierarchy. Graph depth can drive art direction: the primary route receives stronger navigational cues; optional treasure routes can deliberately become subtler.

### Failure mode: WFC produces plausible nonsense

WFC's adjacency constraints can make every seam valid while the overall level remains structurally poor. The cure is not simply “more tiles”; it is to add non-local constraints or run WFC beneath a graph that has already established progression. DeBroglie's backtracking and non-local constraints illustrate this direction. citeturn304655view4

### Failure mode: module pools become overconstrained

Socket/module generators often fail not because the search algorithm is wrong but because the content library has too few mutually compatible pieces.

Warframe reports exactly this kind of issue: complex blocks and too many portal types reduce viable neighbors, while simple connector pieces can increase layout success. Its automated generation tests expose templates requiring excessive rollback. citeturn304655view2

Track for every module:

- number of compatible successors;
- frequency of successful placement;
- rollback contribution;
- repetition frequency;
- spatial collision frequency.

This turns asset-library health into measurable data.

### Failure mode: procedural sameness

Large theoretical seed counts do not imply perceptible variety. If every generated level has the same graph shape, same combat rhythm and same two meaningful decisions, decorative variation will eventually become invisible to players.

Quality-diversity PCG research specifically argues that both quality and behavioral diversity should be treated as objectives, rather than assuming randomness automatically supplies diversity. citeturn437527search5

Measure variation in **player-relevant dimensions**: role sequences, branch structure, encounter pressure, required exploration and traversal trajectory.

### Failure mode: incoherent decoration

Do not decorate uniformly. Generate semantic surfaces or zones first:

`entrance wall`, `landmark focal surface`, `combat floor`, `navigation edge`, `quiet corner`, `door surround`, `hazard zone`.

Then let decorators consume those tags. Dead Cells' contextual decoration rules and biome-specific visual system are a concrete shipped example of this principle. citeturn527437view2

### Failure mode: generation cannot be debugged

Every generation pass should be deterministic from a seed and log its decisions.

At minimum, developer tooling should expose:

`seed → mission graph → spatial graph → room modules → encounters → decorators`

with the ability to stop after any layer.

For solver-based systems, log rejected candidates and rollback counts. For batch testing, save the worst seeds rather than only aggregate statistics. Warframe's workflow of mass-generating layouts and using failure/rollback behavior to improve the module library is an effective precedent. citeturn304655view2

### Evaluation tooling

A production dashboard should batch-generate thousands of seeds and report distributions rather than averages alone.

Recommended structural tests include:

| Metric | What it catches |
|---|---|
| Reachability | Isolated geometry |
| Stateful key/lock reachability | Soft locks and impossible progression |
| Critical-path length | Runs that are too short/long |
| Optional-content ratio | Too little or excessive exploration |
| Cycle count | Overly tree-like layouts |
| Dead-end count and length | Tedious backtracking |
| Degree distribution | Hub spam or corridor chains |
| Path redundancy | Whether alternate routes actually exist |
| Room-role histogram | Missing or excessive shops/rewards/combat |
| Encounter-intensity curve | Poor pacing |
| Landmark spacing | Navigation ambiguity |
| Module repetition rate | Obvious procedural repetition |
| Solver rollback/failure rate | Fragile content sets |
| Agent traversal trajectory | Perceived rather than visual diversity |

Expressive-range analysis is particularly useful. Rather than declaring a generator “good,” plot thousands of outputs across dimensions such as linearity versus redundancy or critical-path length versus optional-space ratio. Research on constrained dungeon generation and newer benchmarking work explicitly treats quality, diversity and controllability as separate evaluation dimensions. citeturn437527search1turn437527academia7

For teams with sufficient telemetry, replace some hand-designed proxy metrics with player data. Examples include completion time, fraction of optional rooms visited, reversal frequency, map-opening frequency, deaths by graph depth, average time since last landmark and path divergence between player cohorts. These are especially useful for detecting a generator whose structural statistics look diverse but whose player behavior does not.

## Recommended Reading and Resources

**Ronald van der Linden, Ricardo Lopes and Rafael Bidarra, “Procedural Generation of Dungeons.”** This remains the best compact academic survey specifically focused on dungeon-generation methods and the need for gameplay-level controllability. citeturn277275search0turn277275search1

**Joris Dormans, “Adventures in Level Design: Generating Missions and Spaces for Action Adventure Games.”** The foundational argument for treating mission generation and spatial generation as two distinct problems, with generative grammars handling each layer. citeturn277275search7

**Joris Dormans, cyclic dungeon generation / Unexplored materials.** Particularly valuable for games involving keys, locks, shortcuts and exploration loops, because it explains why cycles frequently model authored adventure-level patterns better than branching trees. citeturn493145youtube11turn493145search7

**Sebastien Benard, “Building the Level Design of a Procedurally Generated Metroidvania: a Hybrid Approach.”** One of the most actionable production articles available: fixed macrostructure, authored room chunks, biome graphs and controlled procedural assembly in Dead Cells. citeturn304655view0turn527437view1

**Gwenaël Massé, Dead Cells art-design deep dive.** Essential companion reading because it demonstrates that procedural cohesion is also a rendering, visual-language and decorator problem—not merely a topology problem. citeturn527437view2

**Daniel Brewer, “Managing Pacing in Procedural Levels in Warframe.”** A particularly valuable technical reference for modular room assembly, typed portals, recursive backtracking, procedural-template validation, batch generation testing and runtime pacing control. citeturn304655view2

**Ghost Ship Games, Deep Rock Galactic cave-generation retrospective.** Excellent modern case study of authored organic room templates, procedural transformation, biome dressing and human evaluation of wayfinding and traversal. citeturn527437view3

**Antonios Liapis, “Constructive Generation Methods for Dungeons and Levels.”** A practical survey of BSP, room placement, agent/digger generation and related constructive techniques, with useful discussion of controllability trade-offs. citeturn878286search22

**Gillian Smith, Jim Whitehead and Michael Mateas, “Tanagra: Reactive Planning and Constraint Solving for Mixed-Initiative Level Design.”** Though focused on platformers, Tanagra is highly relevant architecturally because it combines hard playability constraints, pacing representations and human editing in a mixed-initiative tool rather than attempting full automation. citeturn437527search0

**Pereira et al., procedural dungeon maps and locked-door missions.** Useful for concrete treatment of mission dependencies, key/lock feasibility, exploration simulation and player validation. citeturn437527search2

**Viana et al., feasible/infeasible evolutionary dungeon generation with barrier mechanics.** Particularly relevant if you want quantitative measures such as map linearity, mission linearity, leniency and path redundancy. citeturn437527search1

**Khalifa et al., “PCGRL: Procedural Content Generation via Reinforcement Learning.”** A good entry point for learned generation; useful mainly to understand what RL can add beyond constructive generators rather than as the default dungeon architecture. citeturn277275academia8

**Gravina et al., procedural content generation through quality diversity.** Recommended for teams that want large families of meaningfully different valid layouts rather than a generator optimized around one “best” style. citeturn437527search5

**Beukman, James and Cleghorn, “Towards Objective Metrics for Procedurally Generated Video Game Levels.”** Useful for thinking about agent-based evaluation and behavioral diversity rather than relying on visual difference between maps. citeturn437527academia6

**WaveFunctionCollapse and DeBroglie.** The original WFC repository is the canonical reference for the local-pattern algorithm; DeBroglie is a more directly production-oriented C# implementation with backtracking and non-local constraints. citeturn277275search5turn304655view4

**Edgar for .NET.** Worth studying even if it is not adopted directly, because its explicit graph-plus-room-template model is close to the recommended architecture for controlled dungeon generation. citeturn304655view3

**Dungeon Architect documentation.** A useful reference for how a commercial tool exposes flow graphs, themes, key/lock systems, manual blockouts and procedural builders to designers without forcing every rule into code. citeturn609589search34turn609589search39turn609589search40

The broad conclusion across these resources is consistent: **the most convincing procedural dungeon is not the one with the most randomness or the cleverest single generator. It is the one whose randomness is subordinated to an explicit design model.** Mission topology establishes why spaces exist; authored or constrained modules establish local quality; pacing systems establish experiential rhythm; biome and decoration rules establish visual coherence; and automated validators prevent seeds that violate the intended experience. That hybrid, layered architecture is the safest path to procedural dungeons that remain replayable without advertising their procedural origins. citeturn277275search7turn304655view0turn304655view2turn527437view3