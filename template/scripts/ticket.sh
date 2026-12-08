#!/usr/bin/env bash
# Tracker writes for the agent workflow (see the workflow doc in the planning docs).
#
# Each subcommand does one step of the process with a fixed gh call, so Claude Code
# permission rules can allow or ask per step, e.g. `Bash(scripts/ticket.sh claim:*)`.
# Raw `gh issue edit/close/comment` and `gh pr edit` are denied in .claude/settings.json,
# so this script is the only way agents write to the tracker.
# Run it from the repository root. Run with no arguments for usage.
#
# Managed by template-agents (copier); local changes are merged on `copier update`.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: scripts/ticket.sh <command> <args>

Issues:
  claim <nn>                      Assign yourself; the ticket becomes In progress.
  ready <nn> [--critical]         Add status:ready (and priority:critical). Needs the user's approval.
  unready <nn>                    Remove status:ready, e.g. from a reopened bug.
  comment <nn> <body-file>        Comment the contents of <body-file>.
  edit <nn> <body-file>           Replace the issue body with <body-file>. Needs the user's approval.
  tier <nn> junior|senior         Set the tier label, replacing any other tier label.
  escalate <nn> <agent> <reason>  Record an escalation to tier:senior as a comment.
  promote <nn>                    Relabel tier:junior to tier:senior.
  needs-owner <nn> <body-file>    Comment <body-file> and add needs:owner.
  close <nn> completed            Close as completed.
  close <nn> not-planned          Close as not planned. Needs the user's approval.
  close <nn> duplicate <orig>     Comment the original, close as duplicate. Needs the user's approval.

Pull requests:
  pr-base <pr> <branch>           Retarget the PR to <branch>.
  pr-milestone <pr> <milestone>   Set the PR's milestone, e.g. "DEST0003: Viewer".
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
  ;;
ready)
  [[ $# -eq 1 || ($# -eq 2 && $2 == --critical) ]] || die "usage: ready <nn> [--critical]"
  number "$1"
  if [[ $# -eq 2 ]]; then
    gh issue edit "$1" --add-label status:ready --add-label priority:critical
  else
    gh issue edit "$1" --add-label status:ready
  fi
  ;;
unready)
  nargs 1 "$@"
  number "$1"
  gh issue edit "$1" --remove-label status:ready
  ;;
comment)
  nargs 2 "$@"
  number "$1"
  body_file "$2"
  gh issue comment "$1" --body-file "$2"
  ;;
edit)
  nargs 2 "$@"
  number "$1"
  body_file "$2"
  gh issue edit "$1" --body-file "$2"
  ;;
tier)
  nargs 2 "$@"
  number "$1"
  case $2 in
  junior) gh issue edit "$1" --remove-label tier:senior --add-label tier:junior ;;
  senior) gh issue edit "$1" --remove-label tier:junior --add-label tier:senior ;;
  *) die "unknown tier: '$2' (junior or senior)" ;;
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
  gh issue edit "$1" --remove-label tier:junior --add-label tier:senior
  ;;
needs-owner)
  nargs 2 "$@"
  number "$1"
  body_file "$2"
  gh issue comment "$1" --body-file "$2"
  gh issue edit "$1" --add-label needs:owner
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
  nargs 2 "$@"
  number "$1"
  [[ $2 =~ ^DEST[0-9]{4}:\ .+$ ]] || die "not a destination milestone: '$2'"
  gh pr edit "$1" --milestone "$2"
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
