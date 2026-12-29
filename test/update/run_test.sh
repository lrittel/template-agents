#!/usr/bin/env bash
# `copier update` on an existing project, layered on template-python: the
# project is generated from an older revision of this template, edited, and
# updated to the current one.
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

# The oldest revision to upgrade from: the first with today's layout.
old=3f4de97
docs=docs/project
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
template=$(mktemp -d)
trap 'rm -rf "$template"' EXIT

as_tester() { git -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false "$@"; }
save() {
  as_tester add -A
  as_tester commit --quiet --no-verify -m "$1"
}

# A copy of this repository with two commits on top: the working tree as it is,
# then an upstream change to a managed file and to project-owned ones, so the
# checks don't depend on what happens to differ from $old.
git clone --quiet "$root" "$template"
as_tester --git-dir="$template/.git" --work-tree="$root" add -A
as_tester --git-dir="$template/.git" --work-tree="$root" commit --quiet --allow-empty -m 'Working tree'
as_tester -C "$template" reset --quiet --hard
for f in orchestrate.md glossary.md decisions/README.md; do
  printf '\nUpstream change.\n' >>"$template/template/{{ docs_dir }}/$f.jinja"
done
(cd "$template" && save 'Upstream change')
new=$(git -C "$template" rev-parse HEAD)

git init --quiet --initial-branch=main
save 'Project template'
copier copy "$template" . --vcs-ref "$old" --trust --defaults --quiet \
  --data project_name=update --data github_repo=example/update
save 'Add the agent workflow'

for f in orchestrate.md glossary.md decisions/README.md; do
  sed -i '1a\\nLocal edit.' "$docs/$f"
done
save 'Local edits'
project_answers=$(sha256sum .copier-answers.yml)
old_answers=$(grep '^_commit:' .copier-answers.agents.yml)

check "update succeeds" copier update --trust --defaults --quiet \
  --answers-file .copier-answers.agents.yml --vcs-ref "$new" --conflict inline \
  --data 'update_command=compose update'

check "no conflicts" bash -c '! git grep -nE "^(<<<<<<<|>>>>>>>)( |$)"'
check "no rejected hunks" test -z "$(git ls-files --others --exclude-standard '*.rej')"
check "recorded revision moved" test "$(grep '^_commit:' .copier-answers.agents.yml)" != "$old_answers"
check "managed file gets the upstream change" grep -qx 'Upstream change.' "$docs/orchestrate.md"
check "managed file keeps the local edit" grep -qx 'Local edit.' "$docs/orchestrate.md"
for f in glossary.md decisions/README.md; do
  check "skipped file keeps the local edit: $f" grep -qx 'Local edit.' "$docs/$f"
  check "skipped file is not updated: $f" bash -c '! grep -qx "Upstream change." "$1"' _ "$docs/$f"
done
check "managed script matches the template" cmp .claude/agents-workflow/ticket.sh \
  "$template/template/{{ claude_dir }}/agents-workflow/ticket.sh"
check "project template's answers untouched" test "$(sha256sum .copier-answers.yml)" = "$project_answers"

# A second update, from a revision that records what it installs, to one that
# drops a permission rule.
save 'Update the agent workflow'
dropped='Bash(.claude/agents-workflow/ticket.sh claim:*)'
fragment="$template/template/{{ claude_dir }}/agents-workflow/claude-settings.json.jinja"
check "the rule to drop is installed" grep -qF "$dropped" .claude/settings.json
sed -i '/ticket\.sh claim:/d' "$fragment"
(cd "$template" && save 'Drop a rule')

check "second update succeeds" copier update --trust --defaults --quiet \
  --answers-file .copier-answers.agents.yml --vcs-ref "$(git -C "$template" rev-parse HEAD)" --conflict inline
check "second update: no conflicts" bash -c '! git grep -nE "^(<<<<<<<|>>>>>>>)( |$)"'
check "second update: no rejected hunks" test -z "$(git ls-files --others --exclude-standard '*.rej')"
check "second update: update command kept" grep -qx 'update_command: compose update' .copier-answers.agents.yml
check "second update: skill still runs the update command" grep -qF '`compose update --defaults`' .claude/skills/update-template/SKILL.md
check "dropped rule removed" bash -c '! grep -qF "$1" .claude/settings.json' _ "$dropped"
check "project template's rules kept" jq -e '.permissions.allow | index("Bash(just run-tests)")' .claude/settings.json

# Switching to the light workflow and back. What the template generated goes and
# comes back; what the project wrote stays.
printf '# ADR0001: Ours\n' >"$docs/decisions/accepted/ADR0001-ours.md"
save 'Second update'
switch() {
  copier update --trust --defaults --quiet --answers-file .copier-answers.agents.yml \
    --vcs-ref "$(git -C "$template" rev-parse HEAD)" --conflict inline --data "planning_docs=$1"
}
check "switch to light succeeds" switch false
check "switch to light: no conflicts" bash -c '! git grep -nE "^(<<<<<<<|>>>>>>>)( |$)"'
check "switch to light: no rejected hunks" test -z "$(git ls-files --others --exclude-standard '*.rej')"
check "switch to light: only the project's own docs are left" diff <(find "$docs" -type f) <(echo "$docs/decisions/accepted/ADR0001-ours.md")
check "switch to light: planning skills removed" test ! -e .claude/skills/planning-session
check "switch to light: planning rules removed" bash -c '! grep -q move-doc .claude/settings.json'
check "switch to light: project template's rules kept" jq -e '.permissions.allow | index("Bash(just run-tests)")' .claude/settings.json
save 'Light'
check "switch back succeeds" switch true
check "switch back: planning docs restored" test -f "$docs/planning.md" -a -f "$docs/glossary.md"
check "switch back: the project's own docs are kept" grep -qx '# ADR0001: Ours' "$docs/decisions/accepted/ADR0001-ours.md"
check "switch back: planning rules restored" grep -q move-doc .claude/settings.json

finish
