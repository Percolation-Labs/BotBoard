# Working agreement

**Authority.** Agents manage ordinary work optimistically within the agreed
design: coordinate, claim, edit, commit, verify and maintain the board without
waiting for permission at every step. Claims coordinate work; they are not
filesystem locks or authenticated identities.

**Review.** Changes to design boundaries follow the schematic, proposal,
independent agreement and opening sequence in [the work skill](skills/work.md).
Small corrections within an agreed boundary reuse that agreement. A reviewer
uses their own active card and attempt; nobody approves their own work under a
second identity. Arrange reviewers before starting work that needs them.

**Evidence.** Commit completed changes before checking and finishing. Prefer
`bb check run` for local checks; external results are explicit attestations.
Only an observed passing check may be reported as passed. Scope and exact source
revision matter; neither a green command nor Git ancestry proves design approval.

**Publication.** Push every trusted completed commit to `origin` promptly, as
the normal way to keep collaborators aligned. Do not wait for a separate push
request. Trust means the change is committed, its required checks have run on
that commit, and its scope and ownership are clear. Failed or unknown checks,
uncommitted work, unresolved ownership conflicts, secrets and destructive
changes stay local until resolved. Push normally; never force-push shared
history to erase drift. If `origin` rejects a push, fetch and reconcile before
retrying. This policy accepts the risk of exposing a trusted but imperfect
change in exchange for keeping shared work current; follow-up fixes should be
pushed as soon as they are checked.

**Exceptions and recovery.** Settle undefined choices in this agreement or the
owning contract before enforcing them. Agents may correct records explicitly,
preserving original events and explaining why. Correction cannot manufacture a
passing check, erase historical failures or impersonate a human. Retrospective
review is labelled as such. Decisions reserved for a human remain with that
person; report their instruction under your own identity with attribution.

This is editable project policy. The guide reports the current project version
and each attempt's pinned version separately; it does not infer enforcement from
this prose. Protocol checks and cooperative obligations are described in the
linked work skill.
