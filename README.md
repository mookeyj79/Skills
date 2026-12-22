# Skills

Skills for Claude Code, OpenCode and other coding agents: land a change in one go, and keep git, files and docs tidy.

| Skill | What it does |
|---|---|
| [`land`](skills/land/SKILL.md) | Commits the current work, opens a PR, waits for CI on that commit, then squash-merges and updates your local default branch. Stops if a check fails. |
| [`clean-git`](skills/clean-git/SKILL.md) | Merges open PRs that are ready, then removes dead worktrees and branches. Keeps and reports anything with work found nowhere else. |
| [`clean-repo`](skills/clean-repo/SKILL.md) | Deletes leftover junk files, untracks junk that was committed, and tightens `.gitignore`. |
| [`clean-docs`](skills/clean-docs/SKILL.md) | Takes AI leftovers out of the docs people read, and moves decisions worth keeping to the agent docs. |
| [`convert-claude-to-agent`](skills/convert-claude-to-agent/SKILL.md) | Moves `CLAUDE.md` rules into `AGENTS.md`, so every agent reads the same file. |
| [`create-human-guide`](skills/create-human-guide/SKILL.md) | Turns the open `ready-for-human` issues into one step-by-step guide. |
| [`update-readme`](skills/update-readme/SKILL.md) | Writes or refreshes a project's README, with every command and claim checked. |

## Install

### Claude Code

```bash
claude plugin marketplace add mookeyj79/Skills
claude plugin install mookey@mookeyj79
```

The skills are then `/mookey:land`, `/mookey:clean-git` and so on. To get updates automatically, run `/plugin`, open **Marketplaces**, choose `mookeyj79` and turn on auto-update.

### OpenCode and other agents

```bash
npx skills@latest add mookeyj79/Skills --global --agent opencode --skill '*' --yes
```

### Docker Sandboxes

[Agent-Sandbox](https://github.com/mookeyj79/Agent-Sandbox) is a wrapper that runs coding agents in Docker Sandboxes. To add the skills to your own sandboxes:

```bash
sbx skills add mookeyj79/Skills
```

## Working on the skills

`tests/check.sh` runs ShellCheck, the frontmatter check and the bats tests, as CI does. To lint before each commit, run `git config core.hooksPath .githooks`.
