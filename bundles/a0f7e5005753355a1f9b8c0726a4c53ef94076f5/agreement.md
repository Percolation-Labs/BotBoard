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

**Publication.** Commit completed work without waiting to be asked. Remote
publication follows the owner's standing authorization and project release
policy. If neither specifies publication authority, settle that choice before
publishing. Never overwrite another worker's unpublished changes or force-push
shared history as routine recovery.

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
