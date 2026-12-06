"""Validate reviewed release notes; publish GitHub metadata after production deployment."""

import argparse
import json
import os
from pathlib import PurePosixPath
import re
import subprocess
import sys
from dataclasses import dataclass


VERSION = re.compile(r"v(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)")
SHA = re.compile(r"[0-9a-f]{40}")


@dataclass(frozen=True)
class Release:
    tag: str
    source: str
    commit: str
    notes: str


def command(*args, payload=None, missing=False):
    result = subprocess.run(args, input=payload, text=True, encoding="utf-8", capture_output=True)
    if result.returncode:
        if missing and "(HTTP 404)" in result.stderr:
            return None
        raise RuntimeError(result.stderr.strip() or result.stdout.strip() or f"{args[0]} failed")
    return result.stdout.strip()


def git(*args):
    return command("git", *args)


def validate(base, head):
    # Resolve full commits first, so revision-like arguments cannot become options to later commands.
    if not SHA.fullmatch(base) or not SHA.fullmatch(head):
        raise RuntimeError("base and head must be full commit SHAs")
    git("cat-file", "-e", f"{base}^{{commit}}")
    git("cat-file", "-e", f"{head}^{{commit}}")
    entries = git("diff", "--name-status", "--no-renames", base, head, "--", "releases/")
    added = []
    for entry in entries.splitlines():
        status, path = entry.split("\t", 1)
        name = PurePosixPath(path)
        if name.parent.as_posix() != "releases" or name.suffix != ".md":
            continue
        if not VERSION.fullmatch(name.stem):
            continue
        if status != "A":
            raise RuntimeError(f"published release notes must not be changed: {path}")
        added.append((name.stem, path))
    if len(added) != 1:
        raise RuntimeError("a production release must add exactly one releases/vX.Y.Z.md file")
    tag, path = added[0]
    content = git("show", f"{head}:{path}")
    lines = content.splitlines()
    if len(lines) < 5 or lines[0] != f"# {tag}" or lines[1] != "":
        raise RuntimeError(f"{path} must start with '# {tag}', a blank line, and 'Source: <main SHA>'")
    source = lines[2].removeprefix("Source: ")
    if lines[2] != f"Source: {source}" or not SHA.fullmatch(source) or lines[3] != "":
        raise RuntimeError("release notes need a full source SHA and a blank line before their body")
    notes = "\n".join(lines[4:]).strip()
    if not notes or not any(line.strip() and not line.startswith("#") for line in lines[4:]):
        raise RuntimeError("release notes must describe the changes")
    try:
        git("merge-base", "--is-ancestor", source, head)
    except RuntimeError as error:
        raise RuntimeError("production releases require Create a merge commit; squash/rebase loses the pinned source ancestry") from error
    # A release promotes the pinned main tree; only release records may be added around it.
    changed = git("diff", "--name-only", source, head).splitlines()
    if any(not path.startswith("releases/") for path in changed):
        raise RuntimeError("release code differs from its pinned main source; reconcile production/main first")
    existing = git("tag", "--list")
    version = tuple(map(int, VERSION.fullmatch(tag).groups()))
    for other in existing.splitlines():
        match = VERSION.fullmatch(other)
        if not match:
            continue
        if other == tag and git("rev-parse", f"refs/tags/{tag}^{{commit}}") == head:
            continue  # a retry may find the exact tag created by its first attempt
        if tuple(map(int, match.groups())) >= version:
            raise RuntimeError(f"{tag} must be newer than existing stable tag {other}")
    return Release(tag, source, head, notes)


def api(repo, method, path, data=None, missing=False):
    args = ["gh", "api", "--method", method, f"repos/{repo}/{path}"]
    if data is not None:
        args += ["--input", "-"]
    raw = command(*args, payload=json.dumps(data) if data is not None else None, missing=missing)
    return json.loads(raw) if raw is not None else None


def remote_tag(repo, tag):
    ref = api(repo, "GET", f"git/ref/tags/{tag}", missing=True)
    if ref is None:
        return None
    obj = ref["object"]
    for _ in range(8):
        if obj["type"] == "commit":
            return obj["sha"]
        if obj["type"] != "tag":
            break
        obj = api(repo, "GET", f"git/tags/{obj['sha']}")["object"]
    raise RuntimeError(f"{tag} does not resolve to a commit")


def preflight(repo, release):
    target = remote_tag(repo, release.tag)
    if target is not None and target != release.commit:
        raise RuntimeError(f"{release.tag} already targets another commit")
    existing = api(repo, "GET", f"releases/tags/{release.tag}", missing=True)
    if existing is not None and (
        target != release.commit
        or existing.get("draft")
        or existing.get("prerelease")
        or existing.get("body", "").strip() != release.notes
    ):
        raise RuntimeError(f"{release.tag} already has different release metadata; nothing was overwritten")
    return existing


def publish(repo, release):
    existing = preflight(repo, release)
    if existing is not None:
        return existing["html_url"]
    if remote_tag(repo, release.tag) is None:
        try:
            api(repo, "POST", "git/refs", {"ref": f"refs/tags/{release.tag}", "sha": release.commit})
        except RuntimeError:
            if remote_tag(repo, release.tag) != release.commit:
                raise
    if remote_tag(repo, release.tag) != release.commit:
        raise RuntimeError("the release tag changed before publication")
    payload = {
        "tag_name": release.tag,
        "target_commitish": release.commit,
        "name": release.tag,
        "body": release.notes,
        "draft": False,
        "prerelease": False,
        "make_latest": "true",
    }
    try:
        return api(repo, "POST", "releases", payload)["html_url"]
    except RuntimeError:
        # A lost response or a concurrent retry must not create or edit a second release.
        existing = preflight(repo, release)
        if existing is None:
            raise
        return existing["html_url"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("check", "publish"))
    parser.add_argument("--base", required=True)
    parser.add_argument("--head", required=True)
    parser.add_argument("--repo", default=os.environ.get("GITHUB_REPOSITORY", "nightcycle/open-shl"))
    parser.add_argument("--remote", action="store_true", help="also check existing GitHub tags/releases (read only)")
    args = parser.parse_args()
    if args.mode == "publish" and not (
        os.environ.get("GITHUB_ACTIONS") == "true"
        and os.environ.get("GITHUB_EVENT_NAME") == "push"
        and os.environ.get("GITHUB_REF") == "refs/heads/production"
        and os.environ.get("GITHUB_SHA") == args.head
    ):
        raise RuntimeError("publication is restricted to the production push workflow after deployment")
    release = validate(args.base, args.head)
    if args.mode == "publish":
        print(publish(args.repo, release))
    else:
        if args.remote:
            preflight(args.repo, release)
        print(f"{release.tag}: notes and source {release.source} verified for {release.commit}")


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, KeyError, ValueError) as error:
        print(f"release: {error}", file=sys.stderr)
        sys.exit(1)
