import { timingSafeEqual } from 'node:crypto';
import { database, json, orderPattern, readSettings, registerBot, site, telegram } from '../server/telegram-stars.mjs';

const storeUrl=site+'/?stars=store';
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

function purchase(settings,action,order,payer,{amount=null,currency=null,receipt=null}={}) {
  return database(settings,'skylon_stars_purchase',{
    p_action:action,p_order:order,p_payer:payer,p_stars:amount,p_currency:currency,p_receipt:receipt
  });
}

async function confirmCheckout(settings, query) {
  const order=orderPattern.exec(query.invoice_payload||'')?.[1];
  let accepted=false;
  if (settings.available && order && query.currency==='XTR' && Number.isSafeInteger(query.total_amount) &&
      Number.isSafeInteger(query.from?.id)) {
    try {
      const result=await purchase(settings,'checkout',order,query.from.id,{
        amount:query.total_amount,currency:query.currency,receipt:query.id
      });
      accepted=result.state==='ok';
    } catch (error) {
      console.error('Telegram Stars pre-checkout:',error.message);
    }
  }
  await telegram(settings.token,'answerPreCheckoutQuery',{
    pre_checkout_query_id:query.id,ok:accepted,...(accepted?{}:{error_message:checkoutError})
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
  const charge=message.successful_payment;
  if (charge) {
    const order=orderPattern.exec(charge.invoice_payload||'')?.[1];
    if (!order || charge.currency!=='XTR' || !Number.isSafeInteger(charge.total_amount)) return;
    const result=await purchase(settings,'credit',order,payer,{
      amount:charge.total_amount,currency:charge.currency,receipt:charge.telegram_payment_charge_id
    });
    if (result.state!=='paid') {
      console.error('Telegram Stars confirmed payment needs review:',order);
      await send('Telegram подтвердил платёж. Передайте этот номер заказа в поддержку SKYLON для проверки.\n'+order,
        button('Поддержка SKYLON',supportUrl));
    } else if (result.notify) {
      await send('Оплата прошла успешно. Начислено '+formatted(result.sc)+' SC.',
        button('Вернуться в SKYLON',site+'/?stars=paid&order='+order));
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
      await send('Skycoin используется в SKYLON. Цена пакета указана в счёте в Telegram Stars. Skycoin зачисляется на аккаунт, который создал заказ. Ошибочные списания и возвраты рассматривает поддержка. Команда /paysupport.',
        button('Условия SKYLON',site+'/legal/documents/offer.txt'));
      break;
    case '/start': {
      const order=orderPattern.exec(payload||'')?.[1];
      if (!settings.available) {
        await send('Оплата Stars в SKYLON пока недоступна.',button('Магазин Skycoin',storeUrl));
        break;
      }
      if (!order) {
        await send('Выберите пакет Skycoin в магазине SKYLON, чтобы получить счёт.',button('Магазин Skycoin',storeUrl));
        break;
      }
      const result=await purchase(settings,'bind',order,payer);
      if (result.state==='ready') {
        const title=formatted(result.sc)+' Skycoin';
        await telegram(settings.token,'sendInvoice',{
          chat_id:payer,title,
          description:'Пополнение баланса SKYLON на '+formatted(result.sc)+' SC. Условия: /terms. Поддержка: /paysupport.',
          payload:'sc_'+order,start_parameter:'sc_'+order,provider_token:'',currency:'XTR',
          prices:[{label:title,amount:result.stars}]
        });
      } else {
        const message=result.state==='paid'?'Этот заказ уже оплачен.':checkoutError;
        await send(message,button('Магазин Skycoin',storeUrl));
      }
      break;
    }
  }
}
