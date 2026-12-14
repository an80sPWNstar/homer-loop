---
description: "Show whether homer-loop is on and how often it has caught Claude half-assing"
allowed-tools:
  - Bash(perl "${CLAUDE_PLUGIN_ROOT}/scripts/homer-ctl.pl" status)
---

```!
perl "${CLAUDE_PLUGIN_ROOT}/scripts/homer-ctl.pl" status
```

Show the status above to the user exactly as printed, in a code block, and nothing else.
