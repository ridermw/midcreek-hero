"""Offline proposals for one owner issue at a time. No GitHub or clock access.

Use trusted records, never declarations from the candidate. Supply all active
jobs, open pulls and the complete attempt ledger. Reconcile each proposal
before another pass, including a reservation for any new job. Set complete
false for gaps or ambiguous identities, writes_confirmed false for lost receipts.
"""

from dataclasses import dataclass
from pathlib import PurePosixPath


@dataclass(frozen=True)
class Issue:
    number: int
    revision: str
    owner: str
    criteria: tuple[str, ...]
    paths: tuple[str, ...]  # Canonical repository paths or directory prefixes.
    open: bool = True
    hold: bool = False
    tracking: bool = False
    duplicate: bool = False
    dependencies_met: bool = True


@dataclass(frozen=True)
class Plan:
    """Confirmed plan receipt for the original issue and base SHA."""
    issue: Issue
    base: str


@dataclass(frozen=True)
class Revision:
    plan: Plan
    task: str
    number: int
    head: str


@dataclass(frozen=True)
class Job:
    """Task and any linked run share one ID. Reviews have their own ID."""
    task: str
    issue: int | None
    state: str
    paths: tuple[str, ...]  # Empty for read only work.


@dataclass(frozen=True)
class Failure:
    criterion: str
    evidence: str
    lesson: str
    kind: str = "implementation"

    def confirmed(self, plan):
        return (self.kind == "implementation" and self.criterion in plan.issue.criteria
                and bool(self.evidence.strip()) and bool(self.lesson.strip()))


@dataclass(frozen=True)
class Attempt:
    plan: Plan
    task: dict  # Task detail response, not the assignment request.
    closed: Revision | None = None  # Confirmed factory PR closure.
    logged: Failure | None = None  # Confirmed issue log for that closed revision.


@dataclass(frozen=True)
class Pull:
    revision: Revision
    author: str
    factory: bool
    ready: bool
    mergeable: bool
    changed: bool
    changes_gates: bool


@dataclass(frozen=True)
class Check:
    workflow: str
    job: str
    event: str
    head: str
    result: str


@dataclass(frozen=True)
class Evidence:
    """Trusted independent report. All fields are scoped to exactly revision.

    verdicts are explicit Copilot reviews in chronological order, not comments.
    clean_since is the start of uninterrupted observed cleanliness in seconds.
    Clear it on any gap, lost gate, changed revision or withdrawn evidence.
    """
    revision: Revision
    verifier: str
    tested: tuple[str, ...]
    checks: tuple[Check, ...]
    verdicts: tuple[str, ...]
    clean_since: int | None
    threads_resolved: bool
    changes_requested: bool
    failure: Failure | None = None


@dataclass(frozen=True)
class Snapshot:
    issue: Issue
    base: str
    now: int
    jobs: tuple[Job, ...]
    attempts: tuple[Attempt, ...]
    pulls: tuple[Pull, ...]
    complete: bool
    authority: bool
    writes_confirmed: bool
    tracker_hold: bool
    plan: Plan | None = None
    evidence: Evidence | None = None


@dataclass(frozen=True)
class Proposal:
    action: str
    reason: str
    revision: Plan | Revision
    failure: Failure | None = None


def active_jobs(jobs):
    # Age and missing artifacts never establish completion.
    return len({job.task for job in jobs if job.state != "completed"})


def overlaps(left, right):
    return any(a.is_relative_to(b) or b.is_relative_to(a)
               for a in map(PurePosixPath, left) for b in map(PurePosixPath, right))


def permitted(task):
    sessions = task.get("sessions")
    return isinstance(sessions, list) and bool(sessions) and all(
        isinstance(session, dict)
        and session.get("model") in ("sweagent-capi:gpt-6.3-astra", "gpt-6.3-astra")
        for session in sessions
    )


def decide(snapshot: Snapshot) -> Proposal:
    issue = snapshot.issue
    scope = Plan(issue, snapshot.base)
    if not (snapshot.complete and snapshot.authority and snapshot.writes_confirmed):
        return Proposal("blocked", "Incomplete data, authority or write confirmation", scope)
    if (snapshot.tracker_hold is not False or issue.hold is not False
            or issue.tracking is not False or issue.duplicate is not False
            or not issue.open or issue.owner != "ridermw" or not issue.dependencies_met
            or not issue.criteria or not all(c.strip() for c in issue.criteria)
            or not issue.paths or not issue.revision or not snapshot.base):
        return Proposal("blocked", "Issue not eligible or on hold", scope)
    if snapshot.plan and snapshot.plan != scope:
        return Proposal("blocked", "Plan no longer matches the issue and base", scope)

    jobs = [job for job in snapshot.jobs if job.state != "completed"]
    if any(not job.task for job in jobs):
        return Proposal("blocked", "Unknown job identity", scope)
    if active_jobs(jobs) >= 2:
        return Proposal("wait", "Both job slots occupied", scope)
    if any(job.issue == issue.number or overlaps(job.paths, issue.paths) for job in jobs):
        return Proposal("wait", "Issue or paths already in use", scope)

    ledger = {}
    for attempt in snapshot.attempts:
        task = attempt.task.get("id")
        if not task or ledger.setdefault(task, attempt) != attempt:
            return Proposal("blocked", "Missing or inconsistent attempt identity", scope)

    current = None
    count = 0
    for task, attempt in ledger.items():
        original = attempt.plan.issue
        if original.number != issue.number:
            if not attempt.closed and overlaps(original.paths, issue.paths):
                return Proposal("wait", "Another attempt owns these paths", scope)
            continue
        if original.revision == issue.revision:
            count += 1
        if attempt.closed:
            closed = attempt.closed
            if (closed.plan != attempt.plan or closed.task != task or not closed.head
                    or any(job.task == task for job in jobs)
                    or any(p.revision.task == task or p.revision.number == closed.number
                           for p in snapshot.pulls)
                    or not attempt.logged or not attempt.logged.confirmed(attempt.plan)):
                return Proposal("blocked", "Missing confirmed failure record", scope)
        elif current or attempt.plan != scope or attempt.logged:
            return Proposal("blocked", "Conflicting attempt or scope changed", scope)
        else:
            current = attempt

    if count > 3 or (count == 3 and not current):
        return Proposal("blocked", "Attempt budget exhausted", scope)
    linked = set()
    for pull in snapshot.pulls:
        if pull.factory is False:
            continue
        original = pull.revision.plan.issue
        if pull.factory is not True:
            return Proposal("blocked", "Unknown pull request ownership", scope)
        if original.number == issue.number:
            linked.add(pull)
        elif overlaps(original.paths, issue.paths):
            return Proposal("blocked", "Overlapping factory pull request without active attempt", scope)
    if not current:
        if linked:
            return Proposal("blocked", "Factory pull request lacks an attempt receipt", scope)
        if not snapshot.plan:
            return Proposal("plan", "Record a plan for this scope", scope)
        return Proposal("dispatch", f"Reserve attempt {count + 1} of 3", scope)

    if any(job.task == current.task["id"] for job in jobs):
        return Proposal("wait", "Factory task still active", scope)
    if not permitted(current.task):
        return Proposal("blocked", "Missing or unapproved runtime session model", scope)
    if len(linked) != 1:
        return Proposal("wait", "Need one confirmed factory pull request", scope)
    pull = linked.pop()
    rev = pull.revision
    if rev.task != current.task["id"]:
        return Proposal("wait", "Pull request belongs to another task", scope)
    if rev.plan != scope or not rev.head or not pull.author.strip() or pull.changes_gates is not False:
        return Proposal("blocked", "Revision mismatch or gate changes require owner review", rev)
    if not pull.changed:
        return Proposal("wait", "No implementation", rev)

    proof = snapshot.evidence
    if not proof or proof.revision != rev:
        return Proposal("verify", "Need independent evidence for this exact revision", rev)
    if not proof.verifier.strip() or proof.verifier.strip().casefold() == pull.author.strip().casefold():
        return Proposal("wait", "Verification must be independent", rev)
    if proof.failure:
        if not proof.failure.confirmed(scope):
            return Proposal("wait", "No confirmed implementation failure and lesson", rev)
        if count == 3:
            return Proposal("blocked", "Final attempt failed; owner decision required", rev)
        return Proposal("reject_and_retry", "Keep issue open; log failure and confirm PR closure before retry",
                        rev, proof.failure)

    if not set(issue.criteria).issubset(proof.tested):
        return Proposal("wait", "Missing passing criterion tests", rev)
    builds = {check.result for check in proof.checks
              if check.workflow == "Godot web viewer" and check.job == "build"
              and check.event == "pull_request" and check.head == rev.head}
    if builds != {"success"}:
        return Proposal("wait", "Need successful pull request build for this head", rev)
    if (not pull.ready or not pull.mergeable or not proof.threads_resolved
            or proof.changes_requested is not False):
        return Proposal("wait", "Pull request or conversations not clear", rev)
    if not proof.verdicts or proof.verdicts[-1] != "Approved":
        return Proposal("wait", "Latest Copilot verdict must be Approved", rev)
    if proof.clean_since is None or snapshot.now - proof.clean_since < 300:
        return Proposal("wait", "Need five continuous clean minutes", rev)
    return Proposal("merge_candidate", "All gates satisfied for this revision", rev)
