import test from 'node:test'
import assert from 'node:assert/strict'
import { randomBytes } from 'node:crypto'
import { connect, keychainEncryption } from './client.mjs'

test('authenticated encryption, unique nonce and no recovery with another key', () => {
  const provider = keychainEncryption(randomBytes(32))
  const first = provider.encrypt('private ⚿')
  assert.notDeepEqual(first, provider.encrypt('private ⚿'))
  assert.equal(provider.decrypt(first), 'private ⚿')
  assert.throws(() => keychainEncryption(randomBytes(32)).decrypt(first))
  first[5] ^= 1
  assert.throws(() => provider.decrypt(first))
  assert.throws(() => keychainEncryption(Buffer.alloc(0)))
})

function fixture() {
  const session = { status: 'connected', profileId: 'profile1', sharing: true, accessToken: 'secret' }
  const calls = []
  const client = {
    getSession: async () => session,
    listModels: async () => [{ slug: 'test', displayName: 'Example' }],
    streamResponse: async options => { calls.push(options); return { text: 'hello' } },
    disconnect: async () => { session.status = 'disconnected' }
  }
  const handle = connect(client)
  const invoke = (action, params) => handle({ action, ...params }, new AbortController().signal)
  const generate = params => invoke('generate', {
    model: 'test', input: 'hi', instructions: 'Answer briefly.', confirmed: true, ...params
  })
  return { session, calls, client, invoke, generate }
}

test('login is separate from sharing and generation, status omits secrets', async () => {
  const { session, calls, client, invoke, generate } = fixture()
  client.signIn = async ({ reconsent }) => { session.sharing = reconsent }
  const status = await invoke('login')
  assert.equal(JSON.stringify(status), '{"connected":true,"sharing":false}')
  await assert.rejects(invoke('models'))
  await assert.rejects(generate())
  assert.equal((await invoke('consent')).sharing, true)
  assert.equal(calls.length, 0)
})

test('generation needs fresh catalog, confirmed usage and same profile', async () => {
  const { session, calls, invoke, generate } = fixture()
  await assert.rejects(generate())
  await invoke('models')
  await assert.rejects(generate({ confirmed: false }))
  await invoke('models')
  await assert.rejects(generate({ model: 'other' }))
  await invoke('models')
  session.profileId = 'changed'
  await assert.rejects(generate())
  assert.equal(calls.length, 0)
  await invoke('models')
  assert.deepEqual(await generate(), { text: 'hello' })
  assert.equal(calls.length, 1)
  await invoke('logout')
  await assert.rejects(generate())
  assert.equal(calls.length, 1)
})

test('quota error disables subsequent requests without automatic retries', async () => {
  const { client, invoke, generate } = fixture()
  let count = 0
  client.streamResponse = async () => {
    count++
    throw Object.assign(new Error(), { code: 'subscription_sharing_usage_limit_exceeded' })
  }
  await invoke('models')
  await assert.rejects(generate(), { code: 'subscription_sharing_usage_limit_exceeded' })
  await assert.rejects(generate(), { code: 'check_usage' })
  assert.equal(count, 1)
})
