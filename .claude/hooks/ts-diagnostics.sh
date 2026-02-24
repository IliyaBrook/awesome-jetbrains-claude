#!/usr/bin/env bash
#
# PostToolUse hook: Run TypeScript diagnostics after file edits
#
# Outputs JSON {decision:"block", reason:"..."} so Claude Code surfaces
# TS errors as feedback to Claude (following aaddrick/claude-desktop-debian pattern)

set -uo pipefail

# Skip if stdin is a terminal (no JSON input)
if [[ -t 0 ]]; then
    exit 0
fi

# Read hook input from stdin (PostToolUse passes JSON)
input=$(cat)

file_path=$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty' 2>/dev/null)

# Skip if no file path
[ -z "$file_path" ] && exit 0

# Only process TypeScript/TSX files
[[ "$file_path" =~ \.(ts|tsx|mts|cts)$ ]] || exit 0

# Make absolute path
[[ "$file_path" = /* ]] || file_path="$(pwd)/$file_path"

# Walk up directories to find tsconfig.json
find_tsconfig() {
    local dir="$1"
    while [ "$dir" != "/" ]; do
        [ -f "$dir/tsconfig.json" ] && echo "$dir/tsconfig.json" && return
        dir=$(dirname "$dir")
    done
}

tsconfig=$(find_tsconfig "$(dirname "$file_path")")
[ -z "$tsconfig" ] && exit 0

project_root=$(dirname "$tsconfig")
rel_name="${file_path#${project_root}/}"

# Run TypeScript diagnostics via Node.js TypeScript compiler API
# Faster than tsc --noEmit: ~0.7s vs 10-45s
TSCONFIG_PATH="$tsconfig" \
FILE_PATH="$file_path" \
REL_NAME="$rel_name" \
PROJECT_ROOT="$project_root" \
node << 'NODE_EOF'
'use strict';
const ts = (() => {
    try {
        return require(require.resolve('typescript', { paths: [process.env.PROJECT_ROOT] }));
    } catch {
        try { return require('typescript'); }
        catch {
            // TypeScript not found — silently skip
            process.exit(0);
        }
    }
})();

const filePath    = process.env.FILE_PATH;
const tsconfigPath = process.env.TSCONFIG_PATH;
const projectRoot = process.env.PROJECT_ROOT;
const relName     = process.env.REL_NAME;

const configFile = ts.readConfigFile(tsconfigPath, ts.sys.readFile);
if (configFile.error) process.exit(0);

const parsedConfig = ts.parseJsonConfigFileContent(configFile.config, ts.sys, projectRoot);

const program = ts.createProgram({
    rootNames: [filePath],
    options: { ...parsedConfig.options, noEmit: true, skipLibCheck: true },
});

const sourceFile = program.getSourceFile(filePath);
if (!sourceFile) process.exit(0);

const diagnostics = [
    ...program.getSyntacticDiagnostics(sourceFile),
    ...program.getSemanticDiagnostics(sourceFile),
];

if (diagnostics.length === 0) {
    process.exit(0);
} else {
    let reason = `TypeScript errors in ${relName}:\n`;
    for (const d of diagnostics) {
        if (d.file && d.start !== undefined) {
            const { line, character } = d.file.getLineAndCharacterOfPosition(d.start);
            const msg = ts.flattenDiagnosticMessageText(d.messageText, ' ');
            reason += `  Line ${line + 1}:${character + 1} — TS${d.code}: ${msg}\n`;
        } else {
            const msg = ts.flattenDiagnosticMessageText(d.messageText, ' ');
            reason += `  TS${d.code}: ${msg}\n`;
        }
    }

    process.stdout.write(JSON.stringify({ decision: 'block', reason }));
    process.exit(0);
}
NODE_EOF
