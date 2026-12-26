#!/usr/bin/env bash
# Prints one issue in full: its fields, its links to other issues, the body, and
# the comments. Works for open and closed issues.
#
#   .claude/agents-workflow/ticket-show.sh <nn>
#
# Outside a terminal, `gh issue view` prints either the body or the comments,
# never both, and leaves out the status, the close reason, and the links.
#
# Read-only: a fixed query, so Claude Code permission rules can allow it instead
# of allowing raw `gh api` (which can also write). Each author is printed with
# their association (OWNER, MEMBER, COLLABORATOR, NONE, ...), because anyone can
# comment on a public repository. Run it from the repository root.
#
# Managed by template-agents (copier); local changes are merged on `copier update`.
set -euo pipefail

[[ $# -eq 1 && $1 =~ ^[0-9]+$ ]] || {
  echo "Usage: .claude/agents-workflow/ticket-show.sh <nn>" >&2
  exit 2
}

# The $names inside the query are GraphQL variables, not shell ones.
# shellcheck disable=SC2016
gh api graphql -F owner='{owner}' -F repo='{repo}' -F number="$1" -f query='
  query($owner: String!, $repo: String!, $number: Int!) {
    repository(owner: $owner, name: $repo) {
      issue(number: $number) {
        number title url state stateReason body
        status { name }
        author { login } authorAssociation
        labels(first: 30) { nodes { name } }
        milestone { title }
        assignees(first: 10) { nodes { login } }
        parent { number title state }
        subIssues(first: 100) { nodes { number title state } }
        blockedBy(first: 50) { nodes { number title state } }
        comments(last: 100) { totalCount nodes { body createdAt author { login } authorAssociation } }
      }
    }
  }' | jq -r '
  def who: "\(.author.login // "ghost") (\(.authorAssociation))";
  def link: "#\(.number) \(.title) (\(.state | ascii_downcase))";
  def list: if length == 0 then "none" else join(", ") end;
  .data.repository.issue
  | "# #\(.number) \(.title)", "",
    "- URL: \(.url)",
    "- State: \(.state | ascii_downcase)\(if .state == "CLOSED" and .stateReason then ", \(.stateReason | ascii_downcase | gsub("_"; " "))" else "" end)",
    "- Status: \(.status.name // "none")",
    "- Author: \(who)",
    "- Labels: \([.labels.nodes[].name] | list)",
    "- Milestone: \(.milestone.title // "none")",
    "- Assignees: \([.assignees.nodes[].login] | list)",
    "- Parent: \(if .parent then (.parent | link) else "none" end)",
    "- Sub-issues: \([.subIssues.nodes[] | link] | list)",
    "- Blocked by: \([.blockedBy.nodes[] | link] | list)",
    "", "# Body", "", .body,
    "", "# Comments (\(.comments.nodes | length) of \(.comments.totalCount))",
    (.comments.nodes[] | "", "## \(who), \(.createdAt)", "", .body)'
