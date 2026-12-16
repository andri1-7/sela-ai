const { generateKeyPairSync, sign, createHash } = require('node:crypto')
const { EventEmitter } = require('node:events')
const { get } = require('node:http')
const assert = require('node:assert/strict')
const { publicKey, privateKey } = generateKeyPairSync('rsa', {
  modulusLength: 2048,
})
const enc = (o) => Buffer.from(JSON.stringify(o)).toString('base64url')
const issuer = 'https://auth.openai.com'
let auth
const clientId = 'sela_simulated'
require('node:child_process').spawn = (command, args) => {
  auth = new URL(args[0])
  assert.equal(auth.origin, issuer)
  assert.equal(auth.searchParams.get('agent_name_hint'), 'Sela')
  const callback = new URL(auth.searchParams.get('redirect_uri'))
  assert.equal(callback.hostname, '127.0.0.1')
  callback.searchParams.set('state', auth.searchParams.get('state'))
  callback.searchParams.set('client_id', clientId)
  callback.searchParams.set('code', 'fake')
  const child = new EventEmitter()
  get(callback, (res) => {
    res.resume()
    assert.equal(res.statusCode, 200)
    child.emit('exit', 0)
  })
  return child
}
let requests = 0
globalThis.fetch = async (url, options) => {
  switch (String(url)) {
    case issuer + '/.well-known/openid-configuration':
      return Response.json({
        issuer,
        authorization_endpoint: issuer + '/authorize',
        token_endpoint: issuer + '/token',
        jwks_uri: issuer + '/keys',
        revocation_endpoint: issuer + '/revoke',
      })
    case issuer + '/token': {
      const now = Math.floor(Date.now() / 1000)
      assert.equal(
        createHash('sha256')
          .update(options.body.get('code_verifier'))
          .digest('base64url'),
        auth.searchParams.get('code_challenge'),
      )
      const parts =
        enc({ alg: 'RS256', kid: 'test' }) +
        '.' +
        enc({
          iss: issuer,
          aud: clientId,
          sub: 'sample',
          iat: now,
          exp: now + 3600,
          email: 'sela@example.invalid',
          nonce: auth.searchParams.get('nonce'),
        })
      const jwt =
        parts +
        '.' +
        sign('RSA-SHA256', Buffer.from(parts), privateKey).toString('base64url')
      return Response.json({
        id_token: jwt,
        access_token: 'fake-access',
        refresh_token: 'fake-refresh',
        expires_in: 3600,
        token_type: 'Bearer',
        scope: auth.searchParams.get('scope'),
      })
    }
    case issuer + '/keys':
      return Response.json({
        keys: [
          {
            ...publicKey.export({ format: 'jwk' }),
            alg: 'RS256',
            kid: 'test',
            use: 'sig',
          },
        ],
      })
    case issuer + '/revoke':
      assert.equal(options.body.get('token'), 'fake-refresh')
      return new Response('OK')
    case 'https://api.openai.com/v1/models':
      assert.equal(
        new Headers(options.headers).get('authorization'),
        'Bearer fake-access',
      )
      return Response.json({
        models: [{ slug: 'demo', display_name: 'Demo', visibility: 'list' }],
      })
    case 'https://api.openai.com/v1/responses': {
      const headers = new Headers(options.headers)
      assert.equal(headers.get('authorization'), 'Bearer fake-access')
      assert.equal(headers.get('openai-project'), null)
      assert.equal(headers.get('openai-organization'), null)
      const data = JSON.parse(options.body)
      assert.equal(data.store, false)
      assert.equal(data.model, 'demo')
      if (requests++ > 0)
        return Response.json(
          { error: { code: 'subscription_sharing_usage_limit_exceeded' } },
          { status: 429 },
        )
      return new Response(
        'data: {"type":"response.output_text.delta","delta":"Halo!"}\n\ndata: {"type":"response.completed"}\n\n',
        { headers: { 'content-type': 'text/event-stream' } },
      )
    }
    default:
      throw new Error('no external requests')
  }
}
