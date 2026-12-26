#!/usr/bin/env bash
# Prints the review feedback on a PR: reviews, unresolved inline threads with
# their file and line, and general comments. `gh pr view --comments` leaves the
# inline threads out.
#
#   .claude/agents-workflow/pr-comments.sh <pr>
#
# Read-only: a fixed query, so Claude Code permission rules can allow it instead
# of allowing raw `gh api` (which can also write). Each author is printed with
# their association (OWNER, MEMBER, COLLABORATOR, NONE, ...), because anyone can
# comment on a public repository. Run it from the repository root.
#
# Managed by template-agents (copier); local changes are merged on `copier update`.
set -euo pipefail

[[ $# -eq 1 && $1 =~ ^[0-9]+$ ]] || {
  echo "Usage: .claude/agents-workflow/pr-comments.sh <pr>" >&2
  exit 2
}

# The $names inside the query are GraphQL variables, not shell ones.
# shellcheck disable=SC2016
gh api graphql -F owner='{owner}' -F repo='{repo}' -F number="$1" -f query='
  query($owner: String!, $repo: String!, $number: Int!) {
    repository(owner: $owner, name: $repo) {
      pullRequest(number: $number) {
        reviews(last: 50) { nodes { state body author { login } authorAssociation } }
        reviewThreads(last: 100) {
          nodes {
            isResolved isOutdated path line
            comments(first: 50) { nodes { body author { login } authorAssociation } }
          }
        }
        comments(last: 50) { nodes { body author { login } authorAssociation } }
      }
    }
  }' | jq -r '
  def who: "\(.author.login // "ghost") (\(.authorAssociation))";
  .data.repository.pullRequest
  | "## Reviews",
    (.reviews.nodes[] | select(.state != "COMMENTED" or .body != "") | "- \(who), \(.state): \(.body)"),
    "", "## Unresolved threads",
    (.reviewThreads.nodes[] | select(.isResolved | not)
      | "- \(.path):\(.line // "?")\(if .isOutdated then " (outdated)" else "" end)",
        (.comments.nodes[] | "  - \(who): \(.body)")),
    "", "## Comments",
    (.comments.nodes[] | "- \(who): \(.body)")'
