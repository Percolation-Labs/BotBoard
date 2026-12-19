# BotBoard Studio

BotBoard Studio is bundled with the `bb` CLI. It is a local, project-aware schematic, card board and source viewer; Studio remains a client of the BotBoard protocol and is not part of the `bb` core API.

## Launch

From any Git project with a BotBoard board configured:

```sh
bb studio
bb studio --port 7350
bb studio --no-open
```

The command starts the bundled local server with the current Git root, serves its bundled web assets and opens `http://127.0.0.1:7340/` unless `--no-open` is supplied. Each project gets its own server state and derives its schematic from that project's `.botboard/project.json`; it does not use a checked-in Studio fixture. `BB_BIN` can select a specific compatible `bb` executable for local development and acceptance runs.

The archive/prefix package contains `share/botboard/studio/server/main` and `share/botboard/studio/dist`. The source installer builds these before packaging. A running server does not need Node or an OCaml toolchain after installation.

## Project maps and nested schematics

`.botboard/project.json` is the canonical map. Its module file ownership defines the top-level surfaces; optional `studio.json` in `.botboard/` adds a hierarchical schematic. A module root may declare child nodes, with each node declaring its files, interfaces, edges and optional further children. Selecting a child drills into that subsystem while the breadcrumb returns to its parent. File paths must belong to the module and must not be assigned to overlapping child nodes. Invalid map data is shown as a project warning rather than silently replaced with the sample architecture.

Projects can describe software modules, services, infrastructure layers, data flows or other systems: nodes are named parts, edges are relationships, files are optional source links, and interfaces describe the boundary. A schematic may be absent; Studio then offers the project's mapped modules as its starting surfaces. Legacy `surfaces.json` remains readable for existing projects.

## MCP connection

Studio serves its local MCP endpoint at `/mcp` on the same loopback host and port as the web UI. The tool catalog is generated into the packaged static assets at build time, so an installed server does not run Node to answer MCP requests. It listens only on loopback. The server creates a private `.studio-token` in the project root; MCP clients must send it as `Authorization: Bearer <token>`.

The UI and MCP server share project context. UI actions such as opening a schematic node or selecting a card are available as context for follow-up requests; MCP actions can navigate, search, inspect and update the same project view.

## Build and acceptance

See [install.md](install.md) for source prerequisites and installer behavior. `ci/release.sh pack OUT` builds the client and server, packages both with `bb`, and writes a SHA-256 sidecar. `python3 test/install.py PACKAGE.tar.gz` verifies installer failure boundaries, the bundled MCP catalog and the packaged server against fresh event commerce, Kubernetes control plane and compiler pipeline project maps.
