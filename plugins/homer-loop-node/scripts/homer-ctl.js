#!/usr/bin/env node
'use strict';
// homer-loop control (Node edition): on | off | status, for the project in the current folder.
const fs = require('fs');
const path = require('path');
const H = require('./homer-loop.js');

const cmd = (process.argv[2] || 'status').toLowerCase();
const off = H.offFile('.');
const pad = n => String(n).padStart(2, '0');
const stamp = s => { const d = new Date(s * 1000); return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`; };

if (cmd === 'off') {
  fs.mkdirSync(path.dirname(off), { recursive: true });
  fs.writeFileSync(off, 'homer-loop is off for this project. Delete this file or run /homer-on to turn it back on.\n');
  console.log(`homer-loop is OFF for this project (${off}). Homer is on his couch.`);
} else if (cmd === 'on') {
  try { fs.unlinkSync(off); } catch {}
  const why = H.disabled('.');
  console.log(why ? `Project switch cleared, but homer-loop is still off: ${why}.` : 'homer-loop is ON for this project. Back to work, Homer.');
} else if (cmd === 'status') {
  const why = H.disabled('.');
  const s = H.readStats();
  console.log(`homer-loop: ${why ? `OFF (${why})` : 'ON'}`);
  console.log(`Replies checked: ${s.checked}   Caught half-assing: ${s.caught}${s.checked ? ` (${Math.round(100 * s.caught / s.checked)}%)` : ''}`);
  const k = s.kinds || {};
  const keys = Object.keys(k).sort((a, b) => k[b] - k[a] || (a < b ? -1 : 1));
  if (keys.length) console.log('By kind: ' + keys.map(x => `${x} ${k[x]}`).join(', '));
  for (const r of s.recent || []) {
    console.log(`- ${stamp(r.at)} ${r.cwd}`);
    for (const g of r.gaps) console.log(`    ${g}`);
  }
  console.log('Stats file: ' + H.statsFile());
} else {
  console.log('usage: homer-ctl.js on|off|status');
  process.exit(1);
}
