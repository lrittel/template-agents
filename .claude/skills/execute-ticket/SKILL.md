---
name: execute-ticket
description: Execute one Ready template-agents ticket as one PR. Claims the ticket, creates its branch, and runs the implementer and reviewer of the ticket's tier. Use when the user asks to work on a ticket by number. For several tickets, run it once per ticket, in order, each branch stacked on the one before.
---

# Execute a ticket

This skill does not push or open PRs. Use `submit-ticket` for that, and only when the user asks.

## Called by `orchestrate`

When `orchestrate` invokes this skill, it has already surveyed the tracker and chosen the ticket, its base branch, and whether the branch completes the ticket. Skip Resume and use those. In place of step 6, return the report to the caller: the branch, the commits, the verdict, the decisions taken, or the reason the ticket stopped. Do not wait for the user.

## Resume

Before the first ticket, run `scout` for a resume survey. A branch, commit, or PR for a ticket may already exist from an earlier session: continue from it rather than starting over. A ticket the ticket graph reports as `finished` needs no work: say so, and offer `submit-ticket` if it has no PR. Report tickets with `needs:owner` and stacks whose base has merged first.

## Per ticket

Run the tickets one at a time, in the order given. Each branch stacks on the previous one.

1. **Read** the ticket and its comments with `.claude/agents-workflow/ticket-show.sh <nn>`. Stop if it carries `needs:owner`, or if it is not Ready as "Tickets" in the rules file defines it. Report which condition fails. When the user asked for an issue that isn't Ready yet, offer to prepare it as step 2 of `orchestrate` describes, and go on once they approve it.
2. **Claim** it: `.claude/agents-workflow/ticket.sh claim <nn>`.
3. **Branch.** Name it `<nn>-<slug>`: the issue number, then a short kebab-case slug of the title, such as `42-parse-config-file`. Tools match a branch to its ticket by the number. Stack it on the previous ticket's branch, or on `main`. When `orchestrate` didn't call you, update `main` before branching from it: `git switch main`, then `git pull --ff-only origin main`. If the pull fails, use the local trunk and say so in the report. If git-spice tracks the repository (see "Git" in the rules file), switch to the base and run `gs branch create <nn>-<slug>`. Otherwise run `git switch -c <nn>-<slug> <base>`.
   If the branch already exists, switch to it and continue. Uncommitted changes on it are an interrupted implementer's work (for example, a usage limit). Keep them, tell the implementer to start from them, and never stash or reset.
4. **Implement.** Run `junior-implementer` for `tier:junior`, `senior-implementer` for `tier:senior`, briefed as "Briefs" describes. Do not write code yourself. Tell the implementer whether the branch completes the ticket (`Closes #nn`) or not (`Refs #nn` only).
   - **escalate**, or **blocked** from `junior-implementer`: on a `tier:junior` ticket, record the escalation (below). Then run `senior-implementer` on the same branch with the junior's report. If a senior implementer handed the ticket off before, tell it to take over.
   - **settled** from `senior-implementer`: run `junior-implementer` on the same branch with the senior's report. The ticket keeps its tier. Remember the decisions for step 5.
   - **done** from `senior-implementer` after an escalation of a `tier:junior` ticket: relabel the ticket (below).
   - **blocked** from `senior-implementer`: an expensive question or a blocker the senior tier could not clear either. Comment it with the recommended answer on the issue, add `needs:owner`, and stop.
5. **Review.** Run the reviewer of the ticket's tier. Give `junior-reviewer` the decisions a senior implementer settled on this ticket.
   - **pass:** if the branch completes the ticket, record it, so that a later session doesn't work the ticket again. Write the reviewer's agent, what it could not check, and the decisions taken to a file under `$TMPDIR`, then run `.claude/agents-workflow/ticket.sh reviewed <nn> <branch> <file>`. The record holds for the branch's current commit only: after any new commit, review and record again.
   - **escalate** from `junior-reviewer`: record the escalation and relabel the ticket (below), then run `senior-reviewer` on the branch with the junior reviewer's report. Its verdict replaces this one. It doesn't count as a fail.
   - **fail:** run `senior-implementer` with the findings, then review again. After two fails, comment the findings, add `needs:owner`, and stop.
   - **blocked-env:** comment the exact fix, add `needs:owner`, and stop. It doesn't count as a fail.
   - **needs-owner** from `senior-reviewer`: comment the question, the options, and the recommended answer on the issue, add `needs:owner`, and stop. It doesn't count as a fail.
   - For every "comment ..., add `needs:owner`" above, write the comment to a file under `$TMPDIR`, then run `.claude/agents-workflow/ticket.sh needs-owner <nn> <file>`, which does both.
6. **Stop before pushing.** Report the branch, the commits, the verdict, and the decisions taken, and wait for the user to ask for a submit.

## Briefs

Agents start with no context. Give each one the issue number, the branch and its base, the docs to read, the "Done when" checklist, and any constraints. Point to documents instead of pasting them. Run one agent at a time.

## Bugs found on the way

A small fix, as "Small fixes" in the rules file defines it, goes into the ticket's branch. For any other bug an agent reports, search the open issues first. If none covers it, write what is broken, how to reproduce it, and the commit to a file under `$TMPDIR`, and run `.claude/agents-workflow/ticket.sh create bug "<title>" <file>`. Add its URL to the report. It waits for the user's approval like any other issue.

## Workflow friction

When an agent's report lists workflow friction, or you met some yourself, file it with `report-template-issue` once the ticket has its verdict or has stopped. Add the URLs to the report.

## Escalating a ticket

- **Record** every escalation on the issue, so later runs can calibrate tiers: `.claude/agents-workflow/ticket.sh escalate <nn> <agent> "<the question or blocker, in one or two sentences>"`.
- **Relabel** only when the senior tier finishes the ticket, because the label picks the reviewer: `.claude/agents-workflow/ticket.sh promote <nn>`. A ticket handed back with **settled** keeps `tier:junior`.
- A ticket is handed off at most once, whatever its tier. An escalation from `junior-implementer` after a hand-off goes to `senior-implementer` to take over.

A `tier:senior` ticket that `senior-implementer` hands off with **settled** is not an escalation: it keeps `tier:senior` and its senior review, and gets no escalation comment.
