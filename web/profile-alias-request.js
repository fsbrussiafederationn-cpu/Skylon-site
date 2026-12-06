const messages = {
  invalid:'Введи от 1 до 32 латинских букв, цифр или знаков подчёркивания.',
  taken:'Это имя уже занято.',
  auth:'Войди в SKYLON ещё раз.',
  forbidden:'У этого аккаунта нет доступа к операции.',
  profile:'Аккаунт получателя не найден.',
  rename:'Не удалось сменить основной username.',
  preview_config:'Выдача имён доступна на основном сайте skylon-orpin.vercel.app.',
  service_config:'Не настроено подключение сервера к реестру имён.',
  session_unavailable:'Сайт не смог проверить сеанс. Обнови страницу и попробуй ещё раз.',
  database_unavailable:'База профилей не ответила. Попробуй выдать имя ещё раз.',
  registry_unavailable:'Хранилище коллекционных имён не подтвердило запись. Повторная выдача того же имени безопасна.'
};

export async function postProfileAlias(client, body, primary = false) {
  const {data} = await client.auth.getSession();
  const token = data?.session?.access_token;
  if (!token) throw Error(messages.auth);
  for (let attempt = 0; attempt < 2; attempt++) {
    let response;
    try {
      response = await fetch('/api/profile-aliases' + (primary ? '?action=primary' : ''), {
        method:'POST', headers:{authorization:'Bearer ' + token,'content-type':'application/json'},
        body:JSON.stringify(body), signal:AbortSignal.timeout(40000)
      });
    } catch {
      if (!primary && attempt === 0) continue;
      throw Error('Ответ сервера не получен. Проверь соединение и повтори.');
    }
    const result = await response.json().catch(()=>null);
    if (response.ok && result) return result;
    if (!primary && attempt === 0 && [502,503,504].includes(response.status) && !['preview_config','service_config'].includes(result?.error)) continue;
    throw Error(messages[result?.error] || 'Не удалось выполнить операцию. Попробуй ещё раз.');
  }
}
