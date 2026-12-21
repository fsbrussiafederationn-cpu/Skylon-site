import { createHmac, timingSafeEqual } from 'node:crypto';
import { json, site, telegram } from './telegram-stars.mjs';

const endpoint='https://chess-registry-d0f74b8492.vercel.app/api/stars';
const plans=new Map([[100,'Gold'],[599,'Platinum'],[1000,'Brilliant']]);
const expired='Счёт недействителен. Создайте новый в разделе «Премиум» приложения «Шахматы».';
const bot='skystarmediabot';
const key=()=>process.env.CHESS_STARS_BRIDGE_SECRET;
const configured=()=>/^[0-9a-f]{64}$/.test(key()||'');
const sign=value=>createHmac('sha256',key()).update(value).digest('hex');

async function relay(event) {
  const time=String(Date.now());
  const body=JSON.stringify(event);
  const response=await fetch(endpoint,{
    method:'POST', redirect:'error', cache:'no-store', signal:AbortSignal.timeout(4800),
    headers:{
      'content-type':'application/json','x-chess-time':time,
      'x-chess-signature':sign('chess-stars:v1:'+time+':'+body)
    },body
  });
  if (!response.ok) throw new Error('Chess payment service unavailable');
  return response.json();
}

// A signed, read-only readiness check. Input can never select a bot operation,
// query a buyer, replace the webhook or send anything to a Telegram chat.
export async function checkChessBridge(settings,request) {
  const time=request.headers.get('x-chess-time');
  const proof=request.headers.get('x-chess-probe');
  if (!configured() || !/^\d{13}$/.test(time||'') || Math.abs(Date.now()-Number(time))>900000 ||
      !/^[0-9a-f]{64}$/.test(proof||'') ||
      !timingSafeEqual(Buffer.from(proof),Buffer.from(sign('chess-stars-probe:v1:'+time)))) {
    return json({ok:false},403);
  }
  if (!settings.botTokenValid || !settings.secretValid) return json({ok:false},503);
  const [me,hook,peer]=await Promise.all([
    telegram(settings.token,'getMe').catch(()=>null),
    telegram(settings.token,'getWebhookInfo').catch(()=>null),
    relay({action:'probe'}).catch(()=>null)
  ]);
  const allowed=hook?.allowed_updates;
  return json({
    bot:me?.username?.toLowerCase()===bot && settings.username?.toLowerCase()===bot,
    webhook:hook?.url===site+'/api/telegram-stars-webhook',
    updates:!!hook && (!allowed?.length || ['message','pre_checkout_query'].every(t=>allowed.includes(t))),
    peer:peer?.decision==='ready', checkout:peer?.checkout===true, store:settings.available
  });
}

export async function handleChess(settings,update) {
  const q=update.pre_checkout_query;
  const m=update.message;
  const paid=m?.successful_payment;
  const refunded=m?.refunded_payment;
  const command=typeof m?.text==='string' && /^\/start(?:@Skystarmediabot)?\s+(chess_[0-9a-f]{40})$/i.exec(m.text.trim());
  const fields=q||paid||refunded;
  const payload=fields ? fields.invoice_payload : command?.[1];
  if (typeof payload!=='string' || !/^chess_[0-9a-f]{40}$/.test(payload)) return false;
  const buyer=q ? q.from?.id : m?.from?.id;
  if (!Number.isSafeInteger(buyer) || buyer<=0 || (!q && (m.chat?.type!=='private' ||
      m.chat.id!==buyer || m.forward_origin || m.forward_date || m.via_bot))) return true;
  if (!configured() || settings.username?.toLowerCase()!==bot) throw new Error('Chess billing configuration missing');

  // Never send the raw Telegram update, user profile or bot credentials to the registry.
  const event={action:q?'check':paid?'paid':refunded?'refunded':'invoice',buyer,payload};
  if (fields) {
    event.amount=fields.total_amount;
    event.currency=fields.currency;
    if (q) event.query=q.id;
    else event.charge=fields.telegram_payment_charge_id;
  }
  const {decision,amount}=await relay(event);
  const send=text=>telegram(settings.token,'sendMessage',{chat_id:buyer,text});
  if (q) {
    const ok=decision==='accept' && q.currency==='XTR' && plans.has(q.total_amount);
    await telegram(settings.token,'answerPreCheckoutQuery',{
      pre_checkout_query_id:q.id,ok,...(!ok && {error_message:expired})
    }).catch(error=>{ if (error.code!=='expired_query') throw error; });
  } else if (paid) {
    if (decision==='refund') {
      await telegram(settings.token,'refundStarPayment',{
        user_id:buyer,telegram_payment_charge_id:paid.telegram_payment_charge_id
      }).catch(error=>{ if (error.code!=='already_refunded') throw error; });
      await send('Счёт устарел или подписка изменилась. Звёзды возвращены. Откройте «Премиум» в «Шахматах».');
    } else if (decision==='applied') {
      await send('Оплата получена. Подписка активна! Вернитесь в «Шахматы» и обновите раздел «Премиум».');
    } else if (decision!=='duplicate') throw new Error('Unknown chess payment status');
  } else if (refunded) {
    if (decision!=='recorded') throw new Error('Chess refund not recorded');
  } else if (decision==='invoice' && plans.has(amount)) {
    const label='Шахматы · '+plans.get(amount);
    await telegram(settings.token,'sendInvoice',{
      chat_id:buyer,title:label,payload,start_parameter:payload,protect_content:true,
      description:'Один месяц подписки '+plans.get(amount)+' для профиля, который создал заказ. Без автопродления. Поддержка /paysupport.',
      currency:'XTR',provider_token:'',prices:[{label,amount}]
    });
  } else await send(expired);
  return true;
}
