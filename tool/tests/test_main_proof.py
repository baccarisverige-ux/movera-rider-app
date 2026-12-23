"""L-CI-DOUBLE-RUNS choice 2: main skips the heavy CI gate jobs only with a proof (tool/main_proof.py).

The proof: the merge commit's tree is byte for byte the tree that a full, green CI gate run of a pull request from a
branch of this repository tested, at most 7 days ago, and that pull request's head is the merge's second parent.
Every way the proof could wrongly pass has a test here; each must give NO proof (= run everything, as before).
"""

import datetime
import io
import json
import re
import sys
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tool'))
import main_proof as mp  # noqa: E402

REPO = 'owner/app'
MERGE, MAIN_BEFORE, HEAD = 'a1' * 20, 'b' * 40, 'c' * 40
TESTED = 'd' * 40  # the pull request's merge ref commit that the run checked out
TREE = '1' * 40
NOW = datetime.datetime(2026, 12, 22, 15, 0, tzinfo=datetime.timezone.utc)


def zipped(text):
    out = io.BytesIO()
    with zipfile.ZipFile(out, 'w') as z:
        z.writestr(mp.TREE_FILE, text)
    return out.getvalue()


class World:
    """A stand-in for git and the GitHub API: everything as on a good day; a test changes one thing."""

    def __init__(self):
        self.event, self.ref, self.repo, self.sha = 'push', 'refs/heads/main', REPO, MERGE
        self.parents = [MAIN_BEFORE, HEAD]
        self.trees = {MERGE: TREE, HEAD: TREE, MAIN_BEFORE: '2' * 40}
        self.run = {
            'id': 77, 'html_url': 'https://github.com/owner/app/actions/runs/77', 'event': 'pull_request',
            'status': 'completed', 'conclusion': 'success', 'head_sha': HEAD, 'path': '.github/workflows/ci.yml',
            'head_repository': {'full_name': REPO}, 'repository': {'full_name': REPO},
            'created_at': '2026-12-22T13:00:00Z',
        }
        self.runs = [self.run]
        self.jobs = [{'name': n, 'status': 'completed', 'conclusion': 'success'}
                     for n in ('Detect docs-only change', 'Unit and widget tests, part 1 of 6', 'gate')]
        self.artifacts = [{'id': 5, 'name': mp.ARTIFACT, 'expired': False}]
        self.artifact = zipped(f'{TESTED} {TREE}\n')
        self.broken = None  # a path whose call fails
        self.checked_out = None  # the commit git has checked out, when it is not the run's commit

    def git(self, *args):
        if args == ('rev-list', '--parents', '-n', '1', 'HEAD'):
            return ' '.join([self.checked_out or self.sha, *self.parents])
        if args[0] == 'rev-parse':
            return self.trees[args[1].replace('^{tree}', '').replace('HEAD', self.sha)]
        raise AssertionError(args)

    def api(self, path):
        if self.broken and self.broken in path:
            raise RuntimeError('HTTP 502')
        if path.startswith(f'repos/{REPO}/actions/workflows/ci.yml/runs?'):
            assert f'head_sha={HEAD}' in path, path
            return {'workflow_runs': self.runs}
        if path.startswith(f'repos/{REPO}/actions/runs/77/jobs'):
            return {'jobs': self.jobs}
        if path.startswith(f'repos/{REPO}/actions/runs/77/artifacts'):
            return {'artifacts': self.artifacts}
        raise AssertionError(path)

    def download(self, path):
        if self.broken and self.broken in path:
            raise RuntimeError('HTTP 502')
        assert path == f'repos/{REPO}/actions/artifacts/5/zip', path
        return self.artifact

    def proof(self):
        env = {'GITHUB_EVENT_NAME': self.event, 'GITHUB_REF': self.ref, 'GITHUB_REPOSITORY': self.repo,
               'GITHUB_SHA': self.sha}
        lines = []
        found = mp.find_proof(env, self.git, self.api, self.download, NOW, lines.append)
        return found, '\n'.join(lines)


class Proof(unittest.TestCase):
    def none(self, world):
        found, said = world.proof()
        self.assertEqual(found, '', said)
        self.assertIn('run everything', said)

    def test_a_good_day_gives_the_run_and_says_which(self):
        found, said = World().proof()
        self.assertEqual(found, '77')
        for word in ('https://github.com/owner/app/actions/runs/77', TESTED, TREE, HEAD):
            self.assertIn(word, said)

    # Not a merge into main
    def test_a_pull_request_never_has_a_proof(self):
        w = World()
        w.event = 'pull_request'
        self.none(w)

    def test_a_push_to_another_branch(self):
        w = World()
        w.ref = 'refs/heads/claude/x'
        self.none(w)

    def test_a_manual_run(self):
        w = World()
        w.event = 'workflow_dispatch'
        self.none(w)

    # The commit itself
    def test_one_parent(self):
        w = World()
        w.parents = [MAIN_BEFORE]
        self.none(w)

    def test_three_parents(self):
        w = World()
        w.parents = [MAIN_BEFORE, HEAD, '9' * 40]
        self.none(w)

    def test_the_merge_tree_is_not_the_tree_of_the_second_parent(self):
        w = World()
        w.trees[MERGE] = '3' * 40
        w.artifact = zipped(f'{TESTED} {"3" * 40}\n')
        self.none(w)

    # The run
    def test_no_run(self):
        w = World()
        w.runs = []
        self.none(w)

    def test_a_run_that_did_not_end_green(self):
        for conclusion in ('failure', 'cancelled', 'skipped', 'timed_out', 'neutral', 'action_required', None):
            with self.subTest(conclusion=conclusion):
                w = World()
                w.run['conclusion'] = conclusion
                self.none(w)

    def test_a_run_not_completed(self):
        w = World()
        w.run['status'] = 'in_progress'
        self.none(w)

    def test_a_run_from_a_fork(self):
        w = World()
        w.run['head_repository'] = {'full_name': 'stranger/app'}
        self.none(w)

    def test_a_run_without_a_head_repository(self):
        w = World()
        w.run['head_repository'] = None
        self.none(w)

    def test_a_run_that_was_not_a_pull_request(self):
        for event in ('push', 'workflow_dispatch', 'pull_request_target'):
            with self.subTest(event=event):
                w = World()
                w.run['event'] = event
                self.none(w)

    def test_a_run_of_another_workflow(self):
        w = World()
        w.run['path'] = '.github/workflows/other.yml'
        self.none(w)

    def test_a_run_of_another_commit(self):
        w = World()
        w.run['head_sha'] = 'f' * 40
        self.none(w)

    def test_a_run_older_than_7_days(self):
        w = World()
        w.run['created_at'] = '2026-12-15T14:59:00Z'
        self.none(w)

    def test_a_run_with_a_strange_date(self):
        for date in ('', 'yesterday', None, '2026-12-23T00:00:00Z'):
            with self.subTest(date=date):
                w = World()
                w.run['created_at'] = date
                self.none(w)

    # The jobs of the run: the full one
    def test_a_job_that_did_not_pass(self):
        for conclusion in ('skipped', 'failure', 'cancelled', None):
            with self.subTest(conclusion=conclusion):
                w = World()
                w.jobs[1]['conclusion'] = conclusion
                self.none(w)

    def test_no_jobs(self):
        w = World()
        w.jobs = []
        self.none(w)

    def test_no_gate_job(self):
        w = World()
        w.jobs = w.jobs[:2]
        self.none(w)

    # What the run tested
    def test_no_tree_artifact(self):
        w = World()
        w.artifacts = []
        self.none(w)

    def test_an_expired_tree_artifact(self):
        w = World()
        w.artifacts[0]['expired'] = True
        self.none(w)

    def test_two_tree_artifacts(self):
        w = World()
        w.artifacts = w.artifacts * 2
        self.none(w)

    def test_the_tested_tree_is_another_tree(self):
        w = World()
        w.artifact = zipped(f'{TESTED} {"4" * 40}\n')
        self.none(w)

    def test_a_broken_tree_file(self):
        for text in ('', TREE, f'{TESTED} {TREE} more', f'{TESTED} {TREE[:-1]}', f'{TESTED} {TREE.upper()}'):
            with self.subTest(text=text):
                w = World()
                w.artifact = zipped(text)
                self.none(w)

    def test_a_broken_zip(self):
        w = World()
        w.artifact = b'not a zip'
        self.none(w)

    # Errors
    def test_any_api_error(self):
        for where in ('/runs?', '/jobs', '/artifacts?', '/zip'):
            with self.subTest(where=where):
                w = World()
                w.broken = where
                self.none(w)

    def test_a_git_error(self):
        w = World()
        w.trees.pop(HEAD)
        self.none(w)

    # E7: the three conditions that had no test of their own
    def test_a_run_of_another_repository(self):
        w = World()
        w.run['repository'] = {'full_name': 'stranger/app'}
        self.none(w)

    def test_a_run_with_100_jobs_or_more(self):
        for count in (100, 101, 250):
            with self.subTest(count=count):
                w = World()
                w.jobs = w.jobs + [{'name': f'job {i}', 'status': 'completed', 'conclusion': 'success'}
                                   for i in range(count - len(w.jobs))]
                self.none(w)

    def test_99_jobs_are_still_seen_whole(self):
        w = World()
        w.jobs = w.jobs + [{'name': f'job {i}', 'status': 'completed', 'conclusion': 'success'}
                           for i in range(99 - len(w.jobs))]
        self.assertEqual(w.proof()[0], '77')

    def test_head_is_not_the_commit_of_the_run(self):
        w = World()
        w.checked_out = 'e' * 40
        self.none(w)

    def test_an_older_good_run_is_found_after_a_newer_red_one(self):
        w = World()
        red = dict(w.run, id=78, conclusion='failure')
        w.runs = [red, w.run]
        self.assertEqual(w.proof()[0], '77')


class Record(unittest.TestCase):
    def test_the_pull_request_run_writes_what_it_tested(self):
        self.assertEqual(mp.record_line(lambda *a: {('rev-parse', 'HEAD'): TESTED,
                                                    ('rev-parse', 'HEAD^{tree}'): TREE}[a]), f'{TESTED} {TREE}\n')


class Workflow(unittest.TestCase):
    text = (ROOT / '.github/workflows/ci.yml').read_text(encoding='utf-8')

    def job(self, name):
        start = self.text.index(f'\n  {name}:\n')
        end = re.search(r'\n  (?:[\w-]+:\n|#)', self.text[start + 1:])
        return self.text[start:start + 1 + end.start() if end else None]

    def test_the_heavy_jobs_skip_only_with_a_proof(self):
        for name in mp.HEAVY:
            with self.subTest(job=name):
                self.assertIn("needs.changes.outputs.proof == ''", self.job(name))

    def test_contract_copy_secret_scan_and_android_unit_never_skip_for_a_proof(self):
        for name in ('changes', 'static', 'secret-scan', 'android-unit'):
            with self.subTest(job=name):
                self.assertNotIn('outputs.proof', self.job(name).replace('proof: ${{ steps.proof.outputs.proof }}', ''))
        self.assertIn('sha256sum --quiet -c CHECKSUMS', self.job('static'))

    def test_the_pull_request_run_hands_over_what_it_tested(self):
        changes = self.job('changes')
        self.assertIn('python3 tool/main_proof.py record', changes)
        self.assertIn(f'name: {mp.ARTIFACT}', changes)
        self.assertIn('proof: ${{ steps.proof.outputs.proof }}', changes)
        self.assertIn('python3 tool/main_proof.py find', changes)
        self.assertIn('fetch-depth: 2', changes)


if __name__ == '__main__':
    unittest.main()
