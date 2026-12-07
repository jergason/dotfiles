// Capture complete OpenCode sessions for the ai-sessions JSONL reader.
import { spawn } from "node:child_process"
import { createHash, randomUUID } from "node:crypto"
import { once } from "node:events"
import { mkdir, rename, rm, writeFile } from "node:fs/promises"
import { homedir } from "node:os"
import { basename, join } from "node:path"
import { text } from "node:stream/consumers"

const dataDir = process.env.AI_SESSIONS_DIR || join(homedir(), ".local", "share", "ai-sessions")
const archiveDir = join(dataDir, "raw", "opencode")

async function exportSession(sessionID, signal) {
  // The V2 plugin context only exposes messages since the last compaction.
  // The CLI exports full history and handles shared-service discovery and auth.
  const cli = basename(process.execPath) === "opencode" ? process.execPath : "opencode"
  const child = spawn(cli, ["session", "export", sessionID], {
    signal,
    stdio: ["ignore", "pipe", "ignore"],
  })
  const [[code], output] = await Promise.all([once(child, "close"), text(child.stdout)])
  if (code !== 0) throw new Error(`opencode session export exited with ${code}`)
  try {
    return JSON.parse(output)
  } catch {
    throw new Error("opencode session export returned invalid JSON")
  }
}

function archivePart(part, index, messageID) {
  if (part.type !== "tool") return part
  const { state } = part
  return {
    ...part,
    id: `${messageID}:${index}`,
    tool: part.name,
    callID: part.id,
    state: {
      ...state,
      output: state.content?.filter(item => item.type === "text").map(item => item.text).join("\n"),
      ...(state.status === "error" && { errorDetail: state.error, error: state.error.message }),
    },
  }
}

// The reader consumes {info, parts}. Keep V2 metadata and non-conversation
// records too, without treating an idle event or a system message as a reply.
function archiveEntry(message, sessionID, directory) {
  const info = { sessionID, role: message.type, path: { cwd: directory }, modelID: message.model?.id }
  if (message.type === "user") {
    const { text, files = [], ...fields } = message
    const parts = [{ type: "text", text }, ...files.map(file => ({ ...file, type: "file" }))]
    return { info: { ...fields, ...info }, parts }
  }
  if (message.type === "assistant") {
    const { content, ...fields } = message
    const parts = content.map((part, index) => archivePart(part, index, message.id))
    return { info: { ...fields, ...info }, parts }
  }
  return { info: { ...message, ...info }, parts: [] }
}

async function saveTranscript(sessionID, lastDigest, signal) {
  const { info, messages } = await exportSession(sessionID, signal)
  if (info.id !== sessionID) throw new Error("opencode exported a different session")
  if (messages.length === 0) return

  const firstMove = messages.find(message => message.type === "location-switched")
  let directory = firstMove?.previous?.location.directory ?? info.location.directory
  const lines = messages.map(message => {
    if (message.type === "location-switched") directory = message.location.directory
    return JSON.stringify(archiveEntry(message, sessionID, directory))
  })
  const dump = lines.join("\n") + "\n"
  const digest = createHash("sha256").update(dump).digest("hex")
  if (lastDigest.get(sessionID) === digest) return

  // Ingest scans *.jsonl; only publish the filename once the write is complete.
  await mkdir(archiveDir, { recursive: true, mode: 0o700 })
  const stamp = new Date().toISOString().replace(/[:.]/g, "-")
  const filename = join(archiveDir, `${encodeURIComponent(sessionID)}.${stamp}.jsonl`)
  const temp = join(archiveDir, `${randomUUID()}.tmp`)
  try {
    await writeFile(temp, dump, { mode: 0o600, signal })
    await rename(temp, filename)
    lastDigest.set(sessionID, digest)
  } finally {
    await rm(temp, { force: true })
  }
}

export default {
  id: "ai-sessions-capture",
  setup(ctx) {
    const controller = new AbortController()
    const { signal } = controller
    const lastDigest = new Map()
    const events = ctx.event.subscribe({
      types: [
        "session.execution.succeeded",
        "session.execution.failed",
        "session.execution.interrupted",
        "session.compaction.ended",
      ],
      signal,
    })
    const listener = (async () => {
      for await (const event of events) {
        const { sessionID } = event.data
        try {
          // The event stream is server-wide, but each location loads this plugin.
          const location = event.location ?? (await ctx.session.get({ sessionID })).location
          if (location.directory !== ctx.location.directory) continue
          await saveTranscript(sessionID, lastDigest, signal)
        } catch (error) {
          if (!signal.aborted) console.warn("ai-sessions-capture: capture failed", sessionID, error.message)
        }
      }
    })().catch(error => {
      if (!signal.aborted) console.warn("ai-sessions-capture: subscription ended", error.message)
    })
    return () => {
      controller.abort()
      return listener
    }
  },
}
