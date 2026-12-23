#!/usr/bin/env python3
"""May the live rider web publish right after a merge? (ANSWERS-C 2026-12-23 00:23, .github/workflows/publish-web-live.yml)

  publish_same_tree.py     push to main: writes publish=true or publish=false to $GITHUB_OUTPUT

publish=true ONLY when all of this holds; anything unclear, missing, running or red gives false (= wait for the
CI gate on main, as before):
  - this run is a push to refs/heads/main and its commit has exactly two parents;
  - a merged pull request of THIS repository into main has this commit as its merge commit and the second parent
    as its head;
  - the merge commit's tree is identical to that head's tree (the workflow files are in the tree, so the same
    tree means the same checks);
  - every check run of that head is completed with success (skipped or neutral count as passed), the CI gate's
    "gate" among them, and its commit status is success (or there is none).
The CI gate on main still runs after the merge; a red one is shown there as before.
"""
import json
import os
import re
import subprocess
import sys

SHA = re.compile(r'[0-9a-f]{40}')
PASSED = ('success', 'skipped', 'neutral')


class Wait(Exception):
    pass


def need(ok, why):
    if not ok:
        raise Wait(why)


def decide(env, git, api, say):
    """True = publish now; False = wait for the CI gate on main. Never raises."""
    try:
        repo, sha = env.get('GITHUB_REPOSITORY', ''), env.get('GITHUB_SHA', '')
        need(env.get('GITHUB_EVENT_NAME') == 'push' and env.get('GITHUB_REF') == 'refs/heads/main',
             'not a push to main')
        line = git('rev-list', '--parents', '-n', '1', 'HEAD').split()
        need(line and line[0] == sha, 'HEAD is not the commit of this run')
        need(len(line) == 3, f'{len(line) - 1} parent(s), not a merge of two')
        head = line[2]
        pulls = [p for p in api(f'repos/{repo}/commits/{sha}/pulls?per_page=100')
                 if p.get('merge_commit_sha') == sha and p.get('merged_at')
                 and (p.get('base') or {}).get('ref') == 'main'
                 and (p.get('head') or {}).get('sha') == head
                 and ((p.get('head') or {}).get('repo') or {}).get('full_name') == repo]
        need(len(pulls) == 1, 'no merged pull request of this repository with this merge and head')
        number = pulls[0].get('number')
        tree, head_tree = git('rev-parse', 'HEAD^{tree}'), git('rev-parse', f'{head}^{{tree}}')
        need(SHA.fullmatch(tree) and tree == head_tree, f'merge tree {tree} is not the head\'s {head_tree}')
        checks = api(f'repos/{repo}/commits/{head}/check-runs?filter=latest&per_page=100')
        runs = checks.get('check_runs') or []
        need(runs and len(runs) < 100 and checks.get('total_count') == len(runs), 'no checks, or too many to see')
        bad = [c.get('name') for c in runs if c.get('status') != 'completed' or c.get('conclusion') not in PASSED]
        need(not bad, f'checks not green: {bad}')
        need(any(c.get('name') == 'gate' and c.get('conclusion') == 'success' for c in runs), 'no green gate check')
        status = api(f'repos/{repo}/commits/{head}/status?per_page=100')
        need(status.get('state') == 'success' or not status.get('statuses'),
             f'commit status {status.get("state")}')
        say(f'PUBLISH NOW: merge {sha} has the tree {tree} of pull request #{number} head {head}, whose '
            f'{len(runs)} checks are all green. The CI gate on main still runs.')
        return True
    except Exception as e:  # noqa: BLE001 - any doubt means: wait for the CI gate on main
        say(f'Wait for the CI gate on main ({type(e).__name__}: {e}).')
        return False


def _git(*args):
    return subprocess.run(['git', *args], check=True, capture_output=True, text=True).stdout.strip()


def _api(path):
    return json.loads(subprocess.run(['gh', 'api', path], check=True, capture_output=True, text=True).stdout)


def main():
    def say(text):
        print(text)
        if os.environ.get('GITHUB_STEP_SUMMARY'):
            with open(os.environ['GITHUB_STEP_SUMMARY'], 'a', encoding='utf-8') as s:
                s.write(text + '\n')
    ok = decide(os.environ, _git, _api, say)
    with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as out:
        out.write(f'publish={"true" if ok else "false"}\n')
    return 0


if __name__ == '__main__':
    sys.exit(main())
