class Botboard < Formula
  desc "Git-backed board protocol and small OCaml client"
  homepage "https://github.com/Percolation-Labs/BotBoard"
  url "https://github.com/Percolation-Labs/BotBoard.git",
      revision: "8d7bde2e9ed1064775e6addb44b9042e4a13fc6d"
  version "0.0.15"
  revision 1
  license "MIT"

  depends_on "opam" => :build
  depends_on "node" => :build
  depends_on "git"

  def install
    ENV["OPAMROOT"] = buildpath/"opamroot"
    system "opam", "init", "--bare", "--disable-sandboxing", "--yes"
    switch = buildpath/"opam-switch"
    system "opam", "switch", "create", switch, "ocaml-base-compiler.5.4.1", "--yes"
    with_env("OPAMSWITCH" => switch.to_s) do
      system "opam", "install", "--yes", "--deps-only", "."
      system "opam", "exec", "--", "dune", "build", "--profile", "release", "bin/main.exe"
      system "npm", "ci", "--prefix", "bin/studio", "--no-audit", "--no-fund"
      system "npm", "run", "build", "--prefix", "bin/studio"
      cd "bin/studio" do
        system "opam", "exec", "--", "dune", "build", "--root", ".", "--profile", "release", "server/main.exe"
      end
    end
    runtime = buildpath/"bin/studio/_build/default/server/main.exe"
    runtime_libs = buildpath/"bin/studio/runtime-libs"
    system "sh", "ci/bundle-runtime.sh", runtime, runtime_libs
    bin.install "_build/default/bin/main.exe" => "bb"
    (share/"botboard").install "README.md", "license", "AGENTS.md", "PROTOCOL.html", "VERSION",
                              "protocol", "docs", "defaults", "examples", "lib", "bin", "test", "ci", ".botboard", ".ocamlformat"
    (share/"botboard/studio/server").install runtime => "main"
    (share/"botboard/studio/lib").install Dir[runtime_libs/"*"]
    (share/"botboard/studio").install "bin/studio/dist"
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
      Open the bundled, project-specific Studio from a Git project with: bb studio
    EOS
  end

  test do
    assert_match "bb #{version}", shell_output("#{bin}/bb --version")
    assert_match "bb studio", shell_output("#{bin}/bb studio --help")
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
    assert_path_exists share/"botboard/studio/server/main"
    assert_path_exists share/"botboard/studio/dist/index.html"
    assert_equal (share/"botboard/defaults/bundle/python-policy.md").read,
                 (testpath/".botboard/bundle/python-policy.md").read
    assert_path_exists testpath/".botboard/bundle/skills/work.md"
    system bin/"bb", "board", "export", testpath/"board.html"
    assert_match "Read-only snapshot", (testpath/"board.html").read
  end
end
