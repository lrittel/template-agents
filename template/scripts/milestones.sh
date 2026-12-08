#!/usr/bin/env bash
# Prints every milestone, open and closed, one per line:
#   <title> | <state> | open:<n> closed:<n>
# Read-only: a fixed GET call, so Claude Code permission rules can allow it
# instead of allowing raw `gh api` (which can also write). Used by the scout
# (see .claude/agents/scout.md). Run it from the repository root.
#
# Managed by template-agents (copier); local changes are merged on `copier update`.
set -euo pipefail

gh api --paginate 'repos/{owner}/{repo}/milestones?state=all' \
  --jq '.[] | .title + " | " + .state + " | open:" + (.open_issues | tostring) + " closed:" + (.closed_issues | tostring)'
