class Botboard < Formula
  desc "Git-backed board protocol and small OCaml client"
  homepage "https://github.com/Percolation-Labs/BotBoard"
  url "https://github.com/Percolation-Labs/BotBoard.git",
      revision: "4c620cea14eef803a4aed7ca89e555da501c6bdc"
  version "0.0.14"

  depends_on "dune" => :build
  depends_on "ocaml" => :build
  depends_on "git"

  resource "yojson" do
    url "https://github.com/ocaml-community/yojson/releases/download/3.0.0/yojson-3.0.0.tbz"
    sha256 "99414da7609b92a02474ef4b49ecda15edc8cbba5229341b124e7e4695c39610"
  end

  def install
    resource("yojson").stage(buildpath/"vendor/yojson")
    system "dune", "build", "--profile", "release", "bin/main.exe"
    bin.install "_build/default/bin/main.exe" => "bb"
    (share/"botboard").install "README.md", "AGENTS.md", "PROTOCOL.html", "VERSION",
                              "protocol", "docs", "defaults", "examples", "lib", "bin", "test", "ci", ".botboard", ".ocamlformat"
    (pkgshare/"licenses/yojson").install "vendor/yojson/LICENSE.md"
  end

  def caveats
    <<~EOS
      The command is bb. Start in a new directory or an existing Git project:
        bb board init
        bb --help
      Default policies:
        #{share}/botboard/defaults/bundle/
      Example project:
        #{share}/botboard/examples/v0/
      brew uninstall botboard removes this installation, not project boards or drafts.
    EOS
  end

  test do
    assert_match "bb #{version}", shell_output("#{bin}/bb --version")
    system bin/"bb", "board", "init"
    assert_path_exists testpath/".git"
    system "git", "config", "user.name", "Homebrew Test"
    system "git", "config", "user.email", "test@localhost"
    (testpath/"hello.txt").write "hello\n"
    system "git", "add", "hello.txt"
    system "git", "commit", "-qm", "Create test source"
    system bin/"bb", "board", "init"
    system bin/"bb", "project", "register", "demo",
           share/"botboard/defaults/bundle", share/"botboard/examples/v0/project.json"
    system bin/"bb", "agent", "register", "demo", "builder", "Builder"
    system bin/"bb", "card", "create", "demo", "greeting", "Check greeting", "Greeting works", "app"
    system bin/"bb", "--operation", "brew-claim", "card", "claim", "demo", "greeting", "builder"
    state = JSON.parse(shell_output("#{bin}/bb --json board status"))
    assert_equal "local:refs/heads/botboard", state.fetch("authority")
    assert_equal 0, state.fetch("state").fetch("format")
    assert_equal "doing", state.fetch("state").fetch("cards").first.fetch("status")
    assert_path_exists share/"botboard/defaults/bundle/manifest.json"
    assert_equal (share/"botboard/defaults/bundle/python-policy.md").read,
                 (testpath/".botboard/bundle/python-policy.md").read
    assert_path_exists testpath/".botboard/bundle/skills/work.md"
    system bin/"bb", "board", "export", testpath/"board.html"
    assert_match "Read-only snapshot", (testpath/"board.html").read
  end
end
