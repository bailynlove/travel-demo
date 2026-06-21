// content.jsx — 主页 / 盯盘 页面内容（壳由 App 提供 状态栏 + 玻璃底栏）
const { Icon, Photo, Badge } = window;

const PAD_BOTTOM = 168; // clear the floating in-progress bar + glass dock
const HOME_SLOGANS = {
  pendingDeparture: '下一站在等你',
  inProgress: '正在路上',
  finished: '旅程已成章',
};

function homeSloganFor({ hasUpcoming = false, trips = [] }) {
  const statuses = trips.map((trip) => trip.m || trip.status || trip.badge).filter(Boolean);
  if (statuses.some((status) => status === '行程中')) return HOME_SLOGANS.inProgress;
  if (hasUpcoming || statuses.some((status) => ['盯盘中', '规划中', '已确认', '草稿'].includes(status))) return HOME_SLOGANS.pendingDeparture;
  if (statuses.some((status) => ['已完成', '已结束', '游记'].includes(status))) return HOME_SLOGANS.finished;
  return HOME_SLOGANS.pendingDeparture;
}

// ── 主页 ──────────────────────────────────────────────────────────────────
function HomeContent({ onOpenMe }) {
  const trips = [
    { t: '滇西环线', s: '大理 · 丽江 · 香格里拉', m: '行程中', mc: 'var(--brand)', tone: 'sage', n: '第 3 天 / 8' },
    { t: '周末·莫干山', s: '裸心谷 · 露营', m: '已完成', mc: 'var(--ink-3)', tone: 'sand', n: '已写游记' },
    { t: '北海道·雪', s: '札幌 · 小樽 · 富良野', m: '草稿', mc: 'var(--ochre)', tone: 'sky', n: '5 个停留点' },
  ];
  return (
    <div style={{ height: '100%', overflow: 'auto' }}>
      <div style={{ padding: '2px 22px ' + PAD_BOTTOM + 'px' }}>
        {/* top row: 我的 avatar (左上) + 通知 */}
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: 16 }}>
          <button onClick={onOpenMe} aria-label="我的" style={{ display: 'flex', alignItems: 'center', gap: 9, border: 'none', background: 'transparent', cursor: 'pointer', padding: 0 }}>
            <Photo label="" height={42} radius={21} tone="green" style={{ width: 42 }}>
              <div style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                <span className="lr-serif" style={{ fontSize: 18, fontWeight: 600, color: 'oklch(0.32 0.05 167)' }}>林</span>
              </div>
            </Photo>
            <span style={{ display: 'flex', flexDirection: 'column', alignItems: 'flex-start' }}>
              <span style={{ fontSize: 11, color: 'var(--ink-3)', lineHeight: 1.2 }}>我的</span>
              <span style={{ fontSize: 14, fontWeight: 600, lineHeight: 1.2 }}>林屿</span>
            </span>
          </button>
          <div style={{ width: 42, height: 42, borderRadius: 21, background: 'var(--card)', border: '1px solid var(--hairline)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
            <Icon name="bell" size={20} color="var(--ink-2)" />
          </div>
        </div>

        <div style={{ marginBottom: 18 }}>
          <div style={{ fontSize: 13, color: 'var(--ink-3)', fontWeight: 500 }}>六月 · 上海多云</div>
          <h1 className="lr-serif" style={{ fontSize: 29, fontWeight: 600, margin: '3px 0 0', letterSpacing: '0.01em' }}>{homeSloganFor({ hasUpcoming: true, trips })}</h1>
        </div>

        {/* 即将出发 */}
        <div style={{ fontSize: 12, fontWeight: 700, color: 'var(--ink-3)', letterSpacing: '0.12em', marginBottom: 11 }}>即将出发</div>
        <div style={{ borderRadius: 24, overflow: 'hidden', background: 'var(--card)', boxShadow: '0 12px 30px oklch(0.5 0.03 60 / 0.10)', border: '1px solid var(--hairline)', marginBottom: 24 }}>
          <Photo label="京都 · 清水寺" height={184} radius={0} tone="terra">
            <div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(180deg, transparent 40%, oklch(0.28 0.04 40 / 0.55))' }} />
            <div style={{ position: 'absolute', top: 14, left: 14 }}>
              <Badge color="#fff" soft={false} style={{ background: 'oklch(0.3 0.02 60 / 0.5)', backdropFilter: 'blur(6px)' }}><Icon name="gauge" size={12} color="#fff" stroke={2} />盯盘中</Badge>
            </div>
            <div style={{ position: 'absolute', bottom: 14, left: 16, right: 16, color: '#fff', display: 'flex', justifyContent: 'space-between', alignItems: 'flex-end' }}>
              <div>
                <div className="lr-serif" style={{ fontSize: 23, fontWeight: 600 }}>关西の初夏</div>
                <div style={{ fontSize: 12.5, opacity: 0.9, marginTop: 2 }}>大阪 · 京都 · 奈良 · 6 天</div>
              </div>
              <div className="lr-tnum" style={{ textAlign: 'right' }}>
                <div style={{ fontSize: 26, fontWeight: 700, lineHeight: 1 }}>12</div>
                <div style={{ fontSize: 11, opacity: 0.85 }}>天后</div>
              </div>
            </div>
          </Photo>
          <div style={{ padding: '14px 16px', display: 'flex', alignItems: 'center', justifyContent: 'space-between' }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 9 }}>
              <div style={{ width: 34, height: 34, borderRadius: 10, background: 'var(--brand-tint)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                <Icon name="trendingDown" size={18} color="var(--brand-deep)" stroke={2} />
              </div>
              <div>
                <div style={{ fontSize: 13.5, fontWeight: 600 }}>机票较昨日 <span style={{ color: 'var(--brand-deep)' }}>↓ ¥220</span></div>
                <div style={{ fontSize: 12, color: 'var(--ink-3)' }}>建议 6/12–6/15 下单 · 置信中</div>
              </div>
            </div>
            <Icon name="chevronRight" size={20} color="var(--ink-3)" />
          </div>
        </div>

        {/* 我的旅行 */}
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'baseline', marginBottom: 12 }}>
          <div style={{ fontSize: 12, fontWeight: 700, color: 'var(--ink-3)', letterSpacing: '0.12em' }}>我的旅行</div>
          <span style={{ fontSize: 13, color: 'var(--brand-deep)', fontWeight: 500 }}>全部 8</span>
        </div>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
          {trips.map((c, i) => (
            <div key={i} style={{ display: 'flex', gap: 13, alignItems: 'center', background: 'var(--card)', borderRadius: 18, padding: 10, border: '1px solid var(--hairline)' }}>
              <Photo label="" height={64} style={{ width: 64, flexShrink: 0 }} radius={13} tone={c.tone} />
              <div style={{ flex: 1, minWidth: 0 }}>
                <div className="lr-serif" style={{ fontSize: 17, fontWeight: 600 }}>{c.t}</div>
                <div style={{ fontSize: 12.5, color: 'var(--ink-3)', marginTop: 1, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{c.s}</div>
                <div style={{ fontSize: 11.5, color: 'var(--ink-3)', marginTop: 4 }}>{c.n}</div>
              </div>
              <Badge color={c.mc}>{c.m}</Badge>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}

// ── 盯盘 ──────────────────────────────────────────────────────────────────
function Spark({ data, up, w = 86, h = 34 }) {
  const lo = Math.min(...data), hi = Math.max(...data) || 1;
  const x = (i) => (i / (data.length - 1)) * w;
  const y = (p) => h - ((p - lo) / (hi - lo || 1)) * (h - 6) - 3;
  const d = data.map((p, i) => (i ? 'L' : 'M') + x(i).toFixed(1) + ' ' + y(p).toFixed(1)).join(' ');
  const col = up ? 'var(--terra)' : 'var(--brand)';
  return (
    <svg viewBox={`0 0 ${w} ${h}`} width={w} height={h}>
      <path d={d + ` L${w} ${h} L0 ${h} Z`} fill={col} opacity="0.10" />
      <path d={d} fill="none" stroke={col} strokeWidth="2" strokeLinejoin="round" strokeLinecap="round" />
    </svg>
  );
}

function WatchContent({ onOpenMe }) {
  const items = [
    { ic: 'plane', t: '上海 → 大阪', s: '机票 · 6.24', price: '¥438', delta: '↓ ¥220', up: false, data: [560, 540, 520, 505, 488, 470, 455, 440, 438], tag: '建议下单', tc: 'var(--brand)' },
    { ic: 'bed', t: 'MIMARU 京都', s: '住宿 · 3 晚', price: '¥1,860', delta: '↑ ¥140', up: true, data: [1600, 1650, 1700, 1720, 1780, 1800, 1860], tag: '价格回升', tc: 'var(--terra)' },
    { ic: 'mapPin', t: '环球影城门票', s: '门票 · 1 日券', price: '¥520', delta: '持平', up: false, data: [520, 518, 522, 520, 519, 520, 520], tag: '已达目标价', tc: 'var(--brand)' },
  ];
  return (
    <div style={{ height: '100%', overflow: 'auto' }}>
      <div style={{ padding: '2px 22px ' + PAD_BOTTOM + 'px' }}>
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: 16 }}>
          <button onClick={onOpenMe} aria-label="我的" style={{ border: 'none', background: 'transparent', cursor: 'pointer', padding: 0 }}>
            <Photo label="" height={42} radius={21} tone="green" style={{ width: 42 }}>
              <div style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                <span className="lr-serif" style={{ fontSize: 18, fontWeight: 600, color: 'oklch(0.32 0.05 167)' }}>林</span>
              </div>
            </Photo>
          </button>
          <div style={{ width: 42, height: 42, borderRadius: 14, background: 'var(--card)', border: '1px solid var(--hairline)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Icon name="plus" size={22} color="var(--brand-deep)" stroke={2.1} /></div>
        </div>

        <h1 className="lr-serif" style={{ fontSize: 29, fontWeight: 600, margin: '0 0 2px' }}>盯盘</h1>
        <div style={{ fontSize: 13, color: 'var(--ink-3)', marginBottom: 16 }}>关西の初夏 · 3 项监控中</div>

        <div style={{ background: 'var(--brand)', borderRadius: 18, padding: '16px 18px', color: '#fff', display: 'flex', alignItems: 'center', gap: 13, marginBottom: 16 }}>
          <div style={{ width: 42, height: 42, borderRadius: 13, background: 'oklch(1 0 0/0.2)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><Icon name="trendingDown" size={22} color="#fff" stroke={2.1} /></div>
          <div style={{ flex: 1 }}>
            <div style={{ fontSize: 15, fontWeight: 600 }}>本次旅行已为你省下 ¥360</div>
            <div style={{ fontSize: 12.5, opacity: 0.9, marginTop: 1 }}>2 项处于建议下单时段</div>
          </div>
        </div>

        <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
          {items.map((it, i) => (
            <div key={i} style={{ background: 'var(--card)', borderRadius: 18, border: '1px solid var(--hairline)', padding: 14, display: 'flex', alignItems: 'center', gap: 13 }}>
              <div style={{ width: 44, height: 44, borderRadius: 13, background: 'var(--paper-2)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><Icon name={it.ic} size={22} color="var(--ink-2)" /></div>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ fontSize: 15, fontWeight: 600 }}>{it.t}</div>
                <div style={{ fontSize: 12, color: 'var(--ink-3)', marginTop: 1 }}>{it.s}</div>
                <div style={{ marginTop: 5 }}><Badge color={it.tc}>{it.tag}</Badge></div>
              </div>
              <div style={{ textAlign: 'right' }}>
                <Spark data={it.data} up={it.up} />
                <div className="lr-tnum" style={{ fontSize: 16, fontWeight: 700, marginTop: 2 }}>{it.price}</div>
                <div className="lr-tnum" style={{ fontSize: 11.5, fontWeight: 600, color: it.up ? 'var(--terra)' : 'var(--brand-deep)' }}>{it.delta}</div>
              </div>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}

Object.assign(window, { HomeContent, WatchContent, PAD_BOTTOM });
