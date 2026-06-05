// glass.jsx — 液态玻璃底栏：主页/盯盘 胶囊 + 规划 圆钮 + 进行中(类播放条) + 对话输入坞
const { Icon, Photo } = window;

// ── liquid-glass surface tokens ──────────────────────────────────────────
const GLASS = {
  background: 'oklch(0.99 0.006 80 / 0.55)',
  backdropFilter: 'blur(28px) saturate(190%)',
  WebkitBackdropFilter: 'blur(28px) saturate(190%)',
  border: '1px solid oklch(1 0 0 / 0.65)',
  boxShadow: '0 10px 34px oklch(0.32 0.03 60 / 0.18), 0 2px 8px oklch(0.32 0.03 60 / 0.10), inset 0 1.5px 0 oklch(1 0 0 / 0.9), inset 0 -1px 2px oklch(0.6 0.02 60 / 0.12)',
};
// specular sheen overlay (top-left light)
function Sheen({ radius }) {
  return (
    <div style={{ position: 'absolute', inset: 0, borderRadius: radius, pointerEvents: 'none',
      background: 'linear-gradient(150deg, oklch(1 0 0 / 0.45) 0%, oklch(1 0 0 / 0.05) 26%, transparent 50%)' }} />
  );
}

// ── 进行中 · 类播放条（可左右滑动切换事件：行程中 ↔ 盯盘中）────────────────
const EVENTS = {
  trip: { key: 'trip', icon: 'mountain', tone: 'sage', tag: '行程中', tagColor: 'var(--brand)',
    title: '关西の初夏 · 第 3 天', sub: '下一站 伏见稻荷大社 · 电车 18 分', cta: 'navigation', prog: 0.62 },
  watch: { key: 'watch', icon: 'plane', tone: 'terra', tag: '盯盘中', tagColor: 'var(--terra)',
    title: '上海 → 大阪 · ¥438', sub: '较昨日 ↓ ¥220 · 建议下单', cta: 'gauge', prog: 0.34 },
};

function InProgressBar({ events = ['trip', 'watch'], index = 0, setIndex, onOpen }) {
  const { useState, useRef } = React;
  const [dx, setDx] = useState(0);
  const g = useRef({ on: false, decided: false, horiz: false, sx: 0, sy: 0, moved: false });
  if (!events || events.length === 0) return null;
  const idx = Math.max(0, Math.min(events.length - 1, index));
  const d = EVENTS[events[idx]] || EVENTS.trip;

  const down = (e) => { g.current = { on: true, decided: false, horiz: false, sx: e.clientX, sy: e.clientY, moved: false }; };
  const move = (e) => {
    const st = g.current; if (!st.on) return;
    const ax = e.clientX - st.sx, ay = e.clientY - st.sy;
    if (!st.decided) { if (Math.abs(ax) > 6 || Math.abs(ay) > 6) { st.decided = true; st.horiz = Math.abs(ax) > Math.abs(ay); st.moved = true; if (!st.horiz) { st.on = false; return; } } else return; }
    if (!st.horiz) return;
    e.preventDefault();
    let v = ax;
    if ((idx === 0 && v > 0) || (idx === events.length - 1 && v < 0)) v *= 0.3;
    setDx(v);
  };
  const up = () => {
    const st = g.current; if (!st.on) return; st.on = false;
    if (st.horiz) {
      if (dx < -46 && idx < events.length - 1) setIndex && setIndex(idx + 1);
      else if (dx > 46 && idx > 0) setIndex && setIndex(idx - 1);
    }
    setDx(0);
  };
  const click = () => { if (!g.current.moved) onOpen && onOpen(d.key); };

  return (
    <div onPointerDown={down} onPointerMove={move} onPointerUp={up} onPointerCancel={up} onClick={click}
      style={{ position: 'relative', borderRadius: 22, padding: '8px 10px 9px', display: 'flex', alignItems: 'center', gap: 11,
        cursor: 'pointer', overflow: 'hidden', touchAction: 'pan-y', ...GLASS }}>
      <Sheen radius={22} />
      <div style={{ display: 'flex', alignItems: 'center', gap: 11, flex: 1, minWidth: 0,
        transform: 'translateX(' + dx + 'px)', opacity: 1 - Math.min(0.6, Math.abs(dx) / 180),
        transition: g.current.on ? 'none' : 'transform .3s cubic-bezier(.32,.72,0,1), opacity .3s' }}>
        <Photo label="" height={42} radius={12} tone={d.tone} style={{ width: 42, flexShrink: 0 }}>
          <div style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
            <Icon name={d.icon} size={19} color="oklch(0.32 0.03 60 / 0.7)" stroke={2} />
          </div>
        </Photo>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            <span style={{ width: 7, height: 7, borderRadius: 4, background: d.tagColor, boxShadow: '0 0 0 3px color-mix(in oklch,' + d.tagColor + ' 22%, transparent)', flexShrink: 0 }} />
            <span style={{ fontSize: 11, fontWeight: 700, color: d.tagColor, letterSpacing: '0.04em' }}>{d.tag}</span>
            <span style={{ fontSize: 13.5, fontWeight: 600, color: 'var(--ink)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{d.title}</span>
          </div>
          <div style={{ fontSize: 11.5, color: 'var(--ink-3)', marginTop: 2, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{d.sub}</div>
          <div style={{ height: 3, borderRadius: 2, background: 'oklch(0.6 0.02 60 / 0.18)', marginTop: 6, overflow: 'hidden' }}>
            <div style={{ height: '100%', width: (d.prog * 100) + '%', borderRadius: 2, background: d.tagColor }} />
          </div>
        </div>
      </div>
      <button onClick={(e) => { e.stopPropagation(); onOpen && onOpen(d.key); }} style={{ width: 38, height: 38, borderRadius: 19, border: 'none', flexShrink: 0,
        background: 'color-mix(in oklch, ' + d.tagColor + ' 14%, oklch(1 0 0 / 0.5))', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', zIndex: 2 }}>
        <Icon name={d.cta} size={18} color={d.tagColor} stroke={2.2} />
      </button>
      {events.length > 1 && (
        <div style={{ position: 'absolute', bottom: 3, left: 0, right: 0, display: 'flex', justifyContent: 'center', gap: 4, pointerEvents: 'none' }}>
          {events.map((_, i) => <span key={i} style={{ width: i === idx ? 12 : 5, height: 4, borderRadius: 2, background: i === idx ? d.tagColor : 'oklch(0.6 0.02 60 / 0.3)', transition: 'all .25s' }} />)}
        </div>
      )}
    </div>
  );
}

// ── 默认底栏：主页/盯盘 胶囊 + 规划 圆钮 ──────────────────────────────
function GlassDock({ active = 'home', onTab, onPlan }) {
  const tabs = [
    { key: 'home', icon: 'home', label: '主页' },
    { key: 'watch', icon: 'gauge', label: '盯盘' },
  ];
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 11 }}>
      {/* tab pill */}
      <div style={{ position: 'relative', flex: 1, borderRadius: 30, height: 62, padding: '0 8px',
        display: 'flex', alignItems: 'center', overflow: 'hidden', ...GLASS }}>
        <Sheen radius={30} />
        {tabs.map((t) => {
          const on = active === t.key;
          return (
            <button key={t.key} onClick={() => onTab && onTab(t.key)} style={{ flex: 1, height: '100%', border: 'none', background: 'transparent',
              display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 3, cursor: 'pointer', fontFamily: 'var(--sans)' }}>
              <Icon name={t.icon} size={23} color={on ? 'var(--brand)' : 'var(--ink-3)'} stroke={on ? 2.2 : 1.8} />
              <span style={{ fontSize: 10.5, fontWeight: on ? 700 : 500, color: on ? 'var(--brand)' : 'var(--ink-3)' }}>{t.label}</span>
            </button>
          );
        })}
      </div>
      {/* 规划 circle */}
      <button onClick={onPlan} aria-label="规划" style={{ position: 'relative', width: 62, height: 62, borderRadius: 31, flexShrink: 0,
        display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', ...GLASS,
        background: 'color-mix(in oklch, var(--brand) 16%, oklch(0.99 0.006 80 / 0.5))' }}>
        <Sheen radius={31} />
        <Icon name="planRoute" size={27} color="var(--brand-deep)" stroke={2} />
      </button>
    </div>
  );
}

// ── 对话输入坞（规划 圆钮展开后）：返回主页 圆 + 对话输入框 ──────────────
function ChatDock({ onHome, onSend }) {
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 11 }}>
      <button onClick={onHome} aria-label="返回主页" style={{ position: 'relative', width: 58, height: 58, borderRadius: 29, flexShrink: 0,
        display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', ...GLASS }}>
        <Sheen radius={29} />
        <Icon name="home" size={23} color="var(--ink)" stroke={2} />
      </button>
      <div style={{ position: 'relative', flex: 1, height: 58, borderRadius: 29, padding: '0 8px 0 18px',
        display: 'flex', alignItems: 'center', gap: 10, overflow: 'hidden', ...GLASS }}>
        <Sheen radius={29} />
        <Icon name="sparkles" size={19} color="var(--brand-deep)" stroke={1.9} />
        <span style={{ flex: 1, fontSize: 14.5, color: 'var(--ink-3)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>拿不定主意？直接对话</span>
        <button onClick={onSend} style={{ width: 42, height: 42, borderRadius: 21, border: 'none', flexShrink: 0,
          background: 'var(--brand)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer',
          boxShadow: '0 4px 12px color-mix(in oklch, var(--brand) 40%, transparent)' }}>
          <Icon name="arrowRight" size={20} color="#fff" stroke={2.3} />
        </button>
      </div>
    </div>
  );
}

Object.assign(window, { GLASS, Sheen, InProgressBar, GlassDock, ChatDock });
