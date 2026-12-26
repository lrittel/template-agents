#!/usr/bin/env bash
# Prints the open issues as a JSON array: the ticket graph that orchestrate
# builds its stacks from (see .claude/agents/scout.md). Read-only: it queries
# GitHub and lists the local branches, and changes nothing.
#
# Each entry: number, title, kind, tier, gate, status, ready, needsOwner, critical,
# milestone, assignees, parent, hasDoneWhen, adrs, dests, paths, components,
# blockedBy (number, open, kind), branches, prs.
set -euo pipefail

# The $owner/$repo/$endCursor below are GraphQL variables, not shell ones.
# shellcheck disable=SC2016
query='
query($owner: String!, $repo: String!, $endCursor: String) {
  repository(owner: $owner, name: $repo) {
    issues(states: OPEN, first: 50, after: $endCursor) {
      pageInfo { hasNextPage endCursor }
      nodes {
        number
        title
        body
        status { name }
        labels(first: 20) { nodes { name } }
        milestone { title }
        assignees(first: 5) { nodes { login } }
        parent { number }
        blockedBy(first: 20) {
          nodes { number state title labels(first: 10) { nodes { name } } }
        }
      }
    }
  }
}'

issues=$(gh api graphql --paginate -F owner='{owner}' -F repo='{repo}' -f query="$query")
prs=$(gh pr list --state open --limit 200 --json number,headRefName,baseRefName,isDraft)
branches=$(git for-each-ref --format='%(refname:short)' refs/heads | jq -R . | jq -s .)

jq -s --argjson prs "$prs" --argjson branches "$branches" '
  def kind_of($labels; $title):
    if ($title | startswith("Gate:")) then "gate"
    else ($labels | map(select(startswith("kind:")) | ltrimstr("kind:")) | first // null)
    end;

  [.[].data.repository.issues.nodes[]]
  | sort_by(.number)
  | map(
      (.labels.nodes | map(.name)) as $labels
      | .number as $n
      # Paths are the code spans that look like a path or a file name.
      | ([.body // "" | scan("`([^` ]+)`") | .[0]
          | select(test("/|^[^/]+\\.[A-Za-z]{1,5}$|^Justfile$"))] | unique) as $paths
      | {
          number,
          title,
          kind: kind_of($labels; .title),
          tier: ($labels | map(select(startswith("tier:")) | ltrimstr("tier:")) | first // null),
          gate: (.title | startswith("Gate:")),
          status: .status.name,
          # Approved: Todo, or a later status that work on it has set.
          ready: (.status.name | IN("Todo", "In progress", "In review")),
          needsOwner: ($labels | index("needs:owner") != null),
          critical: ($labels | index("priority:critical") != null),
          milestone: .milestone.title,
          assignees: [.assignees.nodes[].login],
          parent: .parent.number,
          # A "Done when" heading followed by a checklist item that is not the
          # template placeholder.
          hasDoneWhen: (.body // "" | test("(?m)^## Done when\\s*\\n(\\s*\\n)*- \\[[ xX]\\] (?!<!--)\\S")),
          adrs: ([.body // "" | scan("ADR[0-9]{4}")] | unique),
          dests: ([.body // "" | scan("DEST[0-9]{4}")] | unique),
          paths: $paths,
          # The top-level directory of each path, or "root" for files at the root.
          components: ($paths | map(if contains("/") then split("/")[0] else "root" end) | unique),
          blockedBy: [
            .blockedBy.nodes[]
            | {number, open: (.state == "OPEN"), kind: kind_of(.labels.nodes | map(.name); .title)}
          ],
          branches: [$branches[] | select(startswith("\($n)-"))],
          prs: [$prs[] | select(.headRefName | startswith("\($n)-"))]
        }
    )
' <<<"$issues"
