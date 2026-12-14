#!/usr/bin/env node
'use strict';
// homer-loop Stop hook (Node edition). Same rules and behavior as the Perl edition.
const fs = require('fs');
const H = require('./homer-loop.js');

function main() {
  const input = H.readStdinJson();
  if (H.disabled(input.cwd)) return;
  const rules = H.loadRules();
  const text = typeof input.last_assistant_message === 'string'
    ? input.last_assistant_message
    : H.finalReplyText(input.transcript_path || '');
  if (!text) return;

  const file = H.bounceFile(input.session_id);
  let bounces = 0;
  if (input.stop_hook_active) { try { bounces = parseInt(fs.readFileSync(file, 'utf8'), 10) || 0; } catch {} }

  const hits = H.findGaps(rules, text, input.transcript_path ? H.turnStats(input.transcript_path) : null);
  if (!input.stop_hook_active) H.recordStats(input, hits);
  if (hits.length === 0 || bounces >= rules.max_bounces) { try { fs.unlinkSync(file); } catch {} return; }

  fs.writeFileSync(file, String(bounces + 1));
  const list = hits.slice(0, 8).map(h => `- ${h}`).join('\n');
  process.stdout.write(JSON.stringify({
    decision: 'block',
    reason: `D'oh! homer-loop: your reply hands back ${hits.length} gap(s):\n${list}\n\n${rules.block_instructions}`,
    systemMessage: `D'oh! homer-loop caught ${hits.length} gap(s); sending Claude back (${bounces + 1}/${rules.max_bounces}).`,
  }));
}

if (require.main === module) main();
