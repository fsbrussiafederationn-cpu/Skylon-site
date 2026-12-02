const catalogHost = 'https://ggstandoff.gold/public/storage/items/';

export const catalog = new Map([
  ['m110-flow', ['M110 | Flow', '17872574661f914c2326206441548a4df520fc5cb5.webp']],
  ['p350-blizzard', ['P350 | Blizzard', '1688132467974e5478171fb6540f01492bbaac908f.png']],
  ['mp7-blizzard', ['MP7 | Blizzard', '1688130155cff40bec4bfe8ebdba14d8303e7e50f9.png']],
  ['awm-polar-night', ['AWM | Polar Night', '178715569946f91e56a15bf13cccde1bd8d81bafb5.webp']],
  ['m16-iron-will', ['M16 | Iron Will', '1688128030615ae642fd385b2794bdb66087e630d0.png']],
  ['mp5-northern-fury', ['MP5 | Northern Fury', '1688129421d17b32cf2218b0b4362b476d53055186.png']],
  ['p90-iron-will', ['P90 | Iron Will', '1688130435e93e094f666c05cde1d0b1792d39de8e.png']],
  ['akr12-flow', ['AKR12 | Flow', '1787153161e13ee704c98964e30cbc3ccbba843878.webp']],
  ['m9-frozen', ['M9 Bayonet | Frozen', '1779287007a802c998bf584d030e9e7418a550ba7f.png']],
  ['charm-year-of-ox', ['Charm | Year of Ox', '168970927419971a8067e53f0b58af2d6c9e2d630d.png']],
].map(([code, [name, image]]) => [code, { name, image: catalogHost + image }]));

export const rarity = {
  rare: { title: 'Rare', tone: 'blue' },
  epic: { title: 'Epic', tone: 'violet' },
  legendary: { title: 'Legendary', tone: 'amber' },
  arcane: { title: 'Arcane', tone: 'red' }
};
