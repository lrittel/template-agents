#!/usr/bin/env bash
# Every non-default option: worktrunk on, signing left alone, a starter
# CLAUDE.md, a one-level docs dir, another trunk name, and a check command that
# needs JSON escaping.
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

docs=handbook
check_layout "$docs"
check_rendered "$docs"
check_frontmatter
check_shared_rules
check_scripts
check_settings
check_move_doc "$docs"
check_template_changes
check_template_issue
check_links "$docs"
check_intents "$docs"

check "trunk is develop" test "$(git symbolic-ref --short HEAD)" = develop
check "skills use the trunk" grep -q 'pr-base <number> develop' .claude/skills/restack-stack/SKILL.md
check "skills update the trunk" grep -q 'git pull --ff-only origin develop' .claude/skills/orchestrate/SKILL.md
check "settings: trunk pull allowed" jq -e '.permissions.allow | index("Bash(git pull --ff-only origin develop)")' .claude/settings.json
check "restack moves the stack off a merged branch" grep -qF 'git rebase --update-refs --onto develop <merged-branch> <top-branch>' .claude/skills/restack-stack/SKILL.md
check "worktrunk config exists" test -f .config/wt.toml
check "worktrunk keeps its own template var" grep -qF '{{ repo_path }}/../develop' .config/wt.toml
check "worktrunk runs the check" grep -qF 'check = "make check ARGS=\"-q\""' .config/wt.toml
check "signing left alone" jq -e 'has("env") | not' .claude/settings.json
check "quoted check command allowed" jq -e '.permissions.allow | index("Bash(make check ARGS=\"-q\")")' .claude/settings.json
check "starter CLAUDE.md written" grep -qx '# options' CLAUDE.md
check "starter CLAUDE.md names the check" grep -qF '`make check ARGS="-q"` runs every check' CLAUDE.md
check "starter CLAUDE.md points at the rules" grep -qF '.claude/rules/agent-workflow.md' CLAUDE.md
check "agents run the check" grep -qF 'Run `make check ARGS="-q"` before every commit' .claude/agents/junior-implementer.md

finish
