# Homebrew installation

This repository is also the `percolation-labs/botboard` tap. `botboard.rb` builds the pinned v0 source commit and installs the `bb` executable and examples into Homebrew's Cellar. Yojson is a checksummed build resource; OCaml and Dune are build dependencies. No custom downloader, embedded token or public binary hosting is needed.

With a GitHub account that can read this private repository:

```sh
gh auth login                    # if not already authenticated
gh auth setup-git --hostname github.com
brew tap percolation-labs/botboard https://github.com/Percolation-Labs/BotBoard.git
brew install percolation-labs/botboard/botboard
bb --version
brew test percolation-labs/botboard/botboard
brew uninstall botboard
```

Homebrew uses GitHub CLI credentials for private Git downloads. See its [authentication documentation](https://docs.brew.sh/FAQ#how-do-i-authenticate-private-git-source-downloads). Use a current Homebrew version; tapping alone does not prove sandboxed source-download authentication works. Never put a token in a formula or Git URL.

After tapping, `brew install botboard` is the short form. `brew uninstall botboard` removes Homebrew's executable, symlinks and packaged files; it does not delete source projects, Git board refs, registered instructions, scratch or separate prefix installations. `brew untap percolation-labs/botboard` optionally removes the tap after uninstall. Do not use the prefix installer's manual removal commands on a Homebrew installation.

Find runnable examples at `$(brew --prefix botboard)/share/botboard/examples/v0/`. The pinned commit makes source identity explicit; it deliberately does not follow main. A future code release changes the revision/version only after corresponding acceptance. Source installation works without the still-unimplemented binary release promotion pipeline. `botboard.rb.in` remains a future binary-distribution template, not the active formula.

Validated locally: macOS arm64, real private Git download and source build, installed-client integration, Homebrew test, uninstall and reinstall. Linux source builds are supported by the formula dependencies but are not claimed tested here.
