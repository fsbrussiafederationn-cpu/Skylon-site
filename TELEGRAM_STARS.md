# Оплата Skycoin в Telegram Stars

| Пакет | Цена |
| --- | ---: |
| 100 SC | 99 ⭐ |
| 500 SC | 480 ⭐ |
| 1 000 SC | 890 ⭐ |

Магазин создаёт заказ для текущего аккаунта SKYLON и открывает Telegram-бота. Бот отправляет счёт в Stars. После подтверждения Telegram заказ и баланс обновляются в одной транзакции. При повторной доставке подтверждения баланс второй раз не меняется.

## Подключение

1. Создать нового бота командой `/newbot` у [@BotFather](https://t.me/BotFather).
2. Применить [миграцию Telegram Stars](supabase/migrations/202612020023_telegram_stars.sql) к базе SKYLON через Supabase SQL Editor или обычный процесс применения миграций проекта.
3. В переменных среды **Production** проекта SKYLON в Vercel задать:

   | Переменная | Значение |
   | --- | --- |
   | `SUPABASE_URL` | `https://tecqxmhcahupuwxqphqg.supabase.co` |
   | `SUPABASE_SERVICE_ROLE_KEY` | Серверный ключ Supabase с ролью `service_role` |
   | `TELEGRAM_STARS_BOT_TOKEN` | Токен, выданный BotFather |
   | `TELEGRAM_STARS_BOT_USERNAME` | Имя бота без `@` |
   | `TELEGRAM_STARS_WEBHOOK_SECRET` | Случайная строка. Можно получить командой `openssl rand -hex 32` |

4. Повторно развернуть Production. Запустить `node scripts/register-telegram-stars.mjs` в среде с переменной `TELEGRAM_STARS_WEBHOOK_SECRET`. Токен бота остаётся в Vercel. Скрипт проверит миграцию, имя бота и настроит вебхук и команды Telegram.
5. Задать в Production `TELEGRAM_STARS_ENABLED=true` и повторно развернуть проект. До включения магазин показывает статус недоступности и бот отклоняет новые оплаты.

Токен, серверный ключ и секрет вебхука хранятся на сервере. В запросах от сайта используется только токен сессии того пользователя, который создаёт заказ.

Команда `/paysupport` направляет покупателя в поддержку SKYLON. Номер заказа виден в истории покупок. Команда `/terms` показывает условия покупки и ссылку на документ SKYLON.

[Документация Telegram Stars](https://core.telegram.org/bots/payments-stars)
