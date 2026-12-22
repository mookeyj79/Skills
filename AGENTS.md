# Skills

My own skills for coding agents. Three things install from this repo's `main`, so a merge reaches all of them:

- **Agent-Sandbox** (`mookeyj79/Agent-Sandbox`): its wrappers run `sbx skills add mookeyj79/Skills` for every sandbox.
- **Claude Code on the host**: the repo is a plugin marketplace (`.claude-plugin/`) holding one plugin, `mookey`.
- **Other agents on the host**: the `skills` CLI (`npx skills add`).

## Working here

- Skills live in `skills/<name>/SKILL.md`, with their scripts beside them. A skill that tidies one kind of repo artifact is named `clean-<thing>`.
- A skill runs both in a sandbox and on the host. It refers to its scripts as "this skill's folder", never by an installed path.
- The plugin has no `version` on purpose: Claude Code then treats every commit as an update.
- Sandboxes keep a skill that is deleted or renamed here until `sbx skills rm <name>` is run on the host. Say so in the PR.
- Adding, renaming or removing a skill also updates the table in `README.md`.
- Run `tests/check.sh` before committing. The repo is public: no private hosts, paths or project names in a skill.
