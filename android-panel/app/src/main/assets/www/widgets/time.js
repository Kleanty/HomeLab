import { h, haptic, icon, store, t } from '../main.js';
import { W } from '../registry.js';
import { lines } from './helpers.js';
// some widgets below name a local `t` (a timer element), which hides the translator




W.checklist = {
  needs: ['tick'],
  create(box, { o, page, w }) {
    const items = lines(o.items, ['Water the plants', 'Stretch', 'Inbox zero']);
    const key = `cl:${page.id}/${w.id}`;
    const day = () => new Date().toDateString();
    let st = store.get(key, null) || { day: day(), done: [] };
    const fresh = () => { if (o.daily !== false && st.day !== day()) st = { day: day(), done: [] }; };
    const head = h('span', 'w-sub');
    const list = h('div', 'cl-list');
    box.append(h('div', 'w-title', o.title || t('time.today'), head), list);
    const render = () => {
      fresh();
      const n = items.filter((x) => st.done.includes(x)).length;
      head.textContent = `${n} / ${items.length}`;
      box.classList.toggle('all', n === items.length && n > 0);
      list.replaceChildren(...items.map((it) => {
        const done = st.done.includes(it);
        const row = h('button', 'cl-i' + (done ? ' done' : ''), h('span', 'cl-box', done ? icon('check') : ''), h('span', 'cl-t', it));
        row.addEventListener('click', () => {
          haptic();
          fresh();
          st.done = st.done.includes(it) ? st.done.filter((x) => x !== it) : [...st.done, it];
          st.day = day();
          store.set(key, st);
          render();
        });
        return row;
      }));
    };
    let lastDay = day();
    render();
    return { update() { if (day() !== lastDay) { lastDay = day(); render(); } } };
  },
};

// The time in words, to the nearest five minutes ("quarter past ten").
const NUM_WORDS = ['twelve', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', 'eleven'];
export function timeInWords(d) {
  const total = d.getHours() * 60 + d.getMinutes();
  const r = Math.round(total / 5) * 5;
  const exact = r === total, over = total > r;
  const m = r % 60, hr = Math.floor(r / 60) % 24;
  const hourName = (x) => NUM_WORDS[x % 12];
  const minutes = { 5: 'five', 10: 'ten', 15: 'quarter', 20: 'twenty', 25: 'twenty-five', 30: 'half' };
  let main;
  if (m === 0) main = hr === 0 ? ['midnight'] : hr === 12 ? ['noon'] : [hourName(hr), "o'clock"];
  else if (m <= 30) main = [minutes[m], 'past', hourName(hr)];
  else main = [minutes[60 - m], 'to', hourName(hr + 1)];
  return { lead: exact ? "it's" : over ? "it's just after" : "it's almost", main };
}

