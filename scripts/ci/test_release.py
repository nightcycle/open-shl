"""Offline regression tests: real git histories and a fabricated GitHub API."""

import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts" / "cd"))
import release


class HistoryTests(unittest.TestCase):
    def setUp(self):
        cache = ROOT / ".cache" / "release-tests"
        cache.mkdir(parents=True, exist_ok=True)
        self.temp = tempfile.TemporaryDirectory(dir=cache)
        self.directory = Path(self.temp.name).resolve()
        assert self.directory.is_relative_to(cache.resolve())
        self.previous = Path.cwd()
        os.chdir(self.directory)
        release.git("init", "-q")
        release.git("config", "user.name", "Release fixture")
        release.git("config", "user.email", "release@example.invalid")
        Path("game.txt").write_text("original game", encoding="utf-8")
        self.base = self.commit()

    def tearDown(self):
        os.chdir(self.previous)
        self.temp.cleanup()

    def commit(self):
        release.git("add", ".")
        release.git("commit", "-qm", "fixture")
        return release.git("rev-parse", "HEAD")

    def notes(self, tag="v1.0.1", source=None):
        Path("releases").mkdir(exist_ok=True)
        Path(f"releases/{tag}.md").write_text(
            f"# {tag}\n\nSource: {source or self.base}\n\n## Fixed\n\n- Preserve existing suits.\n",
            encoding="utf-8",
        )

    def test_valid_snapshot_and_same_commit_tag_retry(self):
        self.notes()
        head = self.commit()
        record = release.validate(self.base, head)
        self.assertEqual(record.source, self.base)
        self.assertEqual(record.notes, "## Fixed\n\n- Preserve existing suits.")
        release.git("tag", record.tag, head)
        self.assertEqual(release.validate(self.base, head), record)

    def test_requires_exactly_one_new_release(self):
        with self.assertRaisesRegex(RuntimeError, "exactly one"):
            release.validate(self.base, self.base)
        self.notes()
        self.notes("v1.0.2")
        with self.assertRaisesRegex(RuntimeError, "exactly one"):
            release.validate(self.base, self.commit())

    def test_next_release_preserves_notes_existing_only_on_production(self):
        release.git("checkout", "-qb", "production")
        self.notes("v1.0.0")
        production = self.commit()
        release.git("tag", "v1.0.0", production)
        release.git("checkout", "-qb", "candidate", self.base)
        Path("game.txt").write_text("next main version", encoding="utf-8")
        source = self.commit()
        self.notes(source=source)
        candidate = self.commit()
        release.git("checkout", "-q", "production")
        release.git("merge", "--no-ff", "--no-edit", candidate)
        head = release.git("rev-parse", "HEAD")
        self.assertTrue(Path("releases/v1.0.0.md").is_file())
        self.assertEqual(release.validate(production, head), release.Release(
            "v1.0.1", source, head, "## Fixed\n\n- Preserve existing suits."
        ))

    def test_modified_old_notes_are_rejected(self):
        self.notes("v1.0.0")
        prior = self.commit()
        self.notes("v1.0.0", prior)
        self.notes(source=prior)
        with self.assertRaisesRegex(RuntimeError, "must not be changed"):
            release.validate(prior, self.commit())

    def test_source_does_not_allow_unreviewed_code(self):
        self.notes()
        Path("game.txt").write_text("unexpected modification", encoding="utf-8")
        with self.assertRaisesRegex(RuntimeError, "differs from its pinned"):
            release.validate(self.base, self.commit())

    def test_squash_merge_is_rejected_before_deployment(self):
        release.git("checkout", "-qb", "candidate")
        Path("game.txt").write_text("next main version", encoding="utf-8")
        source = self.commit()
        self.notes(source=source)
        candidate = self.commit()
        release.git("checkout", "-qb", "production", self.base)
        release.git("merge", "--squash", candidate)
        head = self.commit()
        self.assertEqual(release.git("rev-parse", f"{head}^{{tree}}"), release.git("rev-parse", f"{candidate}^{{tree}}"))
        with self.assertRaisesRegex(RuntimeError, "Create a merge commit"):
            release.validate(self.base, head)

    def test_version_must_advance_and_cannot_reuse_a_tag(self):
        self.notes()
        head = self.commit()
        release.git("tag", "v1.0.1", self.base)
        with self.assertRaisesRegex(RuntimeError, "newer"):
            release.validate(self.base, head)

    def test_release_notes_need_a_real_source_and_body(self):
        self.notes()
        path = Path("releases/v1.0.1.md")
        path.write_text(f"# v1.0.1\n\nSource: {self.base}\n\n## Fixed\n", encoding="utf-8")
        with self.assertRaisesRegex(RuntimeError, "describe"):
            release.validate(self.base, self.commit())


class PublicationTests(unittest.TestCase):
    def setUp(self):
        self.record = release.Release("v1.0.1", "a" * 40, "b" * 40, "Fixed suits.")
        self.tag = None
        self.existing = None
        self.writes = []
        self.lose_release_response = False
        self.api_patch = patch.object(release, "api", side_effect=self.api)
        self.api_patch.start()

    def tearDown(self):
        self.api_patch.stop()

    def api(self, repo, method, path, data=None, missing=False):
        if method == "GET" and path.startswith("git/ref/tags/"):
            return {"object": {"type": "commit", "sha": self.tag}} if self.tag else None
        if method == "GET" and path.startswith("releases/tags/"):
            return self.existing
        if method == "POST" and path == "git/refs":
            self.writes.append((path, data))
            self.tag = data["sha"]
            return {"object": {"type": "commit", "sha": self.tag}}
        if method == "POST" and path == "releases":
            self.writes.append((path, data))
            self.existing = {**data, "html_url": "https://example.invalid/release"}
            if self.lose_release_response:
                raise RuntimeError("response lost after creation")
            return self.existing
        raise AssertionError((method, path, data))

    def test_preflight_is_read_only_and_publication_is_idempotent(self):
        release.preflight("fixture/repository", self.record)
        self.assertEqual(self.writes, [])
        url = release.publish("fixture/repository", self.record)
        self.assertEqual([path for path, _ in self.writes], ["git/refs", "releases"])
        self.assertEqual(self.writes[0][1]["sha"], self.record.commit)
        self.assertEqual(self.writes[1][1]["body"], self.record.notes)
        self.assertEqual(release.publish("fixture/repository", self.record), url)
        self.assertEqual(len(self.writes), 2)

    def test_tag_only_retry_finishes_the_missing_release(self):
        self.tag = self.record.commit
        release.publish("fixture/repository", self.record)
        self.assertEqual([path for path, _ in self.writes], ["releases"])

    def test_wrong_tag_stops_without_writes(self):
        self.tag = "c" * 40
        with self.assertRaisesRegex(RuntimeError, "another commit"):
            release.publish("fixture/repository", self.record)
        self.assertEqual(self.writes, [])

    def test_existing_release_is_not_overwritten(self):
        self.tag = self.record.commit
        self.existing = {"body": "different notes", "draft": False, "prerelease": False}
        with self.assertRaisesRegex(RuntimeError, "different release metadata"):
            release.publish("fixture/repository", self.record)
        self.assertEqual(self.writes, [])

    def test_lost_creation_response_is_reconciled(self):
        self.lose_release_response = True
        self.assertEqual(release.publish("fixture/repository", self.record), "https://example.invalid/release")
        self.assertEqual(len(self.writes), 2)

    def test_cli_cannot_publish_from_a_local_or_pull_request_run(self):
        args = ["release.py", "publish", "--base", "a" * 40, "--head", "b" * 40]
        with patch.object(sys, "argv", args), patch.dict(os.environ, {}, clear=True):
            with self.assertRaisesRegex(RuntimeError, "restricted"):
                release.main()
        self.assertEqual(self.writes, [])


if __name__ == "__main__":
    unittest.main()
