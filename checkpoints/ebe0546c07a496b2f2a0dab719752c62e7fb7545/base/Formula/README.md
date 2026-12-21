# Homebrew installation

This repository is also the `percolation-labs/botboard` tap. `botboard.rb` builds the pinned source and installs `bb`, BotBoard Studio and examples into Homebrew's Cellar.

The formula builds the Studio client with Node and compiles its MCP server with the opam dependencies declared by the project. No custom downloader, embedded token or public binary hosting is needed.

## Install

The source repository is public; installation does not require GitHub login:

```sh
brew tap percolation-labs/botboard https://github.com/Percolation-Labs/BotBoard.git
brew install percolation-labs/botboard/botboard
bb --version
brew test percolation-labs/botboard/botboard
brew uninstall botboard
```

- If Homebrew requests trust, run `brew trust --formula percolation-labs/botboard/botboard`, then repeat installation.
- For a private fork, configure authentication separately without embedding a token in the formula or Git URL.
- After tapping, `brew install botboard` is the short form.

Find runnable examples at `$(brew --prefix botboard)/share/botboard/examples/v0/`.

## Test

`brew test percolation-labs/botboard/botboard` checks the installed client through initialization, registration, claiming, HTML export and the bundled Studio launcher.

## Uninstall

`brew uninstall botboard` removes Homebrew's executable, symlinks and packaged files; it does not delete source projects, Git board refs, registered instructions, scratch or separate prefix installations.

- `brew untap percolation-labs/botboard` optionally removes the tap after uninstall.
- Do not use the prefix installer's manual removal commands on a Homebrew installation.

## Pinned source

The pinned commit makes source identity explicit; it deliberately does not follow main. A future code release changes the revision/version only after corresponding acceptance. Keep the formula revision aligned with the Studio-bundled release commit.

- Source installation works without the still-unimplemented binary release promotion pipeline.
- `botboard.rb.in` remains a future binary-distribution template, not the active formula.
- Source defaults live in `defaults/bundle`; the formula remains pinned to its release and uses that revision's bundle layout.
