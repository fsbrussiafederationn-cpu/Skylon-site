import { site, webhookSecretPattern } from '../server/telegram-stars.mjs';

const secret=process.env.TELEGRAM_STARS_WEBHOOK_SECRET;

try {
  if (!webhookSecretPattern.test(secret||'')) throw new Error('Задайте TELEGRAM_STARS_WEBHOOK_SECRET.');
  const response=await fetch(site+'/api/telegram-stars-webhook',{
    method:'POST',
    headers:{'content-type':'application/json','x-telegram-bot-api-secret-token':secret},
    body:JSON.stringify({operation:'register'}),
    signal:AbortSignal.timeout(25000)
  });
  const result=await response.json().catch(()=>null);
  if (!response.ok || !result?.ok) {
    throw new Error('Подключение не подтверждено. Проверьте переменные Production, миграцию и логи вебхука в Vercel.');
  }
  console.log('Вебхук @'+result.username+' подключён к SKYLON.');
} catch (error) {
  console.error(error.message);
  process.exitCode=1;
}
