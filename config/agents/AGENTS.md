## Development Workflow

- **Git:** Keep each commit to one logical concern and follow repository commit conventions. Commits made by the Agent must disable signing for that invocation with `-c commit.gpgSign=false` and `--no-gpg-sign`.

### Browser Use

Use `agent-browser` to see and operate browser. Before the first use, run `agent-browser skills get core` and follow them.

### Computer Use

Use `agent-desktop` to see and operate desktop apps. Before the first use, run `agent-desktop skills get desktop` and `agent-desktop skills get platform`, and follow them.

## Linear

- The rules for working with issues live in the Linear document `Agent Shared Context` (workspace: raspier). Before non-trivial work, read it through the `coordinate-in-linear` skill and follow it. It overrides this file.

## Terminal Multiplexer

Use `rex` to use a terminal multiplexer. Before the first use, run `rex help` and `rex skill show` and follow them.
