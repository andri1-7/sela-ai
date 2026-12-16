import { createInterface } from 'node:readline'
import { homedir } from 'node:os'
import { join } from 'node:path'
import { createChatGPT } from '@siwc/local'
import { connect, keychainEncryption } from './client.mjs'

const pending = new Map()
const lines = createInterface({ input: process.stdin, crlfDelay: Infinity })
let handle
const write = data => process.stdout.write(JSON.stringify(data) + '\n')
lines.on('line', async line => {
  let request
  try {
    request = JSON.parse(line)
    if (!handle) {
      handle = connect(createChatGPT({
        appName: 'Sela', appId: 'io.github.andri1-7.sela', redirectPort: 0,
        storageDir: join(homedir(), 'Library', 'Application Support', 'Sela', 'ChatGPT'),
        credentialEncryption: keychainEncryption(Buffer.from(request.key, 'base64'))
      }))
      return
    }
  } catch { process.exit(1) }
  const { id } = request
  if (request.action === 'cancel') return pending.get(id)?.abort()
  const controller = new AbortController()
  pending.set(id, controller)
  try {
    const result = await handle(request, controller.signal)
    write({ id, ...result })
  } catch (error) {
    // Never pass server messages, tokens, or submitted content back as diagnostics.
    const code = /^[a-z_0-9]{1,90}$/.test(error.code) ? error.code : 'connection_error'
    write({ id, error: error.status === 429 ? 'usage_limit' : code })
  } finally { pending.delete(id) }
})
lines.on('close', () => {
  for (const controller of pending.values()) controller.abort()
  process.exitCode = 0
})
