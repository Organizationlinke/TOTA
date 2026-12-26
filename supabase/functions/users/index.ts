import { createClient } from 'npm:@supabase/supabase-js@2'

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}

const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, 'Content-Type': 'application/json' },
  })

function secretKey(): string {
  const keys = Deno.env.get('SUPABASE_SECRET_KEYS')
  if (keys) {
    const parsed = JSON.parse(keys)
    if (parsed.default) return parsed.default
  }
  return Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (req.method !== 'POST') return reply({ error: 'bad_request' }, 405)

  const token = req.headers.get('Authorization') ?? ''
  const url = Deno.env.get('SUPABASE_URL')!
  const auth = { persistSession: false, autoRefreshToken: false }

  const caller = createClient(url, req.headers.get('apikey') ?? '', {
    auth,
    global: { headers: { Authorization: token } },
  })
  const { data: admin, error: denied } = await caller.rpc('is_admin')
  if (denied || admin !== true) return reply({ error: 'not_allowed' }, 403)

  const { data: me } = await caller.auth.getUser(token.replace(/^Bearer\s+/i, ''))
  if (!me?.user) return reply({ error: 'not_allowed' }, 403)

  let body: Record<string, unknown>
  try {
    body = await req.json()
  } catch {
    return reply({ error: 'bad_request' }, 400)
  }

  const service = createClient(url, secretKey(), { auth })
  const id = String(body.id ?? '')
  const password = String(body.password ?? '')

  if (body.action === 'create') {
    const email = String(body.email ?? '').trim()
    if (!email.includes('@')) return reply({ error: 'bad_email' }, 400)
    if (password.length < 8) return reply({ error: 'weak_password' }, 400)
    const { data, error } = await service.auth.admin.createUser({ email, password, email_confirm: true })
    if (error) return reply({ error: error.code ?? 'failed' }, 400)
    return reply({ id: data.user.id })
  }

  if (body.action === 'password' || body.action === 'update') {
    const email = String(body.email ?? '').trim()
    const changes: { email?: string; email_confirm?: boolean; password?: string } = {}
    if (email) {
      if (!email.includes('@')) return reply({ error: 'bad_email' }, 400)
      changes.email = email
      changes.email_confirm = true
    }
    if (password || body.action === 'password') {
      if (password.length < 8) return reply({ error: 'weak_password' }, 400)
      changes.password = password
    }
    if (Object.keys(changes).length === 0) return reply({ error: 'bad_request' }, 400)
    const { error } = await service.auth.admin.updateUserById(id, changes)
    return error ? reply({ error: error.code ?? 'failed' }, 400) : reply({ id })
  }

  if (body.action === 'delete') {
    if (id === me.user.id) return reply({ error: 'self_lock' }, 400)
    const { error } = await service.auth.admin.deleteUser(id)
    return error ? reply({ error: error.code ?? 'failed' }, 400) : reply({ id })
  }

  return reply({ error: 'bad_request' }, 400)
})
