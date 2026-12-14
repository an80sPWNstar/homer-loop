# homer-loop

> Ralph keeps going. Homer stops cutting corners.

A Claude Code plugin that stops Claude from half-assing it.

Claude has a habit: it answers the question you asked, then hands back the rest as a dash in a table,
a "not checked", a "should work", or a warning it scrolled past, even when the data was sitting in a log
it could have read in ten seconds. homer-loop catches that before the reply reaches you.

## What it does

| Part | When | Cost |
|---|---|---|
| **Reminder** (`UserPromptSubmit` hook) | Every message you send | ~80 input tokens, cached after the first; ~0.1 s |
| **Gap check** (`Stop` hook) | Every time Claude tries to finish | ~0.1 s when the reply is clean; one extra turn when it catches a gap |
| **Skill** (`homer-loop`) | When Claude is about to report results | Loaded only when used |

The Stop hook reads Claude's final reply and looks for:

- blank table cells: `—`, `-`, `?`, `n/a`, `TBD`, `unknown`;
- unverified claims: "not checked", "not run", "untested", "I didn't verify";
- hedges where a measurement was possible: "should work", "probably works", "presumably", "my estimate";
- skipped work: "skipped the test", "left for later".

If it finds any, it blocks the stop, lists them, and tells Claude to close each one with its tools (read the
log, run the test, measure) and rewrite the reply. It bounces a reply at most twice, then lets it through.

Code blocks, inline code, quoted phrases and `>` quotes are ignored, so talking *about* "should work" does not
trigger it.

## Gaps that really cannot be closed

Put them on their own line starting with `Unresolved:` and say why and what it would take:

```
Unresolved: run 3 finish time; it is still running, done by about 13:05.
```

Those lines are exempt. Everything else gets closed or explained.

## Install

```
/plugin marketplace add an80sPWNstar/homer-loop
/plugin install homer-loop@homer-loop
```

Needs `node` on the PATH (any current LTS).

## Turn it off

- For one shell: `HOMER_LOOP=off claude`
- For one project: create `.claude/homer-loop.off`
- For good: `/plugin uninstall homer-loop@homer-loop`

## Tests

```
node --test tests/stop-check.test.js
```

## Why "Homer"

Anthropic's [ralph-loop](https://github.com/anthropics/claude-plugins-public/tree/main/plugins/ralph-loop)
is named for Ralph Wiggum's cheerful persistence. Homer Simpson is famous for doing the visible part of a job and
hoping nobody checks the rest. This plugin checks the rest.

Not affiliated with or endorsed by The Simpsons, 20th Television, or Anthropic.

## License

MIT
