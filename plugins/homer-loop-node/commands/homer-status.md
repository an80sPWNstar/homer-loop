---
description: "Show whether homer-loop is on and how often it has caught Claude half-assing"
allowed-tools:
  - Bash(node "${CLAUDE_PLUGIN_ROOT}/scripts/homer-ctl.js" status)
---

```!
node "${CLAUDE_PLUGIN_ROOT}/scripts/homer-ctl.js" status
```

Show the status above to the user exactly as printed, in a code block, and nothing else.
