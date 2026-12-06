import {exclusiveEdition} from './exclusive-gifts.js';

const reduced = matchMedia('(prefers-reduced-motion: reduce)');
const visible = new Set();
const observer = new IntersectionObserver(entries => {
  for (const entry of entries) {
    const art = entry.target;
    if (entry.isIntersecting && art.isConnected) visible.add(art);
    else visible.delete(art);
    art.sync();
  }
});
function updateVisible() { for (const art of visible) art.sync(); }
document.addEventListener('visibilitychange', updateVisible);
document.addEventListener('skylon-motion-change', updateVisible);
reduced.addEventListener?.('change', updateVisible);

class ExclusiveGiftArt extends HTMLElement {
  connectedCallback() { observer.observe(this); }
  disconnectedCallback() {
    observer.unobserve(this);
    visible.delete(this);
    this.clip?.pause();
  }
  sync() {
    const active = visible.has(this) && !document.hidden && !reduced.matches && !document.body.classList.contains('v11reduce');
    const edition = exclusiveEdition(this.dataset.edition);
    const image = this.querySelector('img');
    if (!edition || !image) return;
    const base = '/web/gifts/exclusive/' + edition.code + '/';
    if (this.hasAttribute('data-pinned')) {
      const target = base + (active ? 'pinned.webp' : 'pinned-still.webp');
      if (image.getAttribute('src') !== target) image.src = target;
      return;
    }
    if (!active || this.failed) {
      this.clip?.pause();
      this.removeAttribute('data-playing');
      return;
    }
    if (!this.clip) {
      const clip = document.createElement('video');
      clip.muted = true;
      clip.defaultMuted = true;
      clip.playsInline = true;
      clip.loop = true;
      clip.setAttribute('aria-hidden','true');
      clip.addEventListener('playing', () => this.toggleAttribute('data-playing',!clip.paused));
      clip.addEventListener('error', () => {
        this.failed = true;
        this.removeAttribute('data-playing');
      });
      clip.src = base + 'card.mp4';
      this.append(clip);
      this.clip = clip;
    }
    void this.clip.play().catch(()=>this.removeAttribute('data-playing'));
  }
  replay() {
    if (this.clip?.readyState >= 1) this.clip.currentTime = 0;
    this.sync();
  }
}
customElements.define('sk-gift-media', ExclusiveGiftArt);

export function exclusiveGiftArt(edition, pinned) {
  const file = pinned ? 'pinned-still.webp' : 'card.webp';
  return `<sk-gift-media class="giftart edition-art" data-edition="${edition.code}" ${pinned ? 'data-pinned' : ''}><img src="/web/gifts/exclusive/${edition.code}/${file}" alt="" decoding="async" loading="lazy"></sk-gift-media>`;
}
