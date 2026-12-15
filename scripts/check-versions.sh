#!/usr/bin/env bash
# Fails when a tool whose version Dependabot doesn't manage has more than one distinct version in this repo's
# workflows and actions, or when its pattern finds none (a renamed variable would otherwise be skipped silently).
# Names the files and versions. Runs from anywhere, no arguments: scripts/check-versions.sh
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

# One line per tool: name, the number of the regex group that holds the version, and an extended regex matched
# against a whole line.
# Comments don't match: the patterns start at the line's indentation.
patterns=(
  'trivy|2|^[[:space:]]*(TRIVY_VERSION|version):[[:space:]]*(v[0-9][^[:space:]]*)[[:space:]]*$'
  'gitleaks|1|^[[:space:]]*GITLEAKS_VERSION:[[:space:]]*([^[:space:]]+)[[:space:]]*$'
  'semgrep|1|^[[:space:]]*SEMGREP_IMAGE:[[:space:]]*semgrep/semgrep:([^[:space:]]+)[[:space:]]*$'
  'actionlint|1|^[[:space:]]*ACTIONLINT_IMAGE:[[:space:]]*rhysd/actionlint:([^[:space:]]+)[[:space:]]*$'
  'zizmor|1|^[[:space:]]*ZIZMOR_IMAGE:[[:space:]]*ghcr.io/zizmorcore/zizmor:([^[:space:]]+)[[:space:]]*$'
  'bruh|1|^[[:space:]]*BRUH_VERSION:[[:space:]]*([^[:space:]]+)[[:space:]]*$'
  'diff-cover|1|^[[:space:]]*DIFF_COVER_VERSION:[[:space:]]*([^[:space:]]+)[[:space:]]*$'
)

files=()
while IFS= read -r f; do files+=("$f"); done < <(find .github -type f \( -name '*.yml' -o -name '*.yaml' \) | sort)

status=0
for entry in "${patterns[@]}"; do
  IFS='|' read -r tool group regex <<< "$entry"
  found=()
  for f in "${files[@]}"; do
    while IFS= read -r v; do
      found+=("$v $f")
    done < <(sed -nE "s#$regex#\\$group#p" "$f")
  done
  if [ "${#found[@]}" -eq 0 ]; then
    echo "::error::$tool: no version found, its pattern in scripts/check-versions.sh matches nothing"
    status=1
    continue
  fi
  distinct=$(printf '%s\n' "${found[@]}" | cut -d' ' -f1 | sort -u | wc -l | tr -d ' ')
  if [ "$distinct" -gt 1 ]; then
    echo "::error::$tool: $distinct different versions"
    printf '  %s\n' "${found[@]}"
    status=1
  else
    echo "ok: $tool ${found[0]%% *} (${#found[@]} place(s))"
  fi
done
exit "$status"
