#!/usr/bin/env bash
# Creates (or updates) the GitHub labels the agent workflow relies on, in the
# repository `gh` resolves from the current directory. Run it once by hand after
# creating the GitHub repository; running it again only updates colours and
# descriptions. It writes to GitHub, so it is not run by copier.
set -euo pipefail

label() {
  gh label create "$1" --force --color "$2" --description "$3"
}

label kind:task 1d76db "Planned work: one ticket, one PR"
label kind:bug d73a4a "Something isn't working as expected"
label kind:planning 5319e7 "Answers open questions or plans a feature"
label tier:junior c2e0c6 "Criteria and ADRs settle what to build (Sonnet)"
label tier:senior 0e8a16 "Needs design judgment (Opus)"
label status:ready fbca04 "Approved by the owner; agents may pick it up"
label needs:owner b60205 "Waiting on the owner: see the last comment"
label priority:critical e11d21 "Its stack runs first"
