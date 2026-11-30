{#- Shared by junior-reviewer.md and senior-reviewer.md. Expects `tier_verdict`
    (the one verdict only that tier can give) to be set by the including file. -#}
## Report (under ~40 lines)

- Ticket and verdict, one of:
  - **pass**: every item is met.
  - **fail**: the work misses an item, `{{ check_command }}` fails, or the diff contradicts an ADR.
  - **blocked-env**: nothing failed, but the environment prevented a check.
  - {{ tier_verdict }}
- Per "Done when" item: pass, fail, or blocked, how you checked it, and the evidence.
- Each failure as a finding: what you expected, what happened, how to reproduce it.
