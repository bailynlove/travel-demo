// tripparts.jsx — 行程通用组件：交通腿、地点条目(带拖拽手柄)、路径地图、地点详情(含大模型引用)
const { Icon, Photo, Badge } = window;
const { transMeta, catIcon, catColor, defLinks } = window;

// 三条横杠拖拽手柄
function DragHandle() {
  return (
    <div style={{ flexShrink: 0, display: 'flex', flexDirection: 'column', gap: 3.5, padding: '0 2px', cursor: 'grab', opacity: 0.55 }}>
      {[0, 1, 2].map(j => <div key={j} style={{ width: 16, height: 2, borderRadius: 1, background: 'var(--ink-3)' }} />)}
    </div>
  );
}

// 条目之间的交通小栏
function TransitLeg({ leg }) {
  if (!leg) return null;
  const m = transMeta[leg.mode] || transMeta['步行'];
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 9, padding: '3px 0 3px 46px', margin: '1px 0' }}>
      <div style={{ width: 2, height: 22, borderLeft: '2px dashed var(--hairline-2)', marginLeft: 1 }} />
      <Icon name={m.icon} size={13} color={m.color} stroke={2} />
      <span style={{ fontSize: 12, color: 'var(--ink-3)', whiteSpace: 'nowrap' }}>{leg.mode} {leg.time} · {leg.dist}</span>
    </div>
  );
}

// 单个地点条目：左 计划时间 · 卡片 · 右 拖拽手柄
function StopRow({ stop, onOpen, showTime = true }) {
  const cc = catColor[stop.cat] || 'var(--terra)';
  return (
    <div style={{ display: 'flex', gap: 10, alignItems: 'stretch' }}>
      {showTime && (
        <div className="lr-tnum" style={{ width: 38, flexShrink: 0, fontSize: 12.5, fontWeight: 700, color: 'var(--ink-2)', paddingTop: 15, textAlign: 'right' }}>{stop.time}</div>
      )}
      <button onClick={() => onOpen && onOpen(stop)} style={{ flex: 1, textAlign: 'left', cursor: 'pointer', background: 'var(--card)', borderRadius: 16,
        border: '1px solid var(--hairline)', padding: 11, display: 'flex', gap: 12, alignItems: 'center', fontFamily: 'var(--sans)' }}>
        <Photo label="" height={56} style={{ width: 56, flexShrink: 0 }} radius={12} tone={stop.tone}>
          <div style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
            <Icon name={catIcon[stop.cat] || 'mapPin'} size={18} color="oklch(0.32 0.03 60 / 0.62)" stroke={2} />
          </div>
        </Photo>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
            <Icon name={catIcon[stop.cat] || 'mapPin'} size={13} color={cc} stroke={2} />
            <span style={{ fontSize: 11, color: 'var(--ink-3)', fontWeight: 600 }}>{stop.cat} · {stop.dur}</span>
            {stop.watch && <span style={{ display: 'inline-flex', alignItems: 'center', gap: 3, fontSize: 10.5, color: 'var(--brand)', fontWeight: 700 }}><Icon name="gauge" size={11} color="var(--brand)" stroke={2.2} />盯盘</span>}
          </div>
          <div className="lr-serif" style={{ fontSize: 16.5, fontWeight: 600, marginTop: 2, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{stop.name}</div>
          <div style={{ fontSize: 12, color: 'var(--ink-3)', marginTop: 2, display: 'flex', alignItems: 'center', gap: 4, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
            {stop.verified && <Icon name="checkCircle" size={13} color="var(--brand)" stroke={2} />}{stop.meta}
          </div>
        </div>
        <DragHandle />
      </button>
    </div>
  );
}

// 一天/一段的地点列表（含交通腿）
function StopList({ stops, onOpen, showTime = true }) {
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
      {stops.map((s, i) => (
        <React.Fragment key={i}>
          <TransitLeg leg={s.leg} />
          <StopRow stop={s} onOpen={onOpen} showTime={showTime} />
        </React.Fragment>
      ))}
    </div>
  );
}

// 当日路径地图
function MiniMap({ pins = [], tone = 'sage', height = 150 }) {
  const grad = {
    terra: 'radial-gradient(circle at 35% 35%, oklch(0.86 0.05 60), oklch(0.78 0.06 48))',
    sage: 'radial-gradient(circle at 35% 40%, oklch(0.85 0.04 150), oklch(0.75 0.05 152))',
    sky: 'radial-gradient(circle at 40% 35%, oklch(0.85 0.045 232), oklch(0.76 0.06 232))',
    ochre: 'radial-gradient(circle at 35% 35%, oklch(0.88 0.05 80), oklch(0.8 0.06 74))',
    sand: 'radial-gradient(circle at 35% 35%, oklch(0.9 0.03 78), oklch(0.83 0.04 72))',
  }[tone] || 'radial-gradient(circle at 35% 40%, oklch(0.85 0.04 150), oklch(0.75 0.05 152))';
  const path = pins.map((p, i) => (i ? 'L' : 'M') + p[0] + ' ' + p[1]).join(' ');
  return (
    <div style={{ position: 'relative', height, borderRadius: 18, overflow: 'hidden', background: grad, border: '1px solid var(--hairline)' }}>
      <div style={{ position: 'absolute', inset: 0, backgroundImage: 'repeating-linear-gradient(90deg, oklch(0 0 0/0.05) 0 1px, transparent 1px 30px), repeating-linear-gradient(0deg, oklch(0 0 0/0.05) 0 1px, transparent 1px 30px)' }} />
      <svg viewBox="0 0 440 280" preserveAspectRatio="xMidYMid slice" style={{ position: 'absolute', inset: 0, width: '100%', height: '100%' }} fill="none">
        <path d={path} stroke="oklch(0.32 0.06 30)" strokeWidth="3" strokeDasharray="2 9" strokeLinecap="round" opacity="0.7" />
        {pins.map((p, i) => (
          <g key={i}>
            <circle cx={p[0]} cy={p[1]} r="13" fill="#fff" />
            <circle cx={p[0]} cy={p[1]} r="13" fill="none" stroke="oklch(0.5 0.09 30)" strokeWidth="1.5" />
            <text x={p[0]} y={p[1] + 4.5} textAnchor="middle" fontSize="13" fontWeight="700" fill="oklch(0.42 0.09 30)" fontFamily="var(--sans)">{i + 1}</text>
          </g>
        ))}
      </svg>
      <span className="lr-mono" style={{ position: 'absolute', top: 8, left: 10, fontSize: 10, color: 'oklch(0.3 0.03 60 / 0.6)', background: 'oklch(1 0 0/0.55)', padding: '2px 7px', borderRadius: 6 }}>MAP · 当日路线</span>
    </div>
  );
}

// 地点详情底片：简介 + 大模型引用（图文块）
function PlaceDetail({ stop, onClose }) {
  if (!stop) return null;
  const cc = catColor[stop.cat] || 'var(--terra)';
  const links = (stop.place && stop.place.links) || defLinks(stop.name);
  const desc = (stop.place && stop.place.desc) || (stop.name + ' 是本日行程的一站。');
  return (
    <div style={{ position: 'absolute', inset: 0, zIndex: 90, display: 'flex', flexDirection: 'column', justifyContent: 'flex-end' }}>
      <div onClick={onClose} style={{ position: 'absolute', inset: 0, background: 'oklch(0.25 0.02 60 / 0.4)', backdropFilter: 'blur(2px)' }} />
      <div style={{ position: 'relative', maxHeight: '86%', background: 'var(--paper)', borderRadius: '26px 26px 0 0', overflow: 'hidden', display: 'flex', flexDirection: 'column',
        boxShadow: '0 -12px 40px oklch(0.3 0.03 60 / 0.25)', animation: 'sheetUp .34s cubic-bezier(.32,.72,0,1)' }}>
        {/* hero */}
        <div style={{ position: 'relative', flexShrink: 0 }}>
          <Photo label={stop.name} height={188} radius={0} tone={stop.tone}>
            <div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(180deg, transparent 35%, oklch(0.26 0.04 40 / 0.62))' }} />
          </Photo>
          <div style={{ position: 'absolute', top: 12, left: 0, right: 0, display: 'flex', justifyContent: 'center' }}>
            <div style={{ width: 38, height: 5, borderRadius: 3, background: 'oklch(1 0 0/0.7)' }} />
          </div>
          <button onClick={onClose} style={{ position: 'absolute', top: 14, right: 14, width: 34, height: 34, borderRadius: 17, border: 'none', cursor: 'pointer',
            background: 'oklch(0.2 0.02 60 / 0.4)', backdropFilter: 'blur(8px)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
            <Icon name="x" size={18} color="#fff" stroke={2.2} />
          </button>
          <div style={{ position: 'absolute', bottom: 14, left: 18, right: 18, color: '#fff' }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 7, fontSize: 12, fontWeight: 600 }}>
              <span style={{ display: 'inline-flex', alignItems: 'center', gap: 4, background: 'oklch(0.25 0.02 60 / 0.45)', backdropFilter: 'blur(6px)', padding: '3px 9px', borderRadius: 7 }}>
                <Icon name={catIcon[stop.cat] || 'mapPin'} size={12} color="#fff" stroke={2} />{stop.cat}
              </span>
              <span style={{ opacity: 0.92 }}>{stop.time} · {stop.dur}</span>
            </div>
            <h2 className="lr-serif" style={{ fontSize: 26, fontWeight: 600, margin: '8px 0 0' }}>{stop.name}</h2>
          </div>
        </div>

        <div style={{ overflow: 'auto', padding: '18px 20px 26px' }}>
          <div style={{ display: 'flex', gap: 9, marginBottom: 16 }}>
            <button style={{ flex: 1, border: 'none', background: 'var(--brand)', color: '#fff', fontFamily: 'var(--sans)', fontSize: 14.5, fontWeight: 600, padding: '12px', borderRadius: 13, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 7, cursor: 'pointer' }}><Icon name="navigation" size={16} color="#fff" stroke={2.2} />导航前往</button>
            <button style={{ border: '1.5px solid var(--hairline-2)', background: 'var(--card)', color: 'var(--ink-2)', padding: '12px 16px', borderRadius: 13, display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}><Icon name="bookmark" size={17} color="var(--ink-2)" /></button>
            <button style={{ border: '1.5px solid var(--hairline-2)', background: 'var(--card)', color: 'var(--ink-2)', padding: '12px 16px', borderRadius: 13, display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}><Icon name="share" size={17} color="var(--ink-2)" /></button>
          </div>

          <div style={{ fontSize: 14.5, color: 'var(--ink-2)', lineHeight: 1.65, textWrap: 'pretty', marginBottom: 22 }}>{desc}</div>

          <div style={{ display: 'flex', alignItems: 'center', gap: 7, marginBottom: 12 }}>
            <Icon name="sparkles" size={15} color="var(--brand-deep)" stroke={2} />
            <span style={{ fontSize: 12, fontWeight: 700, color: 'var(--ink-3)', letterSpacing: '0.1em' }}>资料来源 · AI 整理引用</span>
          </div>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 11 }}>
            {links.map((l, i) => (
              <a key={i} style={{ display: 'flex', gap: 12, alignItems: 'center', background: 'var(--card)', border: '1px solid var(--hairline)', borderRadius: 15, padding: 11, cursor: 'pointer', textDecoration: 'none' }}>
                <Photo label="" height={58} style={{ width: 58, flexShrink: 0 }} radius={11} tone={l.tone}>
                  <div style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Icon name="image" size={16} color="oklch(0.32 0.03 60 / 0.5)" stroke={1.7} /></div>
                </Photo>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontSize: 14, fontWeight: 600, color: 'var(--ink)', lineHeight: 1.35, textWrap: 'pretty' }}>{l.title}</div>
                  <div style={{ fontSize: 12, color: 'var(--ink-3)', marginTop: 4, lineHeight: 1.5, overflow: 'hidden', textOverflow: 'ellipsis', display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical' }}>{l.snippet}</div>
                  <div className="lr-mono" style={{ fontSize: 10.5, color: 'var(--brand-deep)', marginTop: 5, display: 'flex', alignItems: 'center', gap: 4 }}><Icon name="globe" size={11} color="var(--brand-deep)" stroke={2} />{l.source}</div>
                </div>
                <Icon name="arrowUpRight" size={17} color="var(--ink-3)" stroke={2} />
              </a>
            ))}
          </div>
          <div style={{ fontSize: 10.5, color: 'var(--ink-3)', lineHeight: 1.5, marginTop: 14, textWrap: 'pretty' }}>引用内容由 AI 汇总自公开来源，可能存在偏差，请以官方信息为准。</div>
        </div>
      </div>
    </div>
  );
}

if (typeof document !== 'undefined' && !document.getElementById('lr-sheet-kf')) {
  const st = document.createElement('style'); st.id = 'lr-sheet-kf';
  st.textContent = '@keyframes sheetUp{from{transform:translateY(100%)}to{transform:translateY(0)}}';
  document.head.appendChild(st);
}

Object.assign(window, { DragHandle, TransitLeg, StopRow, StopList, MiniMap, PlaceDetail });
