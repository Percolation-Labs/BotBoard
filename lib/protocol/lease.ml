open Domain

let grant ~now (p : project) =
  let seconds = Option.value ~default:default_lease_seconds p.lease in
  { seconds; expires_at = now + seconds }

let expired ~now (h : holding) = match h.lease with None -> false | Some l -> now >= l.expires_at

let renew ~now (h : holding) =
  match h.lease with
  | None -> Fault.conflict "Attempt predates claim leases and does not expire"
  | Some l -> { h with lease = Some { l with expires_at = now + l.seconds } }

let reclaim ~now ~operation ~agent ~model ~base_commit (p : project) (c : card) =
  match (c.status, c.holding) with
  | (Doing | Waiting), Some { lease = None; _ } ->
      Fault.conflict "Attempt predates claim leases and cannot be claimed again"
  | (Doing | Waiting), Some ({ lease = Some l; _ } as h) when now < l.expires_at ->
      Fault.conflict
        (Printf.sprintf "Claim is live until %d; holder %s, attempt %s; use bb agent guide %s %s"
           l.expires_at h.agent h.attempt c.project h.agent)
  | (Doing | Waiting), Some _ ->
      {
        agent;
        model;
        attempt = operation;
        bundle = p.bundle;
        policy = p.policy;
        lease = Some (grant ~now p);
        base_commit;
      }
  | _ -> Fault.conflict "Only held doing or waiting cards can be claimed again"
