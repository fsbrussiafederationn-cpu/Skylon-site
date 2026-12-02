import { createHash, createHmac } from 'node:crypto';
import { botNamePattern, database } from './telegram-stars.mjs';

export const skyIdPattern = /^[A-Za-z0-9]{1,32}$/;
export const ticketPattern = /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/;
const botPattern = /^sid_([0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12})$/;

export const skyIdConfigured = settings => settings.database && settings.botTokenValid && settings.secretValid && botNamePattern.test(settings.username || '');
export const proofHash = proof => createHash('sha256').update(proof).digest('hex');
const signature = (settings, kind, value) => createHmac('sha256', settings.token).update(`skylon-skyid:${kind}:${value}`).digest();
export const networkHash = (settings, address) => signature(settings, 'network', address).toString('hex');
export const codeHash = (settings, ticket, code) => signature(settings, 'validate', `${ticket}:${code}`).toString('hex');

export async function handleSkyIdBot(settings, payload, telegramId, send) {
  const match = botPattern.exec(payload || '');
  if (!match) return false;
  if (!skyIdConfigured(settings)) {
    await send('Вход по SkyID временно недоступен.');
    return true;
  }
  const id = match[1];
  const code = String(signature(settings, 'code', id).readUInt32BE() % 1000000).padStart(6, '0');
  const result = await database(settings, 'skylon_skyid_bot', {
    p_id: id, p_telegram: telegramId, p_code_hash: codeHash(settings, id, code)
  });
  const messages = {
    chat: 'Открой ссылку с Telegram-аккаунта, привязанного к этому SkyID.',
    limited: 'Слишком много запросов. Попробуй через несколько минут.'
  };
  await send(result.state === 'ready'
    ? `Код SKYLON для ${result.skyid}: ${code}\n\nВведи его в той вкладке SKYLON, где запросил код. Код действует до истечения восьми минут с начала запроса. Никому его не передавай.`
    : messages[result.state] || 'Ссылка устарела. Запроси новый код на сайте SKYLON.');
  return true;
}

export function authPassword(password, salt) {
  return salt ? createHmac('sha256', Buffer.from(salt, 'hex')).update(password).digest('base64url') : password;
}

export async function authRequest(settings, path, body) {
  const key = settings.databaseKey;
  const headers = { apikey: key, 'content-type': 'application/json' };
  if (!key.startsWith('sb_secret_')) headers.authorization = `Bearer ${key}`;
  const response = await fetch(`${settings.databaseUrl}/auth/v1/${path}`, {
    method: 'POST', headers, body: JSON.stringify(body), signal: AbortSignal.timeout(4200)
  });
  return { status: response.status, ok: response.ok, data: await response.json().catch(() => null) };
}
