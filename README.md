# Awesome JetBrains + Claude Code

**Tired of Claude Code ignoring TypeScript errors your IDE highlights? Frustrated that it skips deprecated warnings, misses type mismatches, and finishes tasks with broken code?**

**This project fixes that.** A drop-in `.claude/` configuration that forces Claude Code to see and fix every issue your JetBrains IDE catches — from TypeScript compiler errors to the weakest IDE warnings.

---

## How It Works

```
You edit code with Claude Code
        │
        ├─► ts-diagnostics.sh ─── TypeScript Compiler API checks the file (~0.7s)
        │   └─► Errors found? Claude MUST fix them before continuing
        │
        ├─► track-edited-files.sh ─── Records every file Claude touched
        │
        ▼
Claude finishes the task
        │
        └─► jetbrains-diagnostics.sh ─── JetBrains MCP scans ALL edited files
            └─► Any problems (even WEAK WARNING)? Claude MUST fix them too
```

Every prompt starts fresh — the tracked file list resets automatically.

---

## Why This Exists

### Problem 1: JetBrains MCP doesn't expose TypeScript Compiler diagnostics

The JetBrains MCP tool `get_file_problems` does **not** provide access to the TypeScript Compiler. Claude Code simply cannot see TS errors through it. Yes, the [Claude Code JetBrains Plugin](https://plugins.jetbrains.com/plugin/27066-claude-code) has a hidden `mcp__ide__getDiagnostics` tool that works — but using it means you're locked into running Claude only through that plugin's terminal. You lose the freedom to use:

- The standalone Claude Code CLI
- [Claude Desktop](https://github.com/aaddrick/claude-desktop-debian) with its convenient **Code** tab
- Custom agent integrations via `add custom agent` in settings

### Problem 2: Claude Code doesn't reliably check the IDE on its own

Even with JetBrains MCP enabled and explicit instructions in `CLAUDE.md`, Claude Code often skips diagnostics checks — or runs them too late, after it already moved on. Many errors slip through silently. **These hooks make diagnostics mandatory.** Claude Code cannot finish a task if errors exist.

### Problem 3: The built-in `/hooks` command creates broken scripts

Claude Code's built-in `/hooks` slash command can register hook entries in `settings.json`, but when you ask it to create shell scripts with complex logic, it consistently produces scripts that don't pass context back to Claude properly. The **`claude-code-hooks` skill** included here knows the exact protocol — stdin format, JSON output, exit codes — and generates hooks that actually work.

---

## Features

### 1. Real-Time TypeScript Diagnostics

**Hook:** `ts-diagnostics.sh` — runs after every file edit (`PostToolUse`)

Uses the **Node.js TypeScript Compiler API** directly (not `tsc --noEmit`). This gives you:
- Full syntactic + semantic diagnostics
- ~0.7s per file (vs 10–45s for full `tsc`)
- Precise error locations: line, column, TS error code, and code snippet
- Automatic `tsconfig.json` discovery (walks up the directory tree)

If errors are found, Claude Code receives a `block` decision and must fix them immediately.

### 2. JetBrains IDE Diagnostics on Task Completion

**Hook:** `jetbrains-diagnostics.sh` — runs when Claude finishes responding (`Stop`)

Every file Claude edited during the session is tracked. When Claude completes its response, the hook:
1. Reads the list of all edited files
2. Sends them to JetBrains via MCP (`get_file_problems` with `errorsOnly: false`)
3. Collects **all** problems — including `WEAK WARNING` severity
4. Reports everything back to Claude with file paths, line numbers, and code snippets
5. Claude is forced to fix every issue before the task is truly done

The batch MCP client (`get_file_problems_batch.py`) auto-detects the JetBrains MCP port, reuses a single SSE connection for efficiency, and handles retries gracefully.

### 3. Smart Hook Creator Skill

**Skill:** `/claude-code-hooks`

A specialized skill for creating Claude Code hooks. Unlike the built-in `/hooks` command, this skill:
- Knows the mandatory hook skeleton (terminal guard, single stdin read, jq safety, etc.)
- Generates `.sh` scripts that correctly pass context back to Claude via JSON stdout
- Registers hooks in `settings.local.json` with proper matchers and timeouts
- Follows the exact protocol: `exit 0` + JSON = feedback, `exit 1` = ignored error, `exit 2` = block

Tell it what event to hook into and what logic to run — it handles the rest.

---

## Prerequisites

| Dependency | Version | Why |
|---|---|---|
| **Claude Code** | latest | The AI coding agent this configures |
| **JetBrains IDE** | 2024.2+ | WebStorm, IntelliJ IDEA, etc. — any IDE with MCP support |
| **JetBrains MCP** | enabled | Must be turned on in IDE settings (see [setup](#enable-jetbrains-mcp)) |
| **Node.js** | 18+ | Runs the TypeScript Compiler API in `ts-diagnostics.sh` |
| **TypeScript** | 4.7+ | Must be installed in your project (`npm install typescript`) |
| **Python 3** | 3.10+ | Runs the JetBrains MCP batch client (`get_file_problems_batch.py`) |
| **jq** | 1.6+ | JSON parsing in all shell scripts |

### Install system dependencies

**Ubuntu / Debian:**
```bash
sudo apt install jq python3 nodejs
```

**Arch Linux:**
```bash
sudo pacman -S jq python nodejs
```

**macOS:**
```bash
brew install jq python3 node
```

> **Note:** TypeScript must be installed in your project — the hook resolves it from `node_modules`. If TypeScript isn't found, the TS diagnostics hook silently skips (no errors, no blocking).

---

## Installation

### 1. Clone into your project

Copy the `.claude/` directory into your project root:

```bash
# Clone the repo
git clone https://github.com/anthropics/awesome-jetbrains-claude.git /tmp/awesome-jetbrains-claude

# Copy .claude directory to your project
cp -r /tmp/awesome-jetbrains-claude/.claude /path/to/your/project/

# Clean up
rm -rf /tmp/awesome-jetbrains-claude
```

Or clone and copy manually — the only thing you need is the `.claude/` folder.

### 2. Make scripts executable

```bash
cd /path/to/your/project
chmod +x .claude/hooks/*.sh
chmod +x .claude/hooks/helpers/*.py
```

### 3. Enable JetBrains MCP

<a id="enable-jetbrains-mcp"></a>

In your JetBrains IDE:

1. Open **Settings** → **Tools** → **AI Assistant** (or search "MCP" in settings)
2. Enable the **MCP server** (built-in since 2024.2)
3. Ensure the MCP server is running — the hooks auto-detect the port

### 4. Clean up `settings.local.json`

The included `settings.local.json` contains permission entries specific to the author's setup (Figma, MongoDB, Brave Search, etc.). **Review it and remove what you don't need.** The essential entries are:

**Hooks** — keep all hook registrations in the `hooks` section as-is.

**Permissions** — at minimum, keep these for the hooks to work:
```json
{
  "permissions": {
    "allow": [
      "mcp__jetbrains__get_file_problems"
    ]
  }
}
```

Claude Code will prompt you for other permissions as needed.

---

## Project Structure

```
.claude/
├── settings.local.json              # Hook registrations & permissions
├── hooks/
│   ├── ts-diagnostics.sh            # PostToolUse: TypeScript compiler check
│   ├── track-edited-files.sh        # PostToolUse: track edited file paths
│   ├── reset-tracked-files.sh       # UserPromptSubmit: clear tracking list
│   ├── jetbrains-diagnostics.sh     # Stop: batch JetBrains diagnostics
│   ├── data/
│   │   └── edited-files.txt         # Runtime: tracked files (gitignored)
│   └── helpers/
│       ├── get_file_problems.py         # Single-file MCP client (standalone use)
│       ├── get_file_problems.sh         # Shell wrapper for the Python client
│       └── get_file_problems_batch.py   # Batch MCP client (used by hooks)
└── skills/
    └── claude-code-hooks/           # Skill for creating new hooks
        ├── SKILL.md
        └── references/
            └── hooks-guide.md       # Complete hook development reference
```

---

## About Agents and Skills

This configuration is designed to work with **any TypeScript project** — React, React Native, NestJS, Next.js, or anything else. Because of that, **no project-specific agents are included**.

I recommend creating agents tailored to your specific stack and project structure. The included `claude-code-hooks` skill will help you build custom hooks for your workflow.

The `skills/` directory in this repo only contains the `claude-code-hooks` skill. If you see `rn-dev` or `nest-dev` skills — those are examples from the author's own projects and should be removed or replaced with your own.

---

## Tested On

- **Linux** (Ubuntu-based, kernel 6.x)

Should work on **WSL** and **macOS** as well, but this has not been verified. If you test it on another platform, please open an issue or PR.

---

## Recommended Resources

### [Anthropic Skills Repository](https://github.com/anthropics/skills)
Official collection of skills from Anthropic. A great starting point for extending Claude Code with specialized capabilities.

### [Claude Desktop for Linux](https://github.com/aaddrick/claude-desktop-debian)
An excellent project that extracts the official Claude Desktop Electron app from Windows and rebuilds it for Linux. Provides a PPA for regular updates. The desktop app now includes a dedicated **Code** tab that pairs wonderfully with this configuration — you get a full GUI for Claude Code without being locked into any IDE plugin.

---

## License

MIT
