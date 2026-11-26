#!/usr/bin/env bash
set -euo pipefail
checker=$(cd "$(dirname "$0")" && pwd)/check-guide-references.sh
work=$(mktemp -d "${TMPDIR:-/tmp}/sitecmd-guide-references.XXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/tree/scripts" "$work/tree/.github/deep"
cd "$work/tree"
git init -q
touch scripts/run.sh .github/deep/ci.yml
cat >'Other Guide.md' <<'EOF'
# How it works
## Do **one** thing!
## Do one thing!
## Read [the docs](https://example.com/docs) first
Setext heading
--------------
<a name="custom"></a>
```markdown
## Example heading
```
EOF
guide() {
  printf "# Guide\n\n%s\n\n## Guide triggers\n\n- \`%s\`\n" "$1" "${2:-scripts/*.sh}" >AGENTS.md
}

failures=0
run_case() {
  local name=$1 expected=$2 diagnostic=${3:-} status=0 output
  output=$(bash "$checker" 2>&1) || status=$?
  if [ "$status" -eq "$expected" ] && [[ "$output" == *"$diagnostic"* ]]; then
    printf 'ok: %s\n' "$name"
  else
    printf 'FAIL: %s (expected exit %s, got %s)\n%s\n' "$name" "$expected" "$status" "$output" >&2
    failures=$((failures + 1))
  fi
}

guide "See \`scripts/run.sh\`, \`/scripts/run.sh\`, \`/health\`, and \`/v1/sites\`." '/.github/**/*.yml'
run_case 'real paths and a recursive glob pass, and URL routes are skipped' 0
guide "See \`scripts/missing.sh\`."
run_case 'a dead relative path fails' 1 'scripts/missing.sh'
guide "See \`missing.md\`."
run_case 'a dead filename without a slash fails' 1 'missing.md'
guide "See \`/scripts/missing.sh\`."
run_case 'a dead repository-root path fails' 1 '/scripts/missing.sh'
guide "See \`scripts/*.yml\`."
run_case 'a dead reference glob fails' 1 'scripts/*.yml'
guide 'See [missing](missing-page), [external](https://example.com/elsewhere#heading).'
run_case 'a dead local Markdown link fails' 1 'missing-page'
guide 'See [missing](/missing-page).'
run_case 'a root Markdown link is checked even when its first segment is missing' 1 '/missing-page'
guide 'See [wrong](Other%20Guide.md#absent).'
run_case 'a dead anchor fails' 1 'Other%20Guide.md#absent'
guide 'See [example](Other%20Guide.md#example-heading).'
run_case 'a heading inside a code fence is not an anchor' 1 'example-heading'
guide 'See [first](<Other Guide.md#do-one-thing>), [second](Other%20Guide.md#do-one-thing-1), [setext](Other%20Guide.md#setext-heading), [custom](Other%20Guide.md#custom), [self](#guide-triggers), and [external](https://example.com/elsewhere#heading).'
run_case 'valid local anchors and external links pass' 0
guide 'See [linked heading](Other%20Guide.md#read-the-docs-first).'
run_case 'an in-heading link contributes its label to the anchor' 0
guide 'See [the run script][run-ref].

[run-ref]: scripts/missing.sh'
run_case 'a dead reference-style link fails' 1 'scripts/missing.sh'
guide 'No references.' 'scripts/no-*.sh'
run_case 'a trigger glob matching nothing fails' 1 'scripts/no-*.sh'
mkdir scripts/only-dir
guide 'No references.' 'scripts/only-*'
run_case 'a directory alone does not satisfy a trigger glob' 1 'scripts/only-*'
cat >AGENTS.md <<'EOF'
# Guide

```markdown
## Guide triggers
- `scripts/*.sh`
```
EOF
run_case 'the guide needs a real trigger section' 1 'Guide triggers'
guide 'No references.'
cat >.github/AGENTS.md <<'EOF'
# Workflows

See `deep/ci.yml`, `../scripts/run.sh` and [the root guide](/AGENTS.md#guide).

## Guide triggers

- `deep/*.yml`
EOF
run_case 'guide references and trigger globs resolve from the dot folder' 0
printf "\nSee \`deep/missing.yml\`.\n" >>.github/AGENTS.md
run_case 'references in dot folders are checked' 1 '.github/AGENTS.md'
[ "$failures" -eq 0 ]
