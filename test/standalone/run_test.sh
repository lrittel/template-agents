#!/usr/bin/env bash
# template-agents applied to an empty directory, with all defaults.
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

docs=docs/project
check_layout "$docs"
check_rendered "$docs"
check_frontmatter
check_shared_rules
check_scripts
check_ticket_graph
check_wrapper
check_settings
check_prune
check_move_doc "$docs"
check_template_changes
check_template_issue
check_links "$docs"
check_intents "$docs"

check "git repository initialised" git rev-parse --is-inside-work-tree
check "trunk is main" test "$(git symbolic-ref --short HEAD)" = main
check "no worktrunk config by default" test ! -e .config/wt.toml
check "signing disabled by default" jq -e '.env.GIT_CONFIG_VALUE_0 == "false"' .claude/settings.json
check "check command allowed" jq -e '.permissions.allow | index("Bash(just check)")' .claude/settings.json
check "no CLAUDE.md unless asked" test ! -e CLAUDE.md
check "no update command unless passed" bash -c '! grep -q update_command .copier-answers.agents.yml'
check "update skill runs copier" grep -qF '`copier update --trust --defaults' .claude/skills/update-template/SKILL.md
check "no top-level scripts dir" test ! -e scripts

finish
