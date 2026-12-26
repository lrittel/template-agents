#!/usr/bin/env bash
# Files issues on the template this project's agent workflow was generated from,
# for the report-template-issue skill.
#
# Usage: scripts/agents-workflow/template-issue.sh <command> <args>
#
#   list                                       Print the template's open and closed issues.
#   create bug|enhancement <title> <body-file> File an issue and print its URL.
#   comment <nn> <body-file>                   Comment on an existing issue.
#
# The target repository and the revision added to each text come from
# .copier-answers.agents.yml. The template's tracker may be public while this
# project is not, so create and comment refuse a text that names the project,
# its repository, or a home directory.
#
# Managed by template-agents (copier); local changes are merged on `copier update`.
set -euo pipefail

usage() { sed -n 's/^# \{0,1\}//; 5,9p' "${BASH_SOURCE[0]}"; }
die() {
  echo "template-issue.sh: $*" >&2
  exit 2
}

answers=$(dirname "${BASH_SOURCE[0]}")/../../.copier-answers.agents.yml
answer() { sed -n "s/^$1: *//p" "$answers" | sed -E "s/^['\"](.*)['\"]$/\\1/"; }

# Sets `repo` to the template's owner/name on GitHub.
find_repo() {
  local src
  [[ -f $answers ]] || die "$answers not found"
  src=$(answer _src_path)
  repo=${src#git+}
  repo=${repo%/}
  repo=${repo%.git}
  [[ $repo =~ ^(gh:|https://github\.com/|(ssh://)?git@github\.com[:/])([A-Za-z0-9-]+/[A-Za-z0-9._-]+)$ ]] ||
    die "the template's source is not a GitHub repository: '$src'"
  repo=${BASH_REMATCH[3]}
}

# Refuses text $1 if it identifies this project or its user.
check_private() {
  local text=$1 name project own
  name=$(answer project_name)
  project=$(answer github_repo)
  if [[ -n $project ]] && grep -qiF -- "$project" <<<"$text"; then
    die "the text names this project's repository ('$project'). Describe the problem without it."
  fi
  # The template's own name may contain the project's, e.g. "agents". Only the
  # whole name is dropped, so a short one never alters other words.
  own=${repo##*/}
  text=$(sed -E "s/(^|[^[:alnum:]_-])${own//./\\.}($|[^[:alnum:]_-])/\\1\\2/g" <<<"$text")
  if [[ -n $name ]] && grep -qiwF -- "$name" <<<"$text"; then
    die "the text names this project ('$name'). Describe the problem without it."
  fi
  if grep -qE '/(home|Users)/[A-Za-z0-9]' <<<"$text"; then
    die "the text contains a home directory path. Use a path relative to the repository root."
  fi
}

# Prints body file $1 with the revision it was observed on.
with_revision() {
  cat "$1"
  # The backticks are Markdown.
  # shellcheck disable=SC2016
  printf '\n---\nReported from a generated project at template revision `%s`.\n' "$(answer _commit)"
}

body_file() {
  [[ -f $1 ]] || die "body file not found: '$1'"
  [[ -s $1 ]] || die "body file is empty: '$1'"
}

case ${1:-} in
list)
  [[ $# -eq 1 ]] || die "usage: list"
  find_repo
  gh issue list --repo "$repo" --state all --limit 200 --json number,state,title,url \
    --jq '.[] | "#\(.number) \(.state) \(.title) | \(.url)"'
  ;;
create)
  [[ $# -eq 4 ]] || die "usage: create bug|enhancement <title> <body-file>"
  [[ $2 =~ ^(bug|enhancement)$ ]] || die "unknown kind: '$2' (bug or enhancement)"
  [[ -n $3 ]] || die "title must not be empty"
  body_file "$4"
  find_repo
  check_private "$3"$'\n'"$(<"$4")"
  with_revision "$4" | gh issue create --repo "$repo" --title "$3" --label "$2" --body-file -
  ;;
comment)
  [[ $# -eq 3 ]] || die "usage: comment <nn> <body-file>"
  [[ $2 =~ ^[0-9]+$ ]] || die "not an issue number: '$2'"
  body_file "$3"
  find_repo
  check_private "$(<"$3")"
  with_revision "$3" | gh issue comment "$2" --repo "$repo" --body-file -
  ;;
-h | --help | help)
  usage
  ;;
*)
  usage >&2
  exit 2
  ;;
esac
