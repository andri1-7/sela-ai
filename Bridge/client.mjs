import { createCipheriv, createDecipheriv, randomBytes } from 'node:crypto'

export function keychainEncryption(key) {
  if (key.length !== 32) throw new Error('key')
  return {
    id: 'sela-keychain-aes256gcm-v1',
    isAvailable: () => true,
    encrypt(plaintext) {
      const nonce = randomBytes(12)
      const cipher = createCipheriv('aes-256-gcm', key, nonce)
      const body = Buffer.concat([cipher.update(plaintext, 'utf8'), cipher.final()])
      return Buffer.concat([nonce, cipher.getAuthTag(), body])
    },
    decrypt(value) {
      const data = Buffer.from(value)
      const decipher = createDecipheriv('aes-256-gcm', key, data.subarray(0, 12))
      decipher.setAuthTag(data.subarray(12, 28))
      return Buffer.concat([decipher.update(data.subarray(28)), decipher.final()]).toString('utf8')
    }
  }
}

function fail(code) { throw Object.assign(new Error(), { code }) }

// All requests use one local DevKit client. No API keys or fallback providers.
export function connect(client) {
  let catalog
  let epoch = 0
  const invalidate = () => { catalog = undefined; epoch++ }
  return async (request, signal) => {
    const { action } = request
    if (action !== 'generate') invalidate()
    const version = epoch
    try {
      if (action === 'logout') await client.disconnect()
      if (action === 'login' || action === 'consent') {
        await client.signIn({ signal, reconsent: action === 'consent' })
      }
      signal.throwIfAborted()
      const session = await client.getSession()
      if (session.error?.code?.startsWith('storage_')) fail('storage_error')
      const connected = session.status === 'connected'
      const sharing = connected && session.sharing === true && !!session.profileId
      const state = { connected, sharing, label: connected
        ? session.identity?.email || session.identity?.name || session.profileLabel : undefined }
      if (['status', 'login', 'consent', 'logout'].includes(action)) return state
      if (!sharing) fail('sharing_not_enabled')
      if (action === 'models') {
        const models = await client.listModels({ signal })
        if (!models.length) fail('model_not_found')
        if (version !== epoch || signal.aborted) fail('cancelled')
        catalog = { profile: session.profileId, models }
        return { ...state, models }
      }
      if (action !== 'generate' || request.confirmed !== true ||
          catalog?.profile !== session.profileId || version !== epoch ||
          !catalog.models.some(item => item.slug === request.model)) fail('check_usage')
      if (typeof request.input !== 'string' || typeof request.instructions !== 'string') fail('invalid_request')
      signal.throwIfAborted()
      const result = await client.streamResponse({
        input: request.input, instructions: request.instructions, model: request.model, signal
      })
      if (!result.text.trim()) fail('empty_response')
      return { text: result.text }
    } catch (error) {
      if (!signal.aborted && version === epoch) invalidate()
      throw error
    }
  }
}
