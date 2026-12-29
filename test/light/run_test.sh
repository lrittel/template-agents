#!/usr/bin/env bash
# The light workflow (planning_docs: false): open issues only, no planning docs.
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

check_layout
check_light
check_rendered
check_frontmatter
check_shared_rules
check_scripts
check_ticket_graph
check_settings
check_template_changes
check_template_issue
check_links

check "docs_dir is not recorded" bash -c '! grep -q docs_dir .copier-answers.agents.yml'
check "starter CLAUDE.md written" grep -qx '# light' CLAUDE.md

finish
