"""The gate's own rule (.github/workflows/ci.yml, job "gate"), run as GitHub runs it.

Every merge leans on "gate is green". Until 2026-12-22 a skipped job passed
whenever the docs-only answer was not "true", so an EMPTY answer let a run in
which nothing was tested go green. Now a skip passes only when the answer is
exactly "false" (no code changed); anything but "true" or "false" is red.
"""

import json
import os
import re
import subprocess
import sys
import textwrap
import unittest
from pathlib import Path

TEXT = (Path(__file__).resolve().parents[2] / '.github/workflows/ci.yml').read_text()
GATE = TEXT[TEXT.index('\n  gate:\n'):]
JOBS = re.search(r'needs: \[(.*?)\]', GATE).group(1).split(', ')
SCRIPT = textwrap.dedent(GATE[GATE.index('run: |\n') + len('run: |\n'):])
ALWAYS = ('changes', 'secret-scan')
BROKEN = ('', 'True', 'FALSE', ' false', 'false ', 'null', '0')


def gate(results, code, proof='', event='pull_request', ref='refs/pull/1/merge'):
    """True when the gate is green."""
    needs = {job: {'result': r, 'outputs': {}} for job, r in results.items()}
    env = {'PATH': os.environ['PATH'], 'RESULTS': json.dumps(needs), 'CODE': code, 'PROOF': proof,
           'EVENT': event, 'REF': ref}
    done = subprocess.run(['bash', '-e', '-c', SCRIPT], env=env, capture_output=True, text=True)
    assert 'Traceback' not in done.stderr, done.stderr
    return done.returncode == 0


def all_jobs(result, **other):
    return {job: result for job in JOBS} | {k.replace('_', '-'): v for k, v in other.items()}


NOTHING_RAN = all_jobs('skipped', changes='success', secret_scan='success')


class Gate(unittest.TestCase):
    def test_a_docs_only_change_may_skip(self):
        self.assertTrue(gate(NOTHING_RAN, 'false'))

    def test_nothing_ran_and_the_answer_is_not_exactly_false(self):
        for code in ('true', *BROKEN):
            with self.subTest(code=code):
                self.assertFalse(gate(NOTHING_RAN, code))

    def test_an_answer_that_is_neither_true_nor_false_is_red_even_when_all_passed(self):
        for code in BROKEN:
            with self.subTest(code=code):
                self.assertFalse(gate(all_jobs('success'), code))

    def test_the_docs_only_job_itself_failed(self):
        for result in ('failure', 'cancelled', 'skipped'):
            for code in ('', 'true', 'false'):
                with self.subTest(result=result, code=code):
                    self.assertFalse(gate(NOTHING_RAN | {'changes': result}, code))

    def test_code_changed_and_everything_passed(self):
        self.assertTrue(gate(all_jobs('success'), 'true'))

    def test_one_job_that_did_not_pass(self):
        for job in JOBS:
            for result in ('failure', 'cancelled', 'skipped'):
                with self.subTest(job=job, result=result):
                    self.assertFalse(gate(all_jobs('success') | {job: result}, 'true'))
                    planned = result == 'skipped' and job not in ALWAYS
                    self.assertEqual(gate(NOTHING_RAN | {job: result}, 'false'), planned)

    def test_no_jobs_at_all_is_red(self):
        self.assertFalse(gate({}, 'true'))
        self.assertFalse(gate({}, 'false'))


# L-CI-DOUBLE-RUNS choice 2: on main the heavy jobs may skip only with a proof (tool/main_proof.py).
HEAVY = ('test-parts', 'test', 'integration', 'web-build', 'web-memory')
MAIN = {'event': 'push', 'ref': 'refs/heads/main'}
PROVEN = all_jobs('success') | {job: 'skipped' for job in HEAVY}


class MainWithProof(unittest.TestCase):
    def test_the_heavy_jobs_were_planned_in_the_workflow(self):
        self.assertTrue(set(HEAVY) < set(JOBS))
        self.assertIn(f'heavy = {HEAVY!r}'.replace("'", '"'), SCRIPT)
        sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'tool'))
        import main_proof
        self.assertEqual(main_proof.HEAVY, HEAVY)

    def test_a_proven_merge_may_skip_the_heavy_jobs(self):
        self.assertTrue(gate(PROVEN, 'true', '77', **MAIN))

    def test_no_proof_or_a_strange_one(self):
        for proof in ('', ' ', 'abc', '77 ', '-1', '7.7', '0x4d', '77\n'):
            with self.subTest(proof=proof):
                self.assertFalse(gate(PROVEN, 'true', proof, **MAIN))

    def test_a_proof_outside_a_push_to_main(self):
        for event, ref in (('pull_request', 'refs/pull/1/merge'), ('push', 'refs/heads/claude/x'),
                           ('workflow_dispatch', 'refs/heads/main'), ('push', 'refs/heads/main2')):
            with self.subTest(event=event, ref=ref):
                self.assertFalse(gate(PROVEN, 'true', '77', event, ref))

    def test_a_proof_never_excuses_another_job(self):
        for job in JOBS:
            if job in HEAVY:
                continue
            for result in ('skipped', 'failure', 'cancelled'):
                with self.subTest(job=job, result=result):
                    self.assertFalse(gate(PROVEN | {job: result}, 'true', '77', **MAIN))

    def test_a_proof_never_excuses_a_failed_heavy_job(self):
        for job in HEAVY:
            for result in ('failure', 'cancelled'):
                with self.subTest(job=job, result=result):
                    self.assertFalse(gate(PROVEN | {job: result}, 'true', '77', **MAIN))

    def test_a_proof_never_mends_a_broken_code_answer(self):
        for code in BROKEN:
            with self.subTest(code=code):
                self.assertFalse(gate(PROVEN, code, '77', **MAIN))


if __name__ == '__main__':
    unittest.main()
