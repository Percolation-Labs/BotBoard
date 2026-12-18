# Try v0 in a new project

Install `bb`, then set `BB_SOURCE` to this BotBoard checkout's absolute path. All paths below are explicit; scratch lives beside the source, not in a worktree.

```sh
export BB_SOURCE=/absolute/path/to/BotBoard
mkdir bb-demo
cd bb-demo
bb board init --bare
printf 'hello\n' > hello.txt
git add hello.txt
git commit -m 'Add greeting'
# Git needs your normal user.name and user.email for source commits.
bb project register demo "$BB_SOURCE/defaults/bundle" "$BB_SOURCE/examples/v0/project.json"
bb agent register demo ada Ada
bb card create demo greeting 'Deliver greeting' 'Committed greeting reads hello' app
bb --operation greeting-1 card claim demo greeting ada
bb resource acquire demo greeting ada greeting-1 file hello.txt
commit=$(git rev-parse HEAD)
git show "$commit:hello.txt" | grep -qx hello
# Record passed only after that check succeeded.
bb check record demo greeting ada greeting-1 "$commit" greeting passed
bb card finish demo greeting ada greeting-1 "$commit"
bb board status
```

For shared authority, configure a normal Git remote and push your source, then use `bb board init --bare --remote origin` instead of local initialization. Each other clone uses that same command. Board state lives on its own ref; it is never checked out over your source. An existing remote choice is preserved by plain `bb board init --bare`.

## Hand work over

```sh
bb card create demo next 'Improve greeting' 'New greeting is reviewed' app
bb --operation next-1 card claim demo next ada
mkdir ../bb-drafts
printf 'hello again\n' > ../bb-drafts/hello.txt
bb card release demo next ada next-1 ../bb-drafts
bb agent register demo bob Bob
bb --operation next-2 card claim demo next bob
bb card restore demo next ../bb-restored
bb message send demo bob ada 'Draft restored; checking it against current source'
bb message list demo
```

With remote authority the claim/restore can run from another source clone. Only supplied draft files and committed HEAD are captured; include every unique draft that the successor needs. Restoration never overwrites source. Complete source edits and Git delivery separately, then record evidence for the actual delivered commit. Keep local drafts until the accepted receipt is known.

## Change policy deliberately

Copy `project.json` outside the source tree, edit `finish_policy` (`verified`, `commit`, `central`) or `max_active_cards`, then run `bb project configure demo "$BB_SOURCE/defaults/bundle" /path/to/project.json`. Existing attempts retain their finish policy and bundle. Changing the module map while work is held is refused. Every tracked source file must have exactly one module owner.

Use `bb --operation ID ...` when an operation may need retrying. A lost response is not proof of failure: repeat the identical request with the same ID. Reusing an ID for different content fails. Default generated IDs appear in successful JSON output and uncertain-publication diagnostics.

V0 implements leased claims that anyone may claim again once expired (nothing happens automatically), not shared-file put, optional execution views or a test runner. The richer `examples/bundles/shared-tree` describes v1 and is intentionally not accepted as a v0 capability bundle.
