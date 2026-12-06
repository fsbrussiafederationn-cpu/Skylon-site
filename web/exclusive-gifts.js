export const exclusiveEditions = Object.fromEntries([
  ['plush_pepe_emo_boi', 'Plush Pepe', 'Emo Boi', 'Ladybug', 'Ivory White', 20000],
  ['voodoo_doll_emo_curse', 'Voodoo Doll', 'Emo Curse', 'Potion', 'Ivory White', 35000],
  ['snoop_dogg_black_diamond', 'Snoop Dogg', 'Black Diamond', 'Origami', 'Grape', 30000]
].map(([code, series, model, pattern, backdrop, price]) => [
  code, {code, name:series + ' · ' + model, series, model, pattern, backdrop, price, rarity:'Immortal'}
]));

export function exclusiveEdition(code) {
  return Object.hasOwn(exclusiveEditions, code) ? exclusiveEditions[code] : null;
}
