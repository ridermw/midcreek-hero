"""Run locally from the repository root: python3 -m tools.factory_example"""

from dataclasses import replace

from tools.factory_policy import Issue, Job, Snapshot, decide


if __name__ == "__main__":
    issue = Issue(43, "original", "ridermw", ("Select all levels",), ("game",))
    snapshot = Snapshot(issue, "base", 0, (), (), (), complete=True, authority=True,
                        writes_confirmed=True, tracker_hold=False)
    plan = decide(snapshot)
    print(plan.action, plan.reason)
    snapshot = replace(snapshot, plan=plan.revision)
    proposal = decide(snapshot)
    print(proposal.action, proposal.reason)
    reservation = Job("example", 43, "reserved", issue.paths)
    repeat = decide(replace(snapshot, jobs=(reservation,)))
    print(repeat.action, repeat.reason)
