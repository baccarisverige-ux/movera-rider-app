"""L-GRADLE-429 guard (2026-12-22): the Android unit test step of ci.yml.

Maven Central refuses downloads now and then (429). The step runs here for
real, with a stand-in for gradlew and sleep: a refused download gets one more
try, a failed test or any other fault is red at once. Only main may save the
Gradle downloads (a branch's copy is no use to main and fills the space).

Plain text parsing (no PyYAML in CI).
"""

import os
import pathlib
import re
import subprocess
import tempfile
import textwrap
import unittest

WORKFLOW = pathlib.Path(__file__).resolve().parents[2] / ".github/workflows/ci.yml"
REFUSED = "> Could not GET 'https://repo.maven.apache.org/x.pom'. Received status code 429 from server: Too Many Requests"
OFFLINE = "> No cached version of a:b:1 available for offline mode."


def job(text):
    return re.search(r"\n  android-unit:\n(.*?)(?=\n  [a-z][a-z-]*:\n)", text, re.S).group(1)


def script(text):
    step = job(text).split("- name: testDebugUnitTest\n", 1)[1]
    body = re.search(r"\n        run: \|\n((?:          [^\n]*\n|\n)+)", step).group(1)
    return textwrap.dedent(body)


class AndroidUnitStep(unittest.TestCase):
    def run_step(self, tries, saved=""):
        """[tries]: per gradlew call (exit code, output, writes a test result). Returns code, calls, pauses, output."""
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            android = root / "android"
            android.mkdir()
            (root / "bin").mkdir()
            for i, (code, output, result) in enumerate(tries, 1):
                (root / f"{i}.out").write_text(output + "\n")
                (root / f"{i}.code").write_text(str(code))
                if result:
                    (root / f"{i}.result").write_text("")
            (android / "gradlew").write_text(
                "#!/bin/bash\n"
                f'echo "$*" >> "{root}/calls"; i=$(wc -l < "{root}/calls")\n'
                f'cat "{root}/$i.out"\n'
                f'if [ -f "{root}/$i.result" ]; then d=../build/app/test-results/testDebugUnitTest; mkdir -p $d; touch $d/TEST-a.xml; fi\n'
                f'exit "$(cat "{root}/$i.code")"\n'
            )
            (root / "bin/sleep").write_text(f'#!/bin/bash\necho "$1" >> "{root}/pauses"\n')
            for tool in (android / "gradlew", root / "bin/sleep"):
                tool.chmod(0o755)
            (root / "step.sh").write_text(script(WORKFLOW.read_text()))
            env = {**os.environ, "PATH": f"{root}/bin:{os.environ['PATH']}", "RUNNER_TEMP": tmp, "SAVED": saved}
            # The way GitHub runs a step with "shell: bash".
            done = subprocess.run(
                ["bash", "--noprofile", "--norc", "-eo", "pipefail", str(root / "step.sh")],
                cwd=android, env=env, capture_output=True, text=True,
            )
            read = lambda name: (root / name).read_text().splitlines() if (root / name).exists() else []
            return done.returncode, read("calls"), read("pauses"), done.stdout + done.stderr

    def test_green_at_once(self):
        code, calls, pauses, _ = self.run_step([(0, "BUILD SUCCESSFUL", True)])
        self.assertEqual((code, len(calls), pauses), (0, 1, []))
        self.assertNotIn("--offline", calls[0])

    def test_refused_download_gets_one_more_try(self):
        code, calls, pauses, _ = self.run_step([(1, REFUSED, False), (0, "BUILD SUCCESSFUL", True)])
        self.assertEqual((code, len(calls), pauses), (0, 2, ["120"]))

    def test_refused_twice_is_red(self):
        code, calls, pauses, _ = self.run_step([(1, REFUSED, False), (1, REFUSED, False)])
        self.assertEqual((code, len(calls), pauses), (1, 2, ["120"]))

    def test_failed_test_is_red_at_once(self):
        # Also when a download was refused in the same run.
        for saved in ("", "true"):
            code, calls, pauses, _ = self.run_step([(1, "There were failing tests\n" + REFUSED, True)], saved)
            self.assertEqual((code, len(calls), pauses), (1, 1, []))

    def test_other_fault_is_red_at_once(self):
        code, calls, pauses, _ = self.run_step([(1, "Compilation error. See log for more details", False)])
        self.assertEqual((code, len(calls), pauses), (1, 1, []))

    def test_exact_saved_copy_asks_nobody(self):
        code, calls, pauses, _ = self.run_step([(0, "BUILD SUCCESSFUL", True)], "true")
        self.assertEqual((code, len(calls), pauses), (0, 1, []))
        self.assertIn("--offline", calls[0])

    def test_saved_copy_with_a_hole_goes_online(self):
        code, calls, pauses, _ = self.run_step([(1, OFFLINE, False), (1, REFUSED, False), (0, "ok", True)], "true")
        self.assertEqual((code, len(calls), pauses), (0, 3, ["120"]))
        self.assertEqual(["--offline" in c for c in calls], [True, False, False])

    def test_green_without_a_result_is_red(self):
        code, _, _, output = self.run_step([(0, "BUILD SUCCESSFUL", False)])
        self.assertEqual(code, 1)
        self.assertIn("no test result file was produced", output)

    def test_only_main_saves_after_a_green_test(self):
        text = job(WORKFLOW.read_text())
        self.assertIn("        shell: bash\n", text.split("- name: testDebugUnitTest\n", 1)[1], "tee hides a failure without pipefail")
        self.assertIn("SAVED: ${{ steps.gradle.outputs.cache-hit }}", text)
        self.assertEqual(text.count("actions/cache/restore@"), 1)
        self.assertEqual(text.count("actions/cache/save@"), 1)
        for step in text.split("\n      - "):
            if ".gradle/" in step and "uses:" in step:
                self.assertNotRegex(step, r"uses: actions/cache@", "this one saves on every branch")
        save = text.split("- name: Save what Gradle downloaded (main only)\n", 1)[1]
        condition = re.match(r"        if: ([^\n]+)", save).group(1)
        self.assertTrue(condition.startswith("github.ref == 'refs/heads/main' && "))
        self.assertNotRegex(condition, r"always|failure|cancelled|\|\|", "only after a green test")
        self.assertLess(text.index("- name: testDebugUnitTest"), text.index("actions/cache/save@"))


if __name__ == "__main__":
    unittest.main()
