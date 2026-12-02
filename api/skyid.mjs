import { randomBytes } from 'node:crypto';
import { database, json, readSettings, viewer } from '../server/telegram-stars.mjs';
import { authPassword, authRequest, codeHash, networkHash, proofHash, skyIdConfigured, skyIdPattern, ticketPattern } from '../server/skyid.mjs';

const errors = { invalid: 400, unlinked: 404, taken: 409, expired: 410, locked: 429, limited: 429, waiting: 409, code: 400, credentials: 401 };
const fail = (error, status = errors[error] || 503) => json({ error }, status);
const modes = new Set(['login', 'register', 'link']);
const validPassword = (value, mode) => typeof value === 'string' && value.length >= (mode === 'register' ? 8 : 6) && value.length <= 256;

async function start(request, settings, body, owner) {
  if (body.mode !== 'link' && (typeof body.skyid !== 'string' || !skyIdPattern.test(body.skyid))) return fail('invalid');
  const proof = randomBytes(32).toString('base64url');
  const address = request.headers.get('x-vercel-forwarded-for') || request.headers.get('x-forwarded-for') || 'unknown';
  const result = await database(settings, 'skylon_skyid_start', {
    p_mode: body.mode, p_skyid: body.mode === 'link' ? null : body.skyid, p_owner: owner,
    p_proof: proofHash(proof), p_network: networkHash(settings, address)
  });
  if (result.state === 'linked') return json({ linked: true });
  if (result.state !== 'ready' || !ticketPattern.test(result.id || '')) return fail(result.state === 'ready' ? 'unavailable' : result.state);
  return json({ ticket: result.id, proof, url: `https://t.me/${settings.username}?start=sid_${result.id}` }, 201);
}

async function finish(settings, body, owner) {
  if (typeof body.ticket !== 'string' || !ticketPattern.test(body.ticket) || typeof body.proof !== 'string' ||
    !/^[A-Za-z0-9_-]{43}$/.test(body.proof) || typeof body.code !== 'string' || !/^\d{6}$/.test(body.code) ||
    (body.mode !== 'link' && !validPassword(body.password, body.mode))) return fail('invalid');
  const verified = await database(settings, 'skylon_skyid_verify', {
    p_id: body.ticket, p_proof: proofHash(body.proof), p_code_hash: codeHash(settings, body.ticket, body.code), p_owner: owner
  });
  if (verified.state === 'linked' && body.mode === 'link') return json({ linked: true });
  if (verified.state !== body.mode || body.mode === 'link') return fail(verified.state);

  const password = authPassword(body.password, verified.salt);
  let expectedId = verified.owner;
  if (body.mode === 'register') {
    if (!verified.salt || !verified.email) return fail('unavailable');
    const user = await authRequest(settings, 'admin/users', {
      email: verified.email, password, email_confirm: true,
      user_metadata: { nickname: verified.skyid }, app_metadata: { skylon_skyid_enrollment: body.ticket }
    });
    if (!user.ok || !user.data?.id) return fail(user.status === 429 ? 'limited' : 'registration');
    expectedId = user.data.id;
  }
  const session = await authRequest(settings, 'token?grant_type=password', { email: verified.email, password });
  if (session.status === 429) return fail('limited');
  if (!session.ok) return fail([400,401,403,422].includes(session.status) ? 'credentials' : 'unavailable');
  if (!expectedId || session.data?.user?.id !== expectedId || !session.data.access_token || !session.data.refresh_token) return fail('unavailable');
  return json({ skyid: verified.skyid, access_token: session.data.access_token, refresh_token: session.data.refresh_token });
}

export default {
  async fetch(request) {
    if (request.method !== 'POST') return json({ error: 'method' }, 405, { allow: 'POST' });
    const settings = readSettings();
    if (!skyIdConfigured(settings)) return fail('unavailable');
    try {
      const raw = await request.text();
      if (raw.length > 4096) return fail('invalid');
      const body = JSON.parse(raw);
      if (!modes.has(body?.mode) || !['start', 'finish'].includes(body.action)) return fail('invalid');
      const owner = body.mode === 'link' ? await viewer(request, settings) : null;
      if (body.mode === 'link' && !owner) return fail('auth', 401);
      return await (body.action === 'start' ? start(request, settings, body, owner) : finish(settings, body, owner));
    } catch (error) {
      if (error instanceof SyntaxError) return fail('invalid');
      console.error('SkyID request failed');
      return fail('unavailable');
    }
  }
};
