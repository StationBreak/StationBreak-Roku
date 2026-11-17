#!/usr/bin/env bash
# Claude Code Stop hook. Runs the repo's lint (bsc + bslint). Read-only: the lint
# script does not copy to staging or create a package. Skips when this stop was
# already continued by a hook, so a failure cannot loop.
set -u

input=$(cat)
active=$(printf '%s' "$input" | node -e 'let s="";process.stdin.on("data",d=>s+=d);process.stdin.on("end",()=>{try{const j=JSON.parse(s);process.stdout.write(j.stop_hook_active?"1":"0")}catch(e){process.stdout.write("0")}})')
if [ "$active" = "1" ]; then
  exit 0
fi

root=$(cd "$(dirname "$0")/../.." && pwd)
cd "$root" || exit 0

if [ ! -x node_modules/.bin/bsc ]; then
  echo "node_modules is missing; run npm ci. Lint was skipped." >&2
  exit 0
fi

if ! npm run lint; then
  echo "npm run lint failed. Fix the BrighterScript errors before stopping." >&2
  exit 2
fi

exit 0
