# MoonBit Agent Skill

This directory intentionally does **not** vendor a copy of the MoonBit
agent skill. The upstream, maintained skill lives at
[moonbitlang/skills — `skills/moonbit-agent-guide`](https://github.com/moonbitlang/skills/tree/main/skills/moonbit-agent-guide).

A vendored snapshot here drifted out of date, so it was removed; install
from upstream instead:

```sh
git clone https://github.com/moonbitlang/skills
# then expose the skills you want to your agent, e.g.:
mkdir -p ~/.claude/skills
ln -s "$PWD/skills/moonbit-agent-guide" ~/.claude/skills/moonbit-agent-guide
```

For VS Code Copilot, copy or symlink `skills/moonbit-agent-guide` into
`.github/skills/` and enable `chat.useAgentSkills`. See the
[skills repository](https://github.com/moonbitlang/skills) for agent-specific
instructions. The related `moonbit-spec-test-development` and
`moonbit-refactoring` skills are also useful for this codebase.
