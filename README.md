# My template for my personal agent-based workflow

A [copier](https://copier.readthedocs.io/) template that adds an agent-based
workflow for Claude Code to a project: an orchestrator skill, tiered
implementer and reviewer agents, and a planning model built on GitHub
milestones, issues, and labels. It was extracted from the workflows of
circuitext and sigflow.

It is a **layer**. Apply it on top of a project template such as
[template-python](https://github.com/lrittel/template-python), or on its own.

## Usage

```bash
# Without Nix
copier copy --trust "https://github.com/lrittel/template-agents.git" <destination>

# With Nix
nix run "github:lrittel/template-agents" -- copy --trust <destination>
```

On top of template-python, generate the project first, then add this layer to
the same directory:

```bash
copier copy --trust gh:lrittel/template-python my-project
copier copy --trust gh:lrittel/template-agents my-project
```

Then, once the GitHub repository exists, create the workflow's labels:

```bash
.claude/agents-workflow/setup-github-labels.sh
```

If you skip this, `orchestrate` offers to run it when it finds labels missing.

`--trust` is needed for the tasks in `copier.yml`: `git init` (a no-op in an
existing repository) and `.claude/agents-workflow/install.sh`.

## What it generates

| Path                                | What                                                                                    |
| ----------------------------------- | --------------------------------------------------------------------------------------- |
| `.claude/agents/`                   | `junior-`/`senior-implementer`, `junior-`/`senior-reviewer`, `scout`                    |
| `.claude/skills/`                   | `orchestrate` (entry point), `execute-ticket`, `submit-ticket`, `restack-stack`, `planning-session`, `capture-intent`, `triage-bugs`, `record-decision`, `wrap-up`, `update-template`, `report-template-issue` |
| `.claude/rules/agent-workflow.md`   | The process rules. Claude Code loads rule files at session start, next to `CLAUDE.md`   |
| `CLAUDE.md`                         | Optional (`generate_claude_md`): a starter for the project's layout, commands, and conventions |
| `<docs_dir>/`                       | `workflow.md`, `planning.md`, `orchestrate.md`, `glossary.md`, and `intents/`, `decisions/`, `destinations/` with one folder per state |
| `.github/`                          | Task, bug, and planning issue templates, and the PR template                            |
| `.claude/agents-workflow/ticket.sh`                 | Every tracker write the agents make, one subcommand per step, so permissions can target each |
| `.claude/agents-workflow/ticket-graph.sh`           | The open issues as a JSON graph, which `orchestrate` builds its stacks from             |
| `.claude/agents-workflow/ticket-show.sh`            | One issue in full, with its links, body, and comments: a read-only lookup              |
| `.claude/agents-workflow/milestones.sh`             | Every milestone with its state and issue counts: a read-only lookup for the scout       |
| `.claude/agents-workflow/pr-comments.sh`            | A PR's reviews, unresolved inline threads, and comments: a read-only lookup             |
| `.claude/agents-workflow/move-doc.sh`               | Moves an intent, destination, or ADR to its new state folder, and rewrites the links to it |
| `.claude/agents-workflow/`          | The settings fragment, the installer that merges it, the label setup script, and `template-changes.sh`, which reports what a template update brings, and `template-issue.sh`, which files issues on this repository |
| `.config/wt.toml`                   | Optional: a worktrunk `pre-merge` hook that runs the check command                      |

## Without the planning docs

Answer the question `planning_docs` with no (`--data planning_docs=false`) for a
lighter workflow that works through the open issues only. `<docs_dir>/`, the
planning skills (`planning-session`, `capture-intent`, `record-decision`,
`triage-bugs`), `move-doc.sh`, `milestones.sh`, and the planning issue template
are left out. Agents, tiers, reviews, stacks, and submitting stay the same.

- **Any open issue can be worked,** whatever its labels. `orchestrate` reads the
  ones that aren't approved yet and proposes a "Done when" checklist, a tier, and
  blockers for each. It asks once which ones you approve, then runs without
  further questions until the wrap-up. `/orchestrate plan` only prints this.
- **The issue holds everything.** The approved checklist and your answers are
  posted as a comment. The issue's own text is never edited.
- **Readiness, tiers, and small fixes** are defined in
  `.claude/rules/agent-workflow.md`, under "Tickets".

To switch an existing project, pass the new answer to an update:
`copier update --trust --defaults --answers-file .copier-answers.agents.yml --data planning_docs=false`.
This removes the files the template generated, including your edits to them (Git
still has them). Intents, destinations, and ADRs you wrote stay.

## Composing with another template

The template never overwrites a file that a project template owns: no
`CLAUDE.md`, `README.md`, `Justfile`, `.envrc`, or `.pre-commit-config.yaml`.
Apply the project template **first**.

- **`CLAUDE.md`:** the agents read it for the layout, commands, and code
  conventions. The question `generate_claude_md` (default: no) creates a
  starter to fill in: answer yes when using this template on its own, no on
  top of template-python, which brings its own. Once created, `copier update`
  never overwrites it.
- **Answers:** stored in `.copier-answers.agents.yml`, so `copier update` works
  for each template on its own: `copier update --answers-file .copier-answers.agents.yml --trust`.
  `nix run "github:lrittel/template-agents" -- update --trust` passes that file for you.
- **Updating:** run the `update-template` skill in the project. It runs that
  command on a branch, resolves conflicts, merges template changes into the
  files copier skips, removes permission rules the template dropped, applies
  the template's `Migration:` notes, and runs the check.
- **Tools that apply several templates** can pass `--data update_command="..."`:
  the skill then runs that command instead of `copier update`. The command must
  update every template of the project in the current directory, commit each
  update, stop at conflicts, and accept `--defaults` and `--data`. The answer is
  recorded, but never asked for unless it is set.
- **Reporting problems:** agents file workflow friction as issues on the
  template with the `report-template-issue` skill, without asking first. The
  repository comes from `_src_path`, so a project generated from a fork reports
  to the fork (which needs issues enabled). The script refuses text that names
  the project, its repository, or a home directory. To approve each issue
  yourself, add `Bash(.claude/agents-workflow/template-issue.sh create:*)` and
  the same rule for `comment` to `permissions.ask` in `.claude/settings.json`.
- **Instructions:** go to `.claude/rules/agent-workflow.md` instead of `CLAUDE.md`.
- **`.claude/settings.json` and `.gitignore`:** shared, so
  `.claude/agents-workflow/install.sh` merges into them instead of overwriting.
  Permission rules and hooks are unioned, and `.gitignore` gets a marked block.
  The script is idempotent. Run it again after the project template has
  rewritten either file. It also removes rules that the template has dropped,
  but only those it added itself, as recorded in
  `.claude/agents-workflow/installed-settings.json` (commit that file). A rule
  your project already had stays.
- **The check:** agents need one command that runs every check (`check_command`,
  default `just check`). template-python has no such recipe yet, so either add
  one there or answer with an existing recipe.

## Developing the template

```bash
just run-tests                                 # against gh:lrittel/template-python
TEMPLATE_PYTHON=../template-python just run-tests   # against a local checkout's main
```

`just run-tests` generates five projects under `test/*/files` (standalone,
layered on template-python, every non-default option, one without the planning
docs, and one for `copier update`) and runs `test/*/run_test.sh` in each. `test/lib.sh` holds the
shared checks: the layout, leftover Jinja, agent and skill frontmatter, matching
shared rules in each agent pair, shellcheck, idempotent settings merging, and
relative links. CI runs the same command on every push and pull request.

Notes for editing:

- The source tree spells `.claude` as `{{ claude_dir }}`, a hidden copier
  answer. The Claude Code sandbox mounts `**/.claude/{agents,skills,...}`
  read-only, which would otherwise make the template's own sources uneditable
  from a sandboxed session. For the same reason, `just clean-test-projects`
  has to run outside the sandbox.
- `includes/` holds the rules each junior/senior agent pair shares. Each agent
  file includes them, so each pair renders from one source and can't drift
  apart. Includes resolve from the repository root, not from `template/`.
