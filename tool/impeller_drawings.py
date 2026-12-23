#!/usr/bin/env python3
"""Runs every test that really draws once more with the iPhone's engine.

TestFlight 161 (2026-12-23) closed by itself on a drawing that only
Impeller refuses; the other tests draw with Skia. This runs each test file
that draws (stored pictures, toImage, toByteData) with
`flutter test --enable-impeller`. Red when the drawing engine aborts
(SIGABRT, SIGSEGV, bad_function_call...), or when no test passed (a run
that drew nothing proves nothing). A picture that differs a little
under Impeller, or any other failing test, is reported but not red: the Skia
run of the same tests is the one that judges them.

    python3 tool/impeller_drawings.py            # find, run, judge
    python3 tool/impeller_drawings.py --list     # the files only
    python3 tool/impeller_drawings.py FILE...    # these files only
"""

import pathlib
import re
import subprocess
import sys

DRAWS = re.compile(
    r"matchesGoldenFile|\.toImage\(|toImageSync\(|\.toByteData\("
)

# What the test runner prints when the engine process dies.
ABORTS = re.compile(
    r"Shell subprocess crashed|SIGABRT|SIGSEGV|SIGBUS|SIGILL|SIGFPE"
    r"|bad_function_call|Abort(?:ed)? trap|Segmentation fault"
)


def drawing_tests(root="test"):
    """Every *_test.dart under [root] that really draws, sorted."""
    return sorted(
        str(p)
        for p in pathlib.Path(root).rglob("*_test.dart")
        if DRAWS.search(p.read_text(encoding="utf-8", errors="replace"))
    )


def aborts(log):
    """The lines of [log] that show an engine abort."""
    return [line for line in log.splitlines() if ABORTS.search(line)]


COUNT = re.compile(r"^\d+:\d+ \+(\d+)", re.M)


def passed(log):
    """How many tests passed: the runner's last `+N` count (0 if none)."""
    counts = COUNT.findall(log)
    return int(counts[-1]) if counts else 0


def judge(log, code):
    """1 when a drawing aborted, or when no test passed (a run that tested
    nothing, such as a file that does not exist, proves nothing); else 0."""
    if aborts(log):
        return 1
    # flutter test exits 79 when a test process crashed, even when it
    # printed nothing we know.
    if code == 79:
        return 1
    return 0 if passed(log) > 0 else 1


def main(argv):
    if argv[:1] == ["--list"]:
        print("\n".join(drawing_tests()))
        return 0
    files = argv or drawing_tests()
    if not files:
        print("No drawing tests found.")
        return 1
    print(f"Impeller: {len(files)} drawing test files", flush=True)
    run = subprocess.run(
        ["flutter", "test", "--enable-impeller", "--reporter", "expanded",
         *files],
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )
    log = run.stdout
    found = aborts(log)
    verdict = judge(log, run.returncode)
    if verdict and not found and run.returncode != 79:
        print("RED: no test passed, so nothing was drawn with Impeller.")
        print("\n".join(log.splitlines()[-40:]))
        return 1
    if verdict:
        print("RED: the drawing engine (Impeller) aborted:")
        for line in found or [f"flutter test exit {run.returncode}"]:
            print("  " + line.strip())
        print("Last lines of the run:")
        print("\n".join(log.splitlines()[-40:]))
        return 1
    failed = [l for l in log.splitlines() if l.rstrip().endswith("[E]")]
    print(f"GREEN: no abort; {passed(log)} tests passed (flutter test exit "
          f"{run.returncode}).")
    if failed:
        print(f"{len(failed)} test(s) differ under Impeller (not red; the "
              "Skia run judges them):")
        for line in failed[:50]:
            print("  " + line.strip())
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
