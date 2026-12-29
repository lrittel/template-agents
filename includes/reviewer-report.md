{#- Shared by junior-reviewer.md and senior-reviewer.md. Expects `tier_verdict`
    (the one verdict only that tier can give) to be set by the including file. -#}
## Report (under ~40 lines)

- Ticket and verdict, one of:
  - **pass**: every item is met.
  - **fail**: the work misses an item, `{{ check_command }}` fails, {% if planning_docs %}or the diff contradicts an ADR.{% else %}or the diff contradicts a decision on the ticket.{% endif %}
  - **blocked-env**: nothing failed, but the environment prevented a check.
  - {{ tier_verdict }}
- Per "Done when" item: pass, fail, or blocked, how you checked it, and the evidence.
- Each failure as a finding: what you expected, what happened, how to reproduce it.
- Workflow friction, if any: a rule, permission, script, or instruction of the agent workflow that was wrong, unclear, or in the way, with the exact command or file.
