type result = { state : Domain.t; output : Json.t }
(** Pure decisions over a validated snapshot. Prepared commit/tree values come from the effect
    adapter; this module performs no Git or filesystem work. *)

val apply : operation:string -> now:int -> Action.t -> Domain.t -> result
(** [now] is the client's observed time in integer Unix seconds. It sets new leases and decides
    expiry (see {!Lease}); claim and renew results record it through [expires_at].

    [Acquire_files] returns one decision for the whole set or raises [Fault.Conflict] with all
    conflicting paths. It never returns a partial acquisition.

    CARD-DISCOVERY-1: own unexpired live claims return the existing card unchanged, including
    Waiting status and all holds. The receipt ID remains distinct from its retained attempt. Legacy
    own holdings without leases also remain unchanged; expired claims use normal takeover. *)

(** MAP-ADD-1 / PURGE-1: [Configure] permits additional paths/modules while attempts exist,
    preserving every existing module and its path ownership regardless of ordering. Removal or
    reassignment conflicts; rejected configuration leaves state unchanged. [Configure_purge]
    additionally permits removing unheld paths verified deleted from source while still blocking
    module deletion, path reassignment and held-resource removal. Existing attempts retain their
    pinned bundle, policy and lease. *)

(** CONFLICT-1: competing file acquisitions identify the current agent/card and flag shared-file
    contention with a decomposition hint. This does not infer a correct split or grant ownership;
    batch refusal remains atomic. Contract conflicts do not imply that their deliberately shared
    interface should be split. *)

val find_card : Domain.t -> string -> string -> Domain.card
