#!/usr/bin/env bash
# Installs the agent workflow into files that other templates own, by merging
# instead of overwriting. Copier runs it after every copy and update of
# template-agents. Run it again by hand after the project template (e.g.
# template-python) has rewritten .claude/settings.json or .gitignore.
#
# - .claude/settings.json: deep-merged with .claude/agents-workflow/claude-settings.json
#   (see merge-settings.jq). Rules the workflow no longer ships are not removed.
# - .gitignore: a marked block with .claude/agents-workflow/gitignore, replaced in place.
#
# Idempotent: a second run changes nothing.
set -euo pipefail

here=.claude/agents-workflow
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

command -v jq >/dev/null 2>&1 || {
  echo "install.sh: jq is required" >&2
  exit 1
}

# --- .claude/settings.json ---------------------------------------------------
settings=.claude/settings.json
mkdir -p .claude
if [[ -s $settings ]]; then
  merged=$(jq --slurpfile fragment "$here/claude-settings.json" -f "$here/merge-settings.jq" "$settings")
else
  merged=$(jq . "$here/claude-settings.json")
fi
printf '%s\n' "$merged" >"$settings.tmp"
mv "$settings.tmp" "$settings"

# --- .gitignore ----------------------------------------------------------------
begin='# >>> agents-workflow (managed by .claude/agents-workflow/install.sh) >>>'
end='# <<< agents-workflow <<<'
touch .gitignore
{
  awk -v e="$end" 'index($0, "# >>> agents-workflow ") == 1 {skip = 1} !skip {print} $0 == e {skip = 0}' .gitignore |
    sed -e :a -e '/^\n*$/{$d;N;ba' -e '}'
  printf '\n%s\n' "$begin"
  cat "$here/gitignore"
  printf '%s\n' "$end"
} >.gitignore.tmp
mv .gitignore.tmp .gitignore
