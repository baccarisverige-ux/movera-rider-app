"""ANSWERS-C 2026-12-23 00:23 (prepare only): the live rider web may publish right after a merge, without waiting
for the CI gate on main, ONLY when the merge commit's tree is identical to the tree of the pull request head and
every check of that head finished green (tool/publish_same_tree.py). Any difference, a missing, running or red
check, or no pull request = no early publish: the page waits for the CI gate on main as today.
"""

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tool'))
import publish_same_tree as pst  # noqa: E402

REPO = 'owner/app'
MERGE, MAIN_BEFORE, HEAD = 'a1' * 20, 'b' * 40, 'c' * 40
TREE = '1' * 40


class World:
    """git and the GitHub API on a good day; each test changes one thing."""

    def __init__(self):
        self.env = {'GITHUB_EVENT_NAME': 'push', 'GITHUB_REF': 'refs/heads/main', 'GITHUB_REPOSITORY': REPO,
                    'GITHUB_SHA': MERGE}
        self.parents = [MAIN_BEFORE, HEAD]
        self.trees = {MERGE: TREE, HEAD: TREE, MAIN_BEFORE: '2' * 40}
        self.pulls = [{'number': 903, 'state': 'closed', 'merged_at': '2026-12-23T00:40:00Z',
                       'merge_commit_sha': MERGE, 'base': {'ref': 'main'},
                       'head': {'sha': HEAD, 'repo': {'full_name': REPO}}}]
        self.checks = [{'name': n, 'status': 'completed', 'conclusion': 'success'}
                       for n in ('gate', 'Unit and widget tests, part 1 of 12', 'Rule 0: all 5 parts')]
        self.statuses = {'state': 'success', 'statuses': [{'context': 'x', 'state': 'success'}]}

    def git(self, *args):
        if args == ('rev-list', '--parents', '-n', '1', 'HEAD'):
            return ' '.join([MERGE, *self.parents])
        if args[0] == 'rev-parse':
            return self.trees[args[1].replace('^{tree}', '').replace('HEAD', MERGE)]
        raise AssertionError(args)

    def api(self, path):
        if path == f'repos/{REPO}/commits/{MERGE}/pulls?per_page=100':
            return self.pulls
        if path == f'repos/{REPO}/commits/{HEAD}/check-runs?filter=latest&per_page=100':
            return {'total_count': len(self.checks), 'check_runs': self.checks}
        if path == f'repos/{REPO}/commits/{HEAD}/status?per_page=100':
            return self.statuses
        raise AssertionError(path)

    def decide(self):
        said = []
        return pst.decide(self.env, self.git, self.api, said.append), said


class SameTree(unittest.TestCase):
    def test_same_tree_and_all_green_publishes_now(self):
        ok, said = World().decide()
        self.assertTrue(ok)
        self.assertIn('pull request #903', said[-1])

    def test_same_tree_and_one_red_check_waits(self):
        w = World()
        w.checks[1]['conclusion'] = 'failure'
        self.assertFalse(w.decide()[0])

    def test_a_check_still_running_waits(self):
        w = World()
        w.checks[0].update(status='in_progress', conclusion=None)
        self.assertFalse(w.decide()[0])

    def test_a_red_or_pending_commit_status_waits(self):
        for state in ('failure', 'pending', 'error'):
            w = World()
            w.statuses['state'] = state
            self.assertFalse(w.decide()[0], state)

    def test_no_gate_check_waits(self):
        w = World()
        w.checks = [c for c in w.checks if c['name'] != 'gate']
        self.assertFalse(w.decide()[0])

    def test_skipped_checks_count_as_passed(self):
        w = World()
        w.checks.append({'name': 'Batch 7 full matrix', 'status': 'completed', 'conclusion': 'skipped'})
        self.assertTrue(w.decide()[0])

    def test_other_tree_waits(self):
        w = World()
        w.trees[HEAD] = '3' * 40
        self.assertFalse(w.decide()[0])

    def test_no_pull_request_waits(self):
        w = World()
        w.pulls = []
        self.assertFalse(w.decide()[0])

    def test_a_pull_request_of_another_head_or_a_fork_waits(self):
        for change in ({'head': {'sha': 'e' * 40, 'repo': {'full_name': REPO}}},
                       {'head': {'sha': HEAD, 'repo': {'full_name': 'someone/fork'}}},
                       {'merge_commit_sha': 'f' * 40},
                       {'merged_at': None},
                       {'base': {'ref': 'other'}}):
            w = World()
            w.pulls[0].update(change)
            self.assertFalse(w.decide()[0], change)

    def test_not_a_merge_or_not_a_push_to_main_waits(self):
        w = World()
        w.parents = [MAIN_BEFORE]
        self.assertFalse(w.decide()[0])
        for key, value in (('GITHUB_EVENT_NAME', 'workflow_run'), ('GITHUB_REF', 'refs/heads/x')):
            w = World()
            w.env[key] = value
            self.assertFalse(w.decide()[0], key)

    def test_too_many_checks_to_see_waits(self):
        w = World()
        w.checks = w.checks * 40
        self.assertFalse(w.decide()[0])

    def test_any_error_waits(self):
        w = World()
        w.api = lambda path: (_ for _ in ()).throw(RuntimeError('down'))
        self.assertFalse(w.decide()[0])


class Workflow(unittest.TestCase):
    text = (ROOT / '.github/workflows/publish-web-live.yml').read_text(encoding='utf-8')

    def test_a_push_to_main_asks_the_tool_first(self):
        self.assertIn('push:', self.text)
        self.assertIn('python3 tool/publish_same_tree.py', self.text)
        self.assertIn("needs.same_tree.outputs.publish == 'true'", self.text)

    def test_the_ci_gate_path_stays(self):
        self.assertIn('workflows: ["CI gate"]', self.text)
        self.assertIn("github.event.workflow_run.conclusion == 'success'", self.text)


if __name__ == '__main__':
    unittest.main()
