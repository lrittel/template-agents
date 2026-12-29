#!/usr/bin/env bash
# Tracker writes for the agent workflow (see the workflow doc in the planning docs).
#
# Each subcommand does one step of the process with a fixed gh call, so Claude Code
# permission rules can allow or ask per step, e.g. `Bash(.claude/agents-workflow/ticket.sh claim:*)`.
# Raw `gh issue create/edit/close/comment` and `gh pr edit` are denied in .claude/settings.json,
# and raw `gh api` is not allowed, so this script is the only way agents write to the tracker.
# Run it from the repository root. Run with no arguments for usage.
#
# Managed by template-agents (copier); local changes are merged on `copier update`.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: .claude/agents-workflow/ticket.sh <command> <args>

Issues:
  create <kind> <title> <body-file> [--tier junior|senior] [--milestone "<name>"]
         [--blocked-by <nn>]... [--parent <nn>] [--needs-owner]
                                  Create an issue and print its URL. <kind> is task, bug or
                                  planning. A task needs --tier, unless it is a gate
                                  (--needs-owner, no tier). --parent attaches it as a
                                  sub-issue of its slice. Starts in Backlog. If a step after the
                                  creation fails, it prints the commands that finish the job:
                                  run those, and don't create the issue again.
  claim <nn>                      Assign yourself and set the status to In progress.
  ready <nn>... [--critical]      Set the status to Todo (and add priority:critical). Needs the user's approval.
  unready <nn>                    Set the status back to Backlog, e.g. for a reopened bug.
  comment <nn> <body-file>        Comment the contents of <body-file>.
  body <nn> <body-file>           Replace the issue body with <body-file>. Needs the user's approval.
  check <nn> <item-text>...       Tick the one "- [ ]" line containing each <item-text>. Writes nothing
                                  unless every text matches exactly one line, each a different one.
  block <nn> <blocker-nn>...      Add blocked-by links to an existing issue.
  unblock <nn> <blocker-nn>...    Remove blocked-by links.
  sub-issue <parent-nn> <child-nn>  Attach a ticket to its slice.
  tier <nn> junior|senior         Set the tier label, replacing any other tier label.
  kind <nn> task|bug|planning     Set the kind label, replacing any other kind label, e.g. on an issue
                                  that predates the workflow. planning also removes the tier.
  escalate <nn> <agent> <reason>  Record an escalation to tier:senior as a comment.
  promote <nn>                    Relabel tier:junior to tier:senior.
  needs-owner <nn> <body-file>    Comment <body-file> and add needs:owner.
  answered <nn> [<body-file>]     Comment the owner's answer from <body-file>, if it isn't on the issue
                                  yet, and remove needs:owner. Needs the user's approval.
  reviewed <nn> <branch> <body-file>
                                  Record that <branch>, which completes the ticket, passed review at its
                                  current commit, with <body-file> as details. ticket-graph.sh reads it.
  close <nn> completed            Close as completed.
  close <nn> not-planned          Close as not planned. Needs the user's approval.
  close <nn> duplicate <orig>     Comment the original, close as duplicate. Needs the user's approval.

Milestones:
  milestone-create <title> <description>  Create a destination milestone, e.g. "DEST0004: Viewer"; prints its URL.
  milestone-close <DESTnnnn>      Close the open milestone whose title starts with DESTnnnn. Needs the user's approval.

Pull requests:
  pr-base <pr> <branch>           Retarget the PR to <branch>.
  pr-milestone <pr>               Give the PR the milestone of the ticket its <nn>-<slug> branch names.
                                  Does nothing if the ticket has none.
  pr-body <pr> <body-file>        Replace the PR description with <body-file>.
EOF
}

die() {
  echo "ticket.sh: $*" >&2
  exit 2
}

number() {
  [[ $1 =~ ^[0-9]+$ ]] || die "not an issue or PR number: '$1'"
}

body_file() {
  [[ -f $1 ]] || die "body file not found: '$1'"
  [[ -s $1 ]] || die "body file is empty: '$1'"
}

# The REST dependency and sub-issue endpoints take an issue's database ID, not its number.
database_id() {
  gh api "repos/{owner}/{repo}/issues/$1" --jq .id
}

# Make issue $1 blocked by issue $2: the link that ticket-graph.sh reads as blockedBy.
link_blocker() {
  local id
  id=$(database_id "$2") || return
  gh api -X POST "repos/{owner}/{repo}/issues/$1/dependencies/blocked_by" -F "issue_id=$id" >/dev/null
}

# Attach issue $2 to issue $1 as a sub-issue.
attach_sub_issue() {
  local id
  id=$(database_id "$2") || return
  gh api -X POST "repos/{owner}/{repo}/issues/$1/sub_issues" -F "sub_issue_id=$id" >/dev/null
}

# Set the status of issue $1 to $2. Status IDs differ per repository, so they are
# looked up by name. The $names inside the queries are GraphQL variables.
# shellcheck disable=SC2016
set_status() {
  local ids
  ids=$(gh api graphql -F owner='{owner}' -F repo='{repo}' -F number="$1" -f query='
    query($owner: String!, $repo: String!, $number: Int!) {
      repository(owner: $owner, name: $repo) {
        issue(number: $number) { id }
        planningStatuses(first: 20) { nodes { id name } }
      }
    }' --jq ".data.repository | .issue.id, (.planningStatuses.nodes[] | select(.name == \"$2\") | .id)")
  [[ $ids == *$'\n'* ]] || die "no issue status '$2' in this repository"
  gh api graphql -f issue="${ids%%$'\n'*}" -f status="${ids##*$'\n'}" -f query='
    mutation($issue: ID!, $status: ID!) {
      setIssueStatus(input: {issueId: $issue, statusId: $status}) { clientMutationId }
    }' >/dev/null
}

# gh for a call that sets labels. A repository without the workflow's labels
# fails here, so say how to create them.
labelled_gh() {
  local err status=0
  { err=$(command gh "$@" 2>&1 >&3 3>&-) || status=$?; } 3>&1
  [[ -z $err ]] || printf '%s\n' "$err" >&2
  if [[ $status -ne 0 && $err =~ \'(kind|tier|needs|priority):[a-z]+\'\ not\ found ]]; then
    echo "ticket.sh: the workflow's labels are missing. Ask the user whether to run .claude/agents-workflow/setup-github-labels.sh, then retry." >&2
  fi
  return "$status"
}

nargs() {
  local want=$1
  shift
  [[ $# -eq $want ]] || die "expected $want argument(s), got $#. Run without arguments for usage."
}

[[ $# -ge 1 ]] || {
  usage
  exit 2
}
cmd=$1
shift

case $cmd in
claim)
  nargs 1 "$@"
  number "$1"
  gh issue edit "$1" --add-assignee @me
  # After assigning: GitHub moves an assigned issue to Todo on its own.
  set_status "$1" "In progress"
  ;;
ready)
  critical=false
  if [[ $# -gt 0 && ${!#} == --critical ]]; then
    critical=true
    set -- "${@:1:$#-1}"
  fi
  [[ $# -ge 1 ]] || die "usage: ready <nn>... [--critical]"
  # Check every number before the first write, so a typo approves nothing.
  for n in "$@"; do
    number "$n"
  done
  for n in "$@"; do
    [[ $critical == false ]] || labelled_gh issue edit "$n" --add-label priority:critical
    set_status "$n" Todo
    echo "#$n is in Todo"
  done
  ;;
unready)
  nargs 1 "$@"
  number "$1"
  set_status "$1" Backlog
  echo "#$1 is in Backlog"
  ;;
comment)
  nargs 2 "$@"
  number "$1"
  body_file "$2"
  gh issue comment "$1" --body-file "$2"
  ;;
create)
  [[ $# -ge 3 ]] || die "usage: create <kind> <title> <body-file> [--tier junior|senior] [--milestone <name>] [--blocked-by <nn>]... [--parent <nn>] [--needs-owner]"
  kind=$1 title=$2 file=$3
  shift 3
  [[ $kind =~ ^(task|bug|planning)$ ]] || die "unknown kind: '$kind' (task, bug or planning)"
  [[ -n $title ]] || die "title must not be empty"
  body_file "$file"
  tier='' milestone='' parent='' needs_owner=false blockers=()
  while [[ $# -gt 0 ]]; do
    case $1 in
    --tier)
      [[ $# -ge 2 && $2 =~ ^(junior|senior)$ ]] || die "--tier takes junior or senior"
      tier=$2
      shift 2
      ;;
    --milestone)
      [[ $# -ge 2 && $2 =~ ^DEST[0-9]{4}:\ .+$ ]] || die "--milestone takes a destination milestone, e.g. \"DEST0003: Viewer\""
      milestone=$2
      shift 2
      ;;
    --blocked-by)
      [[ $# -ge 2 ]] || die "--blocked-by takes an issue number"
      number "$2"
      blockers+=("$2")
      shift 2
      ;;
    --parent)
      [[ $# -ge 2 && -z $parent ]] || die "--parent takes one issue number, once"
      number "$2"
      parent=$2
      shift 2
      ;;
    --needs-owner)
      needs_owner=true
      shift
      ;;
    *) die "unknown option: '$1'" ;;
    esac
  done
  if [[ $needs_owner == true ]]; then
    [[ $kind == task ]] || die "--needs-owner is for gate tickets, which are tasks"
    [[ -z $tier ]] || die "a gate (--needs-owner) takes no tier"
  elif [[ $kind == planning ]]; then
    [[ -z $tier ]] || die "a planning ticket takes no tier"
  elif [[ $kind == task && -z $tier ]]; then
    die "a task needs --tier junior|senior"
  fi
  # Backlog, never Todo: approval stays with the user (see `ready`).
  args=(--title "$title" --body-file "$file" --label "kind:$kind")
  [[ -z $tier ]] || args+=(--label "tier:$tier")
  [[ $needs_owner == false ]] || args+=(--label needs:owner)
  [[ -z $milestone ]] || args+=(--milestone "$milestone")
  url=$(labelled_gh issue create "${args[@]}")
  echo "$url"
  new=${url##*/}
  number "$new"
  # The issue exists from here on, so a failure must not look like "try again":
  # do every step that works, then report the rest. In subshells, because
  # set_status exits when it fails.
  left=()
  (set_status "$new" Backlog) || left+=(".claude/agents-workflow/ticket.sh unready $new")
  for blocker in ${blockers[@]+"${blockers[@]}"}; do
    (link_blocker "$new" "$blocker") || left+=(".claude/agents-workflow/ticket.sh block $new $blocker")
  done
  [[ -z $parent ]] || (attach_sub_issue "$parent" "$new") || left+=(".claude/agents-workflow/ticket.sh sub-issue $parent $new")
  if [[ ${#left[@]} -gt 0 ]]; then
    {
      echo "ticket.sh: #$new was created, but not finished. Don't create it again. Run:"
      printf '  %s\n' "${left[@]}"
    } >&2
    exit 1
  fi
  ;;
block)
  [[ $# -ge 2 ]] || die "usage: block <nn> <blocker-nn>..."
  number "$1"
  n=$1
  shift
  for blocker in "$@"; do
    number "$blocker"
    link_blocker "$n" "$blocker"
    echo "#$n is now blocked by #$blocker"
  done
  ;;
unblock)
  [[ $# -ge 2 ]] || die "usage: unblock <nn> <blocker-nn>..."
  number "$1"
  n=$1
  shift
  for blocker in "$@"; do
    number "$blocker"
    gh api -X DELETE "repos/{owner}/{repo}/issues/$n/dependencies/blocked_by/$(database_id "$blocker")" >/dev/null
    echo "#$n is no longer blocked by #$blocker"
  done
  ;;
body)
  nargs 2 "$@"
  number "$1"
  body_file "$2"
  gh issue edit "$1" --body-file "$2"
  ;;
check)
  [[ $# -ge 2 ]] || die "usage: check <nn> <item-text>..."
  number "$1"
  n=$1
  shift
  current=$(gh issue view "$n" --json body --jq .body)
  # Find every line before the one write, so a bad item ticks nothing.
  lines=' '
  for item in "$@"; do
    [[ -n $item ]] || die "item text must not be empty"
    found=$(ITEM=$item awk '/^- \[ \] / && index($0, ENVIRON["ITEM"]) { print NR }' <<<"$current")
    matches=$(grep -c . <<<"$found" || true)
    [[ $matches -eq 1 ]] || die "'$item' matches $matches unchecked items in #$n (need exactly 1). Nothing was ticked."
    [[ $lines != *" $found "* ]] || die "'$item' matches the same line as another item. Nothing was ticked."
    lines+="$found "
  done
  LINES_TO_TICK=$lines awk 'index(ENVIRON["LINES_TO_TICK"], " " NR " ") { sub(/\[ \]/, "[x]") } { print }' <<<"$current" |
    gh issue edit "$n" --body-file -
  ;;
sub-issue)
  nargs 2 "$@"
  number "$1"
  number "$2"
  attach_sub_issue "$1" "$2"
  echo "#$2 is now a sub-issue of #$1"
  ;;
milestone-create)
  nargs 2 "$@"
  [[ $1 =~ ^DEST[0-9]{4}:\ .+$ ]] || die "not a destination milestone title: '$1'"
  [[ -n $2 ]] || die "description must not be empty"
  gh api "repos/{owner}/{repo}/milestones" -f "title=$1" -f "description=$2" --jq .html_url
  ;;
milestone-close)
  nargs 1 "$@"
  [[ $1 =~ ^DEST[0-9]{4}$ ]] || die "not a destination ID: '$1' (e.g. DEST0004)"
  # The prefix is validated above, so it is safe inside the jq program.
  found=$(gh api --paginate "repos/{owner}/{repo}/milestones?state=open" --jq ".[] | select(.title | startswith(\"$1:\")) | .number")
  [[ -n $found && $found != *$'\n'* ]] || die "expected exactly one open milestone starting with '$1:'"
  gh api -X PATCH "repos/{owner}/{repo}/milestones/$found" -f state=closed >/dev/null
  echo "closed the milestone of $1"
  ;;
tier)
  nargs 2 "$@"
  number "$1"
  case $2 in
  junior) labelled_gh issue edit "$1" --remove-label tier:senior --add-label tier:junior ;;
  senior) labelled_gh issue edit "$1" --remove-label tier:junior --add-label tier:senior ;;
  *) die "unknown tier: '$2' (junior or senior)" ;;
  esac
  ;;
kind)
  nargs 2 "$@"
  number "$1"
  case $2 in
  task) labelled_gh issue edit "$1" --remove-label kind:bug,kind:planning --add-label kind:task ;;
  bug) labelled_gh issue edit "$1" --remove-label kind:task,kind:planning --add-label kind:bug ;;
  planning) labelled_gh issue edit "$1" --remove-label kind:task,kind:bug,tier:junior,tier:senior --add-label kind:planning ;;
  *) die "unknown kind: '$2' (task, bug or planning)" ;;
  esac
  ;;
escalate)
  nargs 3 "$@"
  number "$1"
  [[ -n $2 && -n $3 ]] || die "agent and reason must not be empty"
  gh issue comment "$1" --body "Escalated to tier:senior by $2: $3"
  ;;
promote)
  nargs 1 "$@"
  number "$1"
  labelled_gh issue edit "$1" --remove-label tier:junior --add-label tier:senior
  ;;
needs-owner)
  nargs 2 "$@"
  number "$1"
  body_file "$2"
  labelled_gh issue edit "$1" --add-label needs:owner
  gh issue comment "$1" --body-file "$2"
  ;;
answered)
  [[ $# -eq 1 || $# -eq 2 ]] || die "usage: answered <nn> [<body-file>]"
  number "$1"
  if [[ $# -eq 2 ]]; then
    body_file "$2"
    gh issue comment "$1" --body-file "$2"
  fi
  gh issue edit "$1" --remove-label needs:owner
  ;;
reviewed)
  nargs 3 "$@"
  number "$1"
  [[ $2 == "$1"-* ]] || die "not a branch of #$1: '$2'"
  body_file "$3"
  # Resolved here, so no agent has to copy a hash.
  sha=$(git rev-parse --verify --quiet "refs/heads/$2^{commit}") || die "no local branch '$2'"
  # ticket-graph.sh matches this first line: change both together.
  { printf 'Review passed at %s\n\n' "$sha" && cat "$3"; } | gh issue comment "$1" --body-file -
  ;;
close)
  [[ $# -ge 2 ]] || die "usage: close <nn> completed|not-planned|duplicate <orig>"
  number "$1"
  case $2 in
  completed)
    nargs 2 "$@"
    gh issue close "$1" --reason completed
    ;;
  not-planned)
    nargs 2 "$@"
    gh issue close "$1" --reason "not planned"
    ;;
  duplicate)
    nargs 3 "$@"
    number "$3"
    gh issue comment "$1" --body "Duplicate of #$3."
    gh issue close "$1" --reason duplicate
    ;;
  *) die "unknown close reason: '$2'" ;;
  esac
  ;;
pr-base)
  nargs 2 "$@"
  number "$1"
  [[ $2 =~ ^[A-Za-z0-9._/-]+$ ]] || die "not a branch name: '$2'"
  gh pr edit "$1" --base "$2"
  ;;
pr-milestone)
  nargs 1 "$@"
  number "$1"
  branch=$(gh pr view "$1" --json headRefName --jq .headRefName)
  [[ $branch =~ ^([0-9]+)- ]] || die "the branch of PR #$1 names no ticket: '$branch'"
  n=${BASH_REMATCH[1]}
  milestone=$(gh issue view "$n" --json milestone --jq '.milestone.title // ""')
  if [[ -z $milestone ]]; then
    echo "#$n has no milestone, so PR #$1 gets none."
  else
    gh pr edit "$1" --milestone "$milestone"
  fi
  ;;
pr-body)
  nargs 2 "$@"
  number "$1"
  body_file "$2"
  gh pr edit "$1" --body-file "$2"
  ;;
-h | --help | help)
  usage
  ;;
*)
  die "unknown command: '$cmd'. Run without arguments for usage."
  ;;
esac
