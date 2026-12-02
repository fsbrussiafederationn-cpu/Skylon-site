import { timingSafeEqual } from 'node:crypto';
import { database, json, orderPattern, promoOrderPattern, readSettings, registerBot, site, telegram } from '../server/telegram-stars.mjs';

const storeUrl=site+'/?stars=store';
const promoUrl=site+'/?promo=store';
const supportUrl='https://t.me/Angelinaskylona';
const checkoutError='Заказ недоступен. Создайте новый заказ в магазине SKYLON.';
const formatted=value=>Number(value).toLocaleString('ru-RU');
const button=(text,url)=>({inline_keyboard:[[{text,url}]]});

export default {
  async fetch(request) {
    if (request.method!=='POST') return json({ok:false},405,{allow:'POST'});
    const settings=readSettings();
    if (!settings.secretValid) {
      console.error('Telegram Stars webhook secret is missing or invalid');
      return json({ok:false},503);
    }
    const received=request.headers.get('x-telegram-bot-api-secret-token')||'';
    const expected=Buffer.from(settings.secret);
    const supplied=Buffer.from(received);
    if (expected.length!==supplied.length || !timingSafeEqual(expected,supplied)) return json({ok:false},403);
    const update=await request.json().catch(()=>null);
    if (update?.operation==='status') {
      const packs=settings.database ? await database(settings,'skylon_stars_catalog').catch(()=>null) : null;
      return json({
        botTokenPresent:!!settings.token,botTokenValid:settings.botTokenValid,
        databaseConfigured:settings.database,migrationReady:Array.isArray(packs) && packs.length>0,
        enabled:settings.available
      });
    }
    if (!settings.botTokenValid) return json({ok:false,error:'bot_token'},503);
    if (update?.operation==='register') {
      try {
        return json(await registerBot(settings));
      } catch (error) {
        console.error('Telegram Stars setup:',error.message);
        return json({ok:false},503);
      }
    }
    if (!update || !Number.isSafeInteger(update.update_id)) return json({ok:false},400);

    try {
      if (update.pre_checkout_query) await confirmCheckout(settings,update.pre_checkout_query);
      else if (update.message?.chat?.type==='private') await onMessage(settings,update.message);
      return json({ok:true});
    } catch (error) {
      console.error('Telegram Stars webhook:',update.update_id,error.message);
      return json({ok:false},503);
    }
  }
};

function parseOrder(payload) {
  const promo=promoOrderPattern.exec(payload||'');
  if (promo) return {id:promo[1],promo:true};
  const skycoin=orderPattern.exec(payload||'');
  return skycoin?{id:skycoin[1],promo:false}:null;
}

function purchase(settings,action,order,payer,{amount=null,currency=null,receipt=null}={}) {
  return database(settings,order.promo?'skylon_promo_purchase':'skylon_stars_purchase',{
    p_action:action,p_order:order.id,p_payer:payer,p_stars:amount,p_currency:currency,p_receipt:receipt
  });
}

async function confirmCheckout(settings, query) {
  const order=parseOrder(query.invoice_payload);
  let accepted=false, denial=checkoutError;
  if (settings.available && order && query.currency==='XTR' && Number.isSafeInteger(query.total_amount) &&
      Number.isSafeInteger(query.from?.id)) {
    try {
      const result=await purchase(settings,'checkout',order,query.from.id,{
        amount:query.total_amount,currency:query.currency,receipt:query.id
      });
      accepted=result.state==='ok';
      if (result.state==='sold_out') denial='Свободные промокоды закончились. Списания не будет.';
    } catch (error) {
      console.error('Telegram Stars pre-checkout:',error.message);
    }
  }
  await telegram(settings.token,'answerPreCheckoutQuery',{
    pre_checkout_query_id:query.id,ok:accepted,...(accepted?{}:{error_message:denial})
  }).catch(error=>{
    if (error.code!=='expired_query') throw error;
  });
}

async function onMessage(settings,message) {
  const payer=message.from?.id;
  if (!Number.isSafeInteger(payer) || payer!==message.chat.id) return;
  const send=(text,markup)=>telegram(settings.token,'sendMessage',{
    chat_id:payer,text,reply_markup:markup
  });
  const refund=message.refunded_payment;
  if (refund) {
    const order=parseOrder(refund.invoice_payload);
    if (order?.promo) await purchase(settings,'refunded',order,payer,{receipt:refund.telegram_payment_charge_id});
    return;
  }
  const charge=message.successful_payment;
  if (charge) {
    const order=parseOrder(charge.invoice_payload);
    if (!order || charge.currency!=='XTR' || !Number.isSafeInteger(charge.total_amount)) return;
    const result=await purchase(settings,'credit',order,payer,{
      amount:charge.total_amount,currency:charge.currency,receipt:charge.telegram_payment_charge_id
    });
    if (order.promo && ['refund_pending','refunded'].includes(result.state)) {
      if (result.state==='refund_pending') {
        await telegram(settings.token,'refundStarPayment',{
          user_id:payer,telegram_payment_charge_id:charge.telegram_payment_charge_id
        }).catch(error=>{ if (error.code!=='already_refunded') throw error; });
        await purchase(settings,'refunded',order,payer,{receipt:charge.telegram_payment_charge_id});
      }
      if (result.notify) {
        await send('Промокод не удалось выдать. 99 ⭐ возвращены.',button('Магазин промокодов',promoUrl));
        await purchase(settings,'notified',order,payer,{receipt:charge.telegram_payment_charge_id});
      }
    } else if (result.state!=='paid') {
      console.error('Telegram Stars confirmed payment needs review:',order.id);
      await send('Telegram подтвердил платёж. Передайте этот номер заказа в поддержку SKYLON для проверки.\n'+order.id,
        button('Поддержка SKYLON',supportUrl));
    } else if (result.notify) {
      if (order.promo) {
        await send('Оплата прошла успешно. Промокод ждёт тебя в уведомлениях SKYLON.',
          button('Открыть уведомления',site+'/?promo=paid'));
      } else {
        await send('Оплата прошла успешно. Начислено '+formatted(result.sc)+' SC.',
          button('Вернуться в SKYLON',site+'/?stars=paid&order='+order.id));
      }
      await purchase(settings,'notified',order,payer,{receipt:charge.telegram_payment_charge_id});
    }
    return;
  }

  const [command,payload]=message.text?.trim().split(/\s+/,2)||[];
  switch (command?.split('@')[0]) {
    case '/paysupport':
      await send('Пришлите поддержке номер заказа и чек из Telegram. Номер заказа есть в истории покупок SKYLON.',
        button('Поддержка SKYLON',supportUrl));
      break;
    case '/terms':
      await send('Skycoin используется в SKYLON. Цена пакета указана в счёте в Telegram Stars. Skycoin зачисляется на аккаунт, который создал заказ. Промокод Standoff 2 доставляется в уведомления аккаунта SKYLON после оплаты 99 ⭐. Ошибочные списания и возвраты рассматривает поддержка. Команда /paysupport.',
        button('Условия SKYLON',site+'/legal/documents/offer.txt'));
      break;
    case '/start': {
      const order=parseOrder(payload);
      const target=order?.promo?promoUrl:storeUrl;
      const label=order?.promo?'Магазин промокодов':'Магазин Skycoin';
      if (!settings.available) {
        await send('Оплата Stars в SKYLON пока недоступна.',button(label,target));
        break;
      }
      if (!order) {
        await send('Выберите пакет Skycoin в магазине SKYLON, чтобы получить счёт.',button(label,target));
        break;
      }
      const result=await purchase(settings,'bind',order,payer);
      if (result.state==='ready') {
        const title=order.promo?'Промокод Standoff 2':formatted(result.sc)+' Skycoin';
        const invoicePayload=(order.promo?'pc_':'sc_')+order.id;
        await telegram(settings.token,'sendInvoice',{
          chat_id:payer,title,
          description:order.promo?'Один промокод в уведомлениях SKYLON. Поддержка: /paysupport.':
            'Пополнение баланса SKYLON на '+formatted(result.sc)+' SC. Условия: /terms. Поддержка: /paysupport.',
          payload:invoicePayload,start_parameter:invoicePayload,provider_token:'',currency:'XTR',
          prices:[{label:title,amount:result.stars}]
        });
      } else {
        const message=result.state==='paid'?'Этот заказ уже оплачен.':
          result.state==='sold_out'?'Свободные промокоды закончились.':checkoutError;
        await send(message,button(label,target));
      }
      break;
    }
  }
}
