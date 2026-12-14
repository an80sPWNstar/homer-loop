#!/usr/bin/env node
'use strict';
// homer-loop UserPromptSubmit hook (Node edition): a short standing reminder (~80 tokens).
const H = require('./homer-loop.js');

const input = H.readStdinJson();
if (!H.disabled(input.cwd)) process.stdout.write(H.loadRules().reminder + '\n');
