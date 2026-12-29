# Where template-python comes from for the layering test. Point it at a local
# checkout to test unpublished changes: TEMPLATE_PYTHON=../template-python just run-tests
template_python := env("TEMPLATE_PYTHON", "gh:lrittel/template-python")

_list:
    just --list

# Runs every check.
[group("test")]
check: run-tests

# Removes the generated test projects. Inside the Claude Code sandbox the
# generated .claude/ paths are read-only, so run this outside it.
[group("test")]
clean-test-projects:
    find test -mindepth 2 -maxdepth 2 -name files -type d -exec rm -rf {} +

[group("test")]
[positional-arguments]
_create-test-project name *EXTRA_ARGS:
    mkdir -p "test/{{ name }}/files"
    shift && copier copy . "test/{{ name }}/files" --trust --defaults "$@"

[group("test")]
create-test-projects: clean-test-projects
    # template-agents alone, all defaults.
    just _create-test-project standalone \
        --data project_name=standalone \
        --data github_repo=example/standalone

    # template-agents layered on a template-python project. template-python's
    # tasks (uv, pre-commit) are skipped: only its files matter here. Its
    # committed `main` is used, so a dirty local checkout doesn't leak in.
    mkdir -p test/on-template-python/files
    copier copy "{{ template_python }}" test/on-template-python/files \
        --trust --defaults --skip-tasks --vcs-ref main \
        --data project_name=on-template-python
    just _create-test-project on-template-python \
        --data project_name=on-template-python \
        --data github_repo=example/on-template-python \
        --data check_command="just run-tests"

    # Every non-default option.
    just _create-test-project options \
        --data project_name=options \
        --data github_repo=example/options \
        --data trunk_branch=develop \
        --data docs_dir=handbook \
        --data 'check_command=make check ARGS="-q"' \
        --data generate_claude_md=true \
        --data use_worktrunk=true \
        --data 'update_command=compose update' \
        --data disable_commit_signing=false

    # The light workflow: no planning docs.
    just _create-test-project light \
        --data project_name=light \
        --data github_repo=example/light \
        --data generate_claude_md=true \
        --data planning_docs=false

    # The project template only: the test adds template-agents itself, from an
    # older revision, and then updates it.
    mkdir -p test/update/files
    copier copy "{{ template_python }}" test/update/files \
        --trust --defaults --skip-tasks --vcs-ref main \
        --data project_name=update

# Checks the template's own shell scripts. The rendered ones are checked by the tests.
[group("test")]
lint:
    shellcheck -x run-copier.sh test/lib.sh test/*/run_test.sh

[group("test")]
_run-test name:
    cd "test/{{ name }}/files" && "../run_test.sh"

# Generates every test project and runs its checks.
[group("test")]
run-tests: lint create-test-projects
    #!/usr/bin/env bash
    set -euo pipefail
    status=0
    for d in test/*/; do
        name=$(basename "$d")
        echo "=== $name"
        just _run-test "$name" || status=1
    done
    exit "$status"
