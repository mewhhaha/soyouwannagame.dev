import { mount, errors, critter } from './engine.js';
import './demos-a.js';
import './demos-b.js';
import { TERMS, AREAS, ASKS, byId, areaById, kidsOf, inArea, search } from './terms.js';

const $ = (sel, root = document) => root.querySelector(sel);
const esc = s => String(s).replace(/[&<>"']/g, ch => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[ch]);
const SITE = 'So you wanna game';
const SIBLINGS = { sprite: 'More on sprites', tile: 'Also built from tiles', shadow: 'Other kinds of shadow', camera: 'Other camera techniques' };

const input = $('#q'), form = $('#ask'), view = $('#view'), statusEl = $('#status');
const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
let stagePlaying = !reducedMotion.matches;
let mounted = [], stage = null, signature = null;

$('#count').textContent = TERMS.length;

/* ---------- URL <-> state ---------- */
function readURL(search_ = location.search) {
  const p = new URLSearchParams(search_);
  if (p.has('all')) return { all: true };
  if (byId[p.get('term')]) return { term: p.get('term') };
  if (areaById[p.get('area')]) return { area: p.get('area') };
  const q = (p.get('q') || '').trim();
  return q ? { q } : {};
}
function urlFor(st) {
  const p = new URLSearchParams();
  for (const k of ['term', 'area', 'q']) if (st[k]) { p.set(k, st[k]); break; }
  const s = p.toString();
  return s ? '?' + s : location.pathname;
}
function resolve(st) {
  if (st.all) return { kind: 'all' };
  if (st.term) return { kind: 'answer', term: byId[st.term], others: [] };
  if (st.area) return { kind: 'area', area: areaById[st.area] };
  if (st.q) {
    const r = search(st.q);
    return r.length ? { kind: 'answer', term: r[0], others: r.slice(1), q: st.q } : { kind: 'none', q: st.q };
  }
  return { kind: 'home' };
}

/* ---------- templates ---------- */
const termLink = t => `<a href="?term=${t.id}">${esc(t.name)}</a>`;
const tile = t => `<li><a class="tile" href="?term=${t.id}">
  <canvas data-demo="${t.demo || t.id}" aria-hidden="true"></canvas>
  <span class="tile-name">${esc(t.name)}</span>
  <span class="tile-short">${esc(t.short)}</span></a></li>`;
const tiles = (heading, list) => (list.length ? `<section class="more"><h3>${esc(heading)}</h3><ul class="tiles">${list.map(tile).join('')}</ul></section>` : '');
const areasList = () => `<section class="areas"><h2>Or pick an area</h2><ul>${AREAS.map(a =>
  `<li><a href="?area=${a.id}">${esc(a.name)}<small>${inArea(a.id).length}</small></a></li>`).join('')}</ul></section>`;

function control(c) {
  if (c.type === 'toggle') return `<label class="ctl"><input type="checkbox" data-ctl="${c.key}"${c.def ? ' checked' : ''}>${esc(c.label)}</label>`;
  return `<label class="ctl">${esc(c.label)}<input type="range" data-ctl="${c.key}" min="${c.min}" max="${c.max}" step="${c.step}" value="${c.def}"></label>`;
}

function answer({ term: t, others, q }) {
  const area = areaById[t.area], parent = byId[t.parent];
  const family = t.kids ? kidsOf(t.id) : parent ? kidsOf(parent.id).filter(x => x !== t) : [];
  const familyLabel = t.kids || (parent && SIBLINGS[parent.id]) || '';
  const rest = others.filter(x => !family.includes(x) && x !== parent).slice(0, 6);
  return `<article class="answer">
    <div class="stage">
      <canvas data-demo="${t.demo || t.id}" data-term="${t.id}" role="img" aria-label="Animated demo. ${esc(t.short)}"></canvas>
      <div class="stage-bar">
        <button type="button" data-pause>${stagePlaying ? 'Pause' : 'Play'}</button>
        ${(t.controls || []).map(control).join('')}
        ${t.hint ? `<p class="hint">${esc(t.hint)}</p>` : ''}
      </div>
    </div>
    <div class="words">
      <p class="crumb"><a href="?area=${area.id}">${esc(area.name)}</a>${parent ? ` / ${termLink(parent)}` : ''}</p>
      <h2 id="answer" tabindex="-1">${esc(t.name)}</h2>
      ${t.aka?.length ? `<p class="aka">Also called ${t.aka.map(esc).join(', ')}</p>` : ''}
      <p class="short">${esc(t.short)}</p>
      <p class="body">${esc(t.body)}</p>
      ${t.related?.length ? `<p class="related">Related: ${t.related.map(id => termLink(byId[id])).join(', ')}</p>` : ''}
    </div>
  </article>
  ${tiles(familyLabel, family)}
  ${tiles(q ? `Also matching “${q}”` : '', rest)}`;
}

const TEMPLATES = {
  home: () => `<div class="home">
    <section class="asks"><h2>People ask</h2><ul>${ASKS.map(([label, q]) =>
      `<li><a href="?q=${encodeURIComponent(q)}">${esc(label)}</a></li>`).join('')}</ul></section>
    ${areasList()}</div>`,
  answer,
  area: ({ area }) => `<section class="area-head"><h2 id="answer" tabindex="-1">${esc(area.name)}</h2>
    <p>${inArea(area.id).length} words. Hover or focus one to see it move.</p>
    <ul class="tiles">${inArea(area.id).map(tile).join('')}</ul></section>`,
  none: ({ q }) => `<div class="home none"><div><h2>No word matches “${esc(q)}” yet</h2>
    <p>Try a plainer word, like shadow, jump or tile.</p></div>${areasList()}</div>`,
  all: () => `<ul class="tiles">${TERMS.map(tile).join('')}</ul><pre id="errs"></pre>`,
};

/* ---------- render ---------- */
function render(st, { force = false } = {}) {
  const res = resolve(st);
  const sig = JSON.stringify([res.kind, res.term?.id, res.area?.id, res.q, res.others?.slice(0, 8).map(t => t.id)]);
  if (sig === signature && !force) return res;
  signature = sig;

  mounted.forEach(m => m.destroy());
  mounted = []; stage = null;
  view.innerHTML = TEMPLATES[res.kind](res);

  for (const cv of view.querySelectorAll('canvas[data-demo]')) {
    const term = byId[cv.dataset.term];
    const values = Object.fromEntries((term?.controls || []).map(c => [c.key, c.def]));
    const ctl = mount(cv, cv.dataset.demo, { values, start: 1.3 });
    mounted.push(ctl);
    const host = cv.closest('.stage');
    if (host) {
      stage = ctl;
      ctl.setPlaying(stagePlaying);
      ctl.setVisible(true);
      watchVisibility(host, ctl);
    } else if (res.kind === 'all') {
      ctl.setVisible(true);
    } else {
      // Tiles stay still until you show interest, so only one thing moves at a time.
      const link = cv.closest('a');
      for (const ev of ['pointerenter', 'focus']) link.addEventListener(ev, () => ctl.setVisible(true));
      for (const ev of ['pointerleave', 'blur']) link.addEventListener(ev, () => ctl.setVisible(false));
    }
  }

  document.title = res.term ? `${res.term.name} | ${SITE}` : res.area ? `${res.area.name} | ${SITE}` : `${SITE}: game dev words you can see`;
  statusEl.textContent =
    res.kind === 'answer' && res.q ? `Showing ${res.term.name}.${res.others.length ? ` ${res.others.length} more ${res.others.length === 1 ? 'word matches' : 'words match'}.` : ''}`
    : res.kind === 'none' ? 'No match. Try a plainer word.' : '';
  if (res.kind === 'all') setTimeout(() => { $('#errs').textContent = errors.length ? errors.join('\n') : 'no demo errors'; }, 800);
  return res;
}

// Stop drawing the stage when the browser isn't rendering it.
function watchVisibility(el, ctl) {
  if ('contentVisibility' in el.style && 'oncontentvisibilityautostatechange' in el) {
    el.addEventListener('contentvisibilityautostatechange', e => ctl.setVisible(!e.skipped));
  } else {
    new IntersectionObserver(es => es.forEach(e => ctl.setVisible(e.isIntersecting)), { rootMargin: '200px' }).observe(el);
  }
}

/* ---------- navigation ---------- */
function syncInput(st) {
  input.value = st.q || (st.term ? byId[st.term].name : '');
  walkTo();
}
function navigate(st, { from = null } = {}) {
  history.pushState(null, '', urlFor(st));
  syncInput(st);
  const update = () => { render(st, { force: true }); scrollTo(0, 0); };
  const focus = () => $('#answer')?.focus({ preventScroll: true });
  if (!document.startViewTransition || reducedMotion.matches) { update(); focus(); return; }
  // Morph the clicked tile's picture into the stage.
  const oldStage = $('.stage canvas');
  if (from?.classList.contains('tile') && st.term) {
    if (oldStage) oldStage.style.viewTransitionName = 'none';
    from.classList.add('is-leaving');
  }
  document.startViewTransition(update).finished.finally(focus);
}

document.addEventListener('click', e => {
  const a = e.target.closest?.('a[href]');
  if (!a || e.defaultPrevented || e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey || a.target) return;
  const url = new URL(a.href);
  if (url.origin !== location.origin || url.pathname !== location.pathname) return;
  e.preventDefault();
  navigate(readURL(url.search), { from: a });
});

addEventListener('popstate', () => { const st = readURL(); syncInput(st); render(st); });

let typing = 0;
input.addEventListener('input', () => {
  walkTo();
  clearTimeout(typing);
  typing = setTimeout(() => {
    const st = input.value.trim() ? { q: input.value.trim() } : {};
    history.replaceState(null, '', urlFor(st));
    render(st);
  }, 70);
});
form.addEventListener('submit', e => {
  e.preventDefault();
  clearTimeout(typing);
  const st = input.value.trim() ? { q: input.value.trim() } : {};
  if (urlFor(st) !== location.search) history.pushState(null, '', urlFor(st));
  render(st);
  $('#answer')?.focus({ preventScroll: true });
  $('.answer, .none')?.scrollIntoView({ block: 'nearest', behavior: reducedMotion.matches ? 'auto' : 'smooth' });
});

view.addEventListener('input', e => {
  const key = e.target.dataset?.ctl;
  if (key && stage) stage.set(key, e.target.type === 'checkbox' ? e.target.checked : Number(e.target.value));
});
view.addEventListener('click', e => {
  const btn = e.target.closest('[data-pause]');
  if (!btn || !stage) return;
  stagePlaying = !stagePlaying;
  stage.setPlaying(stagePlaying);
  btn.textContent = stagePlaying ? 'Pause' : 'Play';
});

/* ---------- the critter on the search field ---------- */
const walker = $('#walker'), wctx = walker.getContext('2d'), measure = document.createElement('canvas').getContext('2d');
const W_SCALE = 3;
const w = { x: 4, target: 4, raf: 0, flip: false };
function drawWalker() {
  wctx.clearRect(0, 0, walker.width, walker.height);
  wctx.imageSmoothingEnabled = false;
  const moving = Math.abs(w.target - w.x) > .5, img = critter(moving ? Math.floor(w.x / 3) % 4 : 0);
  wctx.save();
  wctx.translate(Math.round(w.x) + (w.flip ? 12 : 0), 2);
  wctx.scale(w.flip ? -1 : 1, 1);
  wctx.drawImage(img, 0, 0);
  wctx.restore();
}
function stepWalker() {
  w.raf = 0;
  const d = w.target - w.x;
  if (Math.abs(d) <= 1.2) { w.x = w.target; w.flip = false; drawWalker(); return; }
  w.flip = d < 0;
  w.x += Math.sign(d) * 1.2;
  drawWalker();
  w.raf = requestAnimationFrame(stepWalker);
}
function walkTo() {
  const cs = getComputedStyle(input);
  measure.font = `${cs.fontWeight} ${cs.fontSize} ${cs.fontFamily}`;
  const px = parseFloat(cs.paddingLeft) + measure.measureText(input.value).width;
  w.target = Math.max(4, Math.min(walker.width - 16, Math.round(px / W_SCALE)));
  if (reducedMotion.matches) { w.x = w.target; drawWalker(); } else if (!w.raf) w.raf = requestAnimationFrame(stepWalker);
}
new ResizeObserver(() => {
  walker.width = Math.max(40, Math.round(walker.clientWidth / W_SCALE));
  walkTo();
  if (!w.placed) { w.placed = true; w.x = w.target; }
  w.x = Math.min(w.x, walker.width - 16);
  drawWalker();
}).observe(walker);

/* ---------- start ---------- */
const first = readURL();
syncInput(first);
render(first);
