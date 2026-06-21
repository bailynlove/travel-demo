// home.jsx — 首页 / 我的旅行列表 · 3 个方向
const { StatusBar, TabBar, Photo, Icon, Chip, Badge } = window;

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

function HomeShell({ children, bg = 'var(--paper)', active = 'home', dark, tabItems }) {
  return (
    <div className="lr-screen" style={{ width: '100%', height: '100%', background: bg, display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
      <StatusBar dark={dark} />
      <div style={{ flex: 1, overflow: 'hidden', position: 'relative' }}>{children}</div>
      <TabBar active={active} items={tabItems} />
    </div>
  );
}

// ───────────────────────── A · 杂志列表 ─────────────────────────
function HomeA() {
  const trips = [
    { t: '滇西环线', s: '大理 · 丽江 · 香格里拉', m: '规划中', mc: 'var(--ochre)', tone: 'sage', n: '8 个停留点' },
    { t: '周末·莫干山', s: '裸心谷 · 露营', m: '已完成', mc: 'var(--ink-3)', tone: 'sand', n: '已写游记' },
  ];
  return (
    <HomeShell>
      <div style={{ padding: '4px 24px 20px' }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start' }}>
          <div>
            <div style={{ fontSize: 13.5, color: 'var(--ink-3)', fontWeight: 500 }}>六月 · 上海多云</div>
            <h1 className="lr-serif" style={{ fontSize: 30, fontWeight: 600, margin: '4px 0 0', letterSpacing: '0.01em' }}>{homeSloganFor({ hasUpcoming: true, trips })}</h1>
          </div>
          <div style={{ width: 44, height: 44, borderRadius: 22, background: 'var(--paper-2)', display: 'flex', alignItems: 'center', justifyContent: 'center', border: '1px solid var(--hairline)' }}>
            <Icon name="bell" size={21} color="var(--ink-2)" />
          </div>
        </div>
      </div>

      <div style={{ padding: '0 24px' }}>
        <div style={{ fontSize: 12, fontWeight: 700, color: 'var(--ink-3)', letterSpacing: '0.12em', marginBottom: 12 }}>即将出发</div>
        <div style={{ borderRadius: 24, overflow: 'hidden', background: 'var(--card)', boxShadow: '0 12px 30px oklch(0.5 0.03 60 / 0.10)', border: '1px solid var(--hairline)' }}>
          <Photo label="京都 · 清水寺" height={188} radius={0} tone="terra">
            <div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(180deg, transparent 40%, oklch(0.28 0.04 40 / 0.55))' }} />
            <div style={{ position: 'absolute', top: 14, left: 14, display: 'flex', gap: 7 }}>
              <Badge color="#fff" soft={false} style={{ background: 'oklch(0.3 0.02 60 / 0.55)', backdropFilter: 'blur(6px)' }}><Icon name="gauge" size={12} color="#fff" stroke={2} />盯盘中</Badge>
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
      </div>

      <div style={{ padding: '22px 24px 0', display: 'flex', justifyContent: 'space-between', alignItems: 'baseline' }}>
        <div style={{ fontSize: 12, fontWeight: 700, color: 'var(--ink-3)', letterSpacing: '0.12em' }}>我的旅行</div>
        <span style={{ fontSize: 13, color: 'var(--brand-deep)', fontWeight: 500 }}>全部 8</span>
      </div>
      <div style={{ padding: '12px 24px 0', display: 'flex', flexDirection: 'column', gap: 12 }}>
        {trips.map((c, i) => (
          <div key={i} style={{ display: 'flex', gap: 13, alignItems: 'center', background: 'var(--card)', borderRadius: 18, padding: 10, border: '1px solid var(--hairline)' }}>
            <Photo label="cover" height={64} style={{ width: 64, flexShrink: 0 }} radius={13} tone={c.tone} />
            <div style={{ flex: 1, minWidth: 0 }}>
              <div className="lr-serif" style={{ fontSize: 17, fontWeight: 600 }}>{c.t}</div>
              <div style={{ fontSize: 12.5, color: 'var(--ink-3)', marginTop: 1, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{c.s}</div>
              <div style={{ fontSize: 11.5, color: 'var(--ink-3)', marginTop: 4 }}>{c.n}</div>
            </div>
            <Badge color={c.mc}>{c.m}</Badge>
          </div>
        ))}
      </div>
    </HomeShell>
  );
}

// ───────────────────────── B · 全幅封面流 ─────────────────────────
function HomeB() {
  const trips = [
    { t: '关西の初夏', s: '大阪 · 京都 · 奈良', d: '6.24 – 6.29', tone: 'terra', status: '盯盘中', sc: 'var(--brand)', icon: 'gauge' },
    { t: '滇西环线', s: '大理 · 丽江 · 香格里拉', d: '7.10 – 7.18', tone: 'sage', status: '规划中', sc: 'var(--ochre)', icon: 'route' },
    { t: '北海道·雪', s: '札幌 · 小樽 · 富良野', d: '已完成', tone: 'sky', status: '游记', sc: 'var(--ink-3)', icon: 'bookmark' },
  ];
  return (
    <HomeShell bg="var(--paper-2)">
      <div style={{ padding: '4px 24px 16px', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
        <h1 className="lr-serif" style={{ fontSize: 26, fontWeight: 600, margin: 0 }}>我的旅行</h1>
        <div style={{ display: 'flex', gap: 10 }}>
          <div style={{ width: 42, height: 42, borderRadius: 14, background: 'var(--card)', display: 'flex', alignItems: 'center', justifyContent: 'center', border: '1px solid var(--hairline)' }}><Icon name="search" size={20} color="var(--ink-2)" /></div>
          <div style={{ width: 42, height: 42, borderRadius: 14, background: 'var(--card)', display: 'flex', alignItems: 'center', justifyContent: 'center', border: '1px solid var(--hairline)' }}><Icon name="filter" size={19} color="var(--ink-2)" /></div>
        </div>
      </div>
      <div style={{ padding: '0 24px', display: 'flex', flexDirection: 'column', gap: 16 }}>
        {trips.map((t, i) => (
          <div key={i} style={{ borderRadius: 22, overflow: 'hidden', position: 'relative', boxShadow: '0 8px 22px oklch(0.5 0.03 60 / 0.10)' }}>
            <Photo label={t.t} height={i === 0 ? 196 : 150} radius={0} tone={t.tone}>
              <div style={{ position: 'absolute', inset: 0, background: 'linear-gradient(180deg, oklch(0.28 0.04 40 / 0.12) 30%, oklch(0.24 0.04 40 / 0.62))' }} />
              <div style={{ position: 'absolute', top: 14, right: 14 }}>
                <Badge color="#fff" soft={false} style={{ background: 'oklch(0.28 0.02 60 / 0.5)', backdropFilter: 'blur(6px)' }}><Icon name={t.icon} size={12} color="#fff" stroke={2} />{t.status}</Badge>
              </div>
              <div style={{ position: 'absolute', bottom: 16, left: 18, right: 18, color: '#fff' }}>
                <div style={{ fontSize: 12, opacity: 0.9, fontWeight: 500, letterSpacing: '0.04em' }}>{t.d}</div>
                <div className="lr-serif" style={{ fontSize: 25, fontWeight: 600, marginTop: 2 }}>{t.t}</div>
                <div style={{ fontSize: 13, opacity: 0.92, marginTop: 3, display: 'flex', alignItems: 'center', gap: 5 }}><Icon name="mapPin" size={14} color="#fff" stroke={2} />{t.s}</div>
              </div>
            </Photo>
          </div>
        ))}
      </div>
    </HomeShell>
  );
}

// ───────────────────────── C · 地图前置 + 时间线 ─────────────────────────
function HomeC() {
  return (
    <HomeShell dark active="home">
      <div style={{ position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column' }}>
        {/* map hero */}
        <div style={{ height: 300, position: 'relative', flexShrink: 0,
          background: 'radial-gradient(circle at 30% 30%, oklch(0.82 0.045 150), oklch(0.72 0.05 152)), repeating-linear-gradient(0deg, oklch(0 0 0/0.04) 0 1px, transparent 1px 26px)' }}>
          <div style={{ position: 'absolute', inset: 0, backgroundImage: 'repeating-linear-gradient(90deg, oklch(0 0 0/0.05) 0 1px, transparent 1px 26px), repeating-linear-gradient(0deg, oklch(0 0 0/0.05) 0 1px, transparent 1px 26px)' }} />
          {/* route line */}
          <svg style={{ position: 'absolute', inset: 0 }} width="100%" height="100%" viewBox="0 0 440 300" preserveAspectRatio="none" fill="none">
            <path d="M70 90 C 150 60, 200 150, 260 130 S 360 200, 380 230" stroke="var(--terra)" strokeWidth="3" strokeDasharray="2 9" strokeLinecap="round" />
          </svg>
          {[[70, 90, '大理'], [260, 130, '丽江'], [380, 230, '香格里拉']].map(([x, y, n], i) => (
            <div key={i} style={{ position: 'absolute', left: x, top: y, transform: 'translate(-50%,-100%)', display: 'flex', flexDirection: 'column', alignItems: 'center' }}>
              <div style={{ background: 'var(--card)', padding: '3px 9px', borderRadius: 8, fontSize: 11.5, fontWeight: 600, boxShadow: '0 2px 8px rgba(0,0,0,.18)', whiteSpace: 'nowrap' }}>{n}</div>
              <div style={{ width: 14, height: 14, borderRadius: 8, background: 'var(--terra)', border: '3px solid #fff', marginTop: 3, boxShadow: '0 2px 6px rgba(0,0,0,.25)' }} />
            </div>
          ))}
          <div style={{ position: 'absolute', top: 4, left: 24, right: 24, display: 'flex', justifyContent: 'space-between' }}>
            <span className="lr-mono" style={{ fontSize: 10.5, color: 'oklch(0.3 0.02 150 / 0.6)', background: 'oklch(1 0 0/0.5)', padding: '3px 8px', borderRadius: 7 }}>MAP · 地图占位</span>
          </div>
        </div>

        {/* sheet */}
        <div style={{ flex: 1, marginTop: -24, background: 'var(--paper)', borderRadius: '28px 28px 0 0', padding: '14px 24px 0', position: 'relative', boxShadow: '0 -8px 24px oklch(0.4 0.03 60 / 0.08)' }}>
          <div style={{ width: 38, height: 5, borderRadius: 3, background: 'var(--hairline-2)', margin: '0 auto 14px' }} />
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'baseline', marginBottom: 14, gap: 10 }}>
            <h2 className="lr-serif" style={{ fontSize: 20, fontWeight: 600, margin: 0, whiteSpace: 'nowrap' }}>进行中 · 滇西环线</h2>
            <span style={{ fontSize: 12.5, color: 'var(--brand-deep)', fontWeight: 600, flexShrink: 0 }}>第 3 天 / 8</span>
          </div>
          <div style={{ display: 'flex', flexDirection: 'column' }}>
            {[
              { t: '玉龙雪山', s: '09:30 · 已打卡', done: true, ic: 'mountain' },
              { t: '蓝月谷', s: '13:00 · 下一站 · 步行 1.2km', done: false, ic: 'mapPin', now: true },
              { t: '丽江古城 · 民宿', s: '今晚 · 已预订', done: false, ic: 'bed' },
            ].map((s, i, arr) => (
              <div key={i} style={{ display: 'flex', gap: 14, alignItems: 'flex-start' }}>
                <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', alignSelf: 'stretch' }}>
                  <div style={{ width: 30, height: 30, borderRadius: 16, flexShrink: 0, display: 'flex', alignItems: 'center', justifyContent: 'center',
                    background: s.done ? 'var(--brand)' : s.now ? 'var(--terra)' : 'var(--paper-2)', border: s.done || s.now ? 'none' : '1.5px solid var(--hairline-2)' }}>
                    <Icon name={s.done ? 'check' : s.ic} size={16} color={s.done || s.now ? '#fff' : 'var(--ink-3)'} stroke={2.1} />
                  </div>
                  {i < arr.length - 1 && <div style={{ width: 2, flex: 1, minHeight: 26, background: 'var(--hairline-2)' }} />}
                </div>
                <div style={{ paddingBottom: 18, flex: 1 }}>
                  <div style={{ fontSize: 15.5, fontWeight: 600, color: s.now ? 'var(--terra)' : 'var(--ink)' }}>{s.t}</div>
                  <div style={{ fontSize: 12.5, color: 'var(--ink-3)', marginTop: 1 }}>{s.s}</div>
                </div>
                {s.now && <button style={{ alignSelf: 'center', border: 'none', background: 'var(--terra)', color: '#fff', fontFamily: 'var(--sans)', fontSize: 12.5, fontWeight: 600, padding: '7px 13px', borderRadius: 10, display: 'flex', alignItems: 'center', gap: 4 }}><Icon name="navigation" size={13} color="#fff" stroke={2.2} />导航</button>}
              </div>
            ))}
          </div>
        </div>
      </div>
    </HomeShell>
  );
}

Object.assign(window, { HomeA, HomeB, HomeC });
