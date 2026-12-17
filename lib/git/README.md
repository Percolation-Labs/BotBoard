# Git boundary

Process executes argv directly without shell interpolation. Store uses standard Git objects, trees, private indexes and guarded ref publication. Remote observations fetch exact observed object IDs without touching FETCH_HEAD or the shared index. Rejection and unknown outcomes are reconciled by the client. No Git formats or transport are reimplemented.
