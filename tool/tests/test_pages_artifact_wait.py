"""PAGES-WAIT guard (Fable, 2026-12-12) for publish-web-live.yml.

main 07a3627 failed three times at "Deploy GitHub Pages". The site artifact
was uploaded, but deploy-pages listed this run's artifacts 0.3 s later and
got "Found 0 artifact(s)". A "re-run failed jobs" then held two artifacts
named github-pages ("count is 2"), so a re-run could never succeed.

The workflow must:
  1. name the artifact per run attempt (run_id + run_attempt), so a re-run
     uploads and deploys its own;
  2. wait, between upload and deploy, until the run's artifacts API lists
     that name (bounded, failing loudly when it never shows);
  3. deploy exactly that name (deploy-pages artifact_name);
  4. hold `actions: read` so the wait step may list artifacts.

Plain text parsing (no PyYAML in CI).
"""

import pathlib
import re
import unittest

WORKFLOW = pathlib.Path(__file__).resolve().parents[2] / ".github/workflows/publish-web-live.yml"
NAME = "github-pages-${{ github.run_id }}-${{ github.run_attempt }}"


def steps(text):
    """The workflow's steps as (name, body) in order."""
    out = []
    parts = re.split(r"\n      - ", "\n" + text)
    for part in parts[1:]:
        match = re.match(r"name: (.+)", part)
        out.append((match.group(1).strip() if match else "", part))
    return out


def find(all_steps, needle):
    for index, (name, body) in enumerate(all_steps):
        if needle in body:
            return index, name, body
    return -1, "", ""


class PagesArtifactWait(unittest.TestCase):
    def check(self, text):
        all_steps = steps(text)
        up_i, _, up = find(all_steps, "actions/upload-pages-artifact@")
        dep_i, _, dep = find(all_steps, "actions/deploy-pages@")
        wait_i, _, wait = find(all_steps, "/actions/runs/")
        self.assertGreaterEqual(up_i, 0, "no upload step")
        self.assertGreaterEqual(dep_i, 0, "no deploy step")
        # 1. a name per run attempt.
        self.assertIn(f"name: {NAME}", up, "upload: artifact not named per run attempt")
        # 2. the wait sits between upload and deploy, polls the run's
        # artifacts for that name, is bounded and fails when it never shows.
        self.assertTrue(up_i < wait_i < dep_i, "no wait step between upload and deploy")
        self.assertIn("artifacts?name=", wait)
        self.assertIn(NAME, wait)
        self.assertRegex(wait, r"for i in \$\(seq 1 \d+\)", "wait: not bounded")
        self.assertIn("exit 1", wait, "wait: never fails")
        self.assertIn("is listed", wait, "wait: no line saying it is listed")
        # 3. the deploy takes exactly that name.
        self.assertIn(f"artifact_name: {NAME}", dep, "deploy: not the uploaded name")
        # 4. the job may list artifacts.
        self.assertRegex(text, r"\n      actions: read\b", "job lacks actions: read")

    def test_workflow_waits_and_reruns_safely(self):
        self.check(WORKFLOW.read_text())

    def test_guard_catches_each_removal(self):
        """Mutation proof: dropping any one part makes the check fail."""
        text = WORKFLOW.read_text()
        mutants = {
            "upload name": text.replace(f"          name: {NAME}\n", "", 1),
            "deploy name": text.replace(f"          artifact_name: {NAME}", "", 1),
            "permission": re.sub(r"\n      actions: read[^\n]*", "", text, count=1),
            "wait step": re.sub(
                r"\n      - name: Wait until the site artifact is listed.*?(?=\n      - )",
                "",
                text,
                count=1,
                flags=re.S,
            ),
        }
        for label, mutant in mutants.items():
            with self.subTest(label):
                self.assertNotEqual(mutant, text, f"{label}: mutation did not apply")
                with self.assertRaises(AssertionError):
                    self.check(mutant)


if __name__ == "__main__":
    unittest.main()
