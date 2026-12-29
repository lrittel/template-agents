---
name: restack-stack
description: Restack a template-agents stack of ticket branches after a lower branch changes, or retarget the next PR to main after the bottom PR merges. Use when the user asks to restack, or after a PR in a stack has merged.
---

# Restack a stack

## Before rewriting history

Restacking rewrites history, like `git rebase`. Check whether git-spice tracks the repository (see "Git" in the rules file), then inspect the stack with `gs log short -a`, or `git log` without git-spice. If any branch above the one that changed is already submitted, confirm with the user before restacking. The next submit will need a force-push.

The working tree must be clean. Note which branches the ticket graph reports as `reviewed` (`.claude/agents-workflow/ticket-graph.sh`): restacking changes their commits, so their records need renewing afterwards.

## Restack after a lower branch changes

- **With git-spice:** `gs upstack restack --branch <changed-branch>`. It rebases each branch above in order.
- **Without it:** `git rebase --update-refs <changed-branch> <top-branch>`. It rebases the whole stack above in one go and moves every branch in between. This relies on the changed branch having only gained commits. If its history was rewritten, run `git rebase --update-refs --onto <changed-branch> <its old commit> <top-branch>` instead, with the old commit from `git reflog <changed-branch>`.

## After the bottom PR merges

1. **Update the trunk:** `git switch main`, then `git pull --ff-only origin main`. If it can't fast-forward, stop and tell the user. Check that it now holds the merged work.
2. **Retarget** the next PR: `.claude/agents-workflow/ticket.sh pr-base <number> main`.
3. **Move the rest of the stack** onto `main`, without the merged branch's own commits. A plain restack isn't enough: git-spice would keep the merged branch as the base, and a plain rebase replays commits that a squash merge has already landed, which conflicts. If several PRs merged, `<merged-branch>` is the topmost of them, and `<next-branch>` the one above it.
   - **With git-spice:** `gs upstack onto main --branch <next-branch>`.
   - **Without it:** `git rebase --update-refs --onto main <merged-branch> <top-branch>`.

Leave the merged branch in place. `gs repo sync` would delete it, and `.claude/settings.json` denies that command: the user can run it themselves.

## After any restack

- **No conflicts:** run `just check` on each restacked branch. For each branch that was `reviewed` before, and still passes, renew the record: write "Restacked onto `<base>` without conflicts" to a file under `$TMPDIR`, and run `.claude/agents-workflow/ticket.sh reviewed <nn> <branch> <file>`.
- **Conflicts, or a failing check:** the review no longer covers the branch. After resolving it, run the reviewer of the ticket's tier again, as `execute-ticket` describes. Don't renew the record yourself.

Do not submit here. Pushing and updating PRs is the `submit-ticket` skill.
