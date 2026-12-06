#!/bin/sh
# Run from any directory. Only --update-tools changes anything outside the report.
set -u

usage() {
  printf '%s\n' 'Usage: scripts/preflight.sh [--update-tools]' \
    'Check Git, build tooling, and local fixtures. Upstream status uses the last fetch.' \
    'With --update-tools, upgrade installed Pi and Claude Code using their installation methods.'
}
case ${1-} in
  '') [ "$#" -eq 0 ] || { usage >&2; exit 2; }; update=no ;;
  --update-tools) [ "$#" -eq 1 ] || { usage >&2; exit 2; }; update=yes ;;
  -h|--help) usage; exit 0 ;;
  *) usage >&2; exit 2 ;;
esac

cd "$(dirname "$0")/.." || exit 1
result=0
warn() { printf 'Warning: %s\n' "$*" >&2; }
fail() { warn "$@"; result=1; }

printf '\n== Git ==\n'
# Do not refresh the Git index on disk or change branches.
git --no-optional-locks status --short --branch || exit 1
if git rev-parse --verify --quiet '@{upstream}' >/dev/null; then
  counts=$(git rev-list --left-right --count 'HEAD...@{upstream}') || exit 1
  printf 'Ahead / behind upstream (last fetch): %s\n' "$counts"
else
  printf 'No upstream configured for this branch.\n'
fi

printf '\n== Build tools ==\n'
for tool in node npm; do
  if command -v "$tool" >/dev/null 2>&1; then
    printf '%s: ' "$tool"
    "$tool" --version || fail "$tool is not working."
  else
    fail "$tool not found on PATH."
  fi
done
if [ ! -x node_modules/.bin/vite ]; then
  warn 'Web dependencies not installed. Run npm ci before building or testing.'
fi
if [ "$(uname -s)" = Darwin ]; then
  if [ -z "${DEVELOPER_DIR-}" ] && ! xcodebuild -version >/dev/null 2>&1 \
      && [ -x /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
    printf 'Using %s for this check only; set DEVELOPER_DIR for iOS commands.\n' "$DEVELOPER_DIR"
  fi
  xcodebuild -version 2>/dev/null || fail 'Full Xcode is required for iOS. Check xcode-select or DEVELOPER_DIR.'
  command -v xcodegen >/dev/null 2>&1 || warn 'XcodeGen is only needed when regenerating the Xcode project.'
else
  printf 'iOS build checks require macOS.\n'
fi

printf '\n== Optional Swift/web parity fixtures ==\n'
missing=no
for fixture in samples/hannover-2026.lef samples/dkm-2026.lxf samples/world-champs-2026-beijing.wa.json; do
  if [ ! -r "$fixture" ]; then warn "Missing $fixture"; missing=yes; fi
done
if [ "$missing" = no ]; then printf 'All three local fixtures found.\n'; fi

update_pi() {
  if [ -n "$npm_root" ] && [ "$pi_bin" -ef "$npm_root/@earendil-works/pi-coding-agent/dist/bundle/cli.js" ]; then
    npm install --global --ignore-scripts @earendil-works/pi-coding-agent@latest
  elif [ -n "$npm_root" ] && [ "$pi_bin" -ef "$npm_root/@mariozechner/pi-coding-agent/dist/cli.js" ]; then
    npm install --global --ignore-scripts @mariozechner/pi-coding-agent@latest
  else
    pi update
  fi
}

update_claude() {
  if command -v brew >/dev/null 2>&1 && caskroom=$(brew --caskroom claude-code 2>/dev/null); then
    for binary in "$caskroom"/*/claude; do
      if [ "$claude_bin" -ef "$binary" ]; then brew upgrade --cask claude-code; return; fi
    done
  fi
  if [ -n "$npm_root" ] && [ "$claude_bin" -ef "$npm_root/@anthropic-ai/claude-code/cli.js" ]; then
    npm install --global @anthropic-ai/claude-code@latest
  else
    claude update
  fi
}

printf '\n== Coding agents ==\n'
pi_bin=$(command -v pi || :)
claude_bin=$(command -v claude || :)
if [ "$update" = yes ]; then
  npm_root=$(npm root --global 2>/dev/null) || npm_root=
  if [ -n "$pi_bin" ]; then update_pi || fail 'Pi update failed.'; else fail 'Pi is not installed; skipping update.'; fi
  if [ -n "$claude_bin" ]; then update_claude || fail 'Claude Code update failed.'; else fail 'Claude Code is not installed; skipping update.'; fi
else
  printf 'Check only. Use --update-tools from a standalone terminal to upgrade.\n'
fi
if [ -n "$pi_bin" ]; then printf 'Pi: '; pi --version || fail 'Cannot read Pi version.'; else warn 'Pi not found on PATH.'; fi
if [ -n "$claude_bin" ]; then printf 'Claude Code: '; claude --version || fail 'Cannot read Claude Code version.'; else warn 'Claude Code not found on PATH.'; fi

exit "$result"
