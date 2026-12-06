# open-shl validation

Read the current `README.md`, `.github/workflows/ci.yml`, `deploy.yml`, and scripts referenced below before running
checks. Commands here describe the repository inspected when this skill was created; the owning files take
precedence when they change. Run shell examples in Git Bash from the isolated checkout or snapshot.

## Preserve the active development session

`scripts/ci/analyze.sh` regenerates project configuration, code, and the sourcemap. Building another game also changes
`Generated/BUILD_CONFIG.luau`. Do this in a disposable snapshot or issue worktree that is not serving the user's Rojo
session. Never assume an analysis command is read-only.

For parallel issue work, each worker validates its own worktree and uses separate writable `Packages/`,
`DevPackages/`, `Generated/`, sourcemaps, build outputs, and scratch paths. Do not share writable dependency folders
through links: package type extraction can modify them. Local checks may run concurrently; coordinate access to
Studio so only one worker drives it at a time.

The existing `.claude/skills/studio-check/scripts/build-place.sh` can snapshot either a commit or `WORK`. Use `WORK`
to include uncommitted changes, or an exact commit after committing; a snapshot of `HEAD` omits uncommitted fixes.
Read the helper before use. It copies dependencies/generated asset modules from its source and mirrors or replaces
snapshot destinations. Resolve and verify a new, task-owned destination outside the source repository before
running it, and do not reuse a directory containing anyone else's work. Set `REPO` when the helper's location does
not identify the intended issue worktree. Its `WORK` copy list can change and does not necessarily cover every root
configuration file; verify that all issue changes and validation inputs reached the snapshot.

In a new worktree, install the pinned tools if missing, install Wally dependencies, and prepare generated modules
using the current CI's local preparation steps. `asphalt sync debug` generates asset modules from existing locked
IDs without uploading. Do not assume the CI's `UPLOAD_ASSETS=locked` wrapper is a purely local preparation command:
inspect `scripts/build/sync.sh` first; it currently invokes a cloud dry run before generating code. Do not run
`asphalt` with help or verbose flags because the Studio instructions warn that it can expose a key.

An example preparation sequence inside the isolated checkout, with the desired build variables already set:

```sh
wally install
sh scripts/build/code-gen.sh
asphalt sync debug
lune run scripts/build/config.lune.luau
sh scripts/sourcemap.sh
wally-package-types Packages --sourcemap sourcemap.json
wally-package-types DevPackages --sourcemap sourcemap.json
```

Use the current configuration scripts to select game/place variables from `deploy.yml`. Do not hard-code the place
count: legacy and modern variants both exist, and names differ between universes.

## Required evidence

| Check | Current entry point | What to verify |
| --- | --- | --- |
| Formatting | `stylua --check src scripts` | Format touched files; report pre-existing unrelated failures without bulk reformatting. |
| Lint | `sh scripts/ci/lint.sh` | Selene reports no errors or warnings. |
| Types | `sh scripts/ci/analyze.sh` | Run for each affected game/configuration; shared changes can affect all three games. |
| Runtime specs | A test-enabled build followed by Studio Play | Observe `[test] N passed, 0 failed`, not just a successful place build. |
| Place builds | `DRY_RUN=true lune run scripts/cd/publish.lune.luau` | Build the configured places without publishing. Clear inherited universe/place filters when checking all places. |
| Place structure | `lune run scripts/ci/check-place.lune.luau <place.rbxl>` | Run on every built place; expect `nothing wrong`. |
| Catalogue | `lune run scripts/util/check-catalogue.lune.luau <place.rbxl>` | Run on every built place, matching the current CI. |
| Runtime or visuals | Repository `studio-check` procedure | Reproduce the issue's scenario and inspect the intended result in an owned Studio window. |

`scripts/ci/run.sh` was only a stub when inspected; running it is not evidence that the checks above passed.
`scripts/build/init.sh` formats broadly, generates configuration, and syncs assets. Inspect it and its environment
before use; prefer the relevant individual steps to avoid unrelated edits or accidental uploads.

The type-check script pins and verifies Roblox definitions. Use its pin rather than an arbitrary installed editor
definition file. A generic default-game CI pass does not prove all affected games type-check. For changes involving
`IS_LEGACY`, features, or mode gates, cover the relevant configurations as well as checking unaffected behavior.

## Studio and regression checks

Read `.claude/skills/studio-check/SKILL.md` only when Studio work is needed. Before opening a newly built place, run
`check-place` on that artifact. Launch a uniquely named new window, record the process and Studio identity, and
target only that window. Stop Play and close only the owned window afterwards. Use available tools or Python in
place of the old `.ps1` window helpers while retaining their identity checks and avoiding OS-level input or focus.

For specs and harness testing, build with the relevant `TESTS_ENABLED`, `STORIES_ENABLED`, and `HARNESS_ENABLED`
flags. The deployment dry-run artifacts disable the harness and generally omit stories/specs, so they do not replace
a test-enabled Studio build. Discover current harness commands with its `list` operation; calls that directly
require modules through Studio MCP may use a different module cache from the live game.

For UI defects, exercise the reported interaction and capture the actual UI where possible. Do not claim visual
verification from property inspection alone. For saves/imports, use fabricated fixtures in the unpublished-place
harness, including existing migrated saves and repeat execution when a repair must be idempotent. Keep real player
identifiers and saved values out of artifacts.

If Studio, dependencies, or a required asset cannot be accessed, state exactly what was and was not verified. Keep
the affected issue pending rather than representing a place build as a runtime pass.

## Final diff and PR checks

Check both the working diff and staged changes. The repository excludes `.env`, `staging/`, `Generated/`, `.rbxl`
builds, `sourcemap.json`, `*.project.json`, and `asphalt.lock.toml` changes from ordinary bug-fix PRs. Do not force-add
ignored generated artifacts. Add source `.rbxm` assets only when they are part of the requested fix.

Compare the branch with current `main` and confirm that the PR contains the selected issue's work. Fill the live PR
template rather than copying a stale template into this skill. A useful CLI CI check after PR creation is
`gh pr checks <pr-number> --repo nightcycle/open-shl`; query the PR's current head and check status again after a
correction. Report external blocks and pending jobs separately from failures caused by the implementation.

Before merging, verify that the checks belong to the current PR head and have passed; use that SHA with
`gh pr merge --match-head-commit`. Merge dependencies first, verify the resulting merged state, then delete the
remote and local branches while preserving retained worktrees and their files. Check CI on the final merged `main`
commit as well, since individually passing PRs can still introduce an integration failure.
