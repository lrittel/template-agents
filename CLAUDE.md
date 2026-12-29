# template-agents

A copier template that adds an agent-based workflow for Claude Code (orchestrator skill, tiered implementer and reviewer agents, GitHub-issue planning) to a project. It is a **layer**: used on its own, or on top of a project template such as template-python. `README.md` covers usage; this file covers working on the template.

## Layout

- `copier.yml`: questions, `_skip_if_exists`, and the tasks (`git init`, then `.claude/agents-workflow/install.sh`).
- `template/`: the rendered tree (`_subdirectory`). Files ending in `.jinja` are rendered; all others are copied verbatim.
- `includes/`: Jinja partials shared by the junior/senior agent pairs. Includes resolve from the repository root, not from `template/`, so they are never copied into projects.
- `test/`: one directory per scenario with a `run_test.sh`, and `lib.sh` with the shared checks. Generated projects land in `test/*/files` (ignored).
- `run-copier.sh`, `flake.nix`: the `nix run` wrapper.
- `.claude/`, `.github/ISSUE_TEMPLATE/` and `.github/pull_request_template.md` in the root: this template applied to its own repository. Change the sources in `template/`, never these copies. They change with the `update-template` skill.

## Commands

- `just run-tests` generates every test project and runs its checks. `TEMPLATE_PYTHON=../template-python just run-tests` layers onto a local template-python checkout instead of GitHub; its committed `main` is used, not its working tree.
- `just check` is the same. The repository's own agent workflow uses it.
- `just clean-test-projects` removes the generated projects.
- CI (`.github/workflows/test.yml`) runs `just run-tests` on every push and pull request. `just lint` alone runs shellcheck on `run-copier.sh` and `test/`.
- `test/update` upgrades a layered project from the revision in its `old=` line. Move it forward only if an upgrade from there stops being supported.
- Run `just run-tests` before you consider a change done, and add a check to `test/lib.sh` or a scenario's `run_test.sh` for new behaviour.

## Rules for the template

- **Never overwrite a file a project template owns** (`CLAUDE.md`, `README.md`, `Justfile`, `.envrc`, `.pre-commit-config.yaml`, ...). Process rules go in `.claude/rules/agent-workflow.md`, which Claude Code loads at session start. The starter `CLAUDE.md` is generated only when `generate_claude_md` is answered yes.
- **Shared files are merged, not written:** `.claude/settings.json` through `.claude/agents-workflow/claude-settings.json.jinja` and `merge-settings.jq`, and `.gitignore` through the managed block from `.claude/agents-workflow/gitignore`. `install.sh` must stay idempotent; `check_settings` in `test/lib.sh` tests that. It removes dropped array entries that it recorded adding in `installed-settings.json` (`check_prune`); that file is in `_skip_if_exists` so that `copier update` leaves it alone.
- **Answers live in `.copier-answers.agents.yml`**, so this template and the project template update independently. Don't rename it.
- **`planning_docs: false` is the light workflow:** open issues only. Files that only planning needs are listed in `_exclude` in `copier.yml`; the rest differs through `{% if planning_docs %}`. Text for one mode must not mention the other's files: `check_light` in `test/lib.sh` looks for leftovers. Readiness, tiers, and small fixes have a second home for it, "Tickets" in the rules file: change them together with `workflow.md`.
- **Project-owned files** (glossary, decisions and destinations READMEs, the starter `CLAUDE.md`) belong in `_skip_if_exists`.
- **Keep the agent pairs in sync through `includes/`:** shared rules go in a partial, tier-specific sections stay in the agent file. Each agent still gets a full rendered copy, because an agent's body is its system prompt and survives compaction. `check_shared_rules` compares the rendered `## Rules` sections.
- **Each rule has one home; other places link to it.** `Closes`/`Refs` and git-spice detection: the rules file. What to do on each verdict, hand-offs, and agent briefs: `execute-ticket`. Tier criteria: "Tiers" in `workflow.md`. `ticket.sh` commands: its `help`. Submitting and restacking: their skills. `workflow.md` is the owner's view, and no skill asks for it in full. The exception is agent prompts (and `includes/`), which restate what they need because an agent's body is its system prompt: change them together with the home.
- **Every command a skill tells an agent to run must be non-interactive** (e.g. `gs branch submit` with `--no-web --no-draft --title --body`), and every tracker write goes through `.claude/agents-workflow/ticket.sh`, because raw `gh issue edit/close/comment` and `gh pr edit` are denied.
- **Detect git-spice with `git rev-parse --verify --quiet refs/spice/data`**, never with a `gs` command: `gs log short -a` initialises git-spice in a repository that doesn't use it.

## Jinja and copier pitfalls

- Path segments are templated: `template/{{ docs_dir }}/` (the answer may contain `/`), and `{% if use_worktrunk %}.config{% endif %}` for optional files.
- Text that must keep its own `{{ ... }}` (worktrunk's `{{ repo_path }}`, GitHub Actions' `${{ }}`) goes in `{% raw %}`; `check_rendered` greps rendered files for leftover Jinja.
- Values that land in JSON or TOML go through `| tojson` (see `check_command`).
- An `{% include %}` output ends with the partial's final newline: put the next heading directly on the line after the include tag, and use `-%}` on an include that ends a file.
- Links from `template/{{ docs_dir }}/` to repo-root files use the computed `{{ root }}` prefix, because the docs dir's depth is an answer.

## Sandbox

- The Claude Code sandbox makes `**/.claude/{agents,skills,hooks,settings.json}` read-only from the next command on. That is why the source tree spells `.claude` as `{{ claude_dir }}` (a hidden `when: false` answer): never create a literal `template/.claude/` directory.
- For the same reason, the generated `test/*/files/.claude/` paths can't be deleted inside the sandbox: run `just clean-test-projects` outside it. `run-tests` cleans first, so clean outside the sandbox, then run the tests inside it.
- copier renders this dirty working tree with `git add -A`, which fails on the sandbox's placeholder character devices. That's why the root `.gitignore` lists every placeholder path, unlike the shorter list generated projects get. Never `git add` a character device.
- `nix` commands (e.g. `nix shell nixpkgs#shellcheck`) can't reach the daemon socket inside the sandbox.

## Git

- Commit messages: a short imperative subject, then a body that explains the why.
- A commit that needs follow-up work in existing projects (moved or renamed files, a changed doc format, new labels, a changed project-owned file) gets a paragraph starting with `Migration:`, before the trailers, saying what a project must do. `.claude/agents-workflow/template-changes.sh` collects these paragraphs, and the `update-template` skill applies them. One paragraph only: the next blank line ends it. Leave it out when `copier update` and `install.sh` handle everything.
- `template-changes.sh` hard-codes the sources of the `_skip_if_exists` files. Change both together.
- Commits are unsigned inside the sandbox: pass `-c commit.gpgsign=false`.
