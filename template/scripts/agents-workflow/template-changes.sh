#!/usr/bin/env bash
# Reports what changed in template-agents between the revision this project
# was last generated from and a newer one, for the update-template skill.
# Read-only: it clones the template into a temporary directory and prints.
#
# Usage: scripts/agents-workflow/template-changes.sh [--source <url-or-path>] [<from> [<to>]]
#
#   --source  The template's location. Default: `_src_path` from
#             .copier-answers.agents.yml (`gh:owner/name` is expanded).
#   <from>    Default: `_commit` from .copier-answers.agents.yml.
#   <to>      Default: what `copier update` picks: the newest tag, or the
#             default branch's HEAD when the template has no tags.
#
# The report has one section per kind of follow-up work. "Migration notes"
# holds every paragraph starting with `Migration:` in the template's commit
# messages: what a project has to change by hand after the update.
set -euo pipefail

usage() { sed -n 's/^# \{0,1\}//; 6,12p' "${BASH_SOURCE[0]}"; }

src=
while [[ $# -gt 0 ]]; do
  case $1 in
  --source)
    src=${2:?--source needs a value}
    shift 2
    ;;
  -h | --help | help)
    usage
    exit 0
    ;;
  -*)
    echo "template-changes.sh: unknown option $1" >&2
    usage >&2
    exit 2
    ;;
  *) break ;;
  esac
done
from=${1:-}
to=${2:-}

# A relative --source is relative to where the script was called from.
if [[ -n $src && -d $src ]]; then src=$(cd "$src" && pwd); fi
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

answers=.copier-answers.agents.yml
answer() { sed -n "s/^$1: *//p" "$answers" | sed -E "s/^['\"](.*)['\"]$/\\1/"; }
if [[ -z $src || -z $from ]]; then
  [[ -f $answers ]] || {
    echo "template-changes.sh: $answers not found" >&2
    exit 1
  }
  : "${src:=$(answer _src_path)}"
  : "${from:=$(answer _commit)}"
fi
case $src in
gh:*) src=https://github.com/${src#gh:}.git ;;
gl:*) src=https://gitlab.com/${src#gl:}.git ;;
git+*) src=${src#git+} ;;
esac
# A relative _src_path is relative to the project root.
if [[ $src != *://* && $src != *@*:* && -d $src ]]; then src=$(cd "$src" && pwd); fi

tmp=$(mktemp -d "${TMPDIR:-/tmp}/template-changes.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
if [[ -d $src ]]; then
  git clone --quiet --bare "$src" "$tmp/t"
else
  git clone --quiet --bare --filter=blob:none "$src" "$tmp/t"
fi
g() { git -C "$tmp/t" "$@"; }

# `_commit` is `git describe --tags --always` output: a tag, a short hash, or
# `<tag>-<n>-g<hash>`, with `-dirty` when the template had local changes.
resolve() {
  local rev=${1%-dirty}
  [[ $rev =~ -g([0-9a-f]{7,})$ ]] && rev=${BASH_REMATCH[1]}
  g rev-parse --verify --quiet "$rev^{commit}" || {
    echo "template-changes.sh: $1 is not a revision of $src" >&2
    exit 1
  }
}
if [[ -z $to ]]; then
  to=$(g tag --sort=-v:refname | head -n 1)
  : "${to:=HEAD}"
fi
from_hash=$(resolve "$from")
to_hash=$(resolve "$to")

echo "Source: $src"
echo "From:   $from ($from_hash)"
echo "To:     $to ($to_hash)"
if [[ $from_hash == "$to_hash" ]]; then
  echo
  echo "Up to date: nothing to update."
  exit 0
fi
if ! g merge-base --is-ancestor "$from_hash" "$to_hash"; then
  echo
  echo "Warning: $from is not an ancestor of $to (rewritten history, or a downgrade)."
  echo "The lists below cover only the commits in $to that $from lacks."
fi

echo
echo "## Commits (oldest first)"
echo
g log --reverse --format='- %h %s' "$from_hash..$to_hash"

echo
echo "## Migration notes"
echo
notes=0
while IFS= read -r c; do
  note=$(g show -s --format=%B "$c" | awk '/^Migration:/ {p = 1} p && /^[[:space:]]*$/ {p = 0} p')
  [[ -z $note ]] && continue
  notes=$((notes + 1))
  g show -s --format='### %h %s' "$c"
  echo
  printf '%s\n\n' "$note"
done < <(g rev-list --reverse "$from_hash..$to_hash")
((notes > 0)) || printf 'None.\n\n'

# Keep these paths in sync with `_skip_if_exists` in copier.yml: copier never
# updates those files, so their template changes have to be merged by hand.
section() {
  local title=$1 out
  shift
  echo "## $title"
  echo
  out=$(g diff "$from_hash" "$to_hash" -- "$@")
  if [[ -n $out ]]; then printf '%s\n\n' "$out"; else printf 'None.\n\n'; fi
}
section "Questions (copier.yml)" copier.yml
section "Files the update skips (merge by hand)" \
  'template/*glossary.md.jinja' 'template/*/README.md.jinja' 'template/*CLAUDE.md*'
section "Settings fragment (install.sh adds rules but never removes them)" \
  'template/scripts/agents-workflow/claude-settings.json.jinja'

echo "## Commit messages"
echo
g log --reverse --format='### %h %s%n%n%b' "$from_hash..$to_hash" | grep -v '^Co-Authored-By:'
