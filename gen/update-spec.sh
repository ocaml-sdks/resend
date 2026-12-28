#!/bin/sh
# gen/update-spec.sh [COMMIT]: fetch Resend's OpenAPI specification,
# resend.yaml in the repository resend/resend-openapi, at COMMIT (by
# default the head of its default branch), into gen/spec/resend.yaml,
# regenerate the bindings (gen/gen-api.sh), print what changed in their
# interfaces (openapi-gen-diff, from openapi-gen: modules, values and
# types removed or added), and record the commit, the file's SHA-256 and
# the day in gen/spec/VERSION. Review the changes with git diff, then
# commit gen/spec, api/ and webhooks/ together.
set -eu
cd "$(dirname "$0")/.."
REPO=resend/resend-openapi
COMMIT=${1:-}
if [ -z "$COMMIT" ]; then
  COMMIT=$(curl -sfS -H 'Accept: application/vnd.github.sha' \
    "https://api.github.com/repos/$REPO/commits/HEAD")
fi
case "$COMMIT" in
  *[!0-9a-f]* | "") echo "not a commit: $COMMIT" >&2; exit 1 ;;
esac
TMP=$(mktemp)
OLD=$(mktemp -d)
trap 'rm -rf "$TMP" "$OLD"' EXIT INT TERM
curl -sfS "https://raw.githubusercontent.com/$REPO/$COMMIT/resend.yaml" -o "$TMP"
grep -q '^openapi:' "$TMP" || { echo "resend.yaml: not an OpenAPI specification" >&2; exit 1; }
cp -r api "$OLD"
mv "$TMP" gen/spec/resend.yaml
SHA=$(sha256sum gen/spec/resend.yaml 2>/dev/null || shasum -a 256 gen/spec/resend.yaml)
echo "$REPO $COMMIT ${SHA%% *} $(date -u +%Y-%m-%d)" > gen/spec/VERSION
gen/gen-api.sh
# openapi-gen-diff: from a checkout linked as openapi-gen (see README.md),
# or else installed.
if [ -d openapi-gen/gen/diff ]; then
  dune build ./openapi-gen/gen/diff/openapi_gen_diff.exe
  DIFF=./_build/default/openapi-gen/gen/diff/openapi_gen_diff.exe
else
  DIFF=openapi-gen-diff
fi
"$DIFF" -name API "$OLD/api" api
