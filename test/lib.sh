#!/usr/bin/env bash
# Assertions shared by the test cases. Each test's run_test.sh sources this
# file and runs with the generated project as its working directory.
set -euo pipefail

failures=0

pass() { printf '  ok    %s\n' "$*"; }
fail() {
  printf '  FAIL  %s\n' "$*" >&2
  failures=$((failures + 1))
}
check() {
  local what=$1
  shift
  if "$@" >/dev/null 2>&1; then pass "$what"; else fail "$what"; fi
}
finish() {
  if ((failures > 0)); then
    echo "$failures check(s) failed" >&2
    exit 1
  fi
  echo "all checks passed"
}

# The files every generated project must contain, for a given docs dir. Without
# one, the project has no planning docs.
check_layout() {
  local docs=${1:-} f planning=()
  [[ -z $docs ]] || planning=(
    .claude/skills/{triage-bugs,record-decision,planning-session,capture-intent}/SKILL.md
    .github/ISSUE_TEMPLATE/planning.md
    .claude/agents-workflow/{milestones,move-doc}.sh
    "$docs"/{workflow,planning,orchestrate,glossary}.md
    "$docs"/{decisions,destinations,intents}/README.md
    "$docs"/decisions/{proposed,accepted,superseded,rejected}/README.md
    "$docs"/destinations/{open,reached,cancelled}/README.md
    "$docs"/intents/{draft,accepted,rejected,superseded}/README.md
  )
  for f in \
    .claude/agents/{junior,senior}-{implementer,reviewer}.md \
    .claude/agents/scout.md \
    .claude/skills/{orchestrate,execute-ticket,submit-ticket,restack-stack,wrap-up,update-template,report-template-issue}/SKILL.md \
    .claude/rules/agent-workflow.md \
    .claude/settings.json \
    .github/ISSUE_TEMPLATE/{task,bug}.md \
    .github/ISSUE_TEMPLATE/config.yml \
    .github/pull_request_template.md \
    .claude/agents-workflow/ticket.sh .claude/agents-workflow/ticket-graph.sh .claude/agents-workflow/ticket-show.sh .claude/agents-workflow/pr-comments.sh \
    .claude/agents-workflow/{install.sh,merge-settings.jq,claude-settings.json,setup-github-labels.sh,gitignore,template-changes.sh,template-issue.sh} \
    ${planning[@]+"${planning[@]}"} \
    .copier-answers.agents.yml; do
    check "exists: $f" test -f "$f"
  done
  for f in .claude/agents-workflow/*.sh; do
    check "executable: $f" test -x "$f"
  done
}

# A project without planning docs has none of their files, permission rules, or
# mentions. The scripts are the same in both modes, so they are not searched.
check_light() {
  local f
  for f in docs .claude/skills/{triage-bugs,record-decision,planning-session,capture-intent} \
    .github/ISSUE_TEMPLATE/planning.md .claude/agents-workflow/{milestones,move-doc}.sh; do
    check "light: absent: $f" test ! -e "$f"
  done
  if grep -rnE 'ADR|DEST|INTn|[Ii]ntents?\b|[Dd]estination|glossary|kind:planning|[Pp]lanning (session|ticket|work)|[/`](workflow|planning)\.md|move-doc|milestones\.sh|milestone-|triage-bugs|capture-intent|record-decision|docs/project' \
    .claude/agents .claude/skills .claude/rules .claude/settings.json .github/ISSUE_TEMPLATE .github/pull_request_template.md \
    .claude/agents-workflow/setup-github-labels.sh; then
    fail "light: no mention of the planning docs"
  else
    pass "light: no mention of the planning docs"
  fi
  check "light: rules define a Ready ticket" grep -qx '## Tickets' .claude/rules/agent-workflow.md
  check "light: rules define the tiers" grep -qx '### Tiers' .claude/rules/agent-workflow.md
  check "light: rules define small fixes" grep -qx '### Small fixes' .claude/rules/agent-workflow.md
  check "light: orchestrate picks from the open issues" grep -qx '## 2. Pick the work' .claude/skills/orchestrate/SKILL.md
  check "light: approving asks the user" rule_matches ask ".claude/agents-workflow/ticket.sh ready 1 2"
}

# Nothing copier should have rendered is left as raw Jinja, in the files this
# template owns. .config/wt.toml is excluded: worktrunk's own `{{ repo_path }}`
# is meant to survive. Other templates' files (GitHub Actions' `${{ }}`) too.
# Bash's `${#array[@]}` is not a Jinja comment.
check_rendered() {
  if grep -rnE '\{\{|\{%|(^|[^$])\{#' .claude/agents .claude/skills .claude/rules \
    .github/ISSUE_TEMPLATE .github/pull_request_template.md .claude/agents-workflow ${1:+"$1"}; then
    fail "no unrendered Jinja"
  else
    pass "no unrendered Jinja"
  fi
}

# Each agent and skill declares the name its path implies.
check_frontmatter() {
  local f name
  for f in .claude/agents/*.md; do
    name=$(basename "$f" .md)
    check "agent name: $name" grep -qx "name: $name" "$f"
    check "agent model: $name" grep -qE '^model: (sonnet|opus|haiku)$' "$f"
  done
  for f in .claude/skills/*/SKILL.md; do
    name=$(basename "$(dirname "$f")")
    check "skill name: $name" grep -qx "name: $name" "$f"
  done
}

# Agent pairs share their rules verbatim (rendered from one include).
check_shared_rules() {
  local a b
  for pair in implementer reviewer; do
    # Only the lines of the "## Rules" section, up to the next heading.
    a=$(awk '/^## /{p = ($0 == "## Rules")} p' ".claude/agents/junior-$pair.md")
    b=$(awk '/^## /{p = ($0 == "## Rules")} p' ".claude/agents/senior-$pair.md")
    if [[ -n $a && $a == "$b" ]]; then pass "shared rules identical: $pair"; else fail "shared rules identical: $pair"; fi
  done
}

check_scripts() {
  local f
  for f in .claude/agents-workflow/*.sh; do
    check "bash -n: $f" bash -n "$f"
    if command -v shellcheck >/dev/null 2>&1; then
      check "shellcheck: $f" shellcheck "$f"
    fi
  done
  check "ticket.sh usage" bash -c '.claude/agents-workflow/ticket.sh help | grep -q "Usage: .claude/agents-workflow/ticket.sh"'
  check "ticket.sh rejects bad number" bash -c '! .claude/agents-workflow/ticket.sh claim abc 2>/dev/null'
  check "ticket.sh rejects bad tier" bash -c '! .claude/agents-workflow/ticket.sh tier 1 middle 2>/dev/null'
  check "ticket.sh body rejects missing file" bash -c '! .claude/agents-workflow/ticket.sh body 1 /nonexistent 2>/dev/null'
  for c in answered reviewed create block unblock body check tier kind sub-issue milestone-create milestone-close; do
    check "ticket.sh usage lists $c" bash -c ".claude/agents-workflow/ticket.sh help | grep -qE '^  $c '"
  done
  # create validates before it calls gh, so these refusals need no network.
  body=$(mktemp)
  echo "- [ ] x" >"$body"
  check "ticket.sh create refuses a task without a tier" bash -c "! .claude/agents-workflow/ticket.sh create task T $body 2>/dev/null"
  check "ticket.sh create refuses a tier on a planning ticket" bash -c "! .claude/agents-workflow/ticket.sh create planning T $body --tier junior 2>/dev/null"
  check "ticket.sh create refuses a tier on a gate" bash -c "! .claude/agents-workflow/ticket.sh create task 'Gate: x' $body --needs-owner --tier junior 2>/dev/null"
  check "ticket.sh create refuses a bad kind" bash -c "! .claude/agents-workflow/ticket.sh create epic T $body --tier junior 2>/dev/null"
  check "ticket.sh create refuses a bad milestone" bash -c ".claude/agents-workflow/ticket.sh create task T $body --tier junior --milestone 'not a dest' 2>&1 | grep -q 'takes a destination milestone'"
  check "ticket.sh create refuses a bad blocker" bash -c "! .claude/agents-workflow/ticket.sh create task T $body --tier junior --blocked-by x 2>/dev/null"
  check "ticket.sh block rejects a bad number" bash -c '! .claude/agents-workflow/ticket.sh block 1 abc 2>/dev/null'
  check "ticket.sh milestone-close rejects a bad ID" bash -c '! .claude/agents-workflow/ticket.sh milestone-close DEST4 2>/dev/null'
  rm -f "$body"
  # A missing label points to the setup script; other failures don't.
  local labels
  labels=$(mktemp -d)
  cat >"$labels/gh" <<'STUB'
#!/usr/bin/env bash
cat "${0%/*}/error" >&2
exit 1
STUB
  chmod +x "$labels/gh"
  echo 'Body' >"$labels/body"
  echo "could not add label: 'kind:task' not found" >"$labels/error"
  for args in "create task T $labels/body --tier junior" "tier 1 senior" "needs-owner 1 $labels/body"; do
    check "ticket.sh names the label setup: ${args%% *}" bash -c 'out=$(PATH="$1:$PATH" .claude/agents-workflow/ticket.sh $2 2>&1) && exit 1; grep -q "not found" <<<"$out" && grep -q setup-github-labels.sh <<<"$out"' _ "$labels" "$args"
  done
  echo 'HTTP 502' >"$labels/error"
  check "ticket.sh keeps other errors as they are" bash -c 'out=$(PATH="$1:$PATH" .claude/agents-workflow/ticket.sh tier 1 senior 2>&1) && exit 1; [[ $out == "HTTP 502" ]]' _ "$labels"
  rm -rf "$labels"
  # A stub gh records the calls, so `ready` runs without network.
  local stub
  stub=$(mktemp -d)
  cat >"$stub/gh" <<'STUB'
#!/usr/bin/env bash
# The status lookup answers with an issue ID and the ID of the status that the
# --jq program selects by name.
args="$*"
case $args in
*setIssueStatus*) echo "status $4 $6" >>"${0%/*}/calls" ;;
*planningStatuses*)
  [[ $args =~ number=([0-9]+) ]] && printf 'I%s\n' "${BASH_REMATCH[1]}"
  [[ $args =~ \.name\ ==\ \"([^\"]+)\" ]] && printf '%s\n' "${BASH_REMATCH[1]}"
  ;;
*) echo "$args" >>"${0%/*}/calls" ;;
esac
STUB
  chmod +x "$stub/gh"
  check "ticket.sh ready rejects a bad number in a list" bash -c '! PATH="$1:$PATH" .claude/agents-workflow/ticket.sh ready 1 abc 2>/dev/null' _ "$stub"
  check "ticket.sh ready rejects --critical alone" bash -c '! PATH="$1:$PATH" .claude/agents-workflow/ticket.sh ready --critical 2>/dev/null' _ "$stub"
  check "ticket.sh ready writes nothing when refusing" test ! -e "$stub/calls"
  check "ticket.sh ready takes a list" env PATH="$stub:$PATH" .claude/agents-workflow/ticket.sh ready 1 2 --critical
  check "ticket.sh ready sets each issue to Todo" diff "$stub/calls" <(printf 'issue edit %s --add-label priority:critical\nstatus issue=I%s status=Todo\n' 1 1 2 2)
  rm "$stub/calls"
  PATH="$stub:$PATH" .claude/agents-workflow/ticket.sh claim 3 || true
  check "ticket.sh claim sets In progress after assigning" diff "$stub/calls" <(printf 'issue edit 3 --add-assignee @me\nstatus issue=I3 status=In progress\n')
  rm "$stub/calls"
  PATH="$stub:$PATH" .claude/agents-workflow/ticket.sh unready 4 || true
  check "ticket.sh unready sets Backlog" diff "$stub/calls" <(echo 'status issue=I4 status=Backlog')
  rm "$stub/calls"
  PATH="$stub:$PATH" .claude/agents-workflow/ticket.sh kind 7 task || true
  PATH="$stub:$PATH" .claude/agents-workflow/ticket.sh kind 8 planning || true
  check "ticket.sh kind replaces the kind, and planning drops the tier" diff "$stub/calls" <(printf 'issue edit %s\n' '7 --remove-label kind:bug,kind:planning --add-label kind:task' '8 --remove-label kind:task,kind:bug,tier:junior,tier:senior --add-label kind:planning')
  check "ticket.sh kind rejects an unknown kind" bash -c '! PATH="$1:$PATH" .claude/agents-workflow/ticket.sh kind 7 epic 2>/dev/null' _ "$stub"
  check "ticket.sh block confirms each link" diff <(PATH="$stub:$PATH" .claude/agents-workflow/ticket.sh block 1 2 3) <(printf '#1 is now blocked by #%s\n' 2 3)
  check "ticket.sh unblock confirms" diff <(PATH="$stub:$PATH" .claude/agents-workflow/ticket.sh unblock 1 2) <(echo '#1 is no longer blocked by #2')
  check "ticket.sh sub-issue confirms" diff <(PATH="$stub:$PATH" .claude/agents-workflow/ticket.sh sub-issue 1 2) <(echo '#2 is now a sub-issue of #1')
  check "ticket.sh unready confirms" diff <(PATH="$stub:$PATH" .claude/agents-workflow/ticket.sh unready 4) <(echo '#4 is in Backlog')
  rm "$stub/calls"
  echo 'Use CSV.' >"$stub/answer"
  PATH="$stub:$PATH" .claude/agents-workflow/ticket.sh answered 5 "$stub/answer" || true
  PATH="$stub:$PATH" .claude/agents-workflow/ticket.sh answered 6 || true
  check "ticket.sh answered comments the answer, then removes needs:owner" diff "$stub/calls" <(printf 'issue comment 5 --body-file %s\nissue edit 5 --remove-label needs:owner\nissue edit 6 --remove-label needs:owner\n' "$stub/answer")
  # Creation works, but the status lookup and blocker 8 fail.
  cat >"$stub/gh" <<'STUB'
#!/usr/bin/env bash
case "$*" in
"issue create"*) echo https://github.com/o/r/issues/12 ;;
*graphql* | *issues/8*) exit 1 ;;
*issues/7*) echo 700 ;;
"api repos/{owner}/{repo}/issues/12 "*) echo 1200 ;;
*) echo "$*" >>"${0%/*}/created" ;;
esac
STUB
  echo 'Body' >"$stub/body"
  check "ticket.sh create fails when a later step fails" bash -c '! PATH="$1:$PATH" .claude/agents-workflow/ticket.sh create task T "$1/body" --tier junior --blocked-by 8 --blocked-by 7 --parent 9 >"$1/out" 2>"$1/err"' _ "$stub"
  check "ticket.sh create prints only the URL" diff "$stub/out" <(echo https://github.com/o/r/issues/12)
  check "ticket.sh create names only the steps left" diff <(grep '^  ' "$stub/err") <(printf '  .claude/agents-workflow/ticket.sh %s\n' 'unready 12' 'block 12 8')
  check "ticket.sh create does the steps that work" grep -q 'issues/12/dependencies/blocked_by -F issue_id=700' "$stub/created"
  check "ticket.sh create attaches the parent" grep -q 'issues/9/sub_issues -F sub_issue_id=1200' "$stub/created"
  check "ticket.sh create rejects a bad parent" bash -c '! PATH="$1:$PATH" .claude/agents-workflow/ticket.sh create task T "$1/body" --tier junior --parent x 2>/dev/null' _ "$stub"
  # check and pr-milestone: PR 20 belongs to ticket 5, 21 to a ticket without a
  # milestone, and 22 to no ticket.
  cat >"$stub/gh" <<'STUB'
#!/usr/bin/env bash
case "$*" in
*"--json body"*) printf '## Done when\n\n- [ ] Parses a\\b & c\n- [x] Old item\n- [ ] Prints CSV\n- [ ] Prints JSON\n' ;;
"issue edit"*) cat >"${0%/*}/ticked" ;;
"pr view 20"*) echo 5-export ;;
"pr view 21"*) echo 6-bug ;;
"pr view 22"*) echo template-update ;;
"issue view 5 --json milestone"*) echo 'DEST0003: Viewer' ;;
"issue view 6 --json milestone"*) echo ;;
*) echo "$*" >>"${0%/*}/edits" ;;
esac
STUB
  for args in "'Prints CSV' 'No such item'" "'Prints CSV' Prints" "'Prints CSV' 'Old item'" "'Prints CSV' CSV" "'Prints CSV' ''"; do
    check "ticket.sh check refuses: $args" bash -c '! PATH="$1:$PATH" bash -c ".claude/agents-workflow/ticket.sh check 3 $2" 2>/dev/null' _ "$stub" "$args"
  done
  check "ticket.sh check writes nothing when refusing" test ! -e "$stub/ticked"
  PATH="$stub:$PATH" .claude/agents-workflow/ticket.sh check 3 'Prints JSON' 'a\b & c' || true
  check "ticket.sh check ticks several items at once" diff "$stub/ticked" <(printf '## Done when\n\n- [x] Parses a\\b & c\n- [x] Old item\n- [ ] Prints CSV\n- [x] Prints JSON\n')
  check "ticket.sh pr-milestone accepts a ticket without a milestone" env PATH="$stub:$PATH" .claude/agents-workflow/ticket.sh pr-milestone 21
  check "ticket.sh pr-milestone rejects a branch without a ticket" bash -c '! PATH="$1:$PATH" .claude/agents-workflow/ticket.sh pr-milestone 22 2>/dev/null' _ "$stub"
  check "ticket.sh pr-milestone finds the ticket's milestone" env PATH="$stub:$PATH" .claude/agents-workflow/ticket.sh pr-milestone 20
  check "ticket.sh pr-milestone sets only that one" diff "$stub/edits" <(echo 'pr edit 20 --milestone DEST0003: Viewer')
  cat >"$stub/gh" <<'STUB'
#!/usr/bin/env bash
cat <<'JSON'
{"data": {"repository": {"pullRequest": {
  "reviews": {"nodes": [{"state": "CHANGES_REQUESTED", "body": "Two things.", "author": {"login": "own"}, "authorAssociation": "OWNER"}]},
  "reviewThreads": {"nodes": [
    {"isResolved": false, "isOutdated": false, "path": "src/a.py", "line": 7, "comments": {"nodes": [{"body": "Rename this.", "author": {"login": "own"}, "authorAssociation": "OWNER"}]}},
    {"isResolved": true, "isOutdated": false, "path": "src/b.py", "line": 1, "comments": {"nodes": [{"body": "Settled.", "author": {"login": "own"}, "authorAssociation": "OWNER"}]}}]},
  "comments": {"nodes": [{"body": "Hi.", "author": null, "authorAssociation": "NONE"}]}}}}}
JSON
STUB
  check "pr-comments.sh prints unresolved threads and authors" diff <(PATH="$stub:$PATH" .claude/agents-workflow/pr-comments.sh 9) <(printf '%s\n' \
    '## Reviews' '- own (OWNER), CHANGES_REQUESTED: Two things.' '' \
    '## Unresolved threads' '- src/a.py:7' '  - own (OWNER): Rename this.' '' \
    '## Comments' '- ghost (NONE): Hi.')
  check "pr-comments.sh rejects a bad number" bash -c '! PATH="$1:$PATH" .claude/agents-workflow/pr-comments.sh x 2>/dev/null' _ "$stub"
  cat >"$stub/gh" <<'STUB'
#!/usr/bin/env bash
cat <<'JSON'
{"data": {"repository": {"issue": {
  "number": 9, "title": "Export", "url": "https://github.com/o/r/issues/9", "state": "CLOSED", "stateReason": "NOT_PLANNED",
  "body": "Why.\n\n- [ ] x", "status": null, "author": {"login": "own"}, "authorAssociation": "OWNER",
  "labels": {"nodes": [{"name": "kind:task"}, {"name": "tier:junior"}]}, "milestone": null, "assignees": {"nodes": []},
  "parent": {"number": 4, "title": "Slice", "state": "OPEN"}, "subIssues": {"nodes": []},
  "blockedBy": {"nodes": [{"number": 5, "title": "Parser", "state": "CLOSED"}]},
  "comments": {"totalCount": 1, "nodes": [{"body": "Hi.", "createdAt": "2026-01-02T03:04:05Z", "author": null, "authorAssociation": "NONE"}]}}}}}
JSON
STUB
  check "ticket-show.sh prints fields, links, body, and comments" diff <(PATH="$stub:$PATH" .claude/agents-workflow/ticket-show.sh 9) <(printf '%s\n' \
    '# #9 Export' '' '- URL: https://github.com/o/r/issues/9' '- State: closed, not planned' '- Status: none' \
    '- Author: own (OWNER)' '- Labels: kind:task, tier:junior' '- Milestone: none' '- Assignees: none' \
    '- Parent: #4 Slice (open)' '- Sub-issues: none' '- Blocked by: #5 Parser (closed)' \
    '' '# Body' '' 'Why.' '' '- [ ] x' '' '# Comments (1 of 1)' '' '## ghost (NONE), 2026-01-02T03:04:05Z' '' 'Hi.')
  check "ticket-show.sh rejects a bad number" bash -c '! PATH="$1:$PATH" .claude/agents-workflow/ticket-show.sh x 2>/dev/null' _ "$stub"
  rm -rf "$stub"
}

# run-copier.sh, the `nix run` wrapper, against a stub copier: only `copy` takes
# the template; the others find it through this template's answers file.
check_wrapper() {
  local wrapper stub
  wrapper=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/run-copier.sh
  stub=$(mktemp -d)
  printf '#!/usr/bin/env bash\necho "$*"\n' >"$stub/copier"
  chmod +x "$stub/copier"
  wrapped() { PATH="$stub:$PATH" "$wrapper" gh:o/t "$@"; }
  check "run-copier: copy passes the template" test "$(wrapped copy --trust dst)" = "copy gh:o/t --trust dst"
  for c in update recopy check-update; do
    check "run-copier: $c passes the answers file, not the template" test "$(wrapped "$c" --trust)" = "$c --answers-file .copier-answers.agents.yml --trust"
  done
  check "run-copier: keeps the caller's answers file" test "$(wrapped update --answers-file=x.yml)" = "update --answers-file=x.yml"
  check "run-copier: rejects a subcommand copier lacks" bash -c '! PATH="$1:$PATH" "$2" gh:o/t migrate 2>/dev/null' _ "$stub" "$wrapper"
  rm -rf "$stub"
}

# ticket-graph.sh and `ticket.sh reviewed` against a stub gh, in a fixture
# repository: a recorded pass makes a ticket finished until its branch moves.
check_ticket_graph() {
  local t root out sha
  root=$PWD
  t=$(mktemp -d)
  mkdir "$t/bin" "$t/repo"
  cat >"$t/bin/gh" <<'STUB'
#!/usr/bin/env bash
here=${0%/*}
case "$1 $2" in
"api graphql") cat "$here/issues.json" ;;
"pr list") cat "$here/prs.json" ;;
"issue comment") cat >"$here/comment" ;;
esac
STUB
  chmod +x "$t/bin/gh"
  (
    cd "$t/repo"
    git init --quiet --initial-branch=main
    git -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false commit --quiet --allow-empty -m base
    git branch 1-reviewed
    git branch 2-forged
    git branch 3-moved
    git branch 12-other
  )
  echo 'Reviewer: junior-reviewer' >"$t/details"
  check "ticket.sh reviewed records a pass" bash -c 'cd "$1/repo" && PATH="$1/bin:$PATH" "$2/.claude/agents-workflow/ticket.sh" reviewed 1 1-reviewed "$1/details"' _ "$t" "$root"
  sha=$(git -C "$t/repo" rev-parse main)
  check "ticket.sh reviewed names the commit" diff "$t/bin/comment" <(printf 'Review passed at %s\n\nReviewer: junior-reviewer\n' "$sha")
  check "ticket.sh reviewed refuses another ticket's branch" bash -c 'cd "$1/repo" && ! PATH="$1/bin:$PATH" "$2/.claude/agents-workflow/ticket.sh" reviewed 1 12-other "$1/details" 2>/dev/null' _ "$t" "$root"

  jq -n --rawfile pass "$t/bin/comment" '
    def issue($n; $comments): {number: $n, title: "T\($n)", body: "## Done when\r\n\r\n- [ ] x",
      status: {name: "In progress"}, labels: {nodes: [{name: "kind:task"}]}, milestone: null,
      assignees: {nodes: []}, parent: null, blockedBy: {nodes: []}, comments: {nodes: $comments}};
    {data: {repository: {issues: {nodes: [
      issue(1; [{body: $pass, viewerDidAuthor: true}, {body: "later remark", viewerDidAuthor: true}]),
      issue(2; [{body: $pass, viewerDidAuthor: false}]),
      issue(3; [{body: ("Review passed at " + "0" * 40), viewerDidAuthor: true}]),
      issue(4; []), issue(5; []), issue(6; [])]}}}}' >"$t/bin/issues.json"
  jq -n '[[4, false, "Closes #4"], [5, true, "Closes #5"], [6, false, "Refs #6, closes #60"]]
    | map({number: (.[0] + 100), headRefName: "\(.[0])-x", baseRefName: "main", isDraft: .[1], body: .[2]})' >"$t/bin/prs.json"
  out=$(cd "$t/repo" && PATH="$t/bin:$PATH" "$root/.claude/agents-workflow/ticket-graph.sh") || true
  check "ticket-graph: only the user's own record at the branch's commit counts" jq -e 'map(select(.reviewed) | .number) == [1]' <<<"$out"
  check "ticket-graph: finished is reviewed, or a non-draft PR that closes the ticket" jq -e 'map(select(.finished) | .number) == [1, 4]' <<<"$out"
  check "ticket-graph: branches and Done when are found" jq -e '.[0].branches == ["1-reviewed"] and all(.[]; .hasDoneWhen)' <<<"$out"
  rm -rf "$t"
}

# Whether a Bash rule in .claude/settings.json's list $1 (allow, ask, deny)
# matches command $2. Approximates Claude Code: `*` matches anything, and a
# trailing `:*` is a prefix match.
rule_matches() {
  local rule
  while IFS= read -r rule; do
    # shellcheck disable=SC2053 # The rule is a pattern on purpose.
    [[ $2 == ${rule/%:\*/*} ]] && return 0
  done < <(jq -r --arg l "$1" '.permissions[$l][] | select(startswith("Bash(")) | .[5:-1]' .claude/settings.json)
  return 1
}
export -f rule_matches

# The rules only the planning docs need.
check_planning_settings() {
  check "settings: ticket.sh milestone-close asks" rule_matches ask ".claude/agents-workflow/ticket.sh milestone-close DEST0001"
  check "settings: ticket.sh milestone-create allowed" rule_matches allow ".claude/agents-workflow/ticket.sh milestone-create T D"
  check "settings: milestones.sh allowed" jq -e '.permissions.allow | index("Bash(.claude/agents-workflow/milestones.sh)")' .claude/settings.json
  check "settings: move-doc.sh allowed" jq -e '.permissions.allow | index("Bash(.claude/agents-workflow/move-doc.sh:*)")' .claude/settings.json
}

# The settings fragment is merged in, and a second install run changes nothing.
check_settings() {
  check "settings.json is valid JSON" jq -e . .claude/settings.json
  check "settings: ticket.sh claim allowed" jq -e '.permissions.allow | index("Bash(.claude/agents-workflow/ticket.sh claim:*)")' .claude/settings.json
  check "settings: ticket.sh tier allowed" jq -e '.permissions.allow | index("Bash(.claude/agents-workflow/ticket.sh tier:*)")' .claude/settings.json
  check "settings: ticket.sh kind allowed" rule_matches allow ".claude/agents-workflow/ticket.sh kind 7 task"
  check "settings: ticket-show.sh allowed" rule_matches allow ".claude/agents-workflow/ticket-show.sh 7"
  check "settings: ticket.sh body asks" jq -e '.permissions.ask | index("Bash(.claude/agents-workflow/ticket.sh body:*)")' .claude/settings.json
  check "settings: ticket.sh answered asks" jq -e '.permissions.ask | index("Bash(.claude/agents-workflow/ticket.sh answered:*)")' .claude/settings.json
  check "settings: pr-comments.sh allowed" jq -e '.permissions.allow | index("Bash(.claude/agents-workflow/pr-comments.sh:*)")' .claude/settings.json
  for c in create block unblock check sub-issue; do
    check "settings: ticket.sh $c allowed" jq -e --arg r "Bash(.claude/agents-workflow/ticket.sh $c:*)" '.permissions.allow | index($r)' .claude/settings.json
  done
  check "settings: gh label list allowed" rule_matches allow "gh label list --limit 200"
  check "settings: label setup asks the user" rule_matches ask .claude/agents-workflow/setup-github-labels.sh
  check "settings: label setup not allowed outright" bash -c '! rule_matches allow .claude/agents-workflow/setup-github-labels.sh'
  check "orchestrate offers the label setup" grep -q setup-github-labels.sh .claude/skills/orchestrate/SKILL.md
  check "rules offer the label setup" grep -q setup-github-labels.sh .claude/rules/agent-workflow.md
  check "settings: raw gh issue create denied" jq -e '.permissions.deny | index("Bash(gh issue create:*)")' .claude/settings.json
  for c in issue_write sub_issue_write add_issue_comment update_issue_comment update_issue_status update_pull_request merge_pull_request; do
    check "settings: MCP $c denied" jq -e --arg r "mcp__github__$c" '.permissions.deny | index($r)' .claude/settings.json
  done
  # Flags can stand anywhere in a command, so the push rules must not depend on
  # their position. `git push origin :<branch>` deletes too, but a rule ending in
  # `:*` is a prefix match that would deny every push, so its rule needs the `-`
  # that every ticket branch has.
  for c in "git push --force" "git push origin 1-x --force" "git push -u origin 1-x --force-with-lease" \
    "git push -f" "git push origin 1-x -f" "git push origin +1-x" \
    "gs branch submit --branch 1-x --no-web --force" "gs stack submit --force"; do
    check "settings: asks for: $c" rule_matches ask "$c"
  done
  for c in "git push --delete origin 1-x" "git push origin 1-x --delete" "git push -d origin 1-x" \
    "git push origin -d 1-x" "git push origin :1-x"; do
    check "settings: denies: $c" rule_matches deny "$c"
  done
  for c in "git push -u origin 1-fix-delete-flag" "git push origin 1-x:1-x" "gs branch submit --branch 1-force-x --no-web"; do
    check "settings: leaves alone: $c" bash -c '! rule_matches ask "$1" && ! rule_matches deny "$1"' _ "$c"
  done
  check "settings: raw gh api not allowed" jq -e '(.permissions.allow | map(startswith("Bash(gh api")) | any) | not' .claude/settings.json
  for r in "git status --short --branch" "git branch --no-merged:*" "git branch --merged:*"; do
    check "settings: $r allowed" jq -e --arg r "Bash($r)" '.permissions.allow | index($r)' .claude/settings.json
  done
  check "settings: git branch -D not allowed" jq -e '(.permissions.allow | map(test("^Bash\\(git branch(:|\\))")) | any) | not' .claude/settings.json
  check "scout forbids git -C and raw gh api" bash -c 'grep -q "Never use raw .gh api" .claude/agents/scout.md && grep -q "Never use .git -C" .claude/agents/scout.md'
  if [[ -e .claude/agents-workflow/move-doc.sh ]]; then check_planning_settings; fi
  check "settings: template-changes.sh allowed" jq -e '.permissions.allow | index("Bash(.claude/agents-workflow/template-changes.sh)")' .claude/settings.json
  for c in "list" "create bug T f" "comment 3 f"; do
    check "settings: template-issue.sh allowed: $c" rule_matches allow ".claude/agents-workflow/template-issue.sh $c"
  done
  check "settings: raw gh issue edit denied" jq -e '.permissions.deny | index("Bash(gh issue edit:*)")' .claude/settings.json
  check "settings: gh pr merge denied" jq -e '.permissions.deny | index("Bash(gh pr merge:*)")' .claude/settings.json
  check "settings: no duplicate allow rules" jq -e '(.permissions.allow | length) == (.permissions.allow | unique | length)' .claude/settings.json
  check ".gitignore: managed block once" test "$(grep -c '^# >>> agents-workflow' .gitignore)" = 1
  sed -i 's|^# >>> agents-workflow .*|# >>> agents-workflow (managed by scripts/agents-workflow/install.sh) >>>|' .gitignore
  .claude/agents-workflow/install.sh
  check ".gitignore: block with an older marker is replaced" test "$(grep -c '^# >>> agents-workflow' .gitignore)" = 1

  local before after
  before=$(cat .claude/settings.json .claude/agents-workflow/installed-settings.json .gitignore | sha256sum)
  .claude/agents-workflow/install.sh
  after=$(cat .claude/settings.json .claude/agents-workflow/installed-settings.json .gitignore | sha256sum)
  if [[ $before == "$after" ]]; then pass "install.sh is idempotent"; else fail "install.sh is idempotent"; fi
}

# install.sh removes the entries it added once the fragment drops them, and
# keeps those that were there before. Works on a copy with its own fragment.
# shellcheck disable=SC2329 # `check` calls the helpers.
check_prune() {
  local p
  p=$(mktemp -d)
  mkdir -p "$p/.claude/agents-workflow"
  cp .claude/agents-workflow/{install.sh,merge-settings.jq,gitignore} "$p/.claude/agents-workflow/"
  fragment() { jq -n --args '{permissions: {allow: $ARGS.positional}}' "$@" >"$p/.claude/agents-workflow/claude-settings.json"; }
  allowed() { diff <(jq -r '.permissions.allow[]' "$p/.claude/settings.json") <(printf '%s\n' "$@"); }
  install() { "$p/.claude/agents-workflow/install.sh"; }

  echo '{"permissions": {"allow": ["own", "both"]}}' >"$p/.claude/settings.json"
  fragment both kept dropped
  install
  check "prune: adds the missing rules" allowed own both kept dropped
  fragment kept new
  install
  check "prune: removes only what it added" allowed own both kept new
  install
  check "prune: a second run changes nothing" allowed own both kept new

  # A project from before the record existed.
  rm "$p/.claude/agents-workflow/installed-settings.json"
  fragment new
  install
  check "prune: removes nothing without a record" allowed own both kept new
  rm -rf "$p"
}

# The intent template in planning.md and the sections capture-intent asks about
# stay in sync, and the agents that handle intents know their ID.
check_intents() {
  local docs=$1 section
  for section in 'Problem' 'Proposed outcome' 'Affected users and systems' 'Constraints' 'Open questions'; do
    check "intent template has: $section" grep -qx "## $section" "$docs/planning.md"
    check "capture-intent asks for: $section" grep -qF -- "- **$section:**" .claude/skills/capture-intent/SKILL.md
  done
  check "destination template has Intents line" grep -q '^Intents: ' "$docs/planning.md"
  check "scout finds the next INTnnnn" grep -qF "$docs/intents/*/INT*" .claude/agents/scout.md
  check "planning-session reviews draft intents" grep -qF "ls $docs/intents/draft/" .claude/skills/planning-session/SKILL.md
  check "senior-reviewer checks intents" grep -q 'Intents:' .claude/agents/senior-reviewer.md
  check "rules list capture-intent" grep -q 'capture-intent' .claude/rules/agent-workflow.md
}

# move-doc.sh moves pages between state folders and keeps the links to them
# working. Writes fixture pages into the generated project: run it before
# check_links, which then also checks the rewritten links.
check_move_doc() {
  local docs=$1
  local adr1=$docs/decisions/proposed/ADR9001-first.md
  local adr2=$docs/decisions/proposed/ADR9002-second.md
  local dest=$docs/destinations/open/DEST9001-goal.md
  local int=$docs/intents/draft/INT9001-want.md

  printf '# ADR9001\n\nStatus: Proposed\nQuestion: [DEST9001](../../destinations/open/DEST9001-goal.md)\nSee [ADR9002](ADR9002-second.md#context).\n' >"$adr1"
  printf '# ADR9002\n\nStatus: Proposed\n\n## Context\n' >"$adr2"
  printf '# DEST9001\n\nStatus: Open\nIntents: [INT9001](../../intents/draft/INT9001-want.md)\n\n- [ADR9001](../../decisions/proposed/ADR9001-first.md#decision): x.\n' >"$dest"
  printf '# INT9001\n\nStatus: Draft\nDestination: [DEST9001](../../destinations/open/DEST9001-goal.md)\n' >"$int"
  printf 'Root link: [ADR9001](%s).\n' "$adr1" >MOVE-DOC-FIXTURE.md

  check "move-doc: accept an ADR" .claude/agents-workflow/move-doc.sh ADR9001 accepted
  check "move-doc: ADR moved" test -f "$docs/decisions/accepted/ADR9001-first.md" -a ! -e "$adr1"
  check "move-doc: Status set" grep -qx 'Status: Accepted' "$docs/decisions/accepted/ADR9001-first.md"
  check "move-doc: incoming link rewritten, anchor kept" grep -qF '](../../decisions/accepted/ADR9001-first.md#decision)' "$dest"
  check "move-doc: link from repo root rewritten" grep -qF "]($docs/decisions/accepted/ADR9001-first.md)" MOVE-DOC-FIXTURE.md
  check "move-doc: link into the old folder kept working" grep -qF '](../proposed/ADR9002-second.md#context)' "$docs/decisions/accepted/ADR9001-first.md"

  check "move-doc: supersede an ADR" .claude/agents-workflow/move-doc.sh ADR9002 superseded ADR9001
  check "move-doc: Superseded by links forward" grep -qxF 'Status: Superseded by [ADR9001](../accepted/ADR9001-first.md)' "$docs/decisions/superseded/ADR9002-second.md"
  check "move-doc: link to superseded ADR rewritten" grep -qF '](../superseded/ADR9002-second.md#context)' "$docs/decisions/accepted/ADR9001-first.md"

  check "move-doc: reject an intent with a reason" .claude/agents-workflow/move-doc.sh INT9001 rejected "covered elsewhere"
  check "move-doc: rejection reason kept" grep -qx 'Status: Rejected: covered elsewhere' "$docs/intents/rejected/INT9001-want.md"
  check "move-doc: reach a destination" .claude/agents-workflow/move-doc.sh DEST9001 reached
  check "move-doc: links to the moved destination rewritten" grep -qF '](../../destinations/reached/DEST9001-goal.md)' "$docs/intents/rejected/INT9001-want.md"

  check "move-doc: rejects a state the kind lacks" bash -c '! .claude/agents-workflow/move-doc.sh DEST9001 accepted 2>/dev/null'
  check "move-doc: rejects an unknown ID" bash -c '! .claude/agents-workflow/move-doc.sh ADR9999 accepted 2>/dev/null'
  check "move-doc: rejects a malformed ID" bash -c '! .claude/agents-workflow/move-doc.sh XYZ1 accepted 2>/dev/null'
  check "move-doc: superseded needs an ID" bash -c '! .claude/agents-workflow/move-doc.sh ADR9001 superseded 2>/dev/null'
  rm -f MOVE-DOC-FIXTURE.md
}

# template-changes.sh against a fixture template repository: Migration notes are
# collected, the skipped files and settings fragment are diffed, and `_commit`
# in each `git describe` form resolves.
check_template_changes() {
  local t out c1 c3
  t=$(mktemp -d)
  gt() { git -C "$t" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false -c tag.gpgsign=false "$@"; }
  gt init --quiet --initial-branch=main
  mkdir -p "$t/template/{{ docs_dir }}/decisions" "$t/template/{{ claude_dir }}/agents-workflow"
  printf 'project_name:\n  type: str\n' >"$t/copier.yml"
  printf '# Glossary\n' >"$t/template/{{ docs_dir }}/glossary.md.jinja"
  printf '# Decisions\n' >"$t/template/{{ docs_dir }}/decisions/README.md.jinja"
  printf '{"allow": ["Bash(old)"]}\n' >"$t/template/{{ claude_dir }}/agents-workflow/claude-settings.json.jinja"
  gt add -A && gt commit --quiet -m 'First'
  c1=$(gt rev-parse --short HEAD)
  printf '# Glossary\n\nFixture term\n' >"$t/template/{{ docs_dir }}/glossary.md.jinja"
  printf '{"allow": ["Bash(new)"]}\n' >"$t/template/{{ claude_dir }}/agents-workflow/claude-settings.json.jinja"
  gt add -A && gt commit --quiet -m 'Rename the fixture rule' -m 'Why it changed.' \
    -m 'Migration: run the fixture step
on two lines.' -m 'Co-Authored-By: Fixture <f@example.com>'
  printf 'project_name:\n  type: str\nnew_question:\n  type: bool\n' >"$t/copier.yml"
  gt add -A && gt commit --quiet -m 'Ask a new question'
  c3=$(gt rev-parse --short HEAD)
  gt tag v1.0.0 "$c1"

  out=$(.claude/agents-workflow/template-changes.sh --source "$t" "$c1" "$c3" 2>&1) || true
  check "template-changes: lists the commits" grep -qF -- "- $c3 Ask a new question" <<<"$out"
  check "template-changes: collects the migration note" grep -qx 'on two lines.' <<<"$out"
  check "template-changes: migration note stops at its paragraph" bash -c '! awk "/^## Migration notes/{p=1} /^## Questions/{p=0} p" <<<"$1" | grep -q "Co-Authored-By"' _ "$out"
  check "template-changes: drops Co-Authored-By" bash -c '! grep -q "^Co-Authored-By" <<<"$1"' _ "$out"
  check "template-changes: diffs the questions" grep -qx '+new_question:' <<<"$out"
  check "template-changes: diffs the skipped files" grep -qx '+Fixture term' <<<"$out"
  check "template-changes: diffs the settings fragment" grep -qF '+{"allow": ["Bash(new)"]}' <<<"$out"
  check "template-changes: defaults to the newest tag" bash -c '.claude/agents-workflow/template-changes.sh --source "$1" "$2" | grep -q "^Up to date"' _ "$t" "$c1"
  check "template-changes: resolves describe output" bash -c '.claude/agents-workflow/template-changes.sh --source "$1" "v1.0.0-2-g$2-dirty" "$2" | grep -q "^Up to date"' _ "$t" "$c3"
  check "template-changes: rejects an unknown revision" bash -c '! .claude/agents-workflow/template-changes.sh --source "$1" deadbeef 2>/dev/null' _ "$t"
  # The defaults come from the answers file. Not this project's own: copier
  # renders a dirty template checkout from a temporary commit, so its _commit
  # doesn't exist in the checkout. A copy of the script reads a fixture instead.
  local p
  p=$(mktemp -d)
  mkdir -p "$p/.claude/agents-workflow"
  cp .claude/agents-workflow/template-changes.sh "$p/.claude/agents-workflow/"
  printf "_commit: %s\n_src_path: '%s'\n" "$c1" "$t" >"$p/.copier-answers.agents.yml"
  out=$("$p/.claude/agents-workflow/template-changes.sh" 2>&1) || true
  check "template-changes: reads _commit and _src_path from the answers file" grep -q "^From:   $c1 " <<<"$out"
  rm -rf "$t" "$p"
}

# template-issue.sh against a stub gh and a fixture answers file: it files on the
# template's repository, and refuses text that identifies the project.
check_template_issue() {
  local p src script
  p=$(mktemp -d)
  script=$p/.claude/agents-workflow/template-issue.sh
  mkdir -p "$p/.claude/agents-workflow" "$p/bin"
  cp .claude/agents-workflow/template-issue.sh "$script"
  cat >"$p/bin/gh" <<'STUB'
#!/usr/bin/env bash
echo "$*" >>"${0%/*}/calls"
[[ "$*" != *"--body-file -"* ]] || cat >"${0%/*}/body"
STUB
  chmod +x "$p/bin/gh"
  fixture() { printf "_commit: abc1234\n_src_path: %s\ngithub_repo: acme/rocket-app\nproject_name: '%s'\n" "$1" "$2" >"$p/.copier-answers.agents.yml"; }
  issue() { PATH="$p/bin:$PATH" "$script" "$@" 2>/dev/null; }
  # shellcheck disable=SC2329 # `check` calls it.
  refused() { ! issue "$@" && [[ ! -e $p/bin/calls ]]; }

  echo 'The skill names a missing flag.' >"$p/ok"
  for src in gh:o/t https://github.com/o/t.git git+https://github.com/o/t git@github.com:o/t.git; do
    fixture "$src" Rocket
    rm -f "$p/bin/calls"
    issue create bug 'A title' "$p/ok" || true
    check "template-issue: files on the template from $src" diff "$p/bin/calls" <(echo 'issue create --repo o/t --title A title --label bug --body-file -')
  done
  check "template-issue: adds the revision" grep -q 'template revision `abc1234`' "$p/bin/body"
  rm "$p/bin/calls"
  issue comment 7 "$p/ok" || true
  check "template-issue: comments on the template" diff "$p/bin/calls" <(echo 'issue comment 7 --repo o/t --body-file -')
  rm "$p/bin/calls"

  echo 'Seen in rocket.' >"$p/name"
  echo 'See acme/rocket-app#3.' >"$p/repo"
  echo 'Fails in /home/someone/x.' >"$p/home"
  : >"$p/empty"
  for f in name repo home empty missing; do
    check "template-issue: create refuses a body: $f" refused create bug T "$p/$f"
    check "template-issue: comment refuses a body: $f" refused comment 7 "$p/$f"
  done
  check "template-issue: refuses the project in the title" refused create bug 'Rocket fails' "$p/ok"
  check "template-issue: refuses an unknown kind" refused create task T "$p/ok"
  check "template-issue: refuses a bad number" refused comment x "$p/ok"
  fixture /some/checkout Rocket
  check "template-issue: refuses a template that is not on GitHub" refused create bug T "$p/ok"
  fixture gh:o/template-agents agents
  echo 'template-agents ships a wrong rule.' >"$p/own"
  check "template-issue: the template's own name is fine" issue create bug T "$p/own"
  rm -rf "$p"
}

# Every relative Markdown link in the docs and rules points at a file.
check_links() {
  local file target path
  while IFS= read -r file; do
    while IFS= read -r target; do
      path=${target%%#*}
      [[ -z $path ]] && continue
      if [[ -e "$(dirname "$file")/$path" ]]; then
        pass "link: $file -> $path"
      else
        fail "link: $file -> $path"
      fi
    # Inline code spans hold examples, and `nnnn`/`<...>` mark template placeholders.
    done < <(sed -E 's/`[^`]*`//g' "$file" | grep -oE '\]\([^)]+\)' | sed -E 's/^\]\((.*)\)$/\1/' |
      grep -vE '^(https?:|mailto:|#)' | grep -vE '<|nnnn' || true)
  done < <(find ${1:+"$1"} .claude/rules -name '*.md')
}
