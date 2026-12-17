# Homebrew distribution scaffold

`botboard.rb.in` is an inactive template, not an installable formula. Generate `botboard.rb` only from an accepted release's real URLs, version and checksums, after both target installations pass. Package name is `botboard`; installed command is `bb`.

Keep the formula small: select the platform archive, install `bin/bb` and `share/botboard`, test the installed shell and later one real protocol operation. Do not import P8's Python dependency, wrappers, worktree creation or automatic branch pushing.

Private GitHub downloads need an explicit supported authentication approach before advertising a brew command. Do not copy tokens into formula URLs. See [release contract](../docs/releases.md).
