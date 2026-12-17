# Workspace boundary

Reserved for scratch lifecycle, coherent checkpoint capture, safe restore and explicit shared-file publication. This boundary owns local effects and their reconciliation. It does not decide who owns a resource. No per-agent worktree is required. Optional execution views are separate and must be disposable.
