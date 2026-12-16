// Exercise the production bundle with a synthetic provider and a private temporary home.
import test from 'node:test'
import assert from 'node:assert/strict'
import { randomBytes } from 'node:crypto'
import { spawn } from 'node:child_process'
import { once } from 'node:events'
import { mkdtemp, readFile, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { createInterface } from 'node:readline'

test('browser callback, encrypted restart, Responses, limit and logout', { timeout: 20000 }, async t => {
  const home = await mkdtemp(join(tmpdir(), 'sela-'))
  const key = randomBytes(32).toString('base64')
  let child, lines
  t.after(async () => {
    if (child?.exitCode === null) child.kill()
    await rm(home, { recursive: true, force: true })
  })
  function start() {
    child = spawn(process.execPath, ['--no-addons', '--no-global-search-paths',
      '--require', './Bridge/test/provider.cjs', '.build/sela-chatgpt.cjs'
    ], { env: { HOME: home, PATH: '/usr/bin:/bin' }, stdio: ['pipe', 'pipe', 'inherit'] })
    lines = createInterface({ input: child.stdout })[Symbol.asyncIterator]()
    child.stdin.write(JSON.stringify({ key }) + '\n')
  }
  async function stop() {
    const exit = once(child, 'exit')
    child.stdin.end()
    assert.equal((await exit)[0], 0)
  }
  async function send(action, options) {
    child.stdin.write(JSON.stringify({ action, id: '1', ...options }) + '\n')
    return JSON.parse((await lines.next()).value)
  }
  start()
  assert.equal((await send('status')).connected, false)
  assert.equal((await send('login')).sharing, true)
  await stop()
  const data = await readFile(join(home, 'Library/Application Support/Sela/ChatGPT/chatgpt-auth.json'), 'utf8')
  for (const item of ['fake-access', 'fake-refresh', 'sela@example.invalid']) assert.ok(!data.includes(item))
  start()
  assert.equal((await send('status')).sharing, true)
  assert.equal((await send('models')).models[0].slug, 'demo')
  const payload = { input: 'hello', instructions: 'Answer', model: 'demo', confirmed: true }
  assert.equal((await send('generate', payload)).text, 'Halo!')
  assert.equal((await send('generate', payload)).error, 'usage_limit')
  assert.equal((await send('generate', payload)).error, 'check_usage')
  assert.equal((await send('logout')).connected, false)
  await stop()
  start()
  assert.equal((await send('status')).connected, false)
  await stop()
})
