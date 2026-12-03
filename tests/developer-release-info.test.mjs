import assert from 'node:assert/strict';
import { test } from 'node:test';
import { renderCard, renderDetail } from '../web/developer-views.js';

const operation = 'ecea13dc-a30e-4994-8973-4e7847de4b85';
const entry = {
  id: 96, section: 'changelog', title: 'Проверка релиза', created_at: '2026-12-03T11:10:37Z',
  author: { name: 'Bublik', username: 'SKYLON_CHANGELOG' },
  body: `Описание изменений.

- **Исполнитель** Bublik (Codex)
- **Начало работы** 03.12.2026 14:03:33 МСК
- **Выкладка проверена** 03.12.2026 14:10:37 МСК
- **Длительность работы** 7 мин 04 с
- **Инструменты** Git, Playwright <example>
- **ID операции** \`${operation}\``
};

test('release notes render an explicit details panel and keep the summary readable', () => {
  const card = renderCard(entry);
  assert.match(card, /Описание изменений\./);
  assert.match(card, /Bublik/);
  assert.doesNotMatch(card, /Длительность работы|\*\*/);

  for (const section of ['changelog','releases']) {
    const detail = renderDetail({ ...entry, section }, []);
    assert.match(detail, /aria-label="Данные релиза"/);
    assert.match(detail, /03\.12\.2026 14:10:37 МСК/);
    assert.match(detail, /7 мин 04 с/);
    assert.match(detail, /Git, Playwright &lt;example&gt;/);
    assert.ok(detail.includes(`<code>${operation}</code>`));
    assert.match(detail, /data-dw="copy-operation"/);
    assert.doesNotMatch(detail, /<example>/);
  }
});

test('ordinary Markdown and malformed operation IDs keep their original rendering', () => {
  for (const note of [{ ...entry, section: 'docs' }, { ...entry, body: entry.body.replace(operation,'invalid') }]) {
    const html = renderDetail(note, []);
    assert.match(html, /<strong>Инструменты<\/strong>/);
    assert.doesNotMatch(html, /dw-release-info|copy-operation/);
  }
});
