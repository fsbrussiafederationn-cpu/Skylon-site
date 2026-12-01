const art = '/web/skycases/';
const fragments = [
  ['uncommon-fragment', 'Uncommon Fragment', '82,118%'],
  ['rare-fragment', 'Rare Fragment', '12,62%'],
  [null, 'Epic Fragment', '4,73%'],
  ['legendary-fragment', 'Legendary Fragment', '0,47%'],
  ['arcane-fragment', 'Arcane Fragment', '0,06%'],
  ['nameless-fragment', 'Nameless Fragment', '0,002%']
];
const skins = [
  ['akr12-pixel-camouflage', 'AKR12 Pixel Camouflage'],
  ['desert-eagle-blood', 'Desert Eagle Blood'],
  ['desert-eagle-predator', 'Desert Eagle Predator'],
  ['g22-nest', 'G22 Nest'],
  ['g22-pixel-camouflage', 'G22 Pixel Camouflage'],
  ['izobrazhenie_2026-07-22_180902774', 'Karambit Gold'],
  ['izobrazhenie_2026-07-28_223741701', 'G22 Relic'],
  ['izobrazhenie_2026-07-28_223832814', 'Пистолет · фиолетовый скин'],
  ['izobrazhenie_2026-07-28_224034774', 'AWM V2'],
  ['izobrazhenie_2026-07-28_224049020', 'AWM Treasure Hunter'],
  ['izobrazhenie_2026-07-28_224154248', 'Charm Black Spot'],
  ['izobrazhenie_2026-07-28_224227021', 'Charm V2'],
  ['m9-bayonet-ancient', 'M9 Bayonet Ancient'],
  ['m9-bayonet-dragon-glass', 'M9 Bayonet Dragon Glass'],
  ['m9-bayonet-scratch', 'M9 Bayonet Scratch'],
  ['m9-bayonet-universe', 'M9 Bayonet Universe']
];
const cases = [
  { title: 'Fragment Box', image: 'fragment-box', tone: 'gold', items: fragments },
  { title: 'Gift Box', image: 'gift-box', tone: 'elite', items: skins }
];

export function renderSkyCases(root) {
  root.innerHTML = cases.map(({ title, image, tone, items }) => `
    <details class="competition-tier sky-case" data-tone="${tone}">
      <summary><img src="${art}${image}.webp" width="200" height="100" alt="" loading="lazy" decoding="async">
        <span><strong>${title}</strong><small>Содержимое кейса</small></span>
      </summary>
      <p>Открытие пока недоступно.</p>
      <ul class="sky-case-rewards">${items.map(([id, name, odds]) => `
        <li>${id ? `<img src="${art}${id}.webp" width="200" height="100" alt="" loading="lazy" decoding="async">` :
          '<span class="sky-case-missing">Нет изображения</span>'}
          <span>${name}</span>${odds ? `<b>${odds}</b>` : ''}
        </li>`).join('')}</ul>
    </details>`).join('');
}
