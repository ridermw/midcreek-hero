import unittest
from dataclasses import replace

from tools.factory_policy import (
    Attempt, Check, Evidence, Failure, Issue, Job, Plan, Pull, Revision,
    Snapshot, active_jobs, decide,
)


ISSUE = Issue(43, "original", "ridermw", ("menu", "exit"), ("game",))
PLAN = Plan(ISSUE, "base")
REV = Revision(PLAN, "task", 49, "head")
TASK = {"id": "task", "sessions": [{"model": "sweagent-capi:gpt-6.3-astra"}]}
ATTEMPT = Attempt(PLAN, TASK)
PULL = Pull(REV, "worker", factory=True, ready=True, mergeable=True, changed=True, changes_gates=False)
BUILD = Check("Godot web viewer", "build", "pull_request", "head", "success")
PROOF = Evidence(REV, "independent", ISSUE.criteria, (BUILD,), ("Approved",), 100,
                 threads_resolved=True, changes_requested=False)
EMPTY = Snapshot(ISSUE, "base", 400, (), (), (), complete=True, authority=True,
                 writes_confirmed=True, tracker_hold=False)
GOOD = replace(EMPTY, attempts=(ATTEMPT,), pulls=(PULL,), evidence=PROOF)
FAILURE = Failure("exit", "test exit failed", "check exit trigger")
FAILED = replace(GOOD, evidence=replace(PROOF, failure=FAILURE))


class FactoryTest(unittest.TestCase):
    def action(self, snapshot, expected):
        result = decide(snapshot)
        self.assertEqual(result.action, expected, result.reason)
        self.assertTrue(result.reason)
        self.assertEqual(result, decide(snapshot))
        return result

    def test_plan_dispatch_and_duplicate_delivery(self):
        self.action(EMPTY, "plan")
        planned = replace(EMPTY, plan=PLAN)
        self.action(planned, "dispatch")
        self.action(replace(planned, attempts=(ATTEMPT, ATTEMPT)), "wait")
        self.action(replace(planned, writes_confirmed=False), "blocked")
        self.action(replace(planned, complete=False), "blocked")

    def test_pilot_capacity(self):
        october = Job("october-review", None, "in_progress", ())
        worker = Job("46562b07-1c49-4fc6-943a-73b7c453b065", 43, "in_progress", ("game",))
        draft = replace(PULL, revision=replace(REV, task=worker.task), ready=False)
        # The matching Actions run carries the same confirmed task identity.
        run = replace(worker, state="running")
        other = replace(ISSUE, number=44, paths=("tools",))
        pilot = replace(EMPTY, issue=other, plan=Plan(other, "base"),
                        jobs=(october, worker, run), pulls=(draft,))
        self.assertEqual(active_jobs(pilot.jobs), 2)
        self.action(pilot, "wait")
        self.action(replace(pilot, jobs=(october, worker, run, run)), "wait")
        self.action(replace(pilot, jobs=(october,)), "dispatch")

    def test_locks_and_capacity(self):
        for state in ("queued", "running", "uncertain", "stale", "reserved"):
            with self.subTest(state=state):
                job = Job("a", 44, state, ("game/player.gd",))
                self.action(replace(EMPTY, jobs=(job,)), "wait")
                self.action(replace(EMPTY, jobs=(replace(job, issue=43, paths=()),)), "wait")
                other = replace(job, paths=("tools",))
                self.action(replace(EMPTY, jobs=(other, replace(other, task="b"))), "wait")
        other_plan = Plan(replace(ISSUE, number=44), "base")
        self.action(replace(EMPTY, attempts=(Attempt(other_plan, TASK),)), "wait")

    def test_eligibility_and_stop_controls(self):
        for change in (dict(open=False), dict(owner="other"), dict(criteria=()),
                       dict(hold=True), dict(duplicate=True), dict(tracking=True),
                       dict(dependencies_met=False), dict(paths=())):
            self.action(replace(EMPTY, issue=replace(ISSUE, **change)), "blocked")
        for snapshot in (EMPTY, GOOD, FAILED):
            for flag in ("tracker_hold", "complete", "authority", "writes_confirmed"):
                self.action(replace(snapshot, **{flag: flag == "tracker_hold"}), "blocked")

    def test_revision_and_factory_link(self):
        for change in (dict(base="new"), dict(issue=replace(ISSUE, revision="edit"))):
            self.action(replace(GOOD, **change), "blocked")
            self.action(replace(EMPTY, plan=PLAN, **change), "blocked")
        for change in (dict(number=50), dict(task="foreign"), dict(head="new")):
            pull = replace(PULL, revision=replace(REV, **change))
            for snapshot in (FAILED, GOOD):
                self.assertIn(decide(replace(snapshot, pulls=(pull,))).action, ("wait", "verify"))
        self.action(replace(GOOD, pulls=(replace(PULL, changed=False),)), "wait")

    def test_runtime_model_must_be_in_task_sessions(self):
        for detail in ({"model": "gpt-6.3-astra"}, {"sessions": [{}]}, {"sessions": [None]},
                       {"sessions": TASK["sessions"] + [{"model": "different"}]}):
            self.action(replace(GOOD, attempts=(Attempt(PLAN, {"id": "task", **detail}),)), "blocked")

    def test_contradictory_receipts_cannot_start_or_accept_work(self):
        closed = replace(ATTEMPT, closed=REV, logged=FAILURE)
        self.action(replace(GOOD, attempts=(closed,), plan=PLAN), "blocked")
        self.action(replace(GOOD, attempts=(ATTEMPT, closed)), "blocked")
        running = Job("task", None, "running", ())
        self.action(replace(GOOD, jobs=(running,)), "wait")
        self.action(replace(EMPTY, jobs=(running,), attempts=(closed,), plan=PLAN), "blocked")

    def test_missing_attempt_receipt(self):
        self.action(replace(EMPTY, plan=PLAN, pulls=(PULL,)), "blocked")
        self.action(replace(EMPTY, plan=PLAN, pulls=(replace(PULL, factory=False),)), "dispatch")
        self.action(replace(FAILED, pulls=(replace(PULL, factory=False),)), "wait")
        other = replace(ISSUE, number=44, paths=("game/player.gd",))
        overlap = replace(PULL, revision=replace(REV, plan=Plan(other, "base")))
        self.action(replace(EMPTY, plan=PLAN, pulls=(overlap,)), "blocked")

    def test_ambiguous_or_missing_gate_data(self):
        for flag in ("changes_requested", "threads_resolved"):
            self.action(replace(GOOD, evidence=replace(PROOF, **{flag: None})), "wait")
        self.action(replace(GOOD, pulls=(replace(PULL, changes_gates=None),)), "blocked")
        for snapshot in (GOOD, FAILED):
            self.action(replace(snapshot, evidence=replace(snapshot.evidence, verifier=" ")), "wait")

    def test_independent_coverage_and_gates(self):
        self.action(replace(GOOD, evidence=None), "verify")
        for change in (dict(verifier="worker"), dict(tested=("menu",)),
                       dict(verifier=""), dict(changes_requested=True),
                       dict(threads_resolved=False), dict(verdicts=()),
                       dict(verdicts=("Approved", "Comment")),
                       dict(verdicts=("Looks good",)), dict(clean_since=None)):
            self.action(replace(GOOD, evidence=replace(PROOF, **change)), "wait")
        self.action(replace(GOOD, pulls=(replace(PULL, changes_gates=True),)), "blocked")
        for change in (dict(ready=False), dict(mergeable=False)):
            self.action(replace(GOOD, pulls=(replace(PULL, **change),)), "wait")

    def test_required_build_not_main_or_deploy(self):
        deploy = replace(BUILD, job="deploy", result="skipped")
        for checks in ((), (deploy,), (replace(BUILD, head="old", event="push"),),
                       (replace(BUILD, head="old"),), (replace(BUILD, result="failure"),)):
            self.action(replace(GOOD, evidence=replace(PROOF, checks=checks)), "wait")
        self.action(replace(GOOD, evidence=replace(PROOF, checks=(BUILD, deploy))), "merge_candidate")

    def test_continuous_clean_window(self):
        self.action(replace(GOOD, now=399), "wait")
        self.assertEqual(self.action(GOOD, "merge_candidate").revision, REV)
        self.action(replace(GOOD, evidence=replace(PROOF, clean_since=399)), "wait")

    def test_only_verified_failure_proposes_rejection(self):
        result = self.action(FAILED, "reject_and_retry")
        self.assertEqual((result.revision, result.failure), (REV, FAILURE))
        self.assertTrue(FAILED.issue.open)
        for change in (dict(verifier="worker"), dict(failure=replace(FAILURE, lesson="")),
                       dict(failure=replace(FAILURE, criterion="unrelated")),
                       dict(failure=replace(FAILURE, kind="infrastructure"))):
            self.action(replace(FAILED, evidence=replace(FAILED.evidence, **change)), "wait")

    def test_retry_requires_confirmed_log_and_closure_and_stops_at_three(self):
        history = []
        for n in range(3):
            task = str(n)
            rev = replace(REV, task=task, number=50 + n)
            attempt = Attempt(PLAN, dict(TASK, id=task), closed=rev)
            self.action(replace(EMPTY, attempts=(*history, attempt)), "blocked")
            history.append(replace(attempt, logged=FAILURE))
            self.action(replace(EMPTY, attempts=tuple(history), plan=PLAN),
                        "dispatch" if n < 2 else "blocked")
        self.action(replace(EMPTY, attempts=tuple(history), base="updated"), "blocked")
        self.action(replace(FAILED, attempts=(*history[:2], ATTEMPT)), "blocked")
