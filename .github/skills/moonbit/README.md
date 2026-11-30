# MoonBit Agent Skill

An [Agent Skill](https://agentskills.io/home) that teaches AI coding agents the
MoonBit programming language and its toolchain.

## Integrate the skill into your agent

### Codex CLI

```shell
mkdir -p ~/.codex/skills/
git clone https://github.com/moonbitlang/moonbit-agent-guide ~/.codex/skills/moonbit
```

Documentation: https://developers.openai.com/codex/skills

### Claude Code

```shell
mkdir -p ~/.claude/skills/
git clone https://github.com/moonbitlang/moonbit-agent-guide ~/.claude/skills/moonbit
```

Documentation: https://code.claude.com/docs/en/skills

### GitHub Copilot for VS Code

```shell
mkdir -p ./.github/skills/
git clone https://github.com/moonbitlang/moonbit-agent-guide ./.github/skills/moonbit
```

Enable the `chat.useAgentSkills` setting. See
[Use Agent Skills in VS Code](https://code.visualstudio.com/docs/copilot/customization/agent-skills).

### Cursor & Cursor CLI

Documentation: https://cursor.com/cn/docs/context/skills

### Gemini CLI

Documentation: https://github.com/google-gemini/gemini-cli
