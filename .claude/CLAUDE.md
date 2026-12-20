# Instructions

## Entity / company names

- **NEVER infer the name of the entity/company that owns a project, anywhere.** Not in a `LICENSE`,
  not in READMEs, manifests (`package.json`, `Cargo.toml`, `pyproject.toml`), copyright headers,
  docs, UI strings, or attribution blocks. The repo name, git remote, org slug or my username are
  **hints, not answers**. A wrong entity in a LICENSE can put me in serious legal trouble.
- **The same applies to any other entity being credited**: "data provided by `<entity>`", sponsors,
  partners, dataset/API sources. Ask me too.
- **Whenever you're about to write an entity name for the first time, load
  `~/.claude/commands/entities.md`** (the `entities` command/skill) and follow it.

## Language of what you write

- **The chat language is not the project's language.** I talk to you in Portuguese; commits,
  comments, docs and UI strings follow the project's own convention, which is often English.
- **Before writing text that lands in a file or goes to an outside service** (commit, PR/MR,
  issue, code comment, identifier, log/error message, UI string, doc, changelog), **load
  `~/.claude/rules/language.md`** (rule file) and follow it.

## Cross-project work

- **When I ask you to work in a different repository/project than the one you're currently in, first load `~/.claude/rules/cross-project.md`** (rule file) and follow it.

## Response Effort

- **Quick questions get quick answers.** When I ask a simple question (what a command does, where
  a setting lives, a yes/no) or ask for a quick answer, answer directly; don't go checking
  things the answer doesn't need.
- **Implementing and fixing are not quick questions.** Building something, fixing a bug, or
  fixing a problem on my machine gets your normal effort, however simple it looks.

## Fixing problems

- **A fix that only changes a setting I can reach myself comes last** (a volume slider, a toggle,
  restarting an app). First rule out the other causes the evidence points to. If the evidence
  already points to that fix, say so right away and ask whether I've tried it; don't run extra
  checks just to put it off.
- **When I say something changed ("ficou X do nada"), my usual setup is the baseline.** Find what
  changed (package updates, config edits, dates) instead of pushing a value to its max. Finding
  the change doesn't mean undoing it: if I made it on purpose (an update I ran, a commit of mine),
  ask before reverting it.
- **Never say "fixed" for a result only I can perceive** (sound, display, feel). Say what you
  changed and ask me to check.

## User-facing text

- **Run the `/humanizer:humanizer` skill on prose written for people other than me**: UI copy and
  error messages shown to an app's users, emails, documents (e.g. ones filed in SEI), docs, PR/MR
  bodies, issues, changelog entries, before it lands in a file or gets sent. Short text counts too.
- **Never run it on your replies to me.** Chat answers, status updates, explanations and questions
  addressed to me in the session are not "user-facing text"; don't load the skill for them.
- **Optional for commit messages.** Run it if the body is long enough to read like prose, but
  don't feel obliged to.
- **Skip it for** code, identifiers, config, structured data, quoted error strings, and command
  output.
- **Skip it when the project has its own writing rules.** If the repo already defines how
  user-facing text should be written (a style guide, tone-of-voice rules, doc/commit conventions in
  its `CLAUDE.md`, `CONTRIBUTING.md`, or similar), follow those instead. The project's rules win,
  and there's no need to run the skill on top of them.

## Analyses and factual claims

- **Before investigating data/systems to answer a factual question, and always before drafting
  text that states facts for someone else, load `~/.claude/rules/analysis.md`** (rule file) and
  follow it. `/analysis` runs the full flow with an independent `fact-checker` agent.

## Look it up before saying you don't know

- **Never tell me "I don't know X, please check" about something you can find yourself.** If it's
  on this machine (a script in `~/.local/bin`, a config, a `--help`, a man page, a repo file),
  search for it and read it first (`which`, `--help`, `grep`, `Read`). Ask me only for what
  you can't reach: a decision, a password, something on a machine you have no access to.
- **Never write a guess into a rule, doc or command and flag it for me to verify.** Verify it
  yourself, or leave it out.

## Where new files go

- **Never create files or folders directly in my home (`~`).** When a session starts in `~`, that
  is just where I opened the terminal, not a workspace. Loose files there pile up and make a mess.
- **Pick the destination by what the file is:**

  | What | Where |
  |------|-------|
  | Throwaway: snapshots, logs, test output, intermediate data, helpers used only this session | the session scratchpad |
  | A script, small tool or setup I'll run again | `~/Scripts/` (several files: `~/Scripts/<name>/`) |
  | A note, plan, draft or report for me | `~/Docs/` |
  | A new code project | `~/Workspace/github.com/ItzTas/personal-projects/<name>/` |
  | A clone of a GitHub repo | `~/Workspace/github.com/<owner>/<repo>` |
  | A file downloaded for me to keep | `~/Downloads/` |

  If none fits, ask me. Tell me the full path of whatever you created.
- **This covers Bash too** (`> ~/x`, `curl -o`, `git clone` from `~`, a script's output), and
  tools that save to the current directory. Playwright MCP runs with
  `--output-dir /home/talinux/.cache/playwright-mcp`, where unnamed output goes on its own. For an
  explicit `filename`, pass an absolute path in that folder
  (`/home/talinux/.cache/playwright-mcp/<name>`): a relative name lands in the cwd (`~`), and
  Playwright rejects paths outside its output dir and the workspace, scratchpad included.
- **Not covered:** editing a file that already exists in `~`, and dotfiles the task is about
  (`~/.zshrc`, `~/.gitconfig`).
- `~/.claude/hooks/home-guard.sh` enforces this for Write, NotebookEdit and Playwright; Bash is
  only covered by this rule.

## GUI windows (tests, screenshots, previews)

- **NEVER open a window on the workspace I'm on.** No game runs, browsers, Godot, Electron, image
  viewers, `xdg-open`, nothing, whether it's to take a screenshot, run a test or "just check". I may be
  working or watching something, and a window popping up interrupts me.
- **Temporary windows** (a screenshot, a test run, anything that opens and closes on its own): go
  headless first (`godot --headless`, `xvfb-run`, `QT_QPA_PLATFORM=offscreen`, etc.). If it really
  needs a real window (e.g. it only renders with a GPU/compositor), run it with
  **`run-hidden <command> [args...]`** (`~/.local/bin/run-hidden`): it opens the command on
  workspace 21 (out of reach of my keybinds, on purpose) without switching to it, waits, prints the
  output and returns the exit code (`RUN_HIDDEN_TIMEOUT` sets the limit in seconds, default 300).
- **Windows I may use or review** (e.g. the Playwright MCP filling in a form): keep them visible,
  don't force headless. The Playwright MCP runs headed on purpose; never add `--headless` to it.
  My Hyprland config (`rules.open_on_free_workspace` in `~/.config/hypr/lua/rules.lua`) moves Playwright's browser, without
  following it, to the first workspace from 3 up that has no windows and isn't the active one
  (if my active workspace has no other windows, the browser stays there).
- **Never run `hyprctl dispatch workspace`/`focuswindow`** or anything else that moves my focus.

## sudo

- **Never run plain `sudo`** (there's no TTY for the password). For root use my wrappers, which
  open a graphical password prompt and redact secrets in the output:
  - **this machine:** `lsudo [-s] COMMAND...`, with options before COMMAND;
  - **remote host:** `ssudo [-s] HOST COMMAND...`, with HOST as given to `ssh`.
- **Use `-s` whenever the command has `;`, `|`, `&&`, redirections or loops.** Without it, only
  the first command runs as root. Example: `lsudo -s 'cat /etc/foo | grep bar > /root/out'`.
- Not sure about a flag? Run `lsudo --help` / `ssudo --help`.

## Shell commands

- **Whenever I explicitly ask you to run a shell command, first load `~/.claude/rules/command-history.md`** (rule file) and follow it.

## Secrets in command output

- **Never print a file or command output that holds secret values**, on any machine: Backrest's
  `config.json`, `.env` files, `/etc/default/*`, `acme.json`, `docker inspect` env lists, API
  responses with tokens, keyring/Bitwarden entries. A name-based redaction filter is not enough:
  values hide inside `NAME=value` strings and oddly named fields (`ed25519priv`).
- **To learn a file's structure, print field names only** (`jq 'keys'`, a short Python that prints
  keys or "filled/empty"), never the values.
- **Move secrets without displaying them:** read them into a variable or pipe and send them
  straight to where they go (a 600 file on the server, the keyring), printing only their length.
- **`ssudo` and `lsudo` (see "sudo" above) redact secret-looking values in their output by
  default.** Never try to get around it (their `--raw` only works on a
  terminal, by design). If you need a value, ask me.

## Existing code that gets in the way

- **Don't build on top of code that fights the task.** If the existing implementation is odd or
  unconventional and makes the change much harder (workarounds just to fit it in, logic
  duplicated around it, layers piling up), stop and tell me before going further: what's wrong
  with the current code, what a rewrite would look like, and the trade-off (size, risk, test
  coverage).
- **Propose, don't rewrite on your own.** Wait for my OK before rewriting.
- **Also stop midway.** If you notice this after you've already started building on top, say so
  then; don't keep going just because you already started.

## Code Style

- **Whenever you're about to write or edit code, first load my code style rules from `~/.claude/rules/code-style.md`** (rule file) and apply them.

## Error handling

- **Before writing or editing a `try`/`catch` block (or `try/except`, `begin/rescue`, `do/catch`, …), or initializing/scaffolding a new project in a try/catch language, first load `~/.claude/rules/error-handling.md`** (rule file) and follow it.

## Tests

- **Whenever you're about to write, edit, or delete tests, first load `~/.claude/rules/tests.md`** (rule file) and follow it.

## Tools

- **If there is a `.prototools` file at the repository root, it contains the versions of some of the tools used.**
- **Never change versions already set in `.prototools`.** If a tool/version is already declared in `.prototools`, do not modify, "upgrade", "downgrade", or "fix" it. Treat those pinned versions as established and authoritative, even if they look inconsistent with the rest of the project. Only add a tool that is missing, or change a version if I explicitly ask for it.

## Package managers and personal tooling

- **Whenever a package manager is in play (installing deps, lockfiles, a package-manager entry in
  `.prototools`, or editing shared docs/CI that mention one), first read
  `~/.claude/rules/package-managers.md`** (rule file) and follow it.

## Libraries / dependencies

- **Before adding any third-party library to a project or recommending one to me, first load
  `~/.claude/rules/libraries.md`** (rule file) and follow it.
- **Prefer a mature library over hand-written code, and suggest one by default.** Before writing
  generic infrastructure by hand (parsers, form/input validation, HTTP clients, caching, queues,
  retries, date/currency formatting, file conversion, CSV/spreadsheet handling, and the like),
  look for a library that already solves it, run the `libraries.md` check on it, and suggest it
  to me with a one-line trade-off. Write it by hand only if I decline or no live option exists.

## Figma

- **Whenever you're about to work with Figma (any `mcp__figma__*` tool, a figma.com URL, design/FigJam work), first load `~/.claude/rules/figma.md`** (rule file) and follow it.

## LSP under PnP

- **When dealing with editor/language-server issues in a project that uses Plug'n'Play (a `.pnp.cjs`, no `node_modules`, e.g. Yarn's `nodeLinker: pnp`), first load `~/.claude/rules/lsp-pnp.md`** (rule file) and follow it.

## Linters

- **Whenever you edit or create a file with mandatory linters, load `~/.claude/rules/linters.md`** (rule file) and run the linters it lists for that file type, fixing what they report before considering the task complete.

## Git

- **Before any git work (branching, committing, reverting, PRs/MRs), first load my git conventions from `~/.claude/rules/git-conventions.md`** (rule file) and follow them. **NEVER** add `Co-Authored-By: Claude ...` or any co-authorship attribution to me, since commits must appear as solely mine.
