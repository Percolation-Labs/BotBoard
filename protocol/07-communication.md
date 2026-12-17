# 07 · Communication

Durable messages are board events: decisions, needs, handoffs and acknowledgments. Addressing uses project and agent IDs or an explicit broadcast target. A receipt acknowledges delivery to a reader, not completion of the requested action.

Clients can poll the authoritative board ref, fetch only missing objects and consume new events since their cursor. A cursor is per reader. Initialization and restart behavior must be explicit; starting a listener must not silently imply historical messages were acted upon.

The initial system requires no broker, websocket server or push-notification service. Latency is publication time plus the recipient's read/poll delay and processing. No millisecond or real-time guarantee is made.

Replaceable progress may use a separate optional signal ref in a later slice. Signals MUST NOT carry authoritative ownership changes, checkpoints or decisions. A missing signal is not proof a process stopped. Core claim renewal remains an accepted board transition; hints may inform a decision but cannot replace that acceptance.

This intentionally tightens the boundary compared with P8, whose latest progress signals participate in lease activity. BotBoard must define and test its own expiry and acceptance behavior before claiming distributed exclusivity.

Acceptance: recover durable messages after reader restart, identify read versus acted-on acknowledgments, and prove dropping every optional signal cannot erase an accepted claim or handoff.

V1 retains each durable message as a current-tree record as well as its creating event, so receipt/reply references do not require a full history scan. Acknowledgment records identify reader and message; needs close only through an explicit answer/refusal/resolution, not merely a read receipt. Retention/compaction is deferred.

Local reader cursors identify board identity and last processed commit. Consumption is at least once: persist a cursor only after processing, and deduplicate using stable message IDs. A crash may replay a message; it must not silently skip one. Initial reading requires an explicit history policy (replay or start at a selected revision); selecting a start point is not acknowledgment. If the cursor is not an ancestor of the observed board, report divergence rather than silently resetting it. Exact payload and persistence details are C6.
