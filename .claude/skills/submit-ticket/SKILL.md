---
name: submit-ticket
description: Push a template-agents ticket branch and open or update its PR, only when the user asks. Use after execute-ticket has finished the work and the user has said to submit it.
---

# Submit a ticket

Submitting pushes to the remote and creates or updates PRs, so run it only on the user's explicit go-ahead.

## Steps

1. **Confirm the go-ahead.** If the branch was already submitted and the commits were amended or restacked, the push needs `--force`. Treat that as a force-push: get explicit confirmation first.
2. **Write the PR description** first, for each branch, from `.github/pull_request_template.md`, to a file under `$TMPDIR`:
   - Summary: what the PR does and why.
   - Verification: the reviewer's verdict, its agent, and the reviewed commit. Submit only a ticket whose review passed. For a ticket finished in an earlier session, read these and the decisions taken from its last "Review passed at" comment (`.claude/agents-workflow/ticket-show.sh <nn>`).
   - Decisions taken: the cheap choices from the implementers' reports, or remove the section. Mark a choice settled by a senior implementer on an escalated ticket as such, with its commit, so the owner's review sees it.
   - Stacked on: name the base branch for stacked PRs, or remove the section if the PR targets `main`.
   - Issue: the `Closes` or `Refs` line, matching the commits.
   - Mention any small fixes made along the way.
3. **Push and open the PR**, one branch at a time, from the bottom of the stack up. Never push in parallel: concurrent pushes race on `.git/config.lock`. The base of each PR is the branch below it in the stack, or `main` for the first ticket. Pass every flag: without them, the commands open interactive prompts that a tool call cannot answer.
   - With git-spice tracking the repository (see "Git" in the rules file): `gs branch submit --branch <branch> --no-web --no-draft --title "<title>" --body "<description>"`. For a branch that already has a PR, `gs branch submit --branch <branch> --no-web` pushes it, and `.claude/agents-workflow/ticket.sh pr-body <number> <description-file>` updates the description. Do not use `gs stack submit` or `gs downstack submit` for new PRs: they prompt once per branch.
   - Otherwise: `git push -u origin <branch>`, then `gh pr create --base <previous-branch> --head <branch> --title "<title>" --body-file <description-file>`.
   - The push and PR calls need network and credentials. If the sandbox blocks them, run them outside it.
4. **Set the milestone** on each PR: `.claude/agents-workflow/ticket.sh pr-milestone <number>`. It takes the milestone from the ticket the branch names.
5. **Report** the PR URLs and their bases.

Do not run `gs repo sync` or any merge command here. Merging is the owner's job.
