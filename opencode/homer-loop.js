// homer-loop: opencode plugin that blocks lazy replies (blank table cells, hedges,
// "not checked", etc.) and sends the model back with a bounce prompt.
// Decision logic lives in ../plugins/homer-loop-node/scripts/homer-loop.js.

import fs from "fs"
import os from "os"
import path from "path"
import { createRequire } from "module"

const require = createRequire(import.meta.url)
const { loadRules, findGaps, disabled, recordStats } = require("../plugins/homer-loop-node/scripts/homer-loop.js")

const HOME = os.homedir()
const LOG_DIR = path.join(HOME, ".local", "share", "opencode", "log")
const LOG_FILE = path.join(LOG_DIR, "homer-loop.log")
const SETTLE_MS = 1500
const BOUNCE_PREFIX = "D'oh! homer-loop"
const sessions = new Map()

const sleep = (ms) => new Promise((r) => setTimeout(r, ms))

function log(sid, msg) {
  try {
    fs.mkdirSync(LOG_DIR, { recursive: true })
    fs.appendFileSync(LOG_FILE, `${new Date().toISOString()} ${sid} ${msg}\n`)
  } catch {}
}

function idleSessionID(event) {
  const props = event?.properties ?? {}
  if (event?.type === "session.idle") return props.sessionID
  if (event?.type === "session.status" && props.status?.type === "idle") return props.sessionID
  return undefined
}

function firstText(msg) {
  return (msg.parts ?? []).filter((p) => p.type === "text").map((p) => p.text).join("\n")
}

function countBounces(history) {
  let lastRealIdx = -1
  for (let i = history.length - 1; i >= 0; i--) {
    if (history[i].info?.role !== "user") continue
    if (!firstText(history[i]).startsWith(BOUNCE_PREFIX)) { lastRealIdx = i; break }
  }
  let bounces = 0
  for (let i = lastRealIdx + 1; i < history.length; i++) {
    if (history[i].info?.role === "user" && firstText(history[i]).startsWith(BOUNCE_PREFIX)) bounces++
  }
  return bounces
}

async function handle(client, sid, st, directory) {
  await sleep(SETTLE_MS)
  const session = await client.session.get({ path: { id: sid } })
  if (session?.data?.parentID) return log(sid, "skip: subagent")

  const status = await client.session.status().catch(() => null)
  const type = status?.data?.[sid]?.type
  if (type === "busy" || type === "retry") return log(sid, `skip: ${type}`)

  const res = await client.session.messages({ path: { id: sid } })
  const history = res?.data ?? []
  const last = history[history.length - 1]
  if (last?.info?.role !== "assistant") return
  if (last.info.error) return
  if (last.info.finish && last.info.finish !== "stop") return
  if (last.info.id === st.lastCheckedId) return
  st.lastCheckedId = last.info.id

  const text = firstText(last)
  if (!text.trim()) return

  const rules = loadRules()
  const hits = findGaps(rules, text, null)
  const bounces = countBounces(history)

  if (bounces === 0) {
    try { recordStats({ cwd: directory }, hits) } catch {}
  }
  if (hits.length === 0 || bounces >= rules.max_bounces) return log(sid, `clean bounces=${bounces}`)

  const list = hits.slice(0, 8).map((h) => `- ${h}`).join("\n")
  const bounceText = `${BOUNCE_PREFIX}: your reply hands back ${hits.length} gap(s):\n${list}\n\n${rules.block_instructions}`
  const agent = last.info.agent ?? last.info.mode
  const body = { agent, parts: [{ type: "text", text: bounceText }] }
  if (last.info.providerID && last.info.modelID) {
    body.model = { providerID: last.info.providerID, modelID: last.info.modelID }
  }
  log(sid, `bounce ${hits.length} gaps, bounce #${bounces}`)
  await client.session.promptAsync({ path: { id: sid }, body })
}

export const HomerLoopPlugin = async ({ client, directory }) => ({
  "experimental.chat.system.transform": async (input, output) => {
    try {
      if (disabled(directory)) return
      const rules = loadRules()
      if (rules.reminder) output.system.push(rules.reminder)
    } catch {}
  },

  event: async ({ event }) => {
    try {
      if (String(process.env.HOMER_LOOP || "").toLowerCase() === "off") return
      if (disabled(directory)) return
      const sid = idleSessionID(event)
      if (!sid) return
      const st = sessions.get(sid) ?? { lastCheckedId: null, inFlight: false }
      sessions.set(sid, st)
      if (st.inFlight) return
      st.inFlight = true
      handle(client, sid, st, directory)
        .catch((err) => log(sid, `error: ${String(err?.message ?? err).slice(0, 200)}`))
        .finally(() => { st.inFlight = false })
    } catch {}
  },
})
