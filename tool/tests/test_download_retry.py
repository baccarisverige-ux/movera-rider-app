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


SIGNING = r"secrets\.(MOVERA_RELEASE|MOVERA_UPLOAD|STORE_ANDROID)_"

# L-MIRROR-GUARD-NAMES (2026-12-22): the ONLY workflows that may use the copy of Maven Central and the saved Gradle
# downloads. None of them signs with a real key. Every other workflow counts as signed, whatever its secrets are
# called: a new one that needs the copy is added here on purpose, in a reviewed change.
# Rider 177 (2026-12-27): card-dark-shots.yml, debug pictures on an emulator, never signed.
MAVEN_COPY_ALLOWED = ("android-test-apk.yml", "batch6-phase79-inbound-push.yml", "card-dark-shots.yml", "ci.yml")

# A made-up signed build: its key has a name the old guard did not know, and it uses the copy and the saved downloads.
MADE_UP_SIGNED = """name: Play upload
on: workflow_dispatch
jobs:
  upload:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/cache/restore@v4
        with:
          path: ~/.gradle/caches/modules-2
          key: gradle-unit-${{ runner.os }}-x
      - run: mkdir -p ~/.gradle/init.d && cp android/ci/maven_mirror.init.gradle ~/.gradle/init.d/
      - run: echo "${{ secrets.PLAY_SIGNING_KEY }}" | base64 -d > android/app/key.jks
      - run: bash tool/download_retry.sh flutter build appbundle --release
"""

# A made-up workflow that only copies the Maven copy into place, with no build in the same job.
MADE_UP_COPY_ONLY = """name: Tidy up
on: workflow_dispatch
jobs:
  tidy:
    runs-on: ubuntu-latest
    steps:
      - run: mkdir -p ~/.gradle/init.d && cp android/ci/maven_mirror.init.gradle ~/.gradle/init.d/
"""



def cache_problems(workflows):
    """Every Android build goes through tool/download_retry.sh; one off MAVEN_COPY_ALLOWED never touches the saved
    Gradle downloads.
    Returns (problems, number of build lines)."""
    problems, builds = [], 0
    for path in sorted(workflows.glob("*.yml")):
        text = path.read_text()
        here = 0
        for line in text.splitlines():
            if re.match(r"\s*#", line) or "--config-only" in line or "unit()" in line:
                continue
            if re.search(r"flutter build (apk|appbundle)|\./gradlew ", line):
                here += 1
                if not re.search(r"download_retry\.sh\"? ", line):
                    problems.append(f"{path.name}: {line.strip()}")
        if path.name in MAVEN_COPY_ALLOWED and re.search(SIGNING, text):
            problems.append(f"{path.name}: on the list but has a signing key")
        if here and path.name not in MAVEN_COPY_ALLOWED:
            # Any job on main can write the saved copy: what the real key signs is always fetched fresh.
            if ".gradle/" in text:
                problems.append(f"{path.name}: not on MAVEN_COPY_ALLOWED but reads the saved Gradle downloads")
        elif here:
            if "actions/cache/restore@" not in text:
                problems.append(f"{path.name}: no actions/cache/restore")
            if re.search(r"key: gradle-(?!unit-)", text):
                problems.append(f"{path.name}: a Gradle key that is not gradle-unit-")
            for step in text.split("\n      - "):
                if ".gradle/" in step and re.search(r"uses: actions/cache@", step):
                    problems.append(f"{path.name}: saves on every branch")
            # The key names the Flutter version of the same workflow.
            for version in re.findall(r"gradle-unit-\$\{\{ runner\.os \}\}-(\d[\d.]*)-", text):
                if f"flutter-version: '{version}'" not in text:
                    problems.append(f"{path.name}: Gradle key names Flutter {version}, the workflow another")
        builds += here
    return problems, builds


def mirror_problems(workflows):
    """Every job without the real keys asks the copy of Maven Central first; a signed one never.
    Only the workflows on MAVEN_COPY_ALLOWED may name it at all. Returns (problems, number of jobs that ask the copy)."""
    copy = "cp android/ci/maven_mirror.init.gradle ~/.gradle/init.d/"
    problems, jobs = [], 0
    for path in sorted(workflows.glob("*.yml")):
        if path.name not in MAVEN_COPY_ALLOWED:
            if "maven_mirror" in path.read_text():
                problems.append(f"{path.name}: not on MAVEN_COPY_ALLOWED but uses the copy of Maven Central")
            continue
        for job in re.split(r"\n  (?=[\w-]+:\n)", path.read_text()):
            builds = [m.start() for m in re.finditer(r"flutter build (?:apk|appbundle)|\./gradlew ", job)]
            if not builds:
                continue
            if re.search(SIGNING, job):
                if "maven_mirror" in job:
                    problems.append(f"{path.name}: a signed build asks the copy of Maven Central")
                continue
            jobs += 1
            if copy not in job:
                problems.append(f"{path.name}: does not ask the copy of Maven Central first")
            elif job.index(copy) > builds[0]:
                problems.append(f"{path.name}: copied after the build")
    return problems, jobs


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
        problems, builds = cache_problems(WORKFLOWS)
        self.assertEqual(problems, [])
        self.assertGreater(builds, 0)

    def test_every_job_without_the_real_keys_asks_the_copy_of_maven_central_first(self):
        problems, jobs = mirror_problems(WORKFLOWS)
        self.assertEqual(problems, [])
        self.assertGreaterEqual(jobs, 4)

    def made_up(self, name, text):
        """A folder with every real workflow plus one made-up one; the problems of both guards."""
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        folder = pathlib.Path(tmp.name)
        for path in WORKFLOWS.glob("*.yml"):
            (folder / path.name).write_text(path.read_text())
        (folder / name).write_text(text)
        return [p for p in cache_problems(folder)[0] + mirror_problems(folder)[0] if p.startswith(name)]

    def test_a_signed_build_with_new_secret_names_may_not_use_the_maven_copy(self):
        """L-MIRROR-GUARD-NAMES: the guard knew a signed build only by its secret names. A key with a new name
        (made up here) must still never reach the copy of Maven Central or the saved Gradle downloads."""
        self.assertNotEqual(self.made_up("play-store-upload.yml", MADE_UP_SIGNED), [])

    def test_a_workflow_off_the_list_may_not_use_the_maven_copy_even_without_a_build(self):
        self.assertNotEqual(self.made_up("tidy-up.yml", MADE_UP_COPY_ONLY), [])

    def test_the_list_names_only_workflows_that_use_the_maven_copy(self):
        for name in MAVEN_COPY_ALLOWED:
            self.assertIn("maven_mirror", (WORKFLOWS / name).read_text(), name)

    def test_maven_central_is_never_asked_for_a_list_of_versions_with_a_plus(self):
        script = (ROOT / "android/ci/maven_mirror.init.gradle").read_text()
        behind = script[script.index("repo.maven.apache.org"):]
        self.assertIn("excludeGroupByRegex('androidx(\\\\..*)?')", behind)
        self.assertIn("excludeGroup('com.stripe')", behind)


if __name__ == "__main__":
    unittest.main()
