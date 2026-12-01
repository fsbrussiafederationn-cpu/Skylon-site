(function () {
  'use strict';
  if (!window.skylonCompetitionRpc || document.getElementById('competition-theme')) return;
  const rpc = window.skylonCompetitionRpc;
  delete window.skylonCompetitionRpc;
  const app = document.getElementById('app-screen');
  const sidebar = document.getElementById('sidebar');
  const home = document.getElementById('page-home');
  const oldCases = document.getElementById('page-cases');
  if (!app || !sidebar || !home) return;

  const style = document.createElement('style');
  style.id = 'competition-theme';
  style.textContent = `
    .cmp-panel,.cmp-pack,.cmp-item{border:1px solid #ffffff27;color:#fbfaf7;background:linear-gradient(145deg,#282823f5,#12131bf5 66%);box-shadow:inset 0 1px #ffffff18,0 12px 32px #0005}
    .cmp-panel{position:fixed;inset:0;z-index:9997;overflow:auto;overscroll-behavior:contain;padding:22px max(16px,5vw);font:15px/1.5 system-ui,sans-serif;background:radial-gradient(at 23% 0%,#42341e,#11131d 58%);animation:cmp-in .25s ease-out}
    .cmp-panel[hidden]{display:none}.cmp-panel header{display:flex;align-items:center;justify-content:space-between;gap:12px}
    .cmp-panel h1{font-size:clamp(23px,6vw,34px);line-height:1.13;margin:0}.cmp-panel h2{font-size:17px;margin:0}
    .cmp-pack{display:block;width:100%;margin:16px 0;padding:16px;text-align:left;border-radius:20px;overflow-wrap:anywhere}
    .cmp-pack strong{display:block;font-size:23px;color:#ffdfa9}.cmp-pack span{color:#d8cab3}
    .cmp-action{min-height:44px;padding:9px 14px;border:1px solid #ffffff2c;border-radius:13px;font:inherit;color:#fff4db;background:#29263a;cursor:pointer}
    .cmp-action:active{transform:scale(.97)}.cmp-action:focus-visible{outline:2px solid #efca89}
    .cmp-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(150px,100%),1fr));gap:10px;margin:12px 0}
    .cmp-item{border-radius:18px;padding:14px;min-width:0;overflow-wrap:anywhere;background:linear-gradient(150deg,var(--cmp-tint,#7d6346) 0%,#272634 26%,#131520 78%)}
    .cmp-item img{display:block;max-height:140px;width:100%;object-fit:contain;margin:8px 0}
    .cmp-item p{margin:8px 0;color:#e3ddde}.cmp-form{display:flex;gap:7px;flex-wrap:wrap;margin:15px 0}
    .cmp-form>*{box-sizing:border-box;min-width:0;min-height:44px;border:1px solid #ffffff26;border-radius:10px;color:#fff;background:#222434;padding:8px;}
    .cmp-avatar-frame{position:absolute;z-index:6;left:50%;top:50%;width:124px;height:124px;transform:translate(-50%,-50%);pointer-events:none}
    .cmp-profile-progress{display:block;width:100%;text-align:left;margin:.65rem 0;color:#f4c291}
    .cmp-panel progress,.cmp-section progress,.cmp-profile-progress progress{width:100%;height:7px;accent-color:#eaa560}
    .cmp-reel{position:relative;overflow:hidden;border:1px solid #ffffff27;border-radius:16px;margin:12px 0}
    .cmp-reel::after{content:'';position:absolute;inset:0 auto 0 50%;width:2px;background:#ffe0a2;pointer-events:none}
    .cmp-track{position:relative;display:flex;width:max-content}
    .cmp-case-open{display:block;margin:20px auto;min-width:min(245px,100%);background:#684014;border-color:#f8ba6870;color:#ffe9c8}
    .cmp-prize{border:1px solid var(--rarity);max-width:360px;margin:12px auto;animation:cmp-prize-in .38s ease-out both}
    .cmp-prize[data-rarity=Epic]{animation-duration:.52s}
    .cmp-prize[data-rarity=Legendary]{box-shadow:0 0 26px #f58cda39;animation-duration:.65s}
    .cmp-prize[data-rarity=Arcane]{box-shadow:0 0 36px #fa696e50;animation-duration:.72s}
    .cmp-prize[data-rarity=Nameless]{box-shadow:0 0 45px #ffd78055;animation:cmp-nameless-in .82s ease-out both}
    @keyframes cmp-prize-in{from{opacity:0;transform:scale(.93) translateY(7px)}}
    @keyframes cmp-nameless-in{0%{opacity:0;transform:scale(.85);filter:brightness(1.8)}55%{transform:scale(1.045)}}
    @media(prefers-reduced-motion:reduce){.cmp-prize{animation:none!important}}
    .evo-reduced .cmp-prize,.v11reduce .cmp-prize{animation:none!important}
    .cmp-tile{box-sizing:border-box;flex:0 0 128px;padding:8px;display:grid;place-items:center;text-align:center;border:1px solid #ffffff19;border-bottom:3px solid var(--rarity,#94abde);background:#1b2134}
    .cmp-tile img{width:100%;height:60px;object-fit:contain}
    .cmp-status{margin:16px 0;color:#d9ccbb}.cmp-old-hidden{display:none!important}
    .cmp-logo{display:flex;flex-wrap:wrap;justify-content:center;align-items:baseline;gap:9px;width:100%;margin:10px 0 0;padding:0;border:0;background:transparent;color:#d8c7a8;font-size:15px}
    .cmp-letters{display:inline-flex;font-size:clamp(35px,10vw,62px);font-weight:850;letter-spacing:.08em}
    .cmp-letter{display:inline-block;position:relative;color:#fff0d6;background:linear-gradient(110deg,#a68451,#fff0d4,#c3d0ef,#b99a61);background-size:230%;background-clip:text;-webkit-background-clip:text;-webkit-text-fill-color:transparent;animation:cmp-shine 7s linear infinite}
    .cmp-letters.cmp-performing .cmp-letter::before,.cmp-letters.cmp-performing .cmp-letter::after{content:'';position:absolute;top:24%;width:11%;aspect-ratio:1;border-radius:50%;background:#24232c;border:1px solid #fff;z-index:2}
    .cmp-letter::before{left:33%}.cmp-letter::after{left:50%}
    .cmp-arm{display:none;position:absolute;width:24px;height:7px;left:-18px;top:59%;background:#e8c890;border-radius:9px;transform-origin:right;transform:rotate(-25deg)}
    .cmp-arm.visible{display:block}
    .cmp-letters.cmp-performing .cmp-letter::before,.cmp-letters.cmp-performing .cmp-letter::after{animation:cmp-blink 1.2s ease-in-out infinite}
    @keyframes cmp-blink{0%,43%,57%,100%{transform:scaleY(1)}50%{transform:scaleY(.13)}}
    @keyframes cmp-shine{to{background-position:230% center}}
    @keyframes cmp-in{from{opacity:0;transform:translateY(7px)}}
    @media(prefers-reduced-motion:reduce){.cmp-letter,.cmp-panel{animation:none}.cmp-action:active{transform:none}}
  `;
  document.head.append(style);
  const el = (tag,text,name) => {
    const node = document.createElement(tag);
    if (text) node.textContent = text;
    if (name) node.className = name;
    return node;
  };
  const button = (text, click, cls = 'cmp-action') => {
    const node = el('button',text,cls);
    node.type = 'button';
    node.addEventListener('click',click);
    return node;
  };
  const screens = ['music','universe','passport','studio','identity','winter','season','winter-season'];
  const hidden = new Set(screens);
  const escapedRoutes = /switchPage\(\s*['"]([^'"]+)/;
  for (const control of app.querySelectorAll('[onclick]')) {
    if (hidden.has(control.getAttribute('onclick').match(escapedRoutes)?.[1])) control.classList.add('cmp-old-hidden');
  }
  for (const route of screens) document.getElementById('page-' + route)?.classList.add('cmp-old-hidden');
  for (const item of document.querySelectorAll('.dash-season,.winter-player,#winterSnow')) item.classList.add('cmp-old-hidden');
  if (typeof window.winterSnow === 'function') window.winterSnow(false);
  const oldSearch = window.v11search;
  if (typeof oldSearch === 'function') window.v11search = (...args) => {
    oldSearch(...args);
    const removed = /^(Universe|Passport|Studio|SKYLON ID|Плейлист|Winter Season|Winter Aurora)(?:\s|$)/i;
    for (const result of document.querySelectorAll('#v11results button')) {
      if (removed.test(result.textContent.trim())) result.remove();
    }
  };
  const originalSwitch = window.switchPage;
  if (typeof originalSwitch === 'function') window.switchPage = (route,...rest) =>
    hidden.has(route) ? undefined : originalSwitch(route,...rest);
  if (oldCases) {
    for (const child of oldCases.children) child.classList.add('cmp-old-hidden');
    const card = el('div','','cmp-pack');
    card.append(el('strong','Кейсы Competition'),button('Смотреть кейсы',showCases));
    oldCases.append(card);
    new MutationObserver(list => {
      for (const entry of list) for (const node of entry.addedNodes) {
        if (node !== card && node.nodeType === 1) node.classList.add('cmp-old-hidden');
      }
    }).observe(oldCases,{childList:true});
  }
  const panel = el('section','','cmp-panel');
  panel.hidden = true;
  panel.setAttribute('role','dialog');
  panel.setAttribute('aria-modal','true');
  panel.setAttribute('aria-labelledby','cmp-title');
  document.body.append(panel);
  const contents = el('div');
  let generation = 0;
  let trigger = null;
  let collection = null;
  let stopReel = null;
  function cancelReel() {
    stopReel?.();
    stopReel = null;
  }
  function close() {
    if (panel.hidden) return false;
    generation++;
    cancelReel();
    panel.hidden = true;
    contents.replaceChildren();
    if (trigger?.isConnected && !trigger.closest('#sidebar')) trigger.focus();
    return true;
  }
  const priorClose = window.skylonEvolutionCloseAdmin;
  window.skylonEvolutionCloseAdmin = () => close() || (priorClose ? priorClose() : false);
  new MutationObserver(() => {
    if (!app.classList.contains('active')) { collection = null; close(); }
  }).observe(app,{attributes:true,attributeFilter:['class']});
  function open(title, invoking, load) {
    if (!app.classList.contains('active')) return;
    cancelReel();
    if (panel.hidden) trigger = invoking || document.activeElement;
    if (sidebar.classList.contains('open') && window.toggleSidebar) window.toggleSidebar();
    const card = el('header');
    const heading = el('h1',title);
    heading.id = 'cmp-title';
    const closing = button('Закрыть',close);
    card.append(heading,closing);
    panel.replaceChildren(card,contents);
    panel.hidden = false;
    panel.scrollTop = 0;
    closing.focus();
    load();
  }
  panel.addEventListener('keydown', event => { if (event.key === 'Escape') close(); });
  async function section(load) {
    const current = ++generation;
    contents.replaceChildren(el('p','Загрузка…','cmp-status'));
    try {
      const result = await load();
      if (current === generation && !panel.hidden) contents.replaceChildren(result);
    } catch (error) {
      if (current !== generation || panel.hidden) return;
      const failure = el('div','','cmp-status');
      failure.append(el('p',error.message),button('Повторить',()=>section(load)));
      contents.replaceChildren(failure);
    }
  }
  const money = n => new Intl.NumberFormat('ru-RU',{style:'currency',currency:'RUB',maximumFractionDigits:0}).format(n/100);
  const tint = ['#7a492e','#657184','#856225','#72552a','#5b548d'];
  const art = key => '/__skylon_competition/' + key + '.webp';
  function asset(url, description) {
    if (typeof url !== 'string' || (!url.startsWith('https://') && !/^\/__skylon_competition\/[a-z0-9-]+\.webp$/.test(url))) return null;
    const image = el('img');
    image.src = rpc.artBase && url.startsWith('/__skylon_competition/')
      ? rpc.artBase + url.split('/').pop()
      : url;
    image.alt = description;
    image.loading = 'lazy';
    image.decoding = 'async';
    return image;
  }
  const tones = {Uncommon:'#78d5ed',Rare:'#619df5',Epic:'#aa81fc',Legendary:'#f58cda',Arcane:'#fa696e',Nameless:'#ffd780'};
  function caseTile(item, className = 'cmp-tile') {
    const card = el('article','',className);
    if (tones[item.rarity]) card.style.setProperty('--rarity',tones[item.rarity]);
    const image = asset(item.image_url,item.title);
    if (image) card.append(image);
    card.append(el('b',item.title));
    return card;
  }
  function showCases(event) {
    open('Кейсы Competition',event?.currentTarget,()=>section(async()=>{
      const rows = await rpc('competition_cases');
      const grid = el('div','','cmp-grid');
      for (const row of rows) {
        const card = caseTile(row,'cmp-item');
        card.append(el('p',row.price_g == null ? 'Цена уточняется' : row.price_g+' G'),
          button('Содержимое',()=>caseDetails(row)));
        grid.append(card);
      }
      return grid;
    }));
  }
  function caseDetails(row) {
    open(row.title,null,()=>{
      const body = el('div');
      const reel = el('div','','cmp-reel');
      const strip = el('div','','cmp-track');
      reel.append(strip);
      for (const item of row.items) strip.append(caseTile(item));
      body.append(reel);
      const status = el('div','','cmp-status');
      status.setAttribute('aria-live','polite');
      if (!row.available) status.textContent = 'Открытие пока недоступно.';
      else {
        const start = button('Открыть за '+row.price_g+' G',async()=>{
          if (start.disabled) return;
          start.disabled = true;
          try {
            const owner = await rpc.currentUser();
            if (!owner || !body.isConnected || panel.hidden) throw new Error('Сессия завершена');
            const key = 'competition-pending-' + owner + ':' + row.code;
            let id = localStorage.getItem(key);
            if (!id) {
              if (!confirm('Открыть '+row.title+' за '+row.price_g+' G?')) {
                start.disabled = false;
                return;
              }
              const bytes = crypto.getRandomValues(new Uint8Array(16));
              bytes[6] = (bytes[6] & 15) | 64;
              bytes[8] = (bytes[8] & 63) | 128;
              const hex = Array.from(bytes, byte => byte.toString(16).padStart(2,'0')).join('');
              id = hex.replace(/^(.{8})(.{4})(.{4})(.{4})(.{12})$/,'$1-$2-$3-$4-$5');
              localStorage.setItem(key,id);
            }
            status.textContent = 'Ожидаем результат…';
            const result = await rpc('competition_open_case',{case_id:row.code,operation_id:id});
            localStorage.removeItem(key);
            if (!body.isConnected || panel.hidden) return;
            start.remove();
            const showPrize = () => {
              if (!body.isConnected || panel.hidden) return;
              const prize = caseTile(result,'cmp-item cmp-prize');
              prize.dataset.rarity = result.rarity || '';
              status.replaceChildren(el('p','Получено · '+result.title),prize,button('В инвентарь',showInventory));
            };
            strip.replaceChildren();
            const target = 22;
            for (let i=0;i<28;i++) strip.append(caseTile(i===target?result:row.items[i%row.items.length]));
            const winningTile = strip.children[target];
            const landing = () => reel.clientWidth/2 - winningTile.offsetLeft - winningTile.offsetWidth/2;
            const stop = landing();
            const align = () => { strip.style.transform = 'translateX('+landing()+'px)'; };
            const observer = typeof ResizeObserver === 'function' ? new ResizeObserver(align) : null;
            if (matchMedia('(prefers-reduced-motion: reduce)').matches ||
                document.documentElement.classList.contains('evo-reduced') ||
                document.body.classList.contains('v11reduce') || !strip.animate) {
              align();
              observer?.observe(reel);
              stopReel = () => observer?.disconnect();
              showPrize();
              return;
            }
            const animation = strip.animate([
              {transform:'translateX(0px)',easing:'cubic-bezier(.6,0,.8,.5)'},
              {transform:'translateX('+stop*.11+'px)',offset:.18,easing:'cubic-bezier(.12,.48,.25,1)'},
              {transform:'translateX('+stop+'px)'}
            ],{duration:4200,fill:'forwards'});
            stopReel = () => {
              animation.onfinish = null;
              animation.cancel();
              observer?.disconnect();
            };
            const skip = button('Пропустить',()=>animation.finish());
            status.replaceChildren(skip);
            animation.onfinish = () => {
              align();
              animation.cancel();
              observer?.observe(reel);
              showPrize();
            };
          } catch (error) {
            if (body.isConnected) { status.textContent=error.message; start.disabled=false; }
          }
        }, 'cmp-action cmp-case-open');
        body.append(start);
      }
      body.append(status,el('h2','Возможные предметы'));
      const grid = el('div','','cmp-grid');
      for (const item of row.items) {
        const card=caseTile(item,'cmp-item');
        if (item.rarity) card.append(el('p',item.rarity));
        if (item.milli_percent!=null) card.append(el('p',(item.milli_percent/1000).toLocaleString('ru-RU',{maximumFractionDigits:3})+'% за редкость'));
        grid.append(card);
      }
      body.append(grid,button('К кейсам',showCases));
      contents.replaceChildren(body);
    });
  }
  function showCollection(event) {
    open('Competition Collection',event?.currentTarget,()=>section(async()=>{
      const rows = await rpc('competition_collection');
      const body = el('div');
      const owned = rows.filter(row=>row.owned).length;
      const progress = el('progress');
      progress.max = rows.length;
      progress.value = owned;
      progress.setAttribute('aria-label','Прогресс коллекции');
      body.append(el('p',owned+' из '+rows.length+' наборов · '+money(rows.reduce((sum,row)=>sum+row.amount_kopecks,0)),'cmp-status'),progress);
      const grid = el('div','','cmp-grid');
      rows.forEach(row=>{
        const item = el('article','','cmp-item');
        item.style.setProperty('--cmp-tint',tint[row.tier-1] || tint[0]);
        item.append(el('h2',row.medal),el('p',row.skin),el('p',money(row.amount_kopecks)),
          el('p',row.owned ? 'Приобретён' : row.unlocked ? 'Следующий набор' : 'Открывается после предыдущего'));
        const visual = asset(row.medal_image || art('medal-'+row.tier),row.medal);
        if (visual) item.append(visual);
        item.append(button('Состав набора', () => open(row.medal,null,()=> {
          const details = el('article','','cmp-item');
          for (const [label,url] of [[row.medal,row.medal_image || art('medal-'+row.tier)],[row.skin,row.skin_image || art('skin-'+row.tier)]]) {
            details.append(el('h2',label));
            const visual = asset(url,label);
            if (visual) details.append(visual);
          }
          details.append(button('К коллекции',showCollection));
          contents.replaceChildren(details);
        })));
        grid.append(item);
      });
      body.append(grid,button('История покупок', () => open('История покупок',null,()=>section(async()=>{
        const history = await rpc('competition_checkout_history');
        const view = el('div');
        if (!history.length) view.append(el('p','Подтверждённых покупок нет.'));
        for (const item of history) view.append(el('p',item.medal+' · '+money(item.amount_kopecks)+' · '+new Date(item.paid_at).toLocaleDateString('ru-RU')));
        view.append(button('К коллекции',showCollection));
        return view;
      }))));
      collection = rows;
      updatePack();
      return body;
    }));
  }
  const categories = {skins:'Скины',medals:'Медали',fragments:'Фрагменты',gifts:'Подарки',frames:'Рамки'};
  function showInventory(event) {
    open('Инвентарь',event?.currentTarget,()=>section(async()=>{
      const rows = await rpc('competition_inventory');
      const body = el('div');
      const filter = el('div','','cmp-form');
      const search = el('input');
      search.type = 'search';
      search.placeholder = 'Найти предмет';
      search.setAttribute('aria-label','Поиск предметов');
      function select(label, entries) {
        const node = el('select');
        node.setAttribute('aria-label',label);
        for (const [value,name] of entries) {
          const option = el('option',name);
          option.value = value;
          node.append(option);
        }
        return node;
      }
      const category = select('Категория',[['','Все категории'],...Object.entries(categories)]);
      const rarity = select('Редкость',[['','Все редкости'],...Array.from(new Set(rows.map(item=>item.rarity)),r=>[r,r])]);
      const sort = select('Сортировка',[['new','Сначала новые'],['old','Сначала старые'],['title','По названию']]);
      filter.append(search,category,rarity,sort);
      body.append(filter);
      if (typeof window.switchPage === 'function' && typeof window.showCollection === 'function') {
        body.append(button('Подарки и прежние медали', () => {
          close();
          window.switchPage('collection', null);
          window.showCollection('gifts');
        }));
      }
      const grid = el('div','','cmp-grid');
      body.append(grid);
      function draw() {
        grid.replaceChildren();
        const q = search.value.trim().toLocaleLowerCase();
        const options = rows.filter(item=>(!category.value || item.category===category.value) &&
          (!rarity.value || item.rarity===rarity.value) && item.title.toLocaleLowerCase().includes(q));
        if (sort.value==='title') options.sort((a,b)=>a.title.localeCompare(b.title,'ru'));
        if (sort.value==='old') options.reverse();
        const unique = new Map();
        for (const item of options) {
          const key = item.category==='fragments' ? JSON.stringify([item.title,item.rarity,item.image_url]) : item.id;
          const previous = unique.get(key);
          if (previous) previous.count++;
          else unique.set(key,{item,count:1});
        }
        for (const {item,count} of unique.values()) {
          const card = el('article','','cmp-item');
          const picture = asset(item.image_url,item.title);
          if (picture) card.append(picture);
          card.append(el('h2',item.title+(count>1 ? ' ×'+count : '')),el('p',categories[item.category] || item.category));
          card.append(button('Подробнее',()=>open(item.title,null,()=>{
            const detail = el('div','','cmp-item');
            const picture = asset(item.image_url,item.title);
            if (picture) detail.append(picture);
            detail.append(el('p', 'Редкость · '+item.rarity),el('p','Источник · '+item.source),
              el('p','Получено · '+new Date(item.obtained_at).toLocaleDateString('ru-RU')),
              button('К инвентарю',showInventory));
            contents.replaceChildren(detail);
          })));
          grid.append(card);
        }
        if (!unique.size) grid.append(el('p',rows.length?'По запросу ничего нет.':'Инвентарь Competition пока пуст.'));
      }
      filter.addEventListener('input',draw);
      draw();
      return body;
    }));
  }
  sidebar.append(button('Competition Collection',showCollection),button('Инвентарь',showInventory));
  const pack = button('',showCollection,'cmp-pack');
  const packTitle = el('strong','Competition Pack');
  const packDetail = el('span','Открыть коллекцию');
  pack.append(packTitle,packDetail);
  function updatePack() {
    if (!collection) { packDetail.textContent = 'Открыть коллекцию'; return; }
    const owned = collection.filter(item=>item.owned).length;
    const next = collection.find(item=>item.unlocked&&!item.owned);
    packDetail.textContent = owned+'/'+collection.length+' · '+(next ? 'Следующий набор — '+next.medal : 'Коллекция собрана');
  }
  home.prepend(pack);
  function showProgress(event) {
    open('Уровни и рамки',event?.currentTarget,()=>section(async()=>{
      await rpc('competition_sync_frames');
      const data = await rpc('competition_progression');
      showProfileProgress(data, document.querySelector('#profile-view .avatar-stage'));
      const body = el('div','','cmp-section');
      const bar = el('progress');
      bar.max = data.required_xp;
      bar.value = Math.min(data.xp,data.required_xp);
      bar.setAttribute('aria-label','Опыт до следующего уровня');
      body.append(el('p','Уровень '+data.level+' · '+data.xp+' / '+data.required_xp+' XP'),bar);
      const grid = el('div','','cmp-grid');
      for (const frame of data.frames) {
        const item = el('article','','cmp-item');
        item.append(el('h2','Рамка №'+frame.frame_no));
        const picture = asset(frame.image_url,'Рамка №'+frame.frame_no);
        if (picture) item.append(picture);
        item.append(el('p',frame.required_level ? 'Уровень '+frame.required_level : 'Уровень уточняется'));
        if (frame.frame_no===data.selected) item.append(el('p','Активна'));
        else if (frame.owned) item.append(button('Выбрать',async event=>{
          const control = event.currentTarget;
          control.disabled = true;
          try { await rpc('competition_select_frame',{requested_frame:frame.frame_no}); showProgress(); }
          catch (error) { item.append(el('p',error.message)); control.disabled = false; }
        }));
        grid.append(item);
      }
      body.append(grid);
      return body;
    }));
  }
  const profileView = document.getElementById('profile-view');
  function showProfileProgress(data, stage) {
    if (!stage?.isConnected || !app.classList.contains('active')) return;
    stage.querySelector('.cmp-avatar-frame')?.remove();
    const selected = data.frames.find(frame => frame.frame_no === data.selected);
    const image = selected && asset(selected.image_url, 'Рамка №'+selected.frame_no);
    if (image) {
      image.className = 'cmp-avatar-frame';
      stage.append(image);
    }
    const identity = stage.parentElement.querySelector('.pi');
    if (!identity) return;
    const legacy = stage.closest('.pc')?.querySelector('.lv');
    if (legacy) legacy.hidden = true;
    identity.querySelector('.cmp-profile-progress')?.remove();
    const remaining = Math.max(0, data.required_xp - data.xp);
    const status = button('Уровень '+data.level+' · '+data.xp+' XP · до следующего '+remaining+' XP',
      showProgress, 'cmp-action cmp-profile-progress');
    const bar = el('progress');
    bar.max = data.required_xp;
    bar.value = Math.min(data.xp, data.required_xp);
    bar.setAttribute('aria-label', 'Опыт до следующего уровня');
    status.append(bar);
    (identity.querySelector('.username') || identity.querySelector('h2'))?.after(status);
  }
  if (profileView) {
    const refresh = async () => {
      const stage = profileView.querySelector('.avatar-stage');
      if (!stage || !app.classList.contains('active')) return;
      try { showProfileProgress(await rpc('competition_progression'), stage); }
      catch (_) { /* The profile stays available while progression is offline. */ }
    };
    new MutationObserver(refresh).observe(profileView,{childList:true});
    refresh();
  }
  document.getElementById('page-profile')?.append(button('Уровни и рамки',showProgress));
  const logo = button('',animateLogo,'cmp-logo');
  logo.setAttribute('aria-label','SKYLON | Lumoplatform');
  const letters = el('span','','cmp-letters');
  for (const character of 'SKYLON') letters.append(el('span',character,'cmp-letter'));
  const arms = el('span','','cmp-arm');
  letters.children[1].append(arms);
  logo.append(letters,el('span','| Lumoplatform'));
  home.prepend(logo);
  let performing = false;
  async function animateLogo() {
    if (performing || typeof letters.animate !== 'function' || matchMedia('(prefers-reduced-motion: reduce)').matches || document.documentElement.classList.contains('evo-reduced')) return;
    performing = true;
    letters.classList.add('cmp-performing');
    const steps = [[-18,18,-16],[11,-17,13],[25,9,14],[-22,16,-14],[17,18,14],[25,-10,17]];
    function motion(node,frames,options) { return node.animate(frames,options).finished.catch(()=>{}); }
    try {
      await Promise.all(Array.from(letters.children,(node,i)=>{
        const [x,y,a] = steps[i];
        return motion(node,[{transform:'scale(1)'},{transform:'scale(1.16) translateY(-4px)',offset:.13},
          {transform:'translateX(-4px) rotate(-8deg)',offset:.23},
          {transform:'translateX(4px) rotate(8deg)',offset:.32},
          {transform:'translate('+x+'px,'+y+'px) rotate('+a+'deg)',offset:.52},
          {transform:'translate('+x+'px,'+y+'px) rotate('+(-a/2)+'deg)',offset:.64},
          {transform:'translate('+x*.5+'px,'+y*.5+'px) rotate('+a*.3+'deg)',offset:.82},
          {transform:i===0?'translate(-13px,10px) rotate(-35deg)':'none'}],
        {duration:1850+i*65,easing:'ease-in-out',fill:i===0?'forwards':'none'});
      }));
      const fallen = letters.children[0];
      const helper = letters.children[1];
      await motion(helper,[{transform:'none'},{transform:'rotate(-12deg) translateX(-6px)'}],
        {duration:220,easing:'ease-out',fill:'forwards'});
      arms.classList.add('visible');
      await motion(arms,[{transform:'rotate(-25deg) scaleX(.35)'},{transform:'rotate(-25deg) scaleX(1.5)'}],
        {duration:240,easing:'ease-out',fill:'forwards'});
      await Promise.all([
        motion(fallen,[{transform:'translate(-13px,10px) rotate(-35deg)'},{transform:'translate(-5px,3px) rotate(-12deg)'},{transform:'none'}],
          {duration:500,easing:'cubic-bezier(.2,.8,.25,1)',fill:'forwards'}),
        motion(arms,[{transform:'rotate(-25deg) scaleX(1.5)'},{transform:'rotate(-25deg) scaleX(.35)'}],{duration:500,easing:'ease-out',fill:'forwards'}),
        motion(helper,[{transform:'rotate(-12deg) translateX(-6px)'},{transform:'none'}],
          {duration:500,easing:'ease-out',fill:'forwards'})
      ]);
      for (const node of [fallen,helper,arms]) node.getAnimations().forEach(animation=>{
        if (animation.playState==='finished' && animation.effect.getTiming().fill==='forwards') animation.cancel();
      });
    } finally {
      arms.classList.remove('visible');
      letters.classList.remove('cmp-performing');
      performing = false;
    }
  }
  const avatarInput = document.querySelector('#page-profile input[onchange*="nxUpload"][onchange*="avatar"]');
  if (avatarInput && typeof DataTransfer === 'function' && typeof createImageBitmap === 'function') {
    const title = 'Редактор аватара';
    const profile = document.getElementById('page-profile');
    const edit = button('Изменить аватар',()=>avatarInput.click());
    profile.append(edit);
    profile.addEventListener('click', event => {
      if (event.target.closest('#profile-view .av')) avatarInput.click();
    });
    let forwarding = false;
    avatarInput.addEventListener('change', async event => {
      if (forwarding || !avatarInput.files?.[0]) return;
      const file = avatarInput.files[0];
      if (!/^image\/(jpeg|png|webp)$/.test(file.type)) return;
      event.stopImmediatePropagation();
      avatarInput.value = '';
      if (file.size > 20 * 1024 * 1024) {
        open(title, edit, () => contents.replaceChildren(el('p','Выбери изображение размером до 20 МБ.')));
        return;
      }
      open(title, edit, ()=>section(async()=>{
        const bitmap = await createImageBitmap(file);
        if (panel.hidden || panel.querySelector('#cmp-title')?.textContent !== title) {
          bitmap.close();
          return el('div');
        }
        const body = el('div');
        const canvas = el('canvas');
        canvas.width = canvas.height = 256;
        canvas.style.cssText = 'display:block;width:min(78vw,320px);height:auto;max-width:100%;margin:16px auto;border-radius:50%;touch-action:none;box-shadow:0 0 0 2px #c99651';
        canvas.setAttribute('aria-label','Предпросмотр кадрирования');
        const zoom = el('input');
        zoom.type = 'range'; zoom.min = '1'; zoom.max = '4'; zoom.step = '.01'; zoom.value = '1';
        zoom.setAttribute('aria-label','Масштаб');
        const context = canvas.getContext('2d',{alpha:false});
        let x=0,y=0, angle=0, scale=1, closed=false;
        const pointers = new Map();
        const cleanup = new MutationObserver(()=>{
          if (!canvas.isConnected || panel.hidden) { closed=true; bitmap.close(); cleanup.disconnect(); }
        });
        function draw() {
          if (closed) return;
          const horizontal = angle % 2 !== 0;
          const w = horizontal ? bitmap.height : bitmap.width;
          const h = horizontal ? bitmap.width : bitmap.height;
          const factor = 256 / Math.min(w,h) * scale;
          x = Math.max(-Math.max(0,(w*factor-256)/2),Math.min(x,Math.max(0,(w*factor-256)/2)));
          y = Math.max(-Math.max(0,(h*factor-256)/2),Math.min(y,Math.max(0,(h*factor-256)/2)));
          context.fillStyle = '#12131b'; context.fillRect(0,0,256,256);
          context.save(); context.translate(128+x,128+y); context.rotate(angle*Math.PI/2);
          context.scale(factor,factor); context.drawImage(bitmap,-bitmap.width/2,-bitmap.height/2);
          context.restore();
        }
        const distance = () => {
          const points = Array.from(pointers.values());
          return points.length===2 ? Math.hypot(points[0].x-points[1].x,points[0].y-points[1].y) : 0;
        };
        canvas.addEventListener('pointerdown', e=>{
          if (pointers.size>=2) return;
          canvas.setPointerCapture(e.pointerId);
          pointers.set(e.pointerId,{x:e.clientX,y:e.clientY});
        });
        canvas.addEventListener('pointermove', e=>{
          const previous = pointers.get(e.pointerId);
          if (!previous) return;
          const before=distance();
          pointers.set(e.pointerId,{x:e.clientX,y:e.clientY});
          if (before>0) {
            scale=Math.max(1,Math.min(4,scale*distance()/before));
            zoom.value=String(scale);
          } else {
            const ratio=256/canvas.clientWidth;
            x+=(e.clientX-previous.x)*ratio; y+=(e.clientY-previous.y)*ratio;
          }
          draw();
        });
        for (const name of ['pointerup','pointercancel','lostpointercapture']) {
          canvas.addEventListener(name,e=>pointers.delete(e.pointerId));
        }
        zoom.addEventListener('input',()=>{scale=Number(zoom.value);draw();});
        const rotate=button('Повернуть',()=>{angle=(angle+1)%4; x=0; y=0; draw();});
        const save=button('Сохранить',()=>{
          save.disabled=true;
          canvas.toBlob(blob=>{
            if (!blob || closed || !canvas.isConnected || panel.hidden) { save.disabled=false; return; }
            const transfer = new DataTransfer();
            transfer.items.add(new File([blob],'avatar.jpg',{type:'image/jpeg'}));
            avatarInput.files=transfer.files;
            forwarding=true;
            try { avatarInput.dispatchEvent(new Event('change',{bubbles:true})); }
            finally { forwarding=false; }
            close();
          },'image/jpeg',.9);
        });
        const tools = el('div','','cmp-form');
        tools.append(zoom,rotate,save,button('Отмена',close));
        body.append(canvas,tools);
        draw();
        requestAnimationFrame(()=>{
          if (!canvas.isConnected) { closed=true; bitmap.close(); return; }
          cleanup.observe(panel,{attributes:true,childList:true,subtree:true});
        });
        return body;
      }));
    },true);
  }
})();
