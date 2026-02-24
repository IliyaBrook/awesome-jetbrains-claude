# Claude Code Hooks — Complete Reference

## Table of Contents

1. [Registering a Hook in settings.local.json](#registering-a-hook)
2. [Hook Event Types](#hook-event-types)
3. [Matcher — Filtering by Tool](#matcher)
4. [Input JSON Structure](#input-json-structure)
5. [Output Format and Exit Codes](#output-format-and-exit-codes)
6. [Rules for Writing a Correct .sh File](#rules-for-sh-files)
7. [Common Mistakes](#common-mistakes)
8. [Complete .sh File Template](#sh-file-template)
9. [Reference Example: ts-diagnostics.sh](#reference-example)

---

## Registering a Hook

Add hooks to `.claude/settings.local.json` (project-local, not committed to git).

### File Structure

```json
{
  "permissions": {
    "allow": [...]
  },
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Edit|Write|MultiEdit",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/my-hook.sh\""
          }
        ]
      }
    ],
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/pre-bash.sh\""
          }
        ]
      }
    ]
  }
}
```

### Environment Variables in `command`

| Variable              | Description                       |
| --------------------- | --------------------------------- |
| `$CLAUDE_PROJECT_DIR` | Absolute path to the project root |
| `$HOME`               | User's home directory             |

> **Always use `bash "..."` with quotes** around the path — spaces in the project path will break execution.

### Hook Object Parameters

```json
{
  "type": "command",
  "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/my-hook.sh\"",
  "timeout": 30,
  "statusMessage": "Running TypeScript check...",
  "async": false
}
```

| Field           | Type        | Description                                   |
| --------------- | ----------- | --------------------------------------------- |
| `type`          | `"command"` | Bash command (the only type for .sh hooks)    |
| `command`       | string      | Shell command to run                          |
| `timeout`       | number      | Timeout in seconds (default: 60)              |
| `statusMessage` | string      | Message shown in the spinner during execution |
| `async`         | boolean     | `true` = run in background without blocking   |
| `once`          | boolean     | `true` = run once and remove                  |

---

## Hook Event Types

```json
"hooks": {
  "PreToolUse": [...],
  "PostToolUse": [...],
  "PostToolUseFailure": [...],
  "SessionStart": [...],
  "SessionEnd": [...],
  "Stop": [...],
  "UserPromptSubmit": [...],
  "Notification": [...],
  "SubagentStart": [...],
  "SubagentStop": [...],
  "PreCompact": [...]
}
```

| Event                | When It Fires                     | Can Block?               |
| -------------------- | --------------------------------- | ------------------------ |
| `PreToolUse`         | Before a tool executes            | **Yes** (exit 2 = block) |
| `PostToolUse`        | After successful tool execution   | No (feedback only)       |
| `PostToolUseFailure` | After a tool error                | No                       |
| `SessionStart`       | When a Claude Code session starts | No                       |
| `SessionEnd`         | When a Claude Code session ends   | No                       |
| `Stop`               | When Claude finishes its response | No                       |
| `UserPromptSubmit`   | When the user submits a message   | No                       |
| `Notification`       | When a notification is sent       | No                       |
| `SubagentStart`      | When a subagent starts            | No                       |
| `SubagentStop`       | When a subagent stops             | No                       |
| `PreCompact`         | Before context compaction         | No                       |

### PreToolUse vs PostToolUse

- **`PreToolUse`** — validation BEFORE the action (e.g., prevent `git push` without lint)
- **`PostToolUse`** — checks AFTER the action (e.g., TypeScript diagnostics after editing)

---

## Matcher

`matcher` is a regex matched against the tool name.

### Built-in Tools

| Tool           | Description                     |
| -------------- | ------------------------------- |
| `Edit`         | Edit a file                     |
| `Write`        | Write a new file                |
| `MultiEdit`    | Multiple edits in a single file |
| `Read`         | Read a file                     |
| `Bash`         | Execute a shell command         |
| `Glob`         | Search for files by pattern     |
| `Grep`         | Search file contents            |
| `Task`         | Launch a subagent               |
| `WebFetch`     | Fetch a URL                     |
| `WebSearch`    | Web search                      |
| `NotebookEdit` | Edit a Jupyter notebook         |

### Matcher Examples

```json
"matcher": "Edit"                    // Edit only
"matcher": "Edit|Write"              // Edit or Write
"matcher": "Edit|Write|MultiEdit"    // all file write operations
"matcher": "Bash"                    // Bash commands only
"matcher": ".*"                      // all tools
```

> `matcher` uses regex, `|` = OR. Empty/omitted = all tools.

---

## Input JSON Structure

Hook receives JSON via **stdin**. Structure depends on event type and tool.

### Edit

```json
{
  "tool_name": "Edit",
  "tool_input": {
    "file_path": "/abs/path/to/file.ts",
    "old_string": "...",
    "new_string": "..."
  },
  "tool_response": {
    "type": "text",
    "text": "The file has been updated successfully."
  }
}
```

### Write

```json
{
  "tool_name": "Write",
  "tool_input": {
    "file_path": "/abs/path/to/file.ts",
    "content": "..."
  },
  "tool_response": { ... }
}
```

### Bash

```json
{
  "tool_name": "Bash",
  "tool_input": {
    "command": "git push origin main",
    "description": "Push to remote"
  },
  "tool_response": {
    "stdout": "...",
    "stderr": "...",
    "interrupted": false
  }
}
```

### Extracting Values with jq

```bash
input=$(cat)
tool_name=$(printf '%s' "$input" | jq -r '.tool_name // empty')
file_path=$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty')
command=$(printf '%s' "$input" | jq -r '.tool_input.command // empty')
stdout=$(printf '%s' "$input" | jq -r '.tool_response.stdout // empty')
```

> **Use `printf '%s'` instead of `echo`** — `echo` may mishandle special characters.

---

## Output Format and Exit Codes

### Exit Codes

| Exit code | Meaning                                    | Where it works                                        |
| --------- | ------------------------------------------ | ----------------------------------------------------- |
| `0`       | Success; stdout shown to Claude as info    | Everywhere                                            |
| `2`       | Block / important feedback                 | PreToolUse (block), PostToolUse (important note)      |
| `1`       | Hook execution error (NOT a block!)        | Everywhere — Claude sees this as a script failure     |

> **CRITICAL:** `exit 1` = hook error, NOT feedback! Use JSON output + `exit 0` to communicate.

### stdout Output Formats

#### Plain text (info)
```bash
echo "Check passed"
exit 0
```

#### JSON block/feedback (RECOMMENDED)
```bash
printf '%s' '{"decision": "block", "reason": "TypeScript errors found: ..."}'
exit 0
```

#### JSON via jq (safe escaping)
```bash
reason="Errors in file: line 10"
printf '%s\n' "$reason" | jq -Rs '{"decision": "block", "reason": .}'
exit 0
```

### JSON Format

```json
{"decision": "block", "reason": "Message text for Claude"}
```

| Field      | Value                                                    |
| ---------- | -------------------------------------------------------- |
| `decision` | `"block"` = problem / `"allow"` = permit (PreToolUse)   |
| `reason`   | Text that Claude receives as feedback                    |

> In `PostToolUse`, `decision: "block"` does not undo the action but Claude receives `reason` as a mandatory note.

---

## Rules for .sh Files

### Rule 1: Shebang and set

```bash
#!/usr/bin/env bash
set -uo pipefail
```

- `set -u` — error on uninitialized variable
- `set -o pipefail` — error if any command in pipe fails
- **Do NOT use `set -e`** — too aggressive for hooks

### Rule 2: Check stdin for terminal

```bash
if [[ -t 0 ]]; then
    exit 0
fi
```

Without this, the script hangs if run manually from a terminal.

### Rule 3: Read stdin once

```bash
input=$(cat)
file_path=$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty')
tool_name=$(printf '%s' "$input" | jq -r '.tool_name // empty')
```

stdin can only be read once — save to a variable first.

### Rule 4: Always use `// empty` in jq

```bash
# CORRECT — returns empty string if absent
file_path=$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty')

# WRONG — returns "null" string if absent
file_path=$(printf '%s' "$input" | jq -r '.tool_input.file_path')
```

### Rule 5: Silent exit 0 is fine

```bash
[[ "$file_path" =~ \.(ts|tsx)$ ]] || exit 0
```

No output + `exit 0` = Claude ignores it silently.

### Rule 6: Do NOT use stderr + exit 1

```bash
# WRONG
echo "Error" >&2
exit 1

# CORRECT
printf '%s' '{"decision": "block", "reason": "Error"}'
exit 0
```

### Rule 7: Executable permission

```bash
chmod +x .claude/hooks/my-hook.sh
```

### Rule 8: Absolute paths

```bash
[[ "$file_path" = /* ]] || file_path="$(pwd)/$file_path"
```

### Rule 9: Debug logging

```bash
debug_log="$HOME/.cache/my-project/hook-debug.log"
mkdir -p "$(dirname "$debug_log")"
printf '\n=== %s ===\ntool: %s\nfile: %s\n' "$(date)" "$tool_name" "$file_path" >> "$debug_log"
```

---

## Common Mistakes

1. **exit 1 instead of JSON output** — Claude sees hook error, not feedback
2. **Missing `[[ -t 0 ]]` check** — hook hangs on manual execution
3. **Reading stdin twice** — second `cat` gets empty input
4. **echo instead of printf for JSON** — breaks on special chars
5. **Hook in global settings** — use `.claude/settings.local.json` for project hooks
6. **Path without quotes** — breaks if project path has spaces

---

## .sh File Template

```bash
#!/usr/bin/env bash
#
# <EventType> hook: <description>
#
# Trigger: <matcher> — fires <when>

set -uo pipefail

# ── Debug log (uncomment to debug) ──────────────────────────────────────────
# debug_log="$HOME/.cache/my-project/hook-debug.log"
# mkdir -p "$(dirname "$debug_log")"

# ── 1. Skip if stdin is a terminal ──────────────────────────────────────────
if [[ -t 0 ]]; then
    exit 0
fi

# ── 2. Read stdin ONCE ───────────────────────────────────────────────────────
input=$(cat)

# ── 3. Extract fields ────────────────────────────────────────────────────────
tool_name=$(printf '%s' "$input" | jq -r '.tool_name // empty' 2>/dev/null)
file_path=$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty' 2>/dev/null)

# ── 4. Early exits ───────────────────────────────────────────────────────────
[ -z "$file_path" ] && exit 0
[[ "$file_path" =~ \.(ts|tsx)$ ]] || exit 0

# ── 5. Make path absolute ────────────────────────────────────────────────────
[[ "$file_path" = /* ]] || file_path="$(pwd)/$file_path"

# ── 6. Main logic ────────────────────────────────────────────────────────────
has_error=false
result=""

if [[ "$has_error" == "true" ]]; then
    reason="Issue found in $(basename "$file_path"): $result"
    printf '%s\n' "$reason" | jq -Rs '{"decision": "block", "reason": .}'
    exit 0
fi

echo "Check passed: $(basename "$file_path")"
exit 0
```

---

## Reference Example

### ts-diagnostics.sh

A working TypeScript diagnostics hook.

**What it does:**
- Fires after `Edit|Write|MultiEdit`
- Checks TypeScript/TSX files only
- Finds nearest `tsconfig.json`
- Runs TypeScript Compiler API via Node.js (~0.7s vs ~30s for `tsc --noEmit`)
- On errors: JSON `{"decision": "block", "reason": "..."}` → Claude fixes them

**Registration:**
```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Edit|Write|MultiEdit",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"$CLAUDE_PROJECT_DIR/.claude/hooks/ts-diagnostics.sh\"",
            "timeout": 30,
            "statusMessage": "TypeScript diagnostics..."
          }
        ]
      }
    ]
  }
}
```

**Key design decisions:**

| Decision                  | Reason                                          |
| ------------------------- | ----------------------------------------------- |
| `[[ -t 0 ]] && exit 0`    | Prevents hang on manual execution               |
| `input=$(cat)` once       | stdin can only be read once                     |
| `jq -r '... // empty'`    | Safe extraction, no "null" strings              |
| JSON stdout + exit 0      | The only correct way to send feedback to Claude |
| Node.js + TS Compiler API | ~40x faster than `tsc --noEmit`                 |
| `skipLibCheck: true`      | Skips `node_modules` — keeps it fast            |
| `rootNames: [filePath]`   | Checks only the changed file                    |

---

## Quick Reference

```
# settings.local.json structure
.claude/settings.local.json → "hooks" → "<EventType>" → [{matcher, hooks: [{type, command}]}]

# Event types
PreToolUse    → before the tool, can block (exit 2)
PostToolUse   → after the tool, feedback only

# Matcher examples
"Edit|Write|MultiEdit"   → all file writes
"Bash"                   → all bash commands

# Hook output
exit 0                                           → success (stdout = info)
printf '{"decision":"block","reason":"..."}' → important feedback (JSON + exit 0)
exit 2                                           → block (PreToolUse only)

# Required skeleton
[[ -t 0 ]] && exit 0        # check terminal
input=$(cat)                 # read stdin once
jq -r '.field // empty'      # extract fields safely
chmod +x hook.sh             # set executable permission
```
