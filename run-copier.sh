#!/usr/bin/env bash
set -euo pipefail

SCRIPT_NAME="$(basename "$0")"
# This template's own answers file. Copier's default, .copier-answers.yml,
# belongs to the project template underneath, such as template-python.
ANSWERS_FILE=.copier-answers.agents.yml

usage() {
    cat <<EOF
Usage: $SCRIPT_NAME <template> <subcommand> [args...]

Wrapper around copier. 'copy' gets the template as its first positional
argument. The other subcommands read the template from the project's answers
file, so they get '--answers-file $ANSWERS_FILE' instead, unless
you pass that option yourself.

Arguments:
  template      Path or URL to the copier template (required)

Subcommands:
  copy          Copy the template to a destination directory
  update        Update a project to a newer revision of its template
  recopy        Generate a project again, dropping its own changes
  check-update  Check whether a project's template has a newer revision

Options:
  -h, --help    Show this help message and exit

All arguments after the subcommand are passed through verbatim to copier.

Examples:
  $SCRIPT_NAME ./my-template copy ./my-project
  $SCRIPT_NAME ./my-template copy ./my-project --data author=Jane
  $SCRIPT_NAME gh:org/template update --trust --defaults
  $SCRIPT_NAME gh:org/template recopy --trust --overwrite ./my-project
EOF
}

if [[ $# -eq 0 ]] || [[ "${1:-}" == "-h" ]] || [[ "${1:-}" == "--help" ]]; then
    usage
    exit 0
fi

TEMPLATE="$1"
shift

if [[ $# -eq 0 ]]; then
    echo "$SCRIPT_NAME: subcommand required" >&2
    echo "Run '$SCRIPT_NAME --help' for usage." >&2
    exit 1
fi

SUBCOMMAND="$1"
shift

case "$SUBCOMMAND" in
    copy)
        exec copier copy "$TEMPLATE" "$@"
        ;;
    update | recopy | check-update)
        for arg in "$@"; do
            case "$arg" in
                -a* | --answers-file | --answers-file=*)
                    exec copier "$SUBCOMMAND" "$@"
                    ;;
            esac
        done
        exec copier "$SUBCOMMAND" --answers-file "$ANSWERS_FILE" "$@"
        ;;
    -h | --help)
        usage
        exit 0
        ;;
    *)
        echo "$SCRIPT_NAME: unknown subcommand '$SUBCOMMAND'" >&2
        echo "Valid subcommands: copy, update, recopy, check-update" >&2
        exit 1
        ;;
esac
