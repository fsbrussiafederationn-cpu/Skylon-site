(function () {
  'use strict';
  if (location.origin !== 'https://skylon-orpin.vercel.app' || location.pathname !== '/'
      || document.getElementById('evolution-style')) return;
  const auth = document.getElementById('auth-screen');
  const app = document.getElementById('app-screen');
  if (!auth || !app) return;

  function element(tag, text, classes) {
    const node = document.createElement(tag);
    if (text) node.textContent = text;
    if (classes) node.className = classes;
    return node;
  }
  function button(text, action) {
    const node = element('button', text, 'evo-button');
    node.type = 'button';
    node.addEventListener('click', action);
    return node;
  }

  const style = element('style');
  style.id = 'evolution-style';
  style.textContent = `
    @keyframes evo-enter {from{opacity:0;transform:translateY(6px) scale(.99)}to{opacity:1;transform:none}}
    @keyframes evo-shield {50%{box-shadow:0 0 38px #7278eb45, inset 0 0 24px #797bda28}}
    #auth-screen:not(.hidden) .skylon-emblem{margin-left:auto;margin-right:auto;animation:evo-shield 4s ease-in-out infinite;box-shadow:0 0 14px #7278eb20}
    #auth-screen .evo-password{position:relative;width:min(100%,420px);width:100%;max-width:420px}
    #auth-screen .evo-password input{width:100%!important;padding-right:88px}
    #auth-screen .evo-password button{position:absolute;right:5px;top:3px;min-height:42px;border:0;background:transparent;color:#bcc7ff;font-size:.84rem}
    .evo-credit{color:#aab4cf;text-align:center;margin:22px 0 0;font-size:12px;line-height:1.6}
    .evo-edge{border:1px solid transparent!important;background:linear-gradient(#161b2a,#0c101c) padding-box,linear-gradient(115deg,#282f49,#a7b2ef,#353d64,#282f49) border-box!important;background-size:100% 100%,220% 100%!important}
    @keyframes evo-edge {to{background-position:0 0,220% 0}}
    .evo-edge{animation:evo-edge 7s linear infinite}
    .evo-edge:active{filter:brightness(1.16)}
    #app-screen .pg.active{animation:evo-enter .25s ease-out}
    #sidebar.open .evo-button{animation:evo-enter .28s ease-out}
    #page-home{position:relative;isolation:isolate}
    .evo-live{position:absolute;inset:0;height:100%;width:100%;z-index:-1;overflow:hidden;border-radius:18px;background:#101522 url('/__skylon_evolution/home.jpg') center 42%/cover no-repeat}
    .evo-live video{width:100%;height:100%;object-fit:cover;object-position:50% 42%}
    .evo-live::after{content:'';position:absolute;inset:0;background:linear-gradient(180deg,#090c16af,#090c16ed 78%,#090c16);pointer-events:none}
    .evo-live-switch{margin:12px 0}
    .evo-button{font:inherit;padding:10px 14px;min-height:44px;border-radius:12px;border:1px solid #454d72;background:#171d31;color:#e2e7ff;cursor:pointer}
    .evo-admin{position:fixed;inset:0;z-index:9998;overflow:auto;overscroll-behavior:contain;background:radial-gradient(ellipse at top,#232b52,#0c1019 65%);color:#f3f5ff;padding:clamp(14px,4vw,28px);font:15px/1.5 system-ui,sans-serif}
    .evo-admin[hidden]{display:none}
    .evo-cases{display:grid;grid-template-columns:repeat(auto-fit,minmax(130px,1fr));gap:10px}
    .evo-case{display:grid;text-align:left;gap:8px;min-height:130px;background:var(--case-back,#171d31);overflow-wrap:anywhere}
    .evo-case span:first-child{font-size:30px}
    .evo-reel{position:relative;overflow:hidden;border:1px solid #474f70;border-radius:14px;margin:14px 0}
    .evo-reel::after{content:'';position:absolute;left:50%;top:0;bottom:0;width:2px;background:#d9ddff;pointer-events:none}
    .evo-strip{display:flex;width:max-content;will-change:transform}
    .evo-prize{box-sizing:border-box;flex:0 0 124px;padding:12px 8px;min-height:88px;border:1px solid #3c476c;border-bottom:3px solid #738cc9;background:#161d33;text-align:center;display:grid;place-items:center}
    .evo-prize.rare{border-bottom-color:#b990fa}.evo-prize.legendary{border-bottom-color:#ffd186}
    .evo-winner{padding:14px;border:1px solid #aeb8f3;border-radius:14px;animation:evo-enter .28s ease-out}.evo-admin header,.evo-user,.evo-admin nav{display:flex;gap:8px;flex-wrap:wrap;align-items:center}
    .evo-admin ul{padding-inline-start:24px}.evo-admin header h1{flex:1;font-size:24px;margin:0}.evo-admin nav{margin:16px 0}.evo-admin h2{font-size:17px;margin:14px 0}
    .evo-metrics{display:grid;grid-template-columns:repeat(auto-fit,minmax(115px,1fr));gap:10px}
    .evo-metric,.evo-user,.evo-chart{border:1px solid #38425f;border-radius:16px;background:#161c2d;padding:12px;margin-bottom:8px}
    .evo-metric strong{display:block;color:#e5eaff;font-size:23px}
    .evo-chart{display:flex;align-items:end;gap:6px}.evo-chart div{flex:1;min-width:0;text-align:center;font-size:11px;color:#bac4eb}
    .evo-chart i{display:block;background:linear-gradient(#c3cbff,#6465c2);border-radius:7px 7px 0 0;margin:3px 0}
    .evo-admin input{background:#111628;border:1px solid #455075;border-radius:12px;padding:12px;color:#fff;min-width:0;flex:1}
    .evo-user b{flex-basis:100%;overflow-wrap:anywhere}
    .avatar-stage.has-gifts{isolation:isolate;perspective:460px;min-height:138px}
    .avatar-stage.has-gifts>.av{position:relative;z-index:3}
    .avatar-stage.has-gifts>.evo-orb{animation:none;position:absolute;top:50%;left:50%;width:42px;height:42px;min-width:0;min-height:0;padding:5px;margin:-21px 0 0 -21px;border-radius:50%;overflow:hidden;
      isolation:isolate;background:radial-gradient(ellipse at 27% 17%,#f1f5ffbd 0%,#c1d6ff55 11%,#88adff1b 35%,transparent 60%),radial-gradient(circle at 58% 72%,#9b94ed40,transparent 61%);
      border:1px solid #e9edff57;box-shadow:inset 0 -4px 8px #465fa859,inset 0 2px 4px #fff5,0 5px 14px #04081777;
      backdrop-filter:blur(3px) saturate(1.3);-webkit-backdrop-filter:blur(3px) saturate(1.3)}
    .evo-orb::after{content:'';position:absolute;inset:2px;border-radius:50%;border-top:1px solid #ffffff80;pointer-events:none;mix-blend-mode:screen}
    .evo-orb img,.evo-orb svg{display:block;width:100%;height:100%;object-fit:contain;border:0;border-radius:50%;background:transparent!important}
    .evo-reduced .evo-edge,.evo-reduced #app-screen .pg.active,.evo-reduced .skylon-emblem{animation:none!important}
    @media (prefers-reduced-motion:reduce){.evo-edge,#app-screen .pg.active,.skylon-emblem{animation:none!important}}
  `;
  document.head.appendChild(style);

  const password = auth.querySelector('#password');
  if (password) {
    const wrap = element('div', '', 'evo-password');
    password.parentNode.insertBefore(wrap, password);
    wrap.appendChild(password);
    const show = button('Показать', function () {
      const visible = password.type === 'password';
      password.type = visible ? 'text' : 'password';
      show.textContent = visible ? 'Скрыть' : 'Показать';
      show.setAttribute('aria-pressed', String(visible));
    });
    show.setAttribute('aria-pressed', 'false');
    wrap.appendChild(show);
  }
  const credit = element('p', 'Designed by Angelina & Skylon · Powered by LumoPlatform · V1.1.0 Evolution', 'evo-credit');
  auth.appendChild(credit);
  const message = auth.querySelector('#message');
  if (message) message.setAttribute('aria-live', 'polite');
  const login = auth.querySelector('#auth-btn');
  if (login) login.classList.add('evo-edge');

  const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
  let foreground = false;
  let reduced = localStorage.getItem('skylon-evolution-reduced') === '1';
  let liveEnabled = localStorage.getItem('skylon-evolution-video') !== '0';
  const home = document.getElementById('page-home');
  const live = element('div', '', 'evo-live');
  const video = element('video');
  video.muted = true;
  video.loop = true;
  video.playsInline = true;
  video.preload = 'none';
  video.setAttribute('aria-hidden', 'true');
  video.addEventListener('error', () => { video.hidden = true; });
  live.appendChild(video);
  if (home) {
    home.insertBefore(live, home.firstChild);
    const controls = element('div', '', 'evo-live-switch');
    const animationToggle = button('', () => {
      reduced = !reduced;
      localStorage.setItem('skylon-evolution-reduced', reduced ? '1' : '0');
      syncMotion();
    });
    const backgroundToggle = button('', () => {
      liveEnabled = !liveEnabled;
      localStorage.setItem('skylon-evolution-video', liveEnabled ? '1' : '0');
      syncMotion();
    });
    controls.appendChild(backgroundToggle);
    controls.appendChild(animationToggle);
    home.appendChild(controls);
    function syncMotion() {
      document.documentElement.classList.toggle('evo-reduced', reduced);
      window.skylonProfileOrbitVisibility?.(foreground, reduced);
      backgroundToggle.textContent = liveEnabled ? 'Отключить видеофон' : 'Включить видеофон';
      animationToggle.textContent = reduced ? 'Включить анимации' : 'Уменьшить анимации';
      live.hidden = !liveEnabled;
      if (liveEnabled && !reduced && !reducedMotion.matches && foreground && !document.hidden
          && app.classList.contains('active') && home.classList.contains('active')) {
        if (!video.getAttribute('src')) video.src = '/__skylon_evolution/home.mp4';
        if (video.paused) video.play().catch(() => {});
      } else video.pause();
    }
    window.skylonEvolutionForeground = value => { foreground = value; syncMotion(); };
    new MutationObserver(syncMotion).observe(home, {attributes:true, attributeFilter:['class']});
    new MutationObserver(syncMotion).observe(app, {attributes:true, attributeFilter:['class']});
    document.addEventListener('visibilitychange', syncMotion);
    if (reducedMotion.addEventListener) reducedMotion.addEventListener('change', syncMotion);
    syncMotion();
  }

  let orbs = [];
  let orbTime = 0;
  let previousFrame = 0;
  function updateOrbs() {
    orbs = Array.from(document.querySelectorAll('.avatar-stage.has-gifts .float-gift'));
    orbs.forEach(orb => orb.classList.add('evo-orb'));
  }
  function orbit(now) {
    if (window.skylonProfileOrbitActive || !foreground || document.hidden) { previousFrame = 0; return; }
    if (previousFrame) orbTime += Math.min(40, now - previousFrame);
    previousFrame = now;
    if (now % 700 < 35 || !orbTime) updateOrbs();
    orbs.forEach((orb, index) => {
      if (!orb.isConnected || !orb.offsetParent) return;
      const count = orb.parentNode.querySelectorAll('.evo-orb').length;
      const t = (reduced || reducedMotion.matches ? 0 : orbTime / 3200) + index * (2 * Math.PI / count);
      const depth = Math.sin(t);
      const radius = Math.min(74, orb.parentNode.clientWidth * .45);
      const x = Math.cos(t) * radius;
      const y = depth * 30 + Math.sin(t * 2 + index) * 8;
      const scale = .87 + depth * .21;
      orb.style.transform = 'translate3d(' + x.toFixed(1) + 'px,' + y.toFixed(1)
        + 'px,0) scale(' + (orb.matches(':active') ? scale * 1.15 : scale).toFixed(2) + ')';
      orb.style.zIndex = depth > 0 ? '4' : '2';
      orb.style.opacity = (.84 + depth * .15).toFixed(2);
      orb.style.filter = depth < -.35 ? 'blur(.6px)' : 'none';
    });
    requestAnimationFrame(orbit);
  }
  const prior = window.skylonEvolutionForeground;
  window.skylonEvolutionForeground = value => {
    if (prior) prior(value);
    if (value && !previousFrame && !window.skylonProfileOrbitActive) requestAnimationFrame(orbit);
  };
  document.addEventListener('visibilitychange', () => {
    if (!document.hidden && !previousFrame && !window.skylonProfileOrbitActive) requestAnimationFrame(orbit);
  });
  requestAnimationFrame(orbit);

  const project = 'https://tecqxmhcahupuwxqphqg.supabase.co';
  const key = 'sb_publishable_6I_vruE3TLMGPddEdCs1Ww_hjsGfrcS';
  function storedSession() {
    try { return JSON.parse(localStorage.getItem('sb-tecqxmhcahupuwxqphqg-auth-token') || 'null'); }
    catch (_) { return null; }
  }
  function token() { return storedSession()?.access_token || null; }
  async function rpc(name, data, session = token()) {
    if (!session) throw new Error('Сессия завершена');
    const response = await fetch(project + '/rest/v1/rpc/' + name, {
      method: 'POST',
      headers: {'Content-Type':'application/json', apikey:key, Authorization:'Bearer ' + session},
      body: JSON.stringify(data || {})
    });
    if (!response.ok) throw new Error(response.status === 403 ? 'Недостаточно прав' : 'Запрос не выполнен');
    return response.status === 204 ? null : response.json();
  }
  rpc.currentUser = () => storedSession()?.user?.id;
  window.skylonCompetitionRpc = rpc;
  const casesPanel = element('section', '', 'evo-admin');
  casesPanel.hidden = true;
  casesPanel.setAttribute('role','dialog');
  casesPanel.setAttribute('aria-modal','true');
  casesPanel.setAttribute('aria-label','Коллекционные кейсы');
  document.body.appendChild(casesPanel);
  let casePage = 0;
  let reelAnimation = null;
  let caseEnabled = false;
  function closeCases() {
    if (casesPanel.hidden) return false;
    casePage++;
    if (reelAnimation) reelAnimation.cancel();
    casesPanel.hidden = true;
    casesPanel.replaceChildren();
    return true;
  }
  function caseHeader(title, back) {
    const header = element('header');
    header.appendChild(element('h1', title));
    header.appendChild(button(back ? 'Каталог' : 'Закрыть', back || closeCases));
    return header;
  }
  async function caseCatalog() {
    const page = ++casePage;
    casesPanel.hidden = false;
    casesPanel.replaceChildren(caseHeader('Коллекционные кейсы'), element('p','Загрузка…'));
    try {
      const cases = await rpc('evolution_case_catalog');
      if (page !== casePage) return;
      const filter = element('select');
      const all = element('option','Все коллекции');
      all.value = '';
      filter.appendChild(all);
      for (const collection of Array.from(new Set(cases.map(item => item.collection)))) {
        filter.appendChild(element('option',collection));
      }
      filter.setAttribute('aria-label','Коллекция');
      const grid = element('div','','evo-cases');
      function draw() {
        grid.replaceChildren();
        for (const [index,item] of cases.entries()) {
          if (filter.value && filter.value !== item.collection) continue;
          const card = button('', () => caseDetails(item));
          card.classList.add('evo-case');
          if (/^#[0-9a-f]{6}$/i.test(item.tint)) {
            const angle = 20 + index * 23;
            card.style.setProperty('--case-back','radial-gradient(ellipse at ' + (18 + index * 17 % 65)
              + '% 18%,' + item.tint + '55,transparent 58%),repeating-linear-gradient(' + angle
              + 'deg,#11172b 0px,#11172b ' + (4 + index) + 'px,#1c2542 ' + (5 + index) + 'px,#101525 ' + (10 + index) + 'px)');
          }
          card.appendChild(element('span', item.motif));
          card.appendChild(element('b', item.title));
          card.appendChild(element('small', item.description));
          grid.appendChild(card);
        }
      }
      filter.addEventListener('change',draw);
      draw();
      casesPanel.replaceChildren(caseHeader('Коллекционные кейсы'),
        element('p','Одно бесплатное открытие каждого кейса в сутки. Награды — коллекционные знаки.'),
        filter, button('Мои награды', caseInventory), grid);
    } catch (error) {
      if (page === casePage) casesPanel.replaceChildren(caseHeader('Коллекционные кейсы'), element('p',error.message));
    }
  }
  async function caseInventory() {
    const page = ++casePage;
    casesPanel.replaceChildren(caseHeader('Мои награды',caseCatalog),element('p','Загрузка…'));
    try {
      const rewards = await rpc('evolution_case_inventory');
      if (page !== casePage) return;
      const list = element('ul');
      for (const item of rewards) list.appendChild(element('li', item.reward_title + ' · ' + item.opened_day));
      casesPanel.replaceChildren(caseHeader('Мои награды',caseCatalog),
        rewards.length ? list : element('p','Коллекция пока пуста'));
    } catch (error) {
      if (page === casePage) casesPanel.replaceChildren(caseHeader('Мои награды',caseCatalog),element('p',error.message));
    }
  }
  function operationId() {
    const bytes = crypto.getRandomValues(new Uint8Array(16));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    const hex = Array.from(bytes, value => ('0' + value.toString(16)).slice(-2)).join('');
    return [hex.slice(0,8),hex.slice(8,12),hex.slice(12,16),hex.slice(16,20),hex.slice(20)].join('-');
  }
  function caseDetails(item) {
    const page = ++casePage;
    const rewards = item.rewards || [];
    const total = rewards.reduce((sum,reward) => sum + reward.weight,0);
    const list = element('ul');
    for (const reward of rewards) list.appendChild(element('li',
      reward.title + ' · ' + (100 * reward.weight / total).toLocaleString('ru-RU') + '%'));
    const output = element('div');
    output.setAttribute('aria-live','polite');
    const operation = operationId();
    const open = button('Открыть бесплатно', async () => {
      if (!confirm('Открыть ' + item.title + ' бесплатно?')) return;
      open.disabled = true;
      output.textContent = 'Получаем результат…';
      try {
        const winner = await rpc('evolution_open_case',{case_id:item.code,operation_id:operation});
        if (page !== casePage) return;
        revealCase(rewards,winner,output,page);
      } catch (error) {
        if (page === casePage) { output.textContent = error.message; open.disabled = false; }
      }
    });
    open.disabled = !total;
    casesPanel.replaceChildren(caseHeader(item.title,caseCatalog),element('p',item.description),list,open,output);
  }
  function revealCase(rewards,winner,output,page) {
    function reveal() {
      if (page === casePage) output.replaceChildren(element('p','Получено: ' + winner.reward_title,'evo-winner'),
        button('Мои награды',caseInventory));
      reelAnimation = null;
    }
    if (reduced || reducedMotion.matches || typeof output.animate !== 'function') { reveal(); return; }
    const viewport = element('div','','evo-reel');
    const strip = element('div','','evo-strip');
    const winningAt = 18;
    for (let i=0;i<24;i++) {
      const result = i === winningAt ? {title:winner.reward_title,rarity:winner.rarity} : rewards[i % rewards.length];
      strip.appendChild(element('div', result.title, 'evo-prize ' + result.rarity));
    }
    viewport.appendChild(strip);
    const skip = button('Пропустить', () => { if (reelAnimation) reelAnimation.cancel(); reveal(); });
    output.replaceChildren(viewport,skip);
    const stop = viewport.clientWidth / 2 - (winningAt + .5) * 124;
    reelAnimation = strip.animate([{transform:'translateX(0)'},{transform:'translateX(' + stop + 'px)'}],
      {duration:3800,easing:'cubic-bezier(.12,.74,.15,1)',fill:'forwards'});
    reelAnimation.onfinish = reveal;
  }
  let casesToken = null;
  let casesEntry = null;
  const caseSection = document.getElementById('page-cases');
  if (caseSection) {
    casesEntry = button('Бесплатные кейсы Evolution', caseCatalog);
    casesEntry.hidden = true;
    caseSection.appendChild(casesEntry);
    async function checkCases() {
      const session = app.classList.contains('active') ? token() : null;
      if (session === casesToken) return;
      casesToken = session;
      caseEnabled = false;
      casesEntry.hidden = true;
      closeCases();
      if (!session) return;
      try {
        const list = await rpc('evolution_case_catalog',{}, session);
        caseEnabled = casesToken === session && token() === session && Array.isArray(list);
        if (casesToken === session) casesEntry.hidden = !caseEnabled;
      } catch (_) {}
    }
    new MutationObserver(checkCases).observe(app,{attributes:true,attributeFilter:['class']});
    setInterval(checkCases,5000);
    checkCases();
  }

  const sidebar = document.getElementById('sidebar');
  if (!sidebar) return;
  const panel = element('section', '', 'evo-admin');
  panel.hidden = true;
  panel.setAttribute('role', 'dialog');
  panel.setAttribute('aria-modal', 'true');
  panel.setAttribute('aria-label', 'Developer Center');
  const heading = element('header');
  heading.appendChild(element('h1', 'Developer Center'));
  let currentSection = 0;
  const body = element('div');
  const close = button('Закрыть', closeAdmin);
  heading.appendChild(close);
  panel.appendChild(heading);
  const nav = element('nav');
  nav.appendChild(button('Обзор', showDashboard));
  nav.appendChild(button('Пользователи', showUsers));
  nav.appendChild(button('Платежи', showFinance));
  nav.appendChild(button('Журнал', showAudit));
  panel.appendChild(nav);
  panel.appendChild(body);
  document.body.appendChild(panel);

  const entry = button('⛨ Developer Center', function () {
    if (entry.hidden || !app.classList.contains('active')) return;
    if (sidebar.classList.contains('open') && typeof window.toggleSidebar === 'function') window.toggleSidebar();
    panel.hidden = false;
    close.focus();
    showDashboard();
  });
  entry.classList.add('evo-edge');
  entry.hidden = true;
  sidebar.appendChild(entry);
  function closeAdmin() {
    if (panel.hidden) return;
    currentSection++;
    panel.hidden = true;
    body.replaceChildren();
  }
  window.skylonEvolutionCloseAdmin = () => {
    if (closeCases()) return true;
    if (panel.hidden) return false;
    closeAdmin();
    return true;
  };
  let checkedToken = null;
  async function verifyRole() {
    const session = app.classList.contains('active') ? token() : null;
    if (checkedToken === session) return;
    checkedToken = session;
    entry.hidden = true;
    closeAdmin();
    if (!session) return;
    try {
      const allowed = await rpc('evolution_is_developer', {}, session);
      if (token() === session && checkedToken === session && app.classList.contains('active')) entry.hidden = allowed !== true;
    } catch (_) {
      if (checkedToken === session) entry.hidden = true;
    }
  }
  new MutationObserver(verifyRole).observe(app, {attributes:true, attributeFilter:['class']});
  setInterval(verifyRole, 5000);
  verifyRole();

  async function setSection(name, render) {
    const section = ++currentSection;
    body.replaceChildren(element('h2', name), element('p', 'Загрузка…'));
    try {
      const view = await render(() => section === currentSection && !panel.hidden);
      if (section === currentSection && !panel.hidden) body.replaceChildren(element('h2', name), view);
    } catch (error) {
      if (section === currentSection && !panel.hidden) body.replaceChildren(element('h2', name), element('p', error.message));
    }
  }
  function showDashboard() {
    setSection('Обзор платформы', async function () {
      const snapshot = await rpc('evolution_dashboard');
      const content = element('div');
      const grid = element('div', '', 'evo-metrics');
      const metrics = {registered:'Аккаунты', active_7d:'Входили за 7 дней', verified:'Верификация',
        premium:'Premium', payments:'Платежи', withdrawals:'Заявки на вывод'};
      Object.keys(metrics).forEach(key => {
        const card = element('div', metrics[key], 'evo-metric');
        card.appendChild(element('strong', String(snapshot[key])));
        grid.appendChild(card);
      });
      content.appendChild(grid);
      content.appendChild(element('h2', 'Регистрации за 7 дней'));
      const chart = element('div', '', 'evo-chart');
      const days = snapshot.signups || [];
      const max = Math.max(1, ...days.map(day => day.total));
      for (const day of days) {
        const col = element('div', String(day.total));
        const bar = element('i');
        bar.style.height = (6 + day.total / max * 70) + 'px';
        col.appendChild(bar);
        col.appendChild(element('span', day.day.slice(8, 10)));
        chart.appendChild(col);
      }
      content.appendChild(chart);
      return content;
    });
  }
  function showUsers() {
    setSection('Пользователи', async function (stillOpen) {
      const content = element('div');
      const form = element('form', '', 'evo-user');
      const input = element('input');
      input.placeholder = 'Ник, username или ID';
      input.setAttribute('aria-label', 'Поиск пользователя');
      form.appendChild(input);
      const search = button('Найти', () => load());
      form.appendChild(search);
      form.addEventListener('submit', event => { event.preventDefault(); load(); });
      const results = element('div');
      content.appendChild(form);
      content.appendChild(results);
      let generation = 0;
      async function load() {
        const number = ++generation;
        results.replaceChildren(element('p', 'Загрузка…'));
        try {
          const users = await rpc('evolution_find_users', {query:input.value});
          if (!stillOpen() || number !== generation) return;
          results.replaceChildren();
          if (!users.length) results.appendChild(element('p', 'Пользователи не найдены'));
          for (const user of users) {
            const card = element('div', '', 'evo-user');
            card.appendChild(element('b', (user.nickname || 'Профиль') + ' · ' + (user.display_id || user.id)));
            card.appendChild(element('span', String(user.gold || 0) + ' G · ' + String(user.skycoin || 0) + ' SC'));
            const flags = [
              ['verification', user.is_verified, 'Верификация'],
              ['premium', user.is_premium, 'Premium'],
              ['ban', user.is_banned, 'Блокировка']
            ];
            for (const [operation, enabled, title] of flags) {
              const control = button(title + (enabled ? ' ✓' : ''), async () => {
                if (!confirm('Подтвердить: ' + (enabled ? 'отключить ' : 'включить ') + title + '?')) return;
                control.disabled = true;
                try {
                  await rpc('evolution_set_profile_flag', {target_id:user.id, operation, enabled:!enabled});
                  if (stillOpen()) load();
                } catch (error) {
                  if (stillOpen()) alert(error.message);
                } finally { control.disabled = false; }
              });
              card.appendChild(control);
            }
            results.appendChild(card);
          }
        } catch (error) {
          if (stillOpen() && number === generation) results.replaceChildren(element('p', error.message));
        }
      }
      setTimeout(load, 0);
      return content;
    });
  }
  function showFinance() {
    setSection('Платежи и выводы', async function () {
      const data = await rpc('evolution_finance_overview');
      const view = element('div');
      for (const [label, rows, summary] of [
        ['Платежи', data.payments, row => row.sc_amount + ' SC · ' + (row.amount_kopecks / 100).toLocaleString('ru-RU') + ' ₽'],
        ['Заявки на вывод', data.withdrawals, row => row.amount + ' G']
      ]) {
        view.appendChild(element('h3',label));
        if (!rows.length) view.appendChild(element('p','Записей пока нет'));
        for (const row of rows) {
          const card = element('div','','evo-user');
          card.appendChild(element('b',summary(row) + ' · ' + row.status));
          card.appendChild(element('span',new Date(row.created_at).toLocaleString() + ' · ' + row.id));
          view.appendChild(card);
        }
      }
      return view;
    });
  }
  function showAudit() {
    setSection('Журнал действий', async function () {
      const rows = await rpc('evolution_admin_audit');
      const result = element('div');
      if (!rows.length) result.appendChild(element('p', 'Записей пока нет'));
      for (const row of rows) {
        const card = element('div', '', 'evo-user');
        const actions = {verification:'Верификация', premium:'Premium', ban:'Блокировка'};
        card.appendChild(element('b', actions[row.action] || row.action));
        card.appendChild(element('span', new Date(row.created_at).toLocaleString() + ' · ' + row.target));
        result.appendChild(card);
      }
      return result;
    });
  }
})();
