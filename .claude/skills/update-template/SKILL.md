---
name: update-template
description: Update template-agents to a newer revision of template-agents, the copier template behind its agent workflow. Runs `nix run github:lrittel/templates -- update`, resolves conflicts, merges template changes into the files copier skips, applies the template's migration notes, and checks that nothing broke. Use only when the user asks to update the template, the agent workflow, or the skills and agents.
---

# Update the template

template-agents generated `.claude/agents/`, `.claude/skills/`, `.claude/rules/agent-workflow.md`, and the scripts in `.claude/agents-workflow/`. Its answers and revision are in `.copier-answers.agents.yml`. The project may use other templates too: `nix run github:lrittel/templates -- update` updates all of them, with one commit each. The update happens on its own branch and ends with a commit for the follow-up work. Never push. Submitting is the user's call.

Copier writes to `.claude/agents/`, `.claude/skills/`, and `.claude/settings.json`, which are read-only inside the Claude Code sandbox, and it fetches the template over the network. Run every `nix run github:lrittel/templates -- update` command, and every edit to `.claude/settings.json`, outside the sandbox.

## Steps

1. **Check the start.** The working tree must be clean (`git status --short`) and on `main`: copier refuses to update a dirty repository. If it isn't clean, stop and tell the user.
2. **Preview the changes:** `.claude/agents-workflow/template-changes.sh`. It prints the From and To revisions and these sections: the commits, the migration notes, the questions (`copier.yml`), the files the update skips, the settings fragment, and the full commit messages. It covers template-agents only. If it prints "Up to date", go on anyway, because another template may have an update. Otherwise summarise the commits and the migration notes for the user. Keep the From revision and the full To hash for later steps.
3. **Settle new answers.** In the questions diff, find questions that were added or renamed. For each one, show the user its `help` text and default and ask for an answer. Pass every answer that isn't the default as `--data <key>=<value>` in the next step. Copier fills in the default for any new question you don't answer. This project has no planning docs (`planning_docs: false`): skip changes, notes, and questions that only concern them.
4. **Branch.** If git-spice tracks the repository (`git rev-parse --verify --quiet refs/spice/data` exits 0): `gs branch create template-update-<short to> --no-commit`. Otherwise: `git switch -c template-update-<short to>`.
5. **Update**, outside the sandbox: `nix run github:lrittel/templates -- update --defaults`, plus the `--data` flags from step 3. Don't run `copier update` yourself. The command commits each template's update. If it stops at conflicts, do steps 7 and 8, then run it again with the same flags, until it finishes. If it fails for another reason, stop and tell the user. Afterwards, compare `_commit` in `.copier-answers.agents.yml` with the To hash. If the template moved on in between, run `.claude/agents-workflow/template-changes.sh <from> <new _commit>` and use its report and revision from here on.
6. **Reread this skill.** The update may have changed `.claude/skills/update-template/SKILL.md`. Read it again and follow the new version from this step on. If `template-changes.sh` changed, run it again as `.claude/agents-workflow/template-changes.sh <from> <to hash>`: `_commit` now holds the new revision, so the defaults no longer cover the range.
7. **Resolve conflicts.** Find them with `git grep -nE '^(<<<<<<<|=======|>>>>>>>)( |$)'` and `git ls-files --others --exclude-standard '*.rej'`. A file the template manages should match the template unless the project changed it on purpose. Keep a deliberate project change and fold the template's change into it. If you can't tell which side wins, ask the user. Delete every `.rej` file once its hunks are applied.
8. **Commit resolved conflicts.** Without conflicts, the update is already committed: skip this step. Otherwise stage everything, including the changes under `.claude/`, and commit (`gs commit create` with git-spice, `git commit` otherwise) with the subject `Update <template>`, for the template that the command stopped at. In the body, name each conflict you resolved and how. Inside the sandbox, the pre-commit hook can't handle unstaged changes under `.claude/` (see the rules file). Stage everything first, or commit outside the sandbox.
9. **Do the follow-up work**, as one more commit:
   - **Migration notes:** do what each note says, in order. Before doing a note that writes to the tracker or the remote, such as setting up labels, editing issues, or creating milestones, describe it to the user and wait for their go-ahead.
   - **Skipped files:** copier never updates `CLAUDE.md`, because the project owns it. Merge each change to it in "Files the update skips" into the project's copy by hand, replacing Jinja placeholders with this project's answers. Keep the project's own content.
   - **Stale permission rules:** `install.sh` removes the dropped rules that it recorded adding. If `.claude/settings.json` still has a rule the settings-fragment diff removes or replaces, either the project added it or it predates the record. Show the user these rules and delete the ones they choose, outside the sandbox.
   - **New features:** read the commit messages for new skills, scripts, and commands. If one needs setting up in this project, such as a new label, do it now, or list it in the report if it needs the user.
   - Commit this with the subject `Apply template-agents <to> follow-ups`, and list each note and change in the body. If there was nothing to do, skip this commit.
10. **Check that nothing broke:**
    - `just check` passes.
    - `jq -e . .claude/settings.json` succeeds, and running `.claude/agents-workflow/install.sh` again leaves `git status --short` empty.
    - The conflict searches from step 7 find nothing.
    - `bash -n` passes for every script in `.claude/agents-workflow/`.
    - Every relative link in `.claude/rules/agent-workflow.md`, points at an existing file.
    If a check fails because of the update, fix it in the follow-up commit, or create that commit if step 9 had nothing to do.
11. **Report** the From and To revisions, the template changes in a few lines, the other templates that were updated, the conflicts you resolved, the follow-ups you did, and the ones the user still has to do: answers left at their default, tracker or remote setup they haven't approved yet, and submitting the branch.

Do not push or open a PR.
