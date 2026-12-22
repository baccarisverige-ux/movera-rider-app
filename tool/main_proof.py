#!/usr/bin/env python3
"""May the CI gate on main skip its heavy jobs? (L-CI-DOUBLE-RUNS choice 2, .github/workflows/ci.yml job "changes")

  main_proof.py record   pull request run: writes what it tests ("<commit> <tree>") to tested-tree.txt
  main_proof.py find     push to main: writes proof=<run id> to $GITHUB_OUTPUT, or proof= (empty) = run everything

A proof exists ONLY when all of this holds; anything unclear, missing or failing gives no proof:
  - this run is a push to refs/heads/main, and its commit has exactly two parents;
  - the second parent's tree is the merge commit's tree;
  - a CI gate run (.github/workflows/ci.yml) of event pull_request, from a branch of THIS repository (not a fork),
    for that second parent, is completed and green, at most 7 days old;
  - every job of that run passed (none skipped), the job "gate" among them;
  - that run handed over exactly one tested-tree artifact, and the tree in it is byte for byte the merge's tree.
The workflow files are in the tree, so the same tree means the same jobs ran. It prints which run it relies on.
"""
import datetime
import io
import json
import os
import re
import subprocess
import sys
import zipfile

ARTIFACT = 'tested-tree'
TREE_FILE = 'tested-tree.txt'
WORKFLOW = '.github/workflows/ci.yml'
HEAVY = ('test-parts', 'test', 'integration', 'web-build', 'web-memory')
MAX_AGE = datetime.timedelta(days=7)
SHA = re.compile(r'[0-9a-f]{40}')


class NoProof(Exception):
    pass


def need(ok, why):
    if not ok:
        raise NoProof(why)


def record_line(git):
    return f"{git('rev-parse', 'HEAD')} {git('rev-parse', 'HEAD^{tree}')}\n"


def tested(zip_bytes):
    with zipfile.ZipFile(io.BytesIO(zip_bytes)) as z:
        text = z.read(TREE_FILE).decode('ascii')
    parts = text.split()
    need(text == ' '.join(parts) + '\n' and len(parts) == 2 and all(SHA.fullmatch(p) for p in parts),
         f'the tested-tree file is not "<commit> <tree>": {text!r}')
    return parts


def created(run, now):
    stamp = run.get('created_at') or ''
    need(re.fullmatch(r'\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ', stamp), f'run {run.get("id")}: no clear date')
    when = datetime.datetime.strptime(stamp, '%Y-%m-%dT%H:%M:%SZ').replace(tzinfo=datetime.timezone.utc)
    need(when <= now, f'run {run.get("id")}: date in the future')
    need(now - when <= MAX_AGE, f'run {run.get("id")}: older than 7 days')


def check_run(run, repo, head, tree, api, download, now):
    """The run's tested commit if it is a full green pull request run that tested `tree`; NoProof otherwise."""
    rid = run.get('id')
    need(isinstance(rid, int), 'a run without an id')
    need(run.get('event') == 'pull_request', f'run {rid}: not a pull request run')
    need(run.get('path') == WORKFLOW, f'run {rid}: another workflow')
    need(run.get('head_sha') == head, f'run {rid}: another commit')
    need((run.get('repository') or {}).get('full_name') == repo, f'run {rid}: another repository')
    need((run.get('head_repository') or {}).get('full_name') == repo, f'run {rid}: from a fork')
    need(run.get('status') == 'completed' and run.get('conclusion') == 'success', f'run {rid}: not green')
    created(run, now)
    jobs = api(f'repos/{repo}/actions/runs/{rid}/jobs?filter=latest&per_page=100')['jobs']
    need(jobs and len(jobs) < 100, f'run {rid}: no jobs, or too many to see')
    bad = [j.get('name') for j in jobs if j.get('status') != 'completed' or j.get('conclusion') != 'success']
    need(not bad, f'run {rid}: jobs that did not pass: {bad}')
    need('gate' in [j.get('name') for j in jobs], f'run {rid}: no gate job')
    found = [a for a in api(f'repos/{repo}/actions/runs/{rid}/artifacts?per_page=100')['artifacts']
             if a.get('name') == ARTIFACT]
    need(len(found) == 1 and found[0].get('expired') is False, f'run {rid}: not exactly one {ARTIFACT}')
    commit, its_tree = tested(download(f'repos/{repo}/actions/artifacts/{found[0]["id"]}/zip'))
    need(its_tree == tree, f'run {rid}: tested tree {its_tree}, the merge has {tree}')
    return commit


def find_proof(env, git, api, download, now, say):
    """The run id as text, or '' (= run everything). Never raises."""
    try:
        repo, sha = env.get('GITHUB_REPOSITORY', ''), env.get('GITHUB_SHA', '')
        need(env.get('GITHUB_EVENT_NAME') == 'push' and env.get('GITHUB_REF') == 'refs/heads/main',
             'not a push to main')
        line = git('rev-list', '--parents', '-n', '1', 'HEAD').split()
        need(line and line[0] == sha, 'HEAD is not the commit of this run')
        need(len(line) == 3, f'{len(line) - 1} parent(s), not a merge of two')
        head = line[2]
        tree, head_tree = git('rev-parse', 'HEAD^{tree}'), git('rev-parse', f'{head}^{{tree}}')
        need(SHA.fullmatch(tree) and tree == head_tree, f'merge tree {tree} is not the second parent\'s {head_tree}')
        runs = api(f'repos/{repo}/actions/workflows/ci.yml/runs?head_sha={head}&event=pull_request&per_page=100')
        why = 'no pull request run for the second parent'
        for run in runs['workflow_runs']:
            try:
                commit = check_run(run, repo, head, tree, api, download, now)
            except NoProof as e:
                why = str(e)
                continue
            say(f'PROOF: CI gate run {run["id"]} ({run.get("html_url")}) of pull request head {head} tested commit '
                f'{commit} with tree {tree}, the same tree as this merge {sha}. Heavy jobs skip: {", ".join(HEAVY)}.')
            return str(run['id'])
        raise NoProof(why)
    except Exception as e:  # noqa: BLE001 - any doubt means: run everything
        say(f'No proof ({type(e).__name__}: {e}); run everything.')
        return ''


def _git(*args):
    return subprocess.run(['git', *args], check=True, capture_output=True, text=True).stdout.strip()


def _api(path):
    return json.loads(subprocess.run(['gh', 'api', path], check=True, capture_output=True, text=True).stdout)


def _download(path):
    return subprocess.run(['gh', 'api', path], check=True, capture_output=True).stdout


def main(args):
    if args == ['record']:
        with open(TREE_FILE, 'w', encoding='ascii') as f:
            f.write(record_line(_git))
        return 0
    if args == ['find']:
        def say(text):
            print(text)
            if os.environ.get('GITHUB_STEP_SUMMARY'):
                with open(os.environ['GITHUB_STEP_SUMMARY'], 'a', encoding='utf-8') as s:
                    s.write(text + '\n')
        proof = find_proof(os.environ, _git, _api, _download, datetime.datetime.now(datetime.timezone.utc), say)
        with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as out:
            out.write(f'proof={proof}\n')
        return 0
    sys.exit(__doc__)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
