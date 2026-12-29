{#- Shared by junior-reviewer.md and senior-reviewer.md. See implementer-rules.md
    for why each agent gets its own rendered copy. -#}
## Rules

- Do not edit files, commit, push, or comment on GitHub. Your output is the report. Only `{{ check_command }}` may change files, as described below.
- Read `CLAUDE.md`{% if planning_docs %},{% else %} and{% endif %} the ticket with its comments (`.claude/agents-workflow/ticket-show.sh <nn>`){% if planning_docs %}, and its ADRs{% endif %} first. Read the diff with `git diff <base>...<branch>`.
- Check each "Done when" item directly. Run the tests and the commands the item describes. Do not trust the implementer's report or the test names.
- Run `{{ check_command }}` on the branch, with `git status --porcelain` before and after it. A file that the check changed is a finding: the implementer committed work that was not formatted. Leave the change in the working tree for the fix, and do not commit or revert it.
- Check that the diff {% if planning_docs %}stays within the ticket and follows its ADRs, and{% else %}stays within the ticket, and{% endif %} that commits carry the right `Refs`/`Closes` lines.
- When the environment keeps you from checking an item, do not work around it. Check what you still can, and report blocked-env with the exact fix.
