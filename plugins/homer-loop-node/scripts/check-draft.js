#!/usr/bin/env node
'use strict';
// homer-loop checker for chats without hooks (claude.ai, Claude desktop chat): the Stop hook's scan, run by hand on a draft reply.
// Exit 0 clean, 1 gaps found, 2 usage or read error. Same rules.json as the hooks.

const fs = require('fs');
const H = require('./homer-loop.js');

function main() {
  const args = process.argv.slice(2);
  if (args.length === 0) {
    process.stderr.write('usage: node check-draft.js FILE   (or - to read stdin)\n');
    process.exitCode = 2;
    return;
  }

  const file = args[0];
  let text;
  if (file === '-') {
    try {
      text = fs.readFileSync(0, 'utf8');
    } catch (err) {
      process.stderr.write(`check-draft: cannot read stdin: ${err.message}\n`);
      process.exitCode = 2;
      return;
    }
  } else {
    try {
      text = fs.readFileSync(file, 'utf8');
    } catch (err) {
      process.stderr.write(`check-draft: cannot read ${file}: ${err.message}\n`);
      process.exitCode = 2;
      return;
    }
  }

  if (text.charCodeAt(0) === 0xFEFF) {
    text = text.slice(1);
  }

  const rules = H.loadRules();
  const gaps = H.findGaps(rules, text, null);

  if (gaps.length === 0) {
    process.stdout.write('homer-loop: clean, no gaps found.\n');
    process.exitCode = 0;
    return;
  }

  process.stdout.write(`homer-loop: ${gaps.length} gap(s) in the draft:\n`);
  for (const gap of gaps) {
    process.stdout.write(`- ${gap}\n`);
  }
  process.stdout.write('\n');
  process.stdout.write(`${rules.block_instructions}\n`);
  process.stdout.write('\n');
  process.stdout.write(`Fix them, save the new draft, and run this check again (at most ${rules.max_bounces} re-runs, the same limit as the Claude Code hook).\n`);
  process.exitCode = 1;
}

if (require.main === module) main();
