// plan.jsx — 行程规划结果：每日路线 / 地图 / 攻略 · 3 个方向
const { StatusBar, HomeIndicator, Photo, Icon, Chip, Badge } = window;

const transIcon = { 景点: 'mapPin', 餐厅: 'utensils', 住宿: 'bed', 交通: 'train', 步行: 'navigation' };

function PlanHeaderBar({ title, sub, dark }) {
  return (
    <div style={{ padding: '0 20px 6px', display: 'flex', alignItems: 'center', gap: 12, flexShrink: 0 }}>
      <div style={{ width: 40, height: 40, borderRadius: 13, background: dark ? 'oklch(1 0 0/0.15)' : 'var(--card)', border: dark ? 'none' : '1px solid var(--hairline)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
        <Icon name="chevronLeft" size={22} color={dark ? '#fff' : 'var(--ink-2)'} />
      </div>
      <div style={{ flex: 1 }}>
        <div className="lr-serif" style={{ fontSize: 18, fontWeight: 600, color: dark ? '#fff' : 'var(--ink)' }}>{title}</div>
        {sub && <div style={{ fontSize: 12, color: dark ? 'oklch(1 0 0/0.8)' : 'var(--ink-3)' }}>{sub}</div>}
      </div>
      <Icon name="share" size={20} color={dark ? '#fff' : 'var(--ink-2)'} />
    </div>
  );
}

function DayTabs({ active = 2 }) {
  const days = [['1', '大阪'], ['2', '大阪'], ['3', '京都'], ['4', '京都'], ['5', '奈良'], ['6', '奈良']];
  return (
    <div style={{ display: 'flex', gap: 9, padding: '8px 20px 4px', overflow: 'hidden', flexShrink: 0 }}>
      {days.map(([d, c], i) => (
        <div key={i} style={{ flexShrink: 0, textAlign: 'center', padding: '8px 0', width: 52, borderRadius: 14,
          background: i === active ? 'var(--brand)' : 'var(--card)', border: i === active ? 'none' : '1px solid var(--hairline)' }}>
          <div style={{ fontSize: 10.5, color: i === active ? 'oklch(1 0 0/0.8)' : 'var(--ink-3)', fontWeight: 600 }}>DAY</div>
          <div className="lr-tnum" style={{ fontSize: 19, fontWeight: 700, color: i === active ? '#fff' : 'var(--ink)', lineHeight: 1.1 }}>{d}</div>
          <div style={{ fontSize: 10, color: i === active ? 'oklch(1 0 0/0.8)' : 'var(--ink-3)' }}>{c}</div>
        </div>
      ))}
    </div>
  );
}

// ───────────────────────── A · 每日时间线 ─────────────────────────
function PlanA() {
  const stops = [
    { time: '09:00', type: '景点', name: '清水寺', dur: '1.5h', tone: 'terra', meta: '建议早到避人 · ¥40', watch: true },
    { trans: '步行 12 分 · 800m' },
    { time: '11:00', type: '景点', name: '二年坂 · 三年坂', dur: '1h', tone: 'sand', meta: '老街 · 摄影出片' },
    { time: '12:30', type: '餐厅', name: '京豆庵 汤豆腐', dur: '1h', tone: 'sage', meta: '评分 4.6 · 已验证真实', verified: true },
    { trans: '公交 18 分' },
    { time: '15:00', type: '景点', name: '伏见稻荷大社', dur: '2h', tone: 'terra', meta: '千本鸟居' },
  ];
  return (
    <div className="lr-screen" style={{ width: '100%', height: '100%', background: 'var(--paper)', display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      <StatusBar />
      <PlanHeaderBar title="关西の初夏" sub="6 天 · 已就近优化" />
      <DayTabs active={2} />
      <div style={{ padding: '12px 20px 0', overflow: 'hidden' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'baseline', marginBottom: 12, gap: 10 }}>
          <h2 className="lr-serif" style={{ fontSize: 19, fontWeight: 600, margin: 0, whiteSpace: 'nowrap' }}>第 3 天 · 京都东山</h2>
          <span className="lr-tnum" style={{ fontSize: 12, color: 'var(--ink-3)', flexShrink: 0, whiteSpace: 'nowrap' }}>约 6.5h · ¥120</span>
        </div>
        <div>
          {stops.map((s, i) => s.trans ? (
            <div key={i} style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '2px 0 2px 9px', margin: '2px 0' }}>
              <div style={{ width: 2, height: 26, background: 'var(--hairline-2)', borderLeft: '2px dashed var(--hairline-2)' }} />
              <Icon name="navigation" size={13} color="var(--ink-3)" />
              <span style={{ fontSize: 12, color: 'var(--ink-3)', whiteSpace: 'nowrap' }}>{s.trans}</span>
            </div>
          ) : (
            <div key={i} style={{ display: 'flex', gap: 13, marginBottom: 12 }}>
              <div className="lr-tnum" style={{ width: 40, flexShrink: 0, fontSize: 13, fontWeight: 600, color: 'var(--ink-2)', paddingTop: 14, textAlign: 'right' }}>{s.time}</div>
              <div style={{ flex: 1, background: 'var(--card)', borderRadius: 16, border: '1px solid var(--hairline)', padding: 11, display: 'flex', gap: 12, alignItems: 'center' }}>
                <Photo label="" height={54} style={{ width: 54, flexShrink: 0 }} radius={12} tone={s.tone}><div /></Photo>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
                    <Icon name={transIcon[s.type]} size={14} color="var(--terra)" stroke={2} />
                    <span style={{ fontSize: 11, color: 'var(--ink-3)', fontWeight: 600 }}>{s.type} · {s.dur}</span>
                  </div>
                  <div className="lr-serif" style={{ fontSize: 16.5, fontWeight: 600, marginTop: 2 }}>{s.name}</div>
                  <div style={{ fontSize: 12, color: 'var(--ink-3)', marginTop: 2, display: 'flex', alignItems: 'center', gap: 4 }}>
                    {s.verified && <Icon name="checkCircle" size={13} color="var(--brand)" stroke={2} />}{s.meta}
                  </div>
                </div>
                {s.watch && <div style={{ alignSelf: 'flex-start' }}><Icon name="gauge" size={18} color="var(--brand)" /></div>}
              </div>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}

// ───────────────────────── B · 地图 + 行程抽屉 ─────────────────────────
function PlanB() {
  return (
    <div className="lr-screen" style={{ width: '100%', height: '100%', background: 'var(--paper)', display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      <div style={{ position: 'relative', height: 332, flexShrink: 0, background: 'radial-gradient(circle at 35% 40%, oklch(0.85 0.04 150), oklch(0.74 0.05 152))' }}>
        <StatusBar dark />
        <PlanHeaderBar title="第 3 天 · 京都东山" sub="4 个停留点" dark />
        <div style={{ position: 'absolute', inset: 0, backgroundImage: 'repeating-linear-gradient(90deg, oklch(0 0 0/0.05) 0 1px, transparent 1px 32px), repeating-linear-gradient(0deg, oklch(0 0 0/0.05) 0 1px, transparent 1px 32px)' }} />
        <svg style={{ position: 'absolute', inset: 0 }} width="100%" height="100%" viewBox="0 0 440 332" preserveAspectRatio="none" fill="none">
          <path d="M100 150 C 150 120, 210 170, 250 200 S 320 250, 350 230" stroke="var(--brand-deep)" strokeWidth="3" strokeDasharray="2 9" strokeLinecap="round" />
        </svg>
        {[[100, 150, '1'], [250, 200, '2'], [350, 230, '3']].map(([x, y, n], i) => (
          <div key={i} style={{ position: 'absolute', left: x, top: y, transform: 'translate(-50%,-50%)', width: 26, height: 26, borderRadius: 14, background: 'var(--brand)', color: '#fff', fontSize: 13, fontWeight: 700, display: 'flex', alignItems: 'center', justifyContent: 'center', border: '3px solid #fff', boxShadow: '0 3px 8px rgba(0,0,0,.25)' }}>{n}</div>
        ))}
      </div>
      <div style={{ flex: 1, marginTop: -22, background: 'var(--paper)', borderRadius: '26px 26px 0 0', padding: '14px 22px 0', overflow: 'hidden' }}>
        <div style={{ width: 38, height: 5, borderRadius: 3, background: 'var(--hairline-2)', margin: '0 auto 14px' }} />
        <div style={{ display: 'flex', gap: 9, marginBottom: 16 }}>
          {['全部', '景点', '美食', '住宿'].map((t, i) => <Chip key={t} size="sm" active={i === 0}>{t}</Chip>)}
        </div>
        {[
          { n: '清水寺', t: '景点 · 09:00', tone: 'terra', r: '4.8', tag: '必去' },
          { n: '京豆庵 汤豆腐', t: '午餐 · 12:30', tone: 'sage', r: '4.6', tag: '已验证' },
          { n: '伏见稻荷大社', t: '景点 · 15:00', tone: 'terra', r: '4.9', tag: '出片' },
        ].map((s, i) => (
          <div key={i} style={{ display: 'flex', gap: 13, alignItems: 'center', padding: '11px 0', borderBottom: i < 2 ? '1px solid var(--hairline)' : 'none' }}>
            <div style={{ width: 26, height: 26, borderRadius: 14, background: 'var(--brand-tint-2)', color: 'var(--brand-deep)', fontWeight: 700, fontSize: 13, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>{i + 1}</div>
            <Photo label="" height={56} style={{ width: 56, flexShrink: 0 }} radius={13} tone={s.tone}><div /></Photo>
            <div style={{ flex: 1, minWidth: 0 }}>
              <div className="lr-serif" style={{ fontSize: 16.5, fontWeight: 600 }}>{s.n}</div>
              <div style={{ fontSize: 12.5, color: 'var(--ink-3)', marginTop: 2 }}>{s.t}</div>
              <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 5 }}>
                <span style={{ display: 'flex', alignItems: 'center', gap: 3, fontSize: 12, fontWeight: 600 }}><Icon name="star" size={12} color="var(--ochre)" fill="var(--ochre)" stroke={0} />{s.r}</span>
                <Badge color={s.tag === '已验证' ? 'var(--brand)' : 'var(--terra)'}>{s.tag}</Badge>
              </div>
            </div>
            <Icon name="navigation" size={19} color="var(--brand)" />
          </div>
        ))}
      </div>
    </div>
  );
}

// ───────────────────────── C · 杂志跨页 ─────────────────────────
function PlanC() {
  return (
    <div className="lr-screen" style={{ width: '100%', height: '100%', background: 'var(--paper)', display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      <div style={{ position: 'relative', flexShrink: 0 }}>
        <Photo label="京都 · 东山" height={300} radius={0} tone="terra">
          <div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(180deg, oklch(0.25 0.04 40/0.45) 0%, transparent 30%, oklch(0.24 0.04 40/0.7))' }} />
        </Photo>
        <div style={{ position: 'absolute', top: 0, left: 0, right: 0 }}><StatusBar dark /></div>
        <div style={{ position: 'absolute', top: 56, left: 20, right: 20, display: 'flex', justifyContent: 'space-between' }}>
          <div style={{ width: 40, height: 40, borderRadius: 13, background: 'oklch(1 0 0/0.18)', backdropFilter: 'blur(6px)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Icon name="chevronLeft" size={22} color="#fff" /></div>
          <div style={{ width: 40, height: 40, borderRadius: 13, background: 'oklch(1 0 0/0.18)', backdropFilter: 'blur(6px)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Icon name="share" size={19} color="#fff" /></div>
        </div>
        <div style={{ position: 'absolute', bottom: 22, left: 24, right: 24, color: '#fff' }}>
          <div style={{ fontSize: 12.5, fontWeight: 600, letterSpacing: '0.18em', opacity: 0.9 }}>DAY 03 — 关西の初夏</div>
          <h1 className="lr-serif" style={{ fontSize: 34, fontWeight: 600, margin: '6px 0 0', lineHeight: 1.1 }}>京都，慢走东山</h1>
          <div style={{ display: 'flex', gap: 16, marginTop: 12, fontSize: 13 }}>
            <span style={{ display: 'flex', alignItems: 'center', gap: 5, flexShrink: 0, whiteSpace: 'nowrap' }}><Icon name="mapPin" size={15} color="#fff" stroke={2} />4 站</span>
            <span style={{ display: 'flex', alignItems: 'center', gap: 5, flexShrink: 0, whiteSpace: 'nowrap' }}><Icon name="clock" size={15} color="#fff" stroke={2} />6.5 小时</span>
            <span style={{ display: 'flex', alignItems: 'center', gap: 5, flexShrink: 0, whiteSpace: 'nowrap' }}><Icon name="wallet" size={15} color="#fff" stroke={2} />¥120</span>
          </div>
        </div>
      </div>
      <div style={{ padding: '20px 24px 0', overflow: 'hidden' }}>
        {[
          { time: '上午', name: '清水寺 · 二年坂', txt: '清晨人少，沿石板坂道一路向上，木造舞台俯瞰京都市景。', tone: 'sand' },
          { time: '午后', name: '伏见稻荷大社', txt: '千本鸟居的朱红隧道，越往山上越安静，适合出片。', tone: 'terra' },
        ].map((b, i) => (
          <div key={i} style={{ display: 'flex', gap: 15, marginBottom: 18 }}>
            <div style={{ flexShrink: 0, textAlign: 'center' }}>
              <div className="lr-serif" style={{ fontSize: 15, fontWeight: 600, color: 'var(--terra)' }}>{b.time}</div>
              <div style={{ width: 1, height: 40, background: 'var(--hairline-2)', margin: '6px auto 0' }} />
            </div>
            <div style={{ flex: 1 }}>
              <div className="lr-serif" style={{ fontSize: 18, fontWeight: 600 }}>{b.name}</div>
              <div style={{ fontSize: 13.5, color: 'var(--ink-2)', lineHeight: 1.6, marginTop: 5, textWrap: 'pretty' }}>{b.txt}</div>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}

Object.assign(window, { PlanA, PlanB, PlanC });
