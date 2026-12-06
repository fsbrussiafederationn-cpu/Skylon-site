const messages = {
  invalid:'Введи от 1 до 32 латинских букв, цифр или знаков подчёркивания.',
  taken:'Это имя уже занято.',
  auth:'Войди в SKYLON ещё раз.',
  forbidden:'У этого аккаунта нет доступа к операции.',
  profile:'Аккаунт получателя не найден.',
  rename:'Не удалось сменить основной username.'
};

export async function postProfileAlias(client, body, primary = false) {
  const {data} = await client.auth.getSession();
  const token = data?.session?.access_token;
  if (!token) throw Error(messages.auth);
  const response = await fetch('/api/profile-aliases' + (primary ? '?action=primary' : ''), {
    method:'POST', headers:{authorization:'Bearer ' + token,'content-type':'application/json'},
    body:JSON.stringify(body), signal:AbortSignal.timeout(18000)
  });
  const result = await response.json();
  if (!response.ok) throw Error(messages[result?.error] || 'Сервис временно недоступен. Попробуй ещё раз.');
  return result;
}
