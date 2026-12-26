#!/usr/bin/env bash
# template-agents applied on top of a freshly generated template-python project.
# The point of this case: nothing template-python owns is overwritten, and the
# shared files carry both templates' content.
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

docs=docs/project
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

# Both templates keep their own answers file, so each can be updated alone.
check "template-python answers kept" grep -q 'template-python' .copier-answers.yml
check "template-agents answers separate" grep -q 'github_repo' .copier-answers.agents.yml
check "template-python answers untouched by us" bash -c '! grep -q github_repo .copier-answers.yml'

# Files template-python owns are untouched.
check "CLAUDE.md is template-python's" grep -q '^`src`-layout Python project' CLAUDE.md
check "CLAUDE.md is not the starter" bash -c '! grep -q "Starter file from template-agents" CLAUDE.md'
check "Justfile is template-python's" grep -q '^run-tests' Justfile

# Shared files carry both.
check "settings: template-python hook kept" jq -e '.hooks.PostToolUse[0].hooks[0].command | test("format-on-edit")' .claude/settings.json
check "settings: template-python allow kept" jq -e '.permissions.allow | index("Bash(just run-tests)")' .claude/settings.json
check "settings: shared rule appears once" jq -e '[.permissions.allow[] | select(. == "Bash(just run-tests)")] | length == 1' .claude/settings.json
check ".gitignore: template-python content kept" grep -qx '__pycache__/' .gitignore
check ".gitignore: hooks dir not ignored" bash -c '! git check-ignore -q .claude/hooks/format-on-edit.sh'
check "docs inside mkdocs docs_dir" test -f docs/index.md

finish
