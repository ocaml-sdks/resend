#!/bin/sh
# Regenerate api/ (Resend's API, library resend_api) and webhooks/event.ml
# and event.mli (the variant of the webhooks' events) from
# gen/spec/resend.yaml, then format them. The output is committed, so that
# building the packages needs neither the specification nor the
# generator. gen/update-spec.sh fetches a new specification.
set -eu
cd "$(dirname "$0")/.."
dune build ./gen/src/resend_gen.exe
rm -rf _api.new _webhooks.new
trap 'rm -rf _api.new _webhooks.new' EXIT INT TERM
./_build/default/gen/src/resend_gen.exe gen/spec/resend.yaml _api.new _webhooks.new
JOBS=$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)
find _api.new _webhooks.new \( -name '*.ml' -o -name '*.mli' \) -print0 | xargs -0 -P "$JOBS" -n 20 ocamlformat --enable-outside-detected-project -i
rm -rf api
mv _api.new api
mkdir -p webhooks
mv _webhooks.new/event.ml _webhooks.new/event.mli webhooks/
