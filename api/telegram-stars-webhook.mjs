import { checkChessBridge, handleChess } from '../server/chess-stars.mjs';
import { handleGameUpdate } from '../server/quiet-shift-store.mjs';
import { timingSafeEqual } from 'node:crypto';
import { database, json, orderPattern, promoOrderPattern, rulerOrderPattern, readSettings, registerBot, site, telegram } from '../server/telegram-stars.mjs';

const storeUrl=site+'/?stars=store';
const promoUrl=site+'/?promo=store';
const rulerUrl=site+'/?ruler=store';
const battlePassUrl=site+'/?ruler=pass';
const supportUrl='https://t.me/Angelinaskylona';
const checkoutError='Заказ недоступен. Создайте новый заказ в магазине SKYLON.';
const formatted=value=>Number(value).toLocaleString('ru-RU');
const button=(text,url)=>({inline_keyboard:[[{text,url}]]});

export default {
  async fetch(request) {
    if (request.method!=='POST') return json({ok:false},405,{allow:'POST'});
    const settings=readSettings();
    if (request.headers.has('x-chess-probe')) return checkChessBridge(settings,request);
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
      if (await handleChess(settings,update)) return json({ok:true});
      if (await handleGameUpdate(settings,update)) return json({ok:true});
      if (update.pre_checkout_query) await confirmCheckout(settings,update.pre_checkout_query);
      else if (update.message?.chat?.type==='private') await onMessage(settings,update.message);
      return json({ok:true});
    } catch (error) {
      console.error('Telegram Stars webhook:',update.update_id,error.message);
      return json({ok:false},503);
    }
  }
};

const stores={
  sc:{pattern:orderPattern,rpc:'skylon_stars_purchase',url:storeUrl,label:'Магазин Skycoin'},
  pc:{pattern:promoOrderPattern,rpc:'skylon_promo_purchase',url:promoUrl,label:'Магазин промокодов'},
  rc:{pattern:rulerOrderPattern,rpc:'skylon_ruler_purchase',url:rulerUrl,label:'Магазин Rulercoin'}
};

function parseOrder(payload) {
  if (typeof payload!=='string') return null;
  const kind=payload.slice(0,2);
  const store=Object.hasOwn(stores,kind)?stores[kind]:null;
  const match=store?.pattern.exec(payload);
  return match?{id:match[1],kind,store}:null;
}

function purchase(settings,action,order,payer,{amount=null,currency=null,receipt=null}={}) {
  return database(settings,order.store.rpc,{
    p_action:action,p_order:order.id,p_payer:payer,p_stars:amount,p_currency:currency,p_receipt:receipt
  });
}

function invoiceProduct(order,result) {
  if (order.kind==='pc') return ['Промокод Standoff 2','Один промокод в уведомлениях SKYLON. Поддержка: /paysupport.'];
  if (order.kind==='rc') return result.rc===0
    ? ['Battle Pass+','Премиальная дорожка сезона «Зимняя орбита» в SKYLON. Поддержка: /paysupport.']
    : [formatted(result.rc)+' Rulercoin','Пополнение баланса SKYLON на '+formatted(result.rc)+' RC. Поддержка: /paysupport.'];
  return [formatted(result.sc)+' Skycoin',
    'Пополнение баланса SKYLON на '+formatted(result.sc)+' SC. Условия: /terms. Поддержка: /paysupport.'];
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
    if (order && order.kind!=='sc') await purchase(settings,'refunded',order,payer,{receipt:refund.telegram_payment_charge_id});
    return;
  }
  const charge=message.successful_payment;
  if (charge) {
    const order=parseOrder(charge.invoice_payload);
    if (!order || charge.currency!=='XTR' || !Number.isSafeInteger(charge.total_amount)) return;
    const result=await purchase(settings,'credit',order,payer,{
      amount:charge.total_amount,currency:charge.currency,receipt:charge.telegram_payment_charge_id
    });
    if (order.kind!=='sc' && ['refund_pending','refunded'].includes(result.state)) {
      if (result.state==='refund_pending') {
        await telegram(settings.token,'refundStarPayment',{
          user_id:payer,telegram_payment_charge_id:charge.telegram_payment_charge_id
        }).catch(error=>{ if (error.code!=='already_refunded') throw error; });
        await purchase(settings,'refunded',order,payer,{receipt:charge.telegram_payment_charge_id});
      }
      if (result.notify) {
        const text=order.kind==='pc'?'Промокод не удалось выдать. 99 ⭐ возвращены.':
          'Заказ не удалось выдать. '+formatted(result.stars)+' ⭐ возвращены.';
        await send(text,button(order.store.label,order.store.url));
        await purchase(settings,'notified',order,payer,{receipt:charge.telegram_payment_charge_id});
      }
    } else if (result.state!=='paid') {
      console.error('Telegram Stars confirmed payment needs review:',order.id);
      await send('Telegram подтвердил платёж. Передайте этот номер заказа в поддержку SKYLON для проверки.\n'+order.id,
        button('Поддержка SKYLON',supportUrl));
    } else if (result.notify) {
      if (order.kind==='pc') {
        await send('Оплата прошла успешно. Промокод ждёт тебя в уведомлениях SKYLON.',
          button('Открыть уведомления',site+'/?promo=paid'));
      } else if (order.kind==='rc') {
        await send(result.rc===0?'Оплата прошла успешно. Battle Pass+ подключён.':
          'Оплата прошла успешно. Начислено '+formatted(result.rc)+' RC.',
          button('Вернуться в SKYLON',result.rc===0?battlePassUrl:rulerUrl));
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
      await send('Пришлите поддержке номер заказа и чек из Telegram. Номер заказа есть в истории покупок SKYLON. Для подписки в «Шахматах» укажите тариф и приложите квитанцию Telegram Stars.',
        button('Поддержка SKYLON',supportUrl));
      break;
    case '/terms':
      await send('Skycoin используется в SKYLON. Цена пакета указана в счёте в Telegram Stars. Skycoin зачисляется на аккаунт, который создал заказ. Промокод Standoff 2 доставляется в уведомления аккаунта SKYLON после оплаты 99 ⭐. Rulercoin и Battle Pass+ зачисляются на аккаунт SKYLON, который создал заказ. Модели персонажей «Тихой смены» стоят 1500 ⭐ каждая и выдаются в тот профиль игры, который создал заказ. Подписки в «Шахматах» действуют один календарный месяц без автопродления и выдаются профилю, в котором оформлен заказ. Ошибочные списания и возвраты рассматривает поддержка. Команда /paysupport.',
        button('Условия SKYLON',site+'/legal/documents/offer.txt'));
      break;
    case '/start': {
      const order=parseOrder(payload);
      const {url:target,label}=order?.store||stores.sc;
      if (!settings.available) {
        await send('Оплата Stars в SKYLON пока недоступна.',button(label,target));
        break;
      }
      if (!order) {
        await send('Выберите покупку на сайте SKYLON, чтобы получить счёт.',button(label,target));
        break;
      }
      const result=await purchase(settings,'bind',order,payer);
      if (result.state==='ready') {
        const [title,description]=invoiceProduct(order,result);
        const invoicePayload=order.kind+'_'+order.id;
        await telegram(settings.token,'sendInvoice',{
          chat_id:payer,title,description,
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
