---
name: distributed-coordination
description: Coordinate decisions and authority across agents without depending on a real-time broker.
---

# Agree through the board

Record decisions, needs, handoffs and acceptance as durable events. Address participants by stable IDs. Read new events between work steps; an acknowledgment of receipt is not evidence that the requested work is complete.

Progress reports may be replaceable signals. They do not grant authority or substitute for accepted claim renewal. A silent worker may still be running; takeover must invalidate its old attempt at publication.

If disconnected, keep local experiments and label claims provisional. Reconnect, read accepted state and resolve conflicts before publishing shared effects. Never force the board to your version to win a race.

Keep messages at the grain of decisions and work boundaries, not every token or file write. Do not invent a coordinator service when Git-backed state and polling meet the need.
