# Agent workflow

template-agents is built with an agent workflow. Claude Code loads this file at session start, alongside `CLAUDE.md`. It is managed by template-agents (copier): change the template, or expect `copier update` to merge your edits. Update to a newer template revision with the `update-template` skill.

## Process

- Units of work are GitHub issues and sub-issues, one PR per issue, in `lrittel/template-agents`. The issue's status field tracks progress: Backlog is unapproved, Todo marks an approved (Ready) ticket, In progress and In review follow the work, and a closed issue is Done. The assignee is the claim. Never assign a ticket the user has not approved, except by claiming it: GitHub moves an assigned issue to Todo.
- Approved issues carry `tier:junior` or `tier:senior`. `needs:owner` marks an issue that waits for the user, with a comment that says for what. The kind labels (`kind:task`, `kind:bug`) are only informative. Commits for an issue carry `Refs #nn`. A PR that completes its ticket uses `Closes #nn` on its last commit and in its PR description; a PR that only part-completes it uses `Refs #nn` throughout. A small fix with no issue has neither.
- Skills in `.claude/skills/` (`orchestrate`, `wrap-up`, `execute-ticket`, `submit-ticket`, `restack-stack`, `update-template`, `report-template-issue`) and agents in `.claude/agents/` (`junior-`/`senior-implementer`, `junior-`/`senior-reviewer`, `scout`) carry out this process. `/orchestrate` is the entry point.
- Tracker reads: `.claude/agents-workflow/ticket-graph.sh` for the graph of open tickets, `.claude/agents-workflow/ticket-show.sh <nn>` for one issue in full, open or closed, and `gh issue list --state all --search "<text>"` to find issues, including closed ones.
- Tracker writes go through `.claude/agents-workflow/ticket.sh`; run it with `help` for its commands. Raw `gh issue create/edit/close/comment` and `gh pr edit`, and the GitHub MCP server's tools for the same writes, are denied in `.claude/settings.json`.
- If a tracker write fails because a workflow label is missing, offer the user to run `.claude/agents-workflow/setup-github-labels.sh`, which creates them, and run it only once they agree.
- When the workflow itself gets in the way (a skill, agent, rule, permission, or script from template-agents), file it on the template with `report-template-issue`. Implementers, reviewers, and `scout` put it in their report as **Workflow friction** instead, and the session that runs them files it.
- `just check` runs every check. Run it before you consider work done; implementers commit only after it passes.

## Tickets

There are no planning documents: the issue holds everything about its work. An issue is **Ready** when all of these hold:

- It has a "Done when" checklist, in its body or in a comment by the user, that settles what to build.
- It has a tier.
- It has no open question that is expensive to get wrong.
- The user approved it, which its status records (Todo or later). `orchestrate` proposes the checklist and the tier, and asks for the approval. Assigning someone also sets Todo, so an issue without a tier is not approved.

A choice that is cheap to change later is taken and listed in the PR under *Decisions taken*. An expensive one stops the ticket with `needs:owner`, a question, and a recommended answer. The answer goes on the issue as a comment.

### Tiers

- **`tier:junior`** (Sonnet): the checklist settles what to build. The change stays in one component and follows patterns the code already has.
- **`tier:senior`** (Opus): the ticket needs design judgment. It introduces an interface or pattern the code does not have yet, spans components, touches concurrency, persistence formats, or external interfaces, or its criteria leave room for interpretation.

When in doubt, choose junior: a junior agent escalates a design choice it can't settle.

### Small fixes

A bug found while working on a ticket is fixed in that ticket's PR if the fix takes 20 lines or fewer and needs no decision: as its own commit, mentioned in the PR description. Any other bug becomes an issue.

## Git

- Ticket branches are named `<nn>-<slug>` and stack on each other, starting from `main`.
- Stacked branches use git-spice (`gs`) where the repository already tracks branches with it. Check with `git rev-parse --verify --quiet refs/spice/data` (exit 0: it does), not with a `gs` command: `gs log short -a` initialises git-spice in a repository that doesn't use it yet. Without git-spice, or where `gs` isn't installed (Claude Code web sessions), use plain git. Ask before running `gs repo init`.
- `.claude/settings.json` enforces the git rules: force-pushes ask first; merging PRs, deleting remote branches, `gs repo sync`, and global git config are denied. Commits and tags are never signed in Claude Code sessions (its `env` block), because the sandbox cannot reach gpg-agent.
- Merging is the owner's job.

## Sandbox

- Inside the Claude Code sandbox, `.claude/agents/`, `.claude/skills/`, `.claude/hooks/`, and `.claude/settings.json` are read-only. Before running its hooks, pre-commit checks out the staged version of files with unstaged changes and restores them afterwards. It can't do that for these files, so the commit fails and leaves the other unstaged changes rolled back, saved in the patch file it names under `~/.cache/pre-commit/`. Before a sandboxed commit, stage every change under those paths, or commit outside the sandbox. To recover a rolled-back file, run `git apply --include=<file> <patch>`.
- The sandbox mounts empty character devices over paths it protects, so they show up as untracked files. Never `git add` one (`ls -l` shows a leading `c`).
- Pushing, opening PRs, and `nix develop` need to run outside the sandbox.
