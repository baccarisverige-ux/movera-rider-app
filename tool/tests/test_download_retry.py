"""L-GRADLE-429 guard (2026-12-22): tool/download_retry.sh and the Android builds.

The script runs here for real, with a stand-in for the build and for sleep.
Every Android build in the workflows must go through it and may only read the
saved Gradle downloads; one signed with the real key does not even read them. Plain text parsing (no PyYAML in CI).
"""

import os
import pathlib
import re
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "tool/download_retry.sh"
WORKFLOWS = ROOT / ".github/workflows"
REFUSED = "> Could not GET 'https://repo.maven.apache.org/x.pom'. Received status code 429 from server: Too Many Requests"


class DownloadRetry(unittest.TestCase):
    def run_script(self, *tries):
        """[tries]: per call (exit code, output). Returns the exit code, the calls, the pauses and the output."""
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            for i, (code, output) in enumerate(tries, 1):
                (root / f"{i}.out").write_text(output + "\n")
                (root / f"{i}.code").write_text(str(code))
            build = root / "build"
            build.write_text(
                "#!/bin/bash\n"
                f'printf "%s|" "$@" >> "{root}/calls"; echo >> "{root}/calls"; i=$(wc -l < "{root}/calls")\n'
                f'cat "{root}/$i.out" >&2\nexit "$(cat "{root}/$i.code")"\n'
            )
            (root / "sleep").write_text(f'#!/bin/bash\necho "$1" >> "{root}/pauses"\n')
            for tool in (build, root / "sleep"):
                tool.chmod(0o755)
            done = subprocess.run(
                ["bash", str(SCRIPT), str(build), "--name=a b", "last"],
                env={**os.environ, "PATH": f"{root}:{os.environ['PATH']}"}, capture_output=True, text=True,
            )
            read = lambda name: (root / name).read_text().splitlines() if (root / name).exists() else []
            return done.returncode, read("calls"), read("pauses"), done.stdout + done.stderr

    def test_green_at_once(self):
        code, calls, pauses, output = self.run_script((0, "Built app.apk"))
        self.assertEqual((code, calls, pauses), (0, ["--name=a b|last|"], []))
        self.assertIn("Built app.apk", output)

    def test_refused_download_gets_one_more_try(self):
        code, calls, pauses, _ = self.run_script((1, REFUSED), (0, "Built"))
        self.assertEqual((code, calls, pauses), (0, ["--name=a b|last|"] * 2, ["120"]))

    def test_refused_twice_is_red(self):
        code, calls, pauses, _ = self.run_script((1, REFUSED), (3, REFUSED))
        self.assertEqual((code, len(calls), pauses), (3, 2, ["120"]))

    def test_other_fault_is_red_at_once(self):
        code, calls, pauses, _ = self.run_script((7, "Compilation error"))
        self.assertEqual((code, len(calls), pauses), (7, 1, []))

    def test_every_android_build_uses_it(self):
        builds = 0
        for path in sorted(WORKFLOWS.glob("*.yml")):
            text = path.read_text()
            here = 0
            for line in text.splitlines():
                if re.match(r"\s*#", line) or "--config-only" in line or "unit()" in line:
                    continue
                if re.search(r"flutter build (apk|appbundle)|\./gradlew ", line):
                    here += 1
                    self.assertRegex(line, r"download_retry\.sh\"? ", f"{path.name}: {line.strip()}")
            if here and re.search(r"secrets\.(MOVERA_RELEASE|MOVERA_UPLOAD|STORE_ANDROID)_", text):
                # Any job on main can write the saved copy: what the real key signs is always fetched fresh.
                self.assertNotIn(".gradle/", text, path.name)
            elif here:
                self.assertIn("actions/cache/restore@", text, path.name)
                self.assertNotRegex(text, r"key: gradle-(?!unit-)", path.name)
                for step in text.split("\n      - "):
                    if ".gradle/" in step:
                        self.assertNotRegex(step, r"uses: actions/cache@", f"{path.name}: saves on every branch")
                # The key names the Flutter version of the same workflow.
                for version in re.findall(r"gradle-unit-\$\{\{ runner\.os \}\}-(\d[\d.]*)-", text):
                    self.assertIn(f"flutter-version: '{version}'", text, path.name)
            builds += here
        self.assertGreater(builds, 0)

    def test_every_job_without_the_real_keys_asks_the_copy_of_maven_central_first(self):
        copy = "cp android/ci/maven_mirror.init.gradle ~/.gradle/init.d/"
        jobs = 0
        for path in sorted(WORKFLOWS.glob("*.yml")):
            for job in re.split(r"\n  (?=[\w-]+:\n)", path.read_text()):
                builds = [m.start() for m in re.finditer(r"flutter build (?:apk|appbundle)|\./gradlew ", job)]
                if not builds:
                    continue
                if re.search(r"secrets\.(MOVERA_RELEASE|MOVERA_UPLOAD|STORE_ANDROID)_", job):
                    self.assertNotIn("maven_mirror", job, path.name)
                    continue
                jobs += 1
                self.assertIn(copy, job, path.name)
                self.assertLess(job.index(copy), builds[0], f"{path.name}: copied after the build")
        self.assertGreaterEqual(jobs, 4)

    def test_maven_central_is_never_asked_for_a_list_of_versions_with_a_plus(self):
        script = (ROOT / "android/ci/maven_mirror.init.gradle").read_text()
        behind = script[script.index("repo.maven.apache.org"):]
        self.assertIn("excludeGroupByRegex('androidx(\\\\..*)?')", behind)
        self.assertIn("excludeGroup('com.stripe')", behind)


if __name__ == "__main__":
    unittest.main()
