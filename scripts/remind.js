#!/usr/bin/env node
// homer-loop UserPromptSubmit hook: a short standing reminder (~80 tokens).
'use strict';
const fs = require('fs');
const path = require('path');

let input = {};
try { input = JSON.parse(fs.readFileSync(0, 'utf8') || '{}'); } catch {}
const off = String(process.env.HOMER_LOOP || '').toLowerCase() === 'off' ||
  fs.existsSync(path.join(input.cwd || process.cwd(), '.claude', 'homer-loop.off'));
if (!off) {
  process.stdout.write(
    'homer-loop: before you report, close every gap your tools can close: no blank or "—" table cells, ' +
    'no "not checked/not run/should work/probably" claims, no skipped step or ignored warning. ' +
    'Read the log, run the test, measure. Anything that truly cannot be closed goes on a line starting ' +
    '"Unresolved:" with the reason. A Stop hook checks the final reply.\n'
  );
}
