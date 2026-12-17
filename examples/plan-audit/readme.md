# Replay a planning agreement (PLAN-1)

From the source project, run `python3 /path/to/examples/plan-audit/audit.py PROJECT`
with Python 3.10+ and the local board at refs/heads/botboard. To require a known
roster, append reviewer IDs as separate arguments. Keep source HEAD and board
history available. The output is JSON Lines in first-parent order with Git dates,
board revisions, operation IDs and requests. Save it privately. It can contain
sensitive messages. The last record reports the open revision or an error.

Follow [the message convention](../../defaults/bundle/skills/work.md). Use one
planning cycle at a time per project. A new schematic after opening starts a
new cycle. A revised design discards approvals. An objection requires a new
design. Only the schematic holder publishes design and open. All reviewers
must still hold the same active attempts at opening. Iterations, finishes and check
reports require an open design and a descendant source revision. A nonzero
exit indicates incomplete history or a violation. Correct the work and retain
the failed history for review. Replay stops at the first violation.

This is a read-only example for trusted, complete v0 repositories. It checks
recorded ordering and referenced commits, not authorship, source file contents,
wall-clock ordering, test execution or readiness to finish. Review the actual
design diff, the roster and check outcomes. Rewriting local refs can change
the evidence. Retain both Git histories independently for later comparison.
