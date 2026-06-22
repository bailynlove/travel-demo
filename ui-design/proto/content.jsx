// content.jsx — 主页 / 盯盘 页面内容（对齐当前 iOS 真机原型）
const { Icon, Badge, AvatarButton, IconButton, FreegoPostmarkStamp } = window;

const PAD_BOTTOM = 168; // clear the floating in-progress bar + glass dock
const HOME_SLOGANS = {
  pendingDeparture: '下一站在等你',
  inProgress: '正在路上',
  finished: '旅程已成章',
};

const tripPhaseContent = {
  inProgress: {
    cta: '继续旅程',
    infoA: '第 3 天 / 8',
    infoB: '旅途中',
    briefIcon: 'navigation',
    briefTitle: '旅中助手',
    briefSubtitle: '下一站和路线调整已准备好',
    stamp: false,
  },
  completed: {
    cta: '查看邮册',
    infoA: '4天3晚 · 35个地点',
    infoB: '已盖章',
    briefIcon: 'bookmark',
    briefTitle: '旅后明信片',
    briefSubtitle: '已自动盖章归档',
    stamp: true,
  },
};

function homeSloganFor({ hasUpcoming = false, trips = [] }) {
  const phases = trips.map((trip) => trip.phase || trip.status || trip.badge).filter(Boolean);
  if (phases.includes('inProgress') || phases.includes('行程中')) return HOME_SLOGANS.inProgress;
  if (hasUpcoming || phases.some((phase) => ['upcoming', '盯盘中', '规划中', '已确认', '草稿'].includes(phase))) return HOME_SLOGANS.pendingDeparture;
  if (phases.some((phase) => ['completed', '已完成', '已结束', '游记'].includes(phase))) return HOME_SLOGANS.finished;
  return HOME_SLOGANS.pendingDeparture;
}

const toneColor = (tone) => ({
  brand: 'var(--brand-deep)',
  terra: 'var(--terra)',
  ochre: 'var(--ochre)',
  sage: 'var(--sage)',
  sky: 'var(--route-blue)',
  sand: 'var(--ink-2)',
}[tone] || 'var(--brand-deep)');

const tintFor = (tone) => ({
  brand: 'var(--brand-tint)',
  terra: 'var(--terra-tint)',
  ochre: 'var(--ochre-tint)',
  sage: 'color-mix(in oklch, var(--sage) 28%, var(--card))',
  sky: 'var(--route-blue-tint)',
  sand: 'var(--paper-2)',
}[tone] || 'var(--brand-tint)');

// ── 主页 ──────────────────────────────────────────────────────────────────
function HomeContent({ onOpenMe }) {
  const upcoming = {
    title: '关西の初夏',
    subtitle: '大阪 · 京都 · 奈良 · 6 天',
    countdownNumber: '2',
    countdownUnit: '天后',
    watchTitle: '路线与票价提醒',
    watchSubtitle: '出发前自动整理需要关注的变化',
  };
  const trips = [
    { id: 'dali', title: '滇西环线', subtitle: '大理 · 丽江 · 香格里拉', note: '8天7晚 · 42个地点', phase: 'inProgress', tone: 'sage' },
  ];
  const completedPreviewTrip = {
    id: 'jeju',
    title: '济州岛4日游',
    subtitle: '04.08 至 04.11',
    note: '4天3晚 · 35个地点',
    phase: 'completed',
    tone: 'sand',
  };
  return (
    <div style={{ height: '100%', overflow: 'auto' }}>
      <div style={{ padding: '8px 24px ' + PAD_BOTTOM + 'px' }}>
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: 22 }}>
          <AvatarButton showsName onClick={onOpenMe} />
          <IconButton icon="bell" label="通知" />
        </div>

        <h1 className="lr-serif" style={{ fontSize: 28, fontWeight: 600, margin: '0 0 22px', letterSpacing: 0, color: 'var(--ink)' }}>
          {homeSloganFor({ hasUpcoming: true, trips })}
        </h1>

        <div style={{ display: 'flex', flexDirection: 'column', gap: 22 }}>
          <UpcomingTripPostcardCard upcoming={upcoming} />
          {trips.map((trip) => <HomeTripPostcardCard key={trip.id} trip={trip} />)}
          <HomeTripPostcardCard trip={completedPreviewTrip} />
        </div>
      </div>
    </div>
  );
}

function UpcomingTripPostcardCard({ upcoming }) {
  const countdownText = upcoming.countdownNumber ? `${upcoming.countdownNumber}${upcoming.countdownUnit}出发` : '节奏待确认';
  return (
    <button style={{
      width: '100%', textAlign: 'left', border: '1px solid var(--hairline)', background: 'var(--card)',
      borderRadius: 24, padding: 0, overflow: 'hidden', cursor: 'pointer',
      boxShadow: '0 12px 18px rgba(59,53,45,.08)', fontFamily: 'var(--sans)', color: 'var(--ink)',
    }}>
      <UpcomingRoutePreview />
      <div style={{ padding: '0 18px 16px' }}>
        <div style={{ display: 'flex', alignItems: 'flex-start', gap: 14, marginBottom: 10 }}>
          <div style={{ flex: 1, minWidth: 0 }}>
            <div className="lr-serif" style={{ fontSize: 25, fontWeight: 600, lineHeight: 1.12, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{upcoming.title}</div>
            <div style={{ fontSize: 13, fontWeight: 500, color: 'var(--ink-2)', marginTop: 5, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{upcoming.subtitle}</div>
          </div>
          <span style={{
            height: 38, borderRadius: 19, padding: '0 16px', background: 'var(--brand)',
            color: 'var(--brand-on)', display: 'inline-flex', alignItems: 'center',
            fontSize: 13, fontWeight: 700, flexShrink: 0,
          }}>继续规划</span>
        </div>

        <div style={{ display: 'flex', gap: 8, marginBottom: 10 }}>
          <HomeInfoPill icon="calendar" title={countdownText} tint="var(--brand)" />
          <HomeInfoPill icon="mapPin" title="上海 → 关西" tint="var(--route-blue)" />
        </div>

        <HomeWatchBrief title={upcoming.watchTitle} subtitle={upcoming.watchSubtitle} />
      </div>
    </button>
  );
}

function HomeTripPostcardCard({ trip }) {
  const phase = tripPhaseContent[trip.phase] || tripPhaseContent.inProgress;
  return (
    <button style={{
      width: '100%', textAlign: 'left', border: '1px solid var(--hairline)', background: 'var(--card)',
      borderRadius: 24, padding: 0, overflow: 'hidden', position: 'relative', cursor: 'pointer',
      boxShadow: '0 12px 18px rgba(59,53,45,.08)', fontFamily: 'var(--sans)', color: 'var(--ink)',
    }}>
      <UpcomingRoutePreview showsEndMarker={false} />
      <div style={{ padding: '0 18px 16px' }}>
        <div style={{ display: 'flex', alignItems: 'flex-start', gap: 14, marginBottom: 10 }}>
          <div style={{ flex: 1, minWidth: 0 }}>
            <div className="lr-serif" style={{ fontSize: 25, fontWeight: 600, lineHeight: 1.12, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{trip.title}</div>
            <div style={{ fontSize: 13, fontWeight: 500, color: 'var(--ink-2)', marginTop: 5, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{trip.subtitle}</div>
          </div>
          <span style={{
            height: 38, borderRadius: 19, padding: '0 16px', background: 'var(--brand)',
            color: 'var(--brand-on)', display: 'inline-flex', alignItems: 'center',
            fontSize: 13, fontWeight: 700, flexShrink: 0,
          }}>{phase.cta}</span>
        </div>

        <div style={{ display: 'flex', gap: 8, marginBottom: 10 }}>
          <HomeInfoPill icon="calendar" title={phase.infoA} tint="var(--brand)" />
          <HomeInfoPill icon={trip.phase === 'completed' ? 'bookmark' : 'gauge'} title={phase.infoB} tint="var(--route-blue)" />
        </div>

        <HomeWatchBrief icon={phase.briefIcon} title={phase.briefTitle} subtitle={phase.briefSubtitle} />
      </div>
      {phase.stamp && <FreegoPostmarkStamp size={118} opacity={1} rotation={0} style={{ position: 'absolute', top: 14, right: 12 }} />}
    </button>
  );
}

function UpcomingRoutePreview({ showsEndMarker = true }) {
  return (
    <div style={{ height: 122, margin: 13, borderRadius: 20, position: 'relative', overflow: 'hidden',
      background: 'linear-gradient(135deg, #F8F2D4 0%, #F2F7EC 50%, #E8F2F3 100%)',
      border: '1px solid color-mix(in oklch, var(--ochre) 18%, transparent)' }}>
      <svg viewBox="0 0 360 122" width="100%" height="122" style={{ position: 'absolute', inset: 0 }}>
        {[30, 58, 86].map((y, i) => (
          <path key={'h' + i} d={`M16 ${y} C98 ${y + 10}, 202 ${y - 12}, 344 ${y - 5}`} fill="none" stroke="var(--ochre)" strokeOpacity="0.15" strokeWidth="1" strokeLinecap="round" strokeDasharray="5 8" />
        ))}
        {[58, 138, 218, 298].map((x, i) => (
          <path key={'v' + i} d={`M${x} 14 C${x - 18} 44, ${x + 24} 78, ${x + 16} 108`} fill="none" stroke="var(--ochre)" strokeOpacity="0.15" strokeWidth="1" strokeLinecap="round" strokeDasharray="5 8" />
        ))}
        <rect x="34" y="54" width="84" height="46" rx="17" fill="var(--sage)" opacity="0.22" transform="rotate(-7 76 77)" />
        <rect x="244" y="18" width="74" height="40" rx="16" fill="var(--route-blue-tint)" opacity="0.72" transform="rotate(5 281 38)" />
        <rect x="154" y="78" width="54" height="31" rx="14" fill="var(--icon-orange)" opacity="0.18" transform="rotate(-3 181 93.5)" />
        <path d="M38 84 C105 24, 167 104, 228 54 S304 42, 334 35" fill="none" stroke="var(--route-blue)" strokeOpacity="0.92" strokeWidth="4" strokeLinecap="round" strokeDasharray="8 8" />
      </svg>
      <div style={{ position: 'absolute', left: '50%', top: '45%', transform: 'translate(-50%,-50%) rotate(-12deg)', color: '#fff', filter: 'drop-shadow(0 2px 4px color-mix(in oklch, var(--route-blue) 38%, transparent))' }}>
        <Icon name="paperPlaneFill" size={18} color="#fff" stroke={1.8} />
      </div>
      <div style={{ position: 'absolute', left: '13%', top: '63%', display: 'inline-flex', alignItems: 'center', gap: 4, height: 23, padding: '0 8px', borderRadius: 999,
        background: 'rgba(255,255,255,.90)', border: '1px solid rgba(255,255,255,.72)', color: 'var(--brand-deep)', fontSize: 10, fontWeight: 800,
        boxShadow: '0 4px 8px color-mix(in oklch, var(--ochre) 15%, transparent)' }}>
        <Icon name="navigation" size={9} color="var(--brand-deep)" stroke={2.4} />上海
      </div>
      {showsEndMarker && (
        <div style={{ position: 'absolute', right: '10%', top: '23%', display: 'inline-flex', alignItems: 'center', gap: 4, height: 23, padding: '0 8px', borderRadius: 999,
          background: 'rgba(255,255,255,.90)', border: '1px solid rgba(255,255,255,.72)', color: 'var(--terra)', fontSize: 10, fontWeight: 800,
          boxShadow: '0 4px 8px color-mix(in oklch, var(--terra) 15%, transparent)' }}>
          <Icon name="mapPin" size={9} color="var(--terra)" stroke={2.4} />关西
        </div>
      )}
    </div>
  );
}

function HomeInfoPill({ icon, title, tint }) {
  return (
    <span style={{
      minWidth: 0, flex: 1, display: 'inline-flex', alignItems: 'center', gap: 6, padding: '8px 10px',
      borderRadius: 12, background: 'var(--paper)', color: 'var(--ink-2)', fontSize: 12,
      fontWeight: 650, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis',
    }}>
      <Icon name={icon} size={14} color={tint} stroke={2.1} />
      <span style={{ overflow: 'hidden', textOverflow: 'ellipsis' }}>{title}</span>
    </span>
  );
}

function HomeWatchBrief({ icon = 'gauge', title, subtitle }) {
  const displayTitle = title === '暂无盯盘' ? '路线与票价提醒' : title;
  const displaySubtitle = subtitle === '—' ? '出发前自动整理需要关注的变化' : subtitle;
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 10, padding: 10, borderRadius: 15, background: 'color-mix(in oklch, var(--paper) 78%, transparent)', border: '1px solid color-mix(in oklch, var(--hairline) 72%, transparent)' }}>
      <div style={{ width: 30, height: 30, borderRadius: 15, background: 'color-mix(in oklch, var(--ochre) 12%, transparent)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
        <Icon name="bell" size={14} color="var(--ochre)" stroke={2.2} />
      </div>
      <div style={{ minWidth: 0 }}>
        <div style={{ fontSize: 12.5, fontWeight: 700, color: 'var(--ink)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{displayTitle}</div>
        <div style={{ fontSize: 11.5, color: 'var(--ink-3)', marginTop: 4, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{displaySubtitle}</div>
      </div>
      <span style={{ flex: 1 }} />
    </div>
  );
}

// ── 盯盘 ──────────────────────────────────────────────────────────────────
function Spark({ data, up, w = 86, h = 34 }) {
  const lo = Math.min(...data), hi = Math.max(...data) || 1;
  const x = (i) => (i / (data.length - 1)) * w;
  const y = (p) => h - ((p - lo) / (hi - lo || 1)) * (h - 6) - 3;
  const d = data.map((p, i) => (i ? 'L' : 'M') + x(i).toFixed(1) + ' ' + y(p).toFixed(1)).join(' ');
  const col = up ? 'var(--terra)' : 'var(--brand-deep)';
  return (
    <svg viewBox={`0 0 ${w} ${h}`} width={w} height={h}>
      <path d={d + ` L${w} ${h} L0 ${h} Z`} fill={col} opacity="0.10" />
      <path d={d} fill="none" stroke={col} strokeWidth="2" strokeLinejoin="round" strokeLinecap="round" />
    </svg>
  );
}

function WatchContent({ onOpenMe }) {
  const { useState } = React;
  const [selectedFolder, setSelectedFolder] = useState(() => {
    if (typeof window === 'undefined') return null;
    return new URLSearchParams(window.location.search).get('watch') === 'detail' ? 'kansai' : null;
  });
  const folders = [
    { id: 'kansai', title: '关西の初夏', subtitle: '大阪 · 京都 · 奈良 · 6 天', highlight: '2 项处于建议下单时段', statusText: '同步中', tone: 'terra' },
    { id: 'hangzhou', title: '杭州周末', subtitle: '西湖 · 灵隐 · 2 天', highlight: '门票预约即将开放', statusText: '待处理', tone: 'sky' },
    { id: 'jeju', title: '济州岛4日游', subtitle: '04.08 至 04.11', highlight: '已归档 3 项价格记录', statusText: '已完成', tone: 'sand' },
  ];
  const folder = folders.find((it) => it.id === selectedFolder) || folders[0];

  return (
    <div style={{ height: '100%', overflow: 'auto' }}>
      <div style={{ padding: '8px 22px ' + PAD_BOTTOM + 'px' }}>
        {!selectedFolder ? (
          <WatchFolderContent folders={folders} onOpenMe={onOpenMe} onOpen={setSelectedFolder} />
        ) : (
          <WatchDetailContent folder={folder} onBack={() => setSelectedFolder(null)} />
        )}
      </div>
    </div>
  );
}

function WatchHeader({ title, subtitle, showsBack, onBack, onOpenMe }) {
  return (
    <div style={{ marginBottom: 16 }}>
      <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: 18 }}>
        {showsBack ? (
          <IconButton icon="chevronLeft" label="返回盯盘文件夹" onClick={onBack} />
        ) : (
          <AvatarButton onClick={onOpenMe} />
        )}
        <IconButton icon="plus" label="添加盯盘" tint="var(--brand-deep)" />
      </div>
      <h1 className="lr-serif" style={{ fontSize: 31, fontWeight: 600, margin: 0, color: 'var(--ink)', letterSpacing: 0 }}>{title}</h1>
      <div style={{ fontSize: 13, color: 'var(--ink-3)', fontWeight: 500, marginTop: 3 }}>{subtitle}</div>
    </div>
  );
}

function WatchFolderContent({ folders, onOpen, onOpenMe }) {
  return (
    <>
      <WatchHeader title="盯盘" subtitle={`${folders.length} 个旅行文件夹 · 持续关注中`} onOpenMe={onOpenMe} />
      <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
        {folders.map((folder) => <WatchFolderCard key={folder.id} folder={folder} onOpen={() => onOpen(folder.id)} />)}
      </div>
    </>
  );
}

function WatchFolderCard({ folder, onOpen }) {
  const color = toneColor(folder.tone);
  return (
    <button onClick={onOpen} style={{
      width: '100%', display: 'flex', alignItems: 'center', gap: 14, padding: 16, borderRadius: 18,
      border: '1px solid var(--hairline)', background: 'var(--card)', textAlign: 'left',
      cursor: 'pointer', fontFamily: 'var(--sans)', color: 'var(--ink)',
    }}>
      <div style={{ width: 62, height: 62, borderRadius: 16, background: tintFor(folder.tone), display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
        <Icon name="folder" size={26} color={color} stroke={2.05} />
      </div>
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ fontSize: 18, fontWeight: 700, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{folder.title}</div>
        <div style={{ fontSize: 12.5, color: 'var(--ink-3)', fontWeight: 500, marginTop: 5 }}>{folder.subtitle}</div>
        <div style={{ fontSize: 12.5, color, fontWeight: 700, marginTop: 5 }}>{folder.highlight}</div>
      </div>
      <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'flex-end', gap: 8 }}>
        <Badge color={color}>{folder.statusText}</Badge>
        <Icon name="chevronRight" size={18} color="var(--ink-3)" stroke={2.1} />
      </div>
    </button>
  );
}

function WatchDetailContent({ folder, onBack }) {
  const items = [
    { ic: 'plane', t: '上海 → 大阪', s: '机票 · 06.24', price: '¥438', delta: '↓ ¥220', up: false, data: [560, 540, 520, 505, 488, 470, 455, 440, 438], tag: '建议下单', tone: 'brand' },
    { ic: 'bed', t: 'MIMARU 京都', s: '住宿 · 3 晚', price: '¥1,860', delta: '↑ ¥140', up: true, data: [1600, 1650, 1700, 1720, 1780, 1800, 1860], tag: '价格回升', tone: 'terra' },
    { ic: 'mapPin', t: '环球影城门票', s: '门票 · 1 日券', price: '¥520', delta: '持平', up: false, data: [520, 518, 522, 520, 519, 520, 520], tag: '已达目标价', tone: 'sky', reservation: '可预约日期：06.25 / 06.26' },
  ];
  return (
    <>
      <WatchHeader title={folder.title} subtitle={`${items.length} 项提醒 · 价格与预约自动同步`} showsBack onBack={onBack} />
      <div style={{
        display: 'flex', alignItems: 'center', gap: 13, padding: '16px 18px', borderRadius: 18,
        background: 'var(--brand)', color: 'var(--brand-on)', marginBottom: 16,
      }}>
        <div style={{ width: 42, height: 42, borderRadius: 13, background: 'rgba(255,255,255,.22)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
          <Icon name="chartDown" size={22} color="var(--brand-on)" stroke={2.1} />
        </div>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontSize: 15, fontWeight: 700 }}>本次旅行已为你省下 ¥360</div>
          <div style={{ fontSize: 12.5, fontWeight: 600, opacity: 0.82, marginTop: 2 }}>2 项处于建议下单时段</div>
        </div>
        <button style={{ border: 'none', borderRadius: 999, padding: '8px 10px', background: 'rgba(255,255,255,.24)', display: 'flex', alignItems: 'center', gap: 5, color: 'var(--brand-on)', fontSize: 12, fontWeight: 800, cursor: 'pointer' }}>
          <Icon name="refreshCcw" size={13} color="var(--brand-on)" stroke={2.4} />更新
        </button>
      </div>
      <WatchPlanFileCard />
      <div style={{ display: 'flex', flexDirection: 'column', gap: 12, marginTop: 12 }}>
        {items.map((item) => <WatchMonitorCard key={item.t} item={item} />)}
      </div>
    </>
  );
}

function WatchPlanFileCard() {
  const steps = [
    ['checkCircle', '整理行程信息', '读取日期、目的地与偏好，自动生成关注清单。', 'var(--sage)'],
    ['checkCircle', '同步价格与预约', '持续关注机票、住宿、门票的最新变化。', 'var(--sage)'],
    ['warningTriangle', '给出下单建议', '价格合适时提醒你确认，不会自动购买。', 'var(--terra)'],
  ];
  return (
    <div style={{ padding: 14, borderRadius: 18, border: '1px solid var(--hairline)', background: 'var(--card)' }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 11, marginBottom: 12 }}>
        <div style={{ width: 38, height: 38, borderRadius: 12, background: 'color-mix(in oklch, var(--brand-tint) 72%, var(--card))', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
          <Icon name="docTextMagnify" size={19} color="var(--brand-deep)" stroke={2} />
        </div>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontSize: 15, fontWeight: 700 }}>关西旅行盯盘</div>
          <div style={{ fontSize: 12, color: 'var(--ink-3)', fontWeight: 500, marginTop: 3 }}>3 项自动提醒 · 价格与预约同步</div>
        </div>
        <button style={{ width: 34, height: 34, borderRadius: 17, border: 'none', background: 'color-mix(in oklch, var(--paper) 72%, transparent)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
          <Icon name="chevronUp" size={14} color="var(--ink-2)" stroke={2.2} />
        </button>
      </div>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 7 }}>
        {steps.map(([icon, title, detail, color]) => (
          <div key={title} style={{ display: 'flex', alignItems: 'flex-start', gap: 8 }}>
            <Icon name={icon} size={13} color={color} stroke={2.2} fill={icon === 'checkCircle' ? color : 'none'} style={{ marginTop: 3 }} />
            <div>
              <div style={{ fontSize: 12.5, fontWeight: 700 }}>{title}</div>
              <div style={{ fontSize: 11.5, color: 'var(--ink-3)', fontWeight: 500, marginTop: 2, lineHeight: 1.45 }}>{detail}</div>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}

function WatchMonitorCard({ item }) {
  const color = toneColor(item.tone);
  return (
    <button style={{
      width: '100%', display: 'flex', alignItems: 'center', gap: 13, padding: 14, borderRadius: 18,
      border: '1px solid var(--hairline)', background: 'var(--card)', textAlign: 'left',
      cursor: 'pointer', fontFamily: 'var(--sans)', color: 'var(--ink)',
    }}>
      <div style={{ width: 44, height: 44, borderRadius: 13, background: 'var(--paper-2)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
        <Icon name={item.ic} size={22} color="var(--ink-2)" stroke={2} />
      </div>
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ fontSize: 15, fontWeight: 700, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{item.t}</div>
        <div style={{ fontSize: 12, color: 'var(--ink-3)', fontWeight: 500, marginTop: 4 }}>{item.s}</div>
        <div style={{ marginTop: 5 }}><Badge color={color}>{item.tag}</Badge></div>
        {item.reservation && <div style={{ fontSize: 11, color: 'var(--brand-deep)', fontWeight: 700, marginTop: 5, lineHeight: 1.35 }}>{item.reservation}</div>}
      </div>
      <div style={{ textAlign: 'right', flexShrink: 0 }}>
        <Spark data={item.data} up={item.up} />
        <div className="lr-tnum" style={{ fontSize: 16, fontWeight: 800, marginTop: 2 }}>{item.price}</div>
        <div className="lr-tnum" style={{ fontSize: 11.5, fontWeight: 800, color }}>{item.delta}</div>
      </div>
    </button>
  );
}

Object.assign(window, { HomeContent, WatchContent, PAD_BOTTOM });
