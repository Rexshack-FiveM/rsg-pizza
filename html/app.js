// The rider's panel. Shows whatever the server says about the current load.
const root = document.getElementById('panel')

function h(tag, cls, ...kids) {
  const el = document.createElement(tag)
  if (cls) el.className = cls
  el.append(...kids)
  return el
}
const money = (n) => '$' + Number(n || 0).toLocaleString('en-US')
const clock = (s) => Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0')
const row = (cls, label, value) => h('div', 'mrow ' + cls, h('span', '', label), h('b', '', value))

function draw(d) {
  const t = d.text
  const parts = [h('h1', '', t.title), h('div', 'status', t.status)]
  if (d.stage !== 'return') {
    const share = d.hot && d.hotTotal > 0 ? Math.min(1, d.hotLeft / d.hotTotal) : 0
    const low = share < 0.25 ? 'low' : ''
    const fill = h('i', '')
    fill.style.width = Math.round(share * 100) + '%'
    parts.push(row('big ' + low, t.heat, d.hot ? clock(d.hotLeft) : t.cold), h('div', 'bar ' + low, fill))
    parts.push(row('', t.delivered, d.delivered + ' / ' + d.count))
  }
  parts.push(row('', t.tips, money(d.tips)))
  parts.push(h('div', 'foot', row('', t.done, String(d.done)), row('', t.total, money(d.total))))
  root.className = ['right', 'left', 'top-left', 'top'].includes(d.position) ? d.position : 'right'
  root.replaceChildren(...parts)
}

window.addEventListener('message', ({ data }) => {
  if (data.action === 'hide') root.hidden = true
  if (data.action === 'panel') { draw(data); root.hidden = false }
})
