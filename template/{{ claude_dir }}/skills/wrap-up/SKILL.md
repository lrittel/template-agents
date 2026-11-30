---
name: wrap-up
description: Tell a running orchestrate session to wrap up. By default it finishes the ticket in progress and starts nothing new. With the argument `now` it stops as soon as the running agent returns. Use only when the user asks to wrap up or to stop.
disable-model-invocation: true
---

# Wrap up

The user wants the current `orchestrate` run to end. Follow "Wrapping up early" in `.claude/skills/orchestrate/SKILL.md`:

- **No argument:** finish the ticket in progress, up to its review verdict or its stop. Start no new ticket and no new stack. Then go to step 6 of `orchestrate`.
- **`now`:** let the running agent return, leave its work on its branch as it is, and note the interrupted ticket in the summary. Then go to step 6.

If no `orchestrate` run is active in this session, say so and do nothing else.
