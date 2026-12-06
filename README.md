# open-shl: Superhero Life

An open-source modernization of the Roblox games **Superhero Life**, **Superhero Life II** and **Superhero Life III**.
One codebase, written in strict [Luau](https://luau.org), builds all three games.

This README is for anyone who wants to work on the code, including people new to Roblox programming and AI coding
agents. Read [How the project fits together](#how-the-project-fits-together) first, then
[Getting started](#getting-started). If you want to fix a bug, [Contributing a bug fix](#contributing-a-bug-fix) says
what a pull request needs.

## How the project fits together

- **The game isn't edited in Roblox Studio.** The code lives in files in this repository. [Rojo](https://rojo.space)
  turns those files into a Roblox place file (`.rbxl`), or syncs them into a Studio session while you work. Changes
  made inside Studio are not saved back to the files.
- **One codebase builds three games.** Three build variables decide what a build is:
  - `GAME`: `shl1`, `shl2` (the default) or `shl3`.
  - `MODE`: `combat` (the default), `roleplay` or `private-server`.
  - `MAP`: which map is mounted, a folder under `lib/map`.
- **[deploy.yml](deploy.yml) lists the real places** and the variables each one is built with: SHL2's root,
  roleplay and private-server places, SHL3's root and roleplay places, and SHL1's root place. Each of those is the
  **legacy** place (`IS_LEGACY: true`), the game as it was played, and has a **modern** twin (`IS_LEGACY: false`) in the
  same universe where the game can be improved without changing the legacy one.
- **The build writes those variables into `Generated/BUILD_CONFIG.luau`.** Code finds out which game it's in only
  through `Shared/Definition/Game`. Every place holds the code of all three games, but each module only ever loads its
  own game's parts (see [Code for more than one game](#code-for-more-than-one-game)).

Where each folder ends up in the place:

| Folder in the repository | Where it is in the place | Runs on |
| --- | --- | --- |
| `src/server` | `ServerScriptService.Server` | the server |
| `src/client` | `StarterPlayer.StarterPlayerScripts.Client` | each player's device |
| `src/shared` | `ReplicatedStorage.Shared` | both |
| `Packages`, `DevPackages` | `ReplicatedStorage.Packages`, `ReplicatedStorage.DevPackages` | both (installed by Wally) |
| `Generated` | `ReplicatedStorage.Generated` | both (written by scripts, never edited by hand) |
| `data/shl-N` | `ServerScriptService.Data` | the server |
| `lib/...` | the map, characters, props, scenes, lighting and terrain of the game being built | |

## Getting started

### What you need

- **Roblox Studio** with the **Rojo** plugin, version 7.7 to match [rokit.toml](rokit.toml).
- **Git**. On Windows, use **Git Bash**: every script here is a `sh` script. Windows is the tested setup, and CI runs on
  it too; some tools in `rokit.toml` may only ship Windows builds.
- **[Rokit](https://github.com/rojo-rbx/rokit)**, which installs the project's other tools at the versions pinned in
  [rokit.toml](rokit.toml): Rojo, Lune (runs the `.lune.luau` scripts), Wally (packages), StyLua (formatting), Selene
  (linting), luau-lsp (type checking), asphalt (assets) and a few more.
- Recommended: **VS Code** with the **Luau Language Server** extension, and the **UI Labs** Studio plugin to view UI
  stories.

### First build

```sh
git clone https://github.com/nightcycle/open-shl.git
cd open-shl
rokit install
sh scripts/build/init.sh
```

`init.sh` writes the project file, generates code, installs packages, prepares the images and sounds for Studio,
formats the code and builds `project.rbxl`. With no variables set, that's SHL2's combat place.

Then:

1. Open `project.rbxl` in Studio.
2. Run `rojo serve` in a terminal and press **Connect** in the Rojo plugin. From now on, a saved file shows up in
   Studio.
3. Press **Play**. The Output window should show `[boot] server ok (shl2)` and `[boot] client ok (shl2)`. A line saying
   saves are kept in memory only is normal: an unpublished place has no data stores.

Local work needs no keys. [.env.example](.env.example) lists the ones maintainers use; if you ever need one, copy it to
`.env`, which git ignores. Never commit `.env`.

### In VS Code

Opening the folder runs the `init` task: it installs the tools and packages, then prepares the images, sounds and
animations for Studio. VS Code asks once whether to allow tasks that start on their own. Its Git Bash terminal loads
`.env`, if you have one, and these shortcuts from [scripts/init-terminal.sh](scripts/init-terminal.sh). Run them from
the repository root:

| Shortcut | What it does |
| --- | --- |
| `install-deps` | Installs the tools and packages (`scripts/build/install-deps.sh`). |
| `sync` | Prepares the images, sounds and animations for Studio (`scripts/build/sync.sh`). |
| `sourcemap` | Writes `sourcemap.json`, which the editor and the type checker read (`scripts/sourcemap.sh`). |
| `build` | Builds `project.rbxl` from the current project file (`scripts/build/rbxl.sh`). |
| `unpack <file.rbxm>` | Splits a Roblox model file into files Rojo can read (`scripts/util/unpack-rbxm.lune.luau`). |

### Building another game or place

```sh
eval "$(UNIVERSE=shl3 PLACE=root lune run scripts/build/env.lune.luau)"
sh scripts/build/init.sh
```

The first line sets, for this terminal only, every variable [deploy.yml](deploy.yml) builds that place with. The second
builds `project.rbxl` as that place. Restart `rojo serve` after switching. Universes are `shl1`, `shl2` and `shl3`;
places are the names under each universe in `deploy.yml` (`root`, `roleplay`, `private-server`, and their modern twins
such as `modern-root`).

### Build switches

Set any of these in the terminal before a build, for example `TESTS_ENABLED=true sh scripts/build/init.sh`.

| Variable | Default | What it does |
| --- | --- | --- |
| `GAME` | `shl2` | Which game is built. |
| `MODE` | `combat` | Which mode the place plays. |
| `MAP` | `roblox-city` | The folder mounted from `lib/map`, `lib/lighting` and `lib/terrain`. |
| `IS_LEGACY` | `true` | `true` builds the game as it was played. `false` builds a modern place: code gates improvements behind `BUILD_CONFIG.IS_LEGACY`, and the place sends players to the `modern-` places of its universe. |
| `PVP_ENABLED`, `ENERGY_ENABLED`, `QUESTS_ENABLED`, `MODE_SELECT_ENABLED` | on in `combat`, off otherwise | Combat rules a place can override. |
| `TESTS_ENABLED` | `false` | The server runs every spec before it starts and prints `[test] N passed, M failed`. |
| `STORIES_ENABLED` | `true` locally, `false` in published places | Keeps the UI Labs stories and the specs in the build. |
| `HARNESS_ENABLED` | follows `STORIES_ENABLED`; always off when published | A dev-only bridge AI agents use to drive a running game. |
| `SUIT_GLITCH_ENABLED` | `true` in SHL2 only | SHL2's suit glitch: either identity can wear items made for the other. |

### Release configuration with rollout

The production workflow builds every selected place first, then uses the pinned version of
[rollout](https://github.com/nightcycle/rollout) to plan and apply the release. `deploy.yml` remains the source of
build variables and destination IDs. `rollout/shl1`, `rollout/shl2`, and `rollout/shl3` manage experience activation,
Team Create, place files, passes, developer products, and badges through Open Cloud API keys. Every source and
generated project requires `auth: key-only`; the workflow needs no Roblox login cookie.

Localization stays untouched: languages, translations, source language, and their state bindings are absent from
the release projects. Other cookie-only properties, including avatar settings, genre, friends-only access, paid
access, private-server availability, server fill, reserved slots, and place copying, also remain unmanaged. Change
those through Creator Dashboard. Omitting these settings does not reset their values on Roblox.

Each project's `bindings.json` adopts existing Roblox IDs. Keep a label stable when editing its settings. Renaming
one requires a matching `rollout state mv` before deployment; changing or removing an adopted binding requires
reconciling state first. New resources can be added to the project, but automated releases do not enable rollout's
purchase or spending flags. Never substitute newly created pass/product IDs for the ones existing players own.

State stays in rollout's own data store inside each experience, separate from player saves. On the first release,
the workflow adopts the checked-in IDs only when no rollout state exists. Existing state must match those IDs;
an empty, conflicting, or unsettled state stops the release rather than resetting it. A remote binding absent from
the source project also stops every selected release before any plan or write, including `PLACE` releases. In
particular, state that previously managed localization needs manual reconciliation first: inspect and back up the
state, then deliberately forget only the unmanaged bindings without deleting the Roblox resources. The workflow
never performs that migration automatically. Every writer of that state must use the same serialized `cd` workflow,
or wait until it is idle before a manual state operation.

The workflow still publishes only from `production`. A `DRY_RUN=true` run builds and generates the rollout projects
locally without running a plan, touching remote state, or applying changes. `UNIVERSE` selects an experience.
`PLACE` restricts changes to that place and preserves all other resource labels/settings. Without `PLACE`, the
release also applies the selected experiences' managed settings. `version_type: saved` uses a separate generated
project with a saved-version override; it does not put that place version live. All plans must succeed without
skipped properties before the first resource update. Plans, state snapshots, and apply reports are retained as
workflow artifacts; an interrupted apply can have completed some updates, so inspect its reports before retrying.

Before the first production release, create one user-owned Open Cloud key using the
[Creator Dashboard API key setup](https://create.roblox.com/docs/cloud/auth/api-keys), or reuse an existing key with
the permissions below. Save it as this GitHub Actions repository secret:

| Secret | Experience targets |
| --- | --- |
| `PUBLISH_ROBLOX_API_KEY` | SHL1 `100160368`, SHL2 `197125125`, and SHL3 `711879870` |

The same key handles all three experiences, including the group's SHL3; its owning account needs the necessary
group permissions. Select all three experiences in every API system that supports experience restrictions. Use
the same `PUBLISH_ROBLOX_API_KEY` environment variable for terminal releases. Legacy systems do not advertise
experience targets and apply to resources the account can manage; those grants cannot all be confined to these IDs.

The following operations cover the current projects and rollout 0.9.0's endpoints. API system and operation names
combine into scopes, for example `game-pass:read`. See Roblox's
[scope catalog](https://create.roblox.com/docs/cloud/reference/scopes.md).

| API system | Operations | Used for |
| --- | --- | --- |
| `universe-places` | `write` | Upload saved or published place versions |
| `universe.place` | `read` | Read place-version history |
| `legacy-universe` | `manage` | Read/update experience activation |
| `legacy-team-collaboration` | `manage` | Read/update Team Create |
| `game-pass` | `read`, `write` | Read/update passes |
| `developer-product` | `read`, `write` | Read/update developer products |
| `legacy-universe.badge` | `write`, `manage-and-spend-robux` | The documented scopes for updating badge configuration; see below |
| `universe-datastores.objects` | `read`, `create`, `update`, `delete` | Read/write rollout state and acquire/release its lock |

Restrict the data-store permissions to the store named **`rollout`** within each selected experience. Its entries
are `state` and `lock`; no player-save store access is needed. Deleting the lock requires the `delete` operation.
Add `universe-datastores.versions:list` on that same store only if you also need `rollout state history`. The release
path does not list stores or entries and does not require those permissions. Roblox documents named-store access
in its [data-store guide](https://create.roblox.com/docs/cloud/guides/data-stores).

Roblox's [badge PATCH reference](https://create.roblox.com/docs/cloud/reference/features/badges.md) and the pinned
spec list both badge scopes above, while the scope catalog describes `write` as granting updates. The narrower
grant has not been verified against Roblox here; the table follows the endpoint's documented list. Having a scope
does not make this workflow create paid badges: releases never pass rollout's purchase or spending flags.

The pinned place endpoint is `POST /universes/v1/{universeId}/places/{placeId}/versions`, documented with
`universe-places:write` for both version types in the
[Places reference](https://create.roblox.com/docs/cloud/reference/features/places.md). The newer Assets API guide's
`universe:publish` scope belongs to a different endpoint and does not replace the pinned endpoint's grant.

`rollout doctor --project rollout/<game> --env production --offline` validates configuration without requests.
Version 0.9.0 also lists read scopes for resource kinds this project does not use and includes creation scopes in
its write report; use the table above for this release's permissions rather than granting that entire list.
Preflight requires the shared key, reads all selected experiences' states, adopts missing state, and reviews every
live plan before applying. Local checks cannot verify a production key's grants. Run
`lune run scripts/ci/rollout.spec.lune.luau` for offline regressions using fabricated keys and local state only.

### Preparing a production release

Use the [create-release skill](.agents/skills/create-release/SKILL.md) to prepare all changes currently merged into
`main` as a versioned release candidate. It writes `releases/vX.Y.Z.md` with the pinned main commit and release
notes, then opens a PR into `production` for a human to review and merge. The skill never merges that PR or enables
auto-merge. Use **Create a merge commit** for the production PR; squash/rebase loses the pinned source ancestry and
is rejected before deployment. Unmerged feature PRs are excluded.

Production PR CI validates the proposed merge, immutable release notes, source snapshot, and version. A production
push repeats that validation before publishing any Roblox place. After the entire deployment succeeds, the `cd`
workflow tags the deployed production commit and creates its GitHub release from the reviewed notes. Only that
post-deployment job receives `contents: write`; it uses GitHub's built-in token and needs no new release secret.

Failed deployments do not create a release. Retry the original production push workflow after resolving a failure;
its release step safely reuses an identical tag/release and refuses to overwrite different metadata. Manual CD
dispatches retain their existing place/build behavior and do not create GitHub releases. Local preparation uses
`DRY_RUN=true` only. The metadata regression suite runs with
`python -B -m unittest discover -s scripts/ci -p 'test_release.py' -v`.

## Project layout

```text
src/
  client/    runs on each player's device: services, the React UI, client halves of abilities, props and effects
  server/    runs on the server: services, saves, imports from the old games, server halves
  shared/    required by both sides: definitions, types, utilities, shared halves
lib/         models: maps, characters and clothing, props, scenes, lighting, terrain (a folder per game)
data/        data tables the server reads, a folder per game
asset/       images, sounds and animations, named for the code by asphalt (Generated/Image, Audio, Animation)
scripts/     build/ builds, ci/ checks, cd/ publishes, util/ one-off tools
.github/     ci.yml checks every push and pull request, cd.yml publishes
deploy.yml   the places that are published and how each is built
```

Inside `src/client`, `src/server` and `src/shared`:

| Folder | What's in it |
| --- | --- |
| `Service/` | The systems that run the game, one module or folder each. Started in order by `Definition/Service.luau` on each side. |
| `Definition/` | Rules and data written as tables: items, prices, remotes, transitions. No state. |
| `Type/` | Types, and validators that check values at runtime. |
| `Util/` | Small helpers with no state. |
| `React/` (client) | UI components, contexts and hooks. |
| `Ability/`, `Prop/`, `VFX/` | Powers, held items and effects, each split into client, server and shared halves. |
| `Builder/`, `Constructor/` (shared) | Ways to build complex values step by step. |
| `Harness/` | The dev-only bridge for agents. Never in a published place. |

### Where to find things

| To change... | Look in |
| --- | --- |
| a power | `src/{shared,server,client}/Ability`, its row in `shared/Definition/Power`, its sounds and animations in `shared/Definition/VFXAsset` |
| a menu or the HUD | `src/client/React/Component/<Name>` and the story beside it |
| what a client may ask the server for | `shared/Definition/Remote.luau` |
| items, clothing, the character creator | `lib/character/shl-N`, `shared/Definition/Appearance`, `shared/Definition/CharacterEditor` |
| prices, game passes, products | `shared/Definition/Product` |
| what's saved for a player | `server/Definition/Store`, `server/Service/Session` |
| importing saves from the old games | `server/Service/LegacyImport` |
| which features a game has | `FEATURES` in `shared/Definition/Game.luau` |
| the order services start in | `Definition/Service.luau` in `src/server` and in `src/client` |
| the map | `lib/map/<map>` |
| images, sounds, animations | `asset/` and [asphalt.toml](asphalt.toml) |

## Writing code

### Every file

Every module starts with `--!strict` and these section comments, in this order, even when a section is empty:

```lua
--!strict
-- Services
local Players = game:GetService("Players")
-- Packages
local ServiceLocker = require("@game/ReplicatedStorage/Packages/ServiceLocker")
-- Modules
local GameDefinition = require("@game/ReplicatedStorage/Shared/Definition/Game")
-- Types
local CombatType = require("@game/ReplicatedStorage/Shared/Type/Combat")
type TeamId = CombatType.TeamId
-- Constants
-- Variables
-- References
-- Private Functions
-- Class
```

- **Requires are paths in the place**, starting at `@game`: `@game/ReplicatedStorage/Shared/...`. A module requires its
  own children as `@self/<Child>`.
- **Names**: PascalCase for modules, folders and types; camelCase for local variables and functions; UPPER_SNAKE_CASE
  for constants; a leading underscore for private fields (`_Connections`).
- **Comments** are short, lower-case sentences that say why something is the way it is, or what a value means. Write
  them like the ones around them. If your change makes a comment wrong, fix the comment.
- **Match the code around your change**, even where you'd write it differently. StyLua sets the formatting (tabs, 120
  columns, sorted requires); Selene and luau-lsp catch the rest.

### Services

A service is a module that returns `ServiceLocker(init, destroy)`. Look at
[src/server/Service/Alert.luau](src/server/Service/Alert.luau) for a short one.

- `init` builds the service, with `IsInitialized = true`. `destroy` disconnects and clears everything.
- A method asserts that every service it uses is initialized before it uses it:
  `assert(TeamService.IsInitialized, "the team service isn't initialized")`.
- A new service gets an entry in `Definition/Service.luau` on its side. Services start top to bottom, so put it below
  the ones it needs. `IsFeatured = FEATURES.<Name>` leaves it out of the games that don't have that feature.

### Client and server

- Every remote is declared in [src/shared/Definition/Remote.luau](src/shared/Definition/Remote.luau), with a validator
  for what it carries and a rate limit.
- The server never trusts a client. Check every value a client sends, and decide on the server what happens: damage,
  money, what's saved.

### Code for more than one game

Shared code runs in all three games. When the games need to differ:

- **A whole module differs**: make it a folder. Its `init.luau` picks the game's version with `GameDefinition.pick`,
  and `SHL1.luau`, `SHL2.luau` and `SHL3.luau` sit beside it. Only the built game's file is ever required.

  ```lua
  local CATALOGUE = GameDefinition.pick({
  	shl1 = function()
  		return require("@self/SHL1")
  	end,
  	shl2 = function()
  		return require("@self/SHL2")
  	end,
  	shl3 = function()
  		return require("@self/SHL3")
  	end,
  })
  ```

- **One value differs**: `GameDefinition.tune(default, { shl3 = otherValue })`.
- **A game has a feature or not**: `GameDefinition.FEATURES.<Name>`.
- **Models, data and assets**: a folder per game, named `shl-1`, `shl-2` and `shl-3`. What several games use goes in
  `core`.
- **Numbers like damage, prices and cooldowns** come from the old games. Don't change them unless that's the bug.

### Other house rules

- A module that only one other module requires becomes that module's child: turn the parent into a folder with an
  `init.luau` and put the child inside.
- A UI Labs story sits in the folder of what it shows (`AlertStrip/init.luau` + `AlertStrip/AlertStrip.story.luau`), not
  beside it.
- Builders don't change: every method returns a new builder, so calls chain.
- **Never edit `Generated/`.** `PseudoEnum.luau` comes from [pseudo-enum.toml](pseudo-enum.toml), `BUILD_CONFIG.luau`
  from the build variables, and `Image`, `Audio` and `Animation` from [asphalt.toml](asphalt.toml). `init.sh` writes
  all of them again.
- **Saves**: every game saves its players to the `PlayerSave` data store. Never rename a data store, a key or a field
  players already have. Changing what a save holds means a new save version with a step that brings old saves forward
  (`server/Definition/Store`). The old games' data stores are only ever read, to bring a player's save over once.
- **Assets**: add the file under `asset/` and asphalt names it in `Generated/`. Uploading is the maintainers' job. An
  animation only plays in games owned by whoever uploaded it, so SHL1 and SHL2 (a user's games) and SHL3 (a group's)
  use different uploads; [asphalt.toml](asphalt.toml) explains how.

## Checking your work

| Check | Command | Passes when |
| --- | --- | --- |
| Formatting | `stylua src scripts` | it changes nothing (`stylua --check src scripts`) |
| Lint | `sh scripts/ci/lint.sh` | 0 errors, 0 warnings |
| Types | `sh scripts/ci/analyze.sh` | no errors. The first run downloads Roblox's type definitions. It checks the game the terminal is set to, so switch games and run it again for each game you touched. |
| Specs | `TESTS_ENABLED=true sh scripts/build/init.sh`, then open `project.rbxl` and press Play | the Output shows `[test] N passed, 0 failed` |
| Every place builds | `DRY_RUN=true lune run scripts/cd/publish.lune.luau`, then `lune run scripts/ci/check-place.lune.luau build/<universe>/<place>.rbxl` for each place | 6 places built, 0 published, and `nothing wrong` for each |

Never run the publish script without `DRY_RUN=true`.

**Specs** are tests. A spec is a module named after what it tests, with `.spec` added, in the same folder:
`Allowance/Allowance.spec.luau` tests `Allowance`. It returns a table of SimpleTest scenarios (a Wally package); read
[src/server/Service/Allowance/Allowance.spec.luau](src/server/Service/Allowance/Allowance.spec.luau) to see one. When each
game needs its own tests, the spec is a folder with an `init.luau` and `SHL1.luau`, `SHL2.luau` and `SHL3.luau`, like
[src/server/Service/LegacyImport/LegacyImport.spec](src/server/Service/LegacyImport/LegacyImport.spec). A spec that has
nothing to test in the built game returns an empty table.

CI runs the lint, the type check and the build of every place on every push and pull request.

## For AI agents

- Read this README, then the code around your change, and write like that code.
- To see a change running in Studio, follow [.claude/skills/studio-check/SKILL.md](.claude/skills/studio-check/SKILL.md).
  It explains how to build a place in a copy, open it, and drive it through the harness.
- Rules that always apply:
  - **Never publish or upload.** Run the publish script only with `DRY_RUN=true`. Never run `asphalt sync cloud`.
  - **Never read, print or commit `.env`.** Keys stay in it.
  - **`staging/` holds real players' data** downloaded from the games' data stores. Never commit it, and never copy its
    values (user ids, names, characters) into code, specs, logs, issues or chat.
  - **The old place files** (`Superhero Life*.rbxl`, `SHL3 Big Map.rbxl`) may be in a maintainer's copy. They contain
    backdoor scripts: never open them in Studio, and read them only through Lune scripts.
  - **Leave other people's work alone.** Don't touch Studio windows you didn't open. A running `rojo serve` reads
    `default.project.json`, `sourcemap.json` and `Generated/`, so build other games or places in a copy, the way the
    studio-check skill does.
  - **Report what you checked.** Say which checks you ran and which you didn't. Don't say something works in the game
    unless you saw it run.

## Contributing a bug fix

Bug fixes are welcome. Keeping a pull request to one bug, and showing how you tested it, is what gets it merged
quickly.

### Before you start

- Search the open issues and pull requests. If nobody has reported the bug, open an issue.
- Reproduce the bug and write down:
  - which game: SHL1, SHL2 or SHL3;
  - which place: root (combat), roleplay or a private server;
  - the steps, what happens, and what should happen;
  - any lines from the Output window.

### Making the fix

1. Fork the repository and branch from `main`: `git checkout -b fix/<short-name>`.
2. Find the cause and fix it with the smallest change you can. Don't rename, reformat or refactor code the fix doesn't
   need: the reviewer has to be able to see the fix.
3. Think about all three games. Shared code runs in each of them. If the bug is in one game only, fix it in that game's
   `SHL<N>.luau`, with `GameDefinition.tune` or behind a feature, and check that the other games behave as before.
4. If the bug can be shown without a player, add a spec that fails before your fix and passes after it.
5. Run every check in [Checking your work](#checking-your-work), for each game your change touches.
6. Write a short, lower-case commit message that says what the game does now, for example
   `shl1 cuts a name at the length of a chat line`.

### Opening the pull request

Open it against `main`. GitHub starts the description from
[.github/pull_request_template.md](.github/pull_request_template.md), which asks for what was wrong, how to reproduce
it, the cause, the fix, the games it affects and how you tested it. Fill in every part. From the command line
(`gh pr create`), write the description under the same headings.

### What gets a pull request sent back

- It changes a data store, a save key or field, a remote's name, or how saves from the old games are imported, without
  an issue that agreed on it first.
- It includes `.env`, `Generated/`, a `.rbxl` file, `staging/`, `sourcemap.json`, a `*.project.json` or changes to
  `asphalt.lock.toml`.
- It mixes the fix with unrelated changes.
- CI fails.
- It changes a number from the old games that isn't the bug.

Merging a fix doesn't put it in the live games: maintainers publish from the `production` branch.

### Repairing existing saves

Use `server/Definition/Store` migrations when a saved document changes shape. SHL2 version 5 adds
`AppliedPatches`, the completion ledger for repairs that run after loading and initial legacy conversion, before
the player gets a session. The data store name and player keys stay the same.

Add a module to `server/Definition/SavePatch/<Game>` and append it to that game's `Conversion` or `General` list.
Conversion patches repair earlier imports using the old stores as context; general patches repair current saves
without importing old data again. Each patch has a permanent unique `Id` and an `Apply(save, context)` function
that edits the supplied draft and returns a `Result`. Conversion patches run first, in list order, followed by
general patches. Never rename or reuse an applied ID; a later correction gets a new one.

`context.Read(store)` reads a legacy store through the data service and caches it for that load. It never writes to
the old store. `context.PriorImportVersion` says which conversion pass the save had before this load; zero means
the initial conversion just ran. A repair must match characters by ID, preserve unrelated fields and subsequent
edits, and leave characters without trustworthy old context alone. Errors and thrown exceptions discard the whole
batch and leave it pending for the next join. Completed IDs and repaired fields are saved in the same document,
so later joins skip them and do not read their old stores again.

The first SHL2 repair restores the absence of eyes/mouth when the old identity omitted them and the current identity has
the neutral default. Non-default choices stay. Historical saves have no face-edit history, so an intentionally
chosen neutral face is indistinguishable from an unwanted one; this repair restores the old absence in that case.
Edits made after the repair, including choosing neutral again, are protected by its completion marker. New imports
already preserve absence and mark this repair complete without another legacy read.

The next SHL2 conversion repair recovers valid original character slots beyond the former raw index limit of 20.
It appends only missing IDs, leaves current characters and the active selection intact, and never restores deleted
ordinary slots. Recovered names/backstories pass through the same filter as initial imports. New imports preserve
every valid existing slot; the live editor still requires an existing slot ID and only grants new slots up to the
player's entitlement limit.

SHL1 and SHL3 currently have empty patch lists and keep their existing save formats. Before adding their first
patch, add the ledger to that game's schema, default and version migration. Specs for the runner and repairs live
under `server/Util/SavePatch`; use fabricated saves and an unpublished Studio place for validation.

## License

[Apache License 2.0](LICENSE).
