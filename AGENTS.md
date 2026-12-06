## Before starting work

Run `./scripts/preflight.sh` to check Git status, build tools, and local fixtures. Preserve existing worktree changes. Upstream counts are based on the last fetch; run `git fetch` separately if you need fresh counts.

To update Pi and Claude Code too, run `./scripts/preflight.sh --update-tools` from a standalone terminal before starting an agent session. The default preflight does not install or update anything.

## Agent skills

### Issue tracker

Issues are tracked in GitHub Issues (`AlexKulibaba/swimresults`) via the `gh` CLI. Every issue's title and short description are human-written: ask for them and use them verbatim, never draft or edit them. See `docs/agents/issue-tracker.md`.

### Triage labels

Default vocabulary: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: `GLOSSARY.md` + `docs/adr/` at the repo root. See `docs/agents/domain.md`.
