---
name: create-release
description: Prepare an open-shl release from everything currently merged into main, write release notes, validate deployment readiness, and open a PR into production for human review. After a human merges it, CI deploys Roblox and creates the GitHub release/tag. Never merge or enable auto-merge on a production PR.
---

# Prepare an open-shl release

Create a reviewed release candidate for `nightcycle/open-shl` from the current remote `main`, with release notes and
a PR targeting `production`. A human decides when to merge. The production workflow then deploys the configured
Roblox places and creates the corresponding GitHub release/tag only after deployment succeeds.

## Boundary

- Never merge a PR into `production`, enable its auto-merge, enqueue it for merging, push directly to production,
  or run a real deployment. This applies even when every check passes. The `pr-issue` skill's automatic merge rule
  is for issue PRs into `main` and does not apply here.
- Do not create/publish a GitHub release or tag while preparing the candidate. The post-deployment job owns that.
- Creating this skill is not invoking it: only prepare an actual production PR when the user asks to create a release.
- Do not incorporate unmerged issue branches, including intentionally deferred PRs. Release what is actually in main.
- Keep `.env`, player data, credentials, asset uploads, and other people's work out of the process. Do not alter
  repository secrets or Roblox settings merely to make a preflight pass.

## Establish the candidate

1. Read repository instructions, `README.md`, `deploy.yml`, `.github/workflows/{ci,cd}.yml`, and
   `scripts/cd/release.py`. Use the actual publisher on main, whether rbxcloud or rollout; do not assume an unmerged
   tooling PR is installed. Discover GitHub tools; authenticated `gh` is the fallback when no connector suffices.
2. Verify the remote and working state, then fetch `main`, `production`, and tags. Record their exact SHAs. Use an
   isolated worktree so building and generating files cannot disturb an active Rojo/Studio session.
   Verify that repository policy allows **Create a merge commit** for the eventual human merge. Squash/rebase merges
   lose the pinned source ancestry and are not supported by this release protocol. If policy disallows merge
   commits, report that blocker instead of changing repository settings.
3. Check open PRs targeting production and existing GitHub releases/tags. Reuse a matching candidate rather than
   opening duplicates; ask if an existing release PR represents a different scope/version. If production already
   contains all of main, report that there are no new changes instead of inventing a release.
4. Use a requested stable `vMAJOR.MINOR.PATCH` version. If none was supplied, default to the next patch after the
   highest existing stable tag and state that choice. Never reuse or move a published tag. Ask about a version only
   when no stable baseline exists or the requested tag conflicts with an existing release.
5. Create `release/<tag>` from the pinned remote main in a separate worktree. Its only new content should be the new
   release record. Reconcile production-only code changes through normal review before promoting a snapshot that
   would lose or alter them. Do not rewrite production history or silently resolve meaningful conflicts.

## Write notes from the complete change set

Inspect the commits, merged PRs, and actual code differences between production and the pinned main. Include the
whole unreleased change set, not just the most recent chat or batch of PRs. Explain player-visible changes, affected
games/modes, fixes, data conversions/repairs, and deployment requirements. Link relevant PRs and state known
limitations. Do not claim a change was deployed merely because it merged into main.

Add exactly one immutable `releases/<tag>.md` with this structure:

```markdown
# v1.0.1

Source: <full pinned main commit SHA>

## Changes

- Describe the resulting behavior and link its PR.

## Deployment notes

- Document data repairs, required configuration, or known limitations when applicable.
```

Use the chosen version in both filename and heading, and an actual 40-character SHA for `Source`. The file body
after the source line becomes the GitHub release notes. Keep previously published release files unchanged.

## Validate and open the production PR

- Verify the deployment workflow validates release metadata before publishing and its GitHub release job depends
  on successful deployment. The job must tag the deployed production commit with `contents: write`; ordinary CI
  and deployment preflight use read access. Missing/broken tooling needs a reviewed prerequisite fix on main, not
  an improvised live publish or a claim that the release is ready.
- Inspect required secret **names** from the current workflow and check their presence without reading values.
  Check documented API access and any available read-only diagnostics. Missing secrets/scopes are release blockers.
  Secret presence and a build do not prove live credential permissions; report any unverified permissions clearly.
- Run the current CI regression checks and a complete `DRY_RUN=true` build with inherited universe/place filters
  cleared, then structure/catalogue checks for every configured place. No asset uploads or real publisher calls.
  Use the repository validation instructions for affected type/runtime requirements; reuse current-main evidence
  when it still applies, and rerun checks affected by candidate changes.
- Review the candidate's merge into production in an isolated checkout. `release.py check --base <production SHA>
  --head <candidate merge SHA> --remote` validates its notes, source tree, and existing GitHub metadata read-only.
  Use full SHAs. The production PR's `release-check` job repeats this against GitHub's actual merge result.
- Commit the release record and push only `release/<tag>`. Recheck remote main before handoff: if it moved, update
  the candidate and notes to include the newly merged work, then rerun relevant checks. Do not force-update a
  reviewed candidate without first inspecting its state and other contributors' changes.
- Open or update one PR with **base `production`**, using a body file or structured argument. Include the version,
  pinned main SHA, production baseline, release notes, validation, and deployment prerequisites. Never use auto-merge.
  Clearly instruct the human to select **Create a merge commit**, not squash or rebase.
  If credentials, external access, or checks block readiness, keep it draft and identify the blocker.
- Inspect checks on the latest head. Debug code or metadata failures, push corrections, and recheck. Do not bypass
  failing/pending checks or call a dry run a successful live release. When ready, leave the PR open for human review.

Do not delete the release branch before merge. If a later task asks for post-merge cleanup, confirm the human merge,
successful deployment/release, and exact branch identity before deleting it; never delete main or production.

## Handoff

Report the production PR, version, pinned main SHA, release-note path, check results, and any remaining readiness
limits. Explicitly state that the PR is open and no deployment, tag, or GitHub release was performed by the agent.
Include the human's required **Create a merge commit** method in the handoff.
After a human merges it, the `cd` workflow performs deployment and then release publication; its reports provide the
actual success/failure evidence. Failed or partial deployments must not be described as a completed release.
