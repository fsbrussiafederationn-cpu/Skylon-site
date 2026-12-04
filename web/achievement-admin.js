import { conditionLabels, escapeText, rarityLabels, safeAchievementImage } from '/web/achievements.js';
import { TEAM_RGG } from '/web/achievement-team-rgg.js';

const dateTime = new Intl.DateTimeFormat('ru-RU',{dateStyle:'short',timeStyle:'short'});
const defaultImage = '/web/achievements/shield.webp';
const veteran2026 = 'veteran_2026';
const automaticOnly = new Set([TEAM_RGG,veteran2026]);
const images = ['star','legend','phoenix','collector','community','veteran','veteran-2026','chosen','founder','shield','team-rgg'];
const errorLabels = {
  achievement_forbidden:'Недостаточно прав.',
  achievement_reason_required:'Укажите причину выдачи, от 3 до 300 символов.',
  achievement_unavailable:'Достижение недоступно.',
  achievement_user_unavailable:'Пользователь не найден или заблокирован.',
  achievement_founder_reserved:'Для основателей нужен подтверждённый список регистраций.',
  achievement_team_automatic_only:'Team RGG выдаётся участникам клана автоматически.',
  achievement_veteran_2026_level_required:'Veteran 2026 выдаётся автоматически за 3000-й уровень.',
  achievement_id_taken:'Этот ID уже занят.',
  achievement_id_missing:'Достижение не найдено.'
};

const option = (value,label)=>`<option value="${escapeText(value)}">${escapeText(label)}</option>`;

export function setupAchievementAdmin(root,supabase) {
  const form = root.querySelector('[data-achievement-editor]');
  const grantForm = root.querySelector('[data-achievement-grant]');
  const fields = form.elements;
  const selector = root.querySelector('[data-achievement-select]');
  const preview = root.querySelector('[data-achievement-preview]');
  const catalog = grantForm.elements.namedItem('id');
  const audit = root.querySelector('[data-achievement-audit]');
  const status = root.querySelector('[data-achievement-admin-status]');
  const binding = root.querySelector('[data-team-rgg-binding]');
  const bindingStatus = binding.querySelector('[data-team-rgg-status]');
  const bindButton = binding.querySelector('[data-team-rgg-bind]');
  let definitions = [];
  let loading = false;
  fields.namedItem('rarity').innerHTML = Object.entries(rarityLabels).map(args=>option(...args)).join('');
  fields.namedItem('condition_kind').innerHTML = Object.entries(conditionLabels).map(args=>option(...args)).join('');
  root.querySelector('#achievement-local-art').innerHTML = images.map(name=>option(`/web/achievements/${name}.webp`,name+'.webp')).join('');

  async function rpc(action,payload={}) {
    const { data,error } = await supabase.rpc('skylon_achievement_admin',{p_action:action,p_payload:payload});
    if (error) throw Error(errorLabels[error.message] || error.message);
    return data;
  }

  function showPreview() {
    preview.src = safeAchievementImage(fields.namedItem('image').value.trim()) || defaultImage;
  }

  function makeEditable() {
    const condition = fields.namedItem('condition_kind').value;
    const target = fields.namedItem('target');
    const fixed = ['founder','manual','clan_membership'].includes(condition);
    target.readOnly = fixed || selector.value===veteran2026;
    fields.namedItem('reward_xp').readOnly = selector.value===veteran2026;
    target.max = ({level:3000,visit_streak:3650,gift_types:10000,friends:10000,years:100})[condition] || 1;
    if (fixed) target.value = 1;
    fields.namedItem('condition_kind').querySelector('[value=founder]').disabled = selector.value!=='skylon_founder';
    fields.namedItem('condition_kind').querySelector('[value=clan_membership]').disabled = selector.value!==TEAM_RGG;
    fields.namedItem('condition_kind').disabled = selector.value==='skylon_founder' || automaticOnly.has(selector.value);
  }

  function edit(selected) {
    const item = definitions.find(entry=>entry.id===selected);
    form.reset();
    fields.namedItem('id').readOnly = !!item;
    if (item) {
      for (const key of ['id','title','description','image','rarity','condition_kind','target','reward_xp']) {
        fields.namedItem(key).value = item[key];
      }
      fields.namedItem('secret').checked = item.secret;
      fields.namedItem('active').checked = item.active;
    } else {
      fields.namedItem('image').value = defaultImage;
    }
    makeEditable();
    showPreview();
  }

  async function loadAudit() {
    const rows = await rpc('audit');
    audit.replaceChildren();
    for (const row of rows || []) {
      const item = document.createElement('li');
      const action = ({create:'Создание',update:'Редактирование',grant:'Выдача'})[row.action] || row.action;
      const changes = row.action==='update' ? Object.keys(row.details.after || {})
        .filter(key=>row.details.after[key]!==row.details.before?.[key]) : [];
      const details = [row.target_user && `получатель ${row.target_user}`,row.details.reason,
        changes.length && `поля: ${changes.join(', ')}`].filter(Boolean).join(' · ');
      item.textContent = `${dateTime.format(new Date(row.happened_at))} · ${action} · ${row.achievement_id} · админ ${row.actor}${details ? ' · '+details : ''}`;
      audit.append(item);
    }
    if (!audit.children.length) {
      const empty = document.createElement('li');
      empty.textContent = 'Записей пока нет.';
      audit.append(empty);
    }
  }

  async function reload(selected=selector.value) {
    definitions = await rpc('list');
    selector.innerHTML = option('','Новое достижение')+definitions.map(row=>option(row.id,row.title)).join('');
    catalog.innerHTML = option('','Выберите достижение')+definitions.filter(row=>row.active && !automaticOnly.has(row.id))
      .map(row=>option(row.id,`${row.title} · ${row.reward_xp} XP`)).join('');
    selector.value = selected;
    edit(selector.value);
    await Promise.all([loadAudit(),loadBinding()]);
  }

  async function loadBinding(bind=false) {
    binding.hidden = !definitions.some(row=>row.id===TEAM_RGG);
    if (binding.hidden) return;
    bindButton.disabled = true;
    try {
      const {data,error} = await supabase.rpc('skylon_achievement_team_rgg_clan',{p_bind:bind});
      if (error) {
        bindingStatus.textContent = error.message.includes('achievement_team_clan_missing')
          ? 'В справочнике должен быть один клан с именем SKYLON.'
          : 'Не удалось прочитать привязку медали Team RGG.';
        return;
      }
      bindButton.hidden = data!=null;
      bindingStatus.textContent = data==null ? 'Team RGG ждёт привязки к существующему клану SKYLON.'
        : `Team RGG привязана к клану №${data}.`;
      if (bind) await loadAudit();
    } finally { bindButton.disabled = false; }
  }

  bindButton.onclick = ()=>void loadBinding(true);
  selector.onchange = ()=>edit(selector.value);
  fields.namedItem('image').oninput = showPreview;
  fields.namedItem('condition_kind').onchange = makeEditable;
  root.querySelector('[data-achievement-admin-reload]').onclick = ()=>void load();

  form.onsubmit = async event=>{
    event.preventDefault();
    const button = form.querySelector('[type=submit]');
    const payload = Object.fromEntries(new FormData(form));
    payload.condition_kind = fields.namedItem('condition_kind').value;
    payload.secret = fields.namedItem('secret').checked;
    payload.active = fields.namedItem('active').checked;
    payload.mode = selector.value ? 'update' : 'create';
    if (!safeAchievementImage(payload.image.trim())) {
      status.textContent = 'Укажите WebP или PNG из списка либо HTTPS-ссылку на изображение.';
      fields.namedItem('image').focus();
      return;
    }
    button.disabled = true;
    try {
      const entry = await rpc('save',payload);
      await reload(entry.id);
      status.textContent = 'Достижение сохранено.';
    } catch (error) { status.textContent = error.message; }
    finally { button.disabled = false; }
  };

  grantForm.onsubmit = async event=>{
    event.preventDefault();
    const button = grantForm.querySelector('[type=submit]');
    const payload = Object.fromEntries(new FormData(grantForm));
    payload.user = payload.user.trim();
    button.disabled = true;
    try {
      const result = await rpc('grant',payload);
      if (result.granted) grantForm.reset();
      await loadAudit();
      status.textContent = result.granted?'Достижение выдано.':'У игрока уже есть эта медаль.';
    } catch (error) { status.textContent = error.message; }
    finally { button.disabled = false; }
  };

  async function load() {
    if (loading) return;
    loading = true;
    status.textContent = 'Загрузка…';
    try { await reload(); status.textContent = ''; }
    catch (error) { status.textContent = 'Не удалось загрузить достижения. '+error.message; }
    finally { loading = false; }
  }
  return {load};
}
