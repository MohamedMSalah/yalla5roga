# AI agent configuration

Open the repository root in your agent. The [root AGENTS.md](../../AGENTS.md) owns project-wide instructions and points to the [engineering standards](../engineering/README.md) and [business rules](../business/README.md). Read linked references for the task before making changes. If you start in a subdirectory, make sure the agent's workspace includes the root.

## Discovery

| Agent | Repository entry | How to inspect |
| --- | --- | --- |
| OpenAI Codex | Root `AGENTS.md` discovered natively | Start a new session at the root and ask which project instructions it loaded. [Codex documentation](https://learn.chatgpt.com/docs/agent-configuration/agents-md) |
| Claude Code | `CLAUDE.md` imports `@AGENTS.md`. Newer releases can also load the root directly | Use `/memory` to check the loaded sources. [Claude Code documentation](https://code.claude.com/docs/en/memory) |
| Cursor | Root `AGENTS.md` and the always-applied `.cursor/rules/global.mdc` file reference | Check Settings → Rules and the context attached to a new Agent chat. [Cursor rules documentation](https://cursor.com/docs/rules) |
| GitHub Copilot | `.github/copilot-instructions.md` contains a generated copy of the root entry with links relative to `.github/`. Some surfaces also recognize root `AGENTS.md` | Enable custom instructions where required and check the answer references or agent context. [GitHub Copilot support matrix](https://docs.github.com/en/copilot/reference/custom-instructions-support) |
| Google Antigravity | Root `AGENTS.md` discovered as a workspace rule. Antigravity also sees the Gemini adapter as a rule | Check Customizations → Rules. Open the root directly if the Gemini import is shown as text. [Antigravity rules](https://antigravity.google/docs/rules/) |
| Gemini CLI | Root `GEMINI.md` imports `@./AGENTS.md` | Use `/memory show` or `/memory reload`. [Gemini CLI documentation](https://geminicli.com/docs/cli/gemini-md/) |
| Other agents | Configure native `AGENTS.md` discovery, an import, or a deterministic adapter from the root | Verify the actual instructions in a fresh project session. |

These checks concern project-level agent features. Client settings, enterprise policy and feature support can affect discovery. Inline completion and closed review surfaces may lack tools to open detailed references.

## Skills and local integrations

[Shared project skills](../../.agents/skills/README.md) use the Agent Skills format. Codex, Antigravity, Gemini CLI, recent Copilot CLI, and compatible Cursor versions can discover the shared directory. Claude Code discovers generated entry points in its native project directory. An entry point directs Claude to the canonical skill. Client versions with different discovery conventions can open the canonical skill directly. [Codex skills](https://developers.openai.com/codex/skills/) · [Antigravity skills](https://antigravity.google/docs/skills/) · [Gemini skills](https://geminicli.com/docs/cli/skills/) · [Copilot CLI skills](https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/add-skills) · [Cursor skills](https://prod.cursor.com/changelog/2-4) · [Claude Code skills](https://code.claude.com/docs/en/skills)

Existing local Flutter skills use the `flutter/agent-plugins` package. Impeccable remains local in its agent-specific install locations, including its UI hooks and subagents. The backend's Spec Kit Cursor skills and `backend/.specify/` workflow remain a local toolchain. Install those packages separately if a task requires them, after verifying their sources, version and hooks. Their templates and process cannot override current owner-approved policy.

Keep authenticator, MCP and personal tool settings, history, memory, backups, binaries and local diagnostics outside the tracked project surface. Review local configurations before enabling auto-run hooks. Existing configured Dart, Figma, Refero, Graphify and Firebase integrations remain optional and depend on the agent, approved permissions and actual login.

## Maintenance and verification

Run from the root with Git and Node 24. The commands require zero added packages.

```sh
npm run ai:sync
npm run ai:check
```

Sync writes the expected adapters only when their content changes. Check verifies adapter content and format, required canonical links and anchors, shared skill metadata, undeclared instruction and integration files, and likely accidental tracked secrets or personal paths. If a project skill is removed, remove its generated Claude entry too. Review the staged diff every time. The validator is a structural check and heuristic secret scan. Resolve policy meaning against the owning documents and apply the [precedence model](instruction-priority.md).

There are currently zero committed scoped instruction files. To add one, use the client-supported location, declare its scope and root reference here and in the validator, and document any generated adapter it needs. Keep authority and release permissions in the existing policy.

See the [consolidation audit](../audit/AI_CONFIGURATION_SSOT.md) for the baseline, changes and validation evidence.
