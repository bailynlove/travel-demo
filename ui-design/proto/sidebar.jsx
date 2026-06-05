// sidebar.jsx — 我的 · 侧边栏（从左滑入 / 点击左上角图标）账号设置 + 默认设置
const { Icon, Photo } = window;

function SideRow({ icon, label, value, color = 'var(--ink-2)', last }) {
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 13, padding: '13px 2px',
      borderBottom: last ? 'none' : '1px solid var(--hairline)' }}>
      <div style={{ width: 34, height: 34, borderRadius: 10, background: 'var(--paper-2)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
        <Icon name={icon} size={18} color={color} stroke={1.9} />
      </div>
      <span style={{ flex: 1, fontSize: 14.5, fontWeight: 500, color: 'var(--ink)' }}>{label}</span>
      {value && <span style={{ fontSize: 13, color: 'var(--ink-3)', whiteSpace: 'nowrap' }}>{value}</span>}
      <Icon name="chevronRight" size={18} color="var(--ink-3)" />
    </div>
  );
}

const GroupLabel = ({ children }) => (
  <div style={{ fontSize: 11.5, fontWeight: 700, color: 'var(--ink-3)', letterSpacing: '0.12em', margin: '22px 2px 4px' }}>{children}</div>
);

// open: boolean, onClose
function MeSidebar({ open, onClose, dragX = null }) {
  const W = 320;
  // dragX (0..W) lets a swipe gesture drive the panel; falls back to open state
  const x = dragX != null ? dragX : (open ? W : 0);
  const t = Math.max(0, Math.min(1, x / W));
  return (
    <div style={{ position: 'absolute', inset: 0, zIndex: 60, pointerEvents: open || dragX ? 'auto' : 'none' }}>
      {/* scrim */}
      <div onClick={onClose} style={{ position: 'absolute', inset: 0, background: 'oklch(0.25 0.02 60 / ' + (0.42 * t).toFixed(3) + ')',
        backdropFilter: t > 0.02 ? 'blur(2px)' : 'none', transition: dragX != null ? 'none' : 'background .32s ease' }} />
      {/* panel */}
      <div style={{ position: 'absolute', top: 0, bottom: 0, left: 0, width: W,
        transform: 'translateX(' + (-W + x) + 'px)', transition: dragX != null ? 'none' : 'transform .34s cubic-bezier(.32,.72,0,1)',
        background: 'var(--paper)', boxShadow: '12px 0 40px oklch(0.3 0.03 60 / 0.22)', display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
        {/* header */}
        <div style={{ padding: '60px 22px 18px', background: 'linear-gradient(165deg, var(--brand-tint), var(--paper))', flexShrink: 0 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 14 }}>
            <Photo label="" height={58} radius={29} tone="green" style={{ width: 58, flexShrink: 0 }}>
              <div style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                <span className="lr-serif" style={{ fontSize: 24, fontWeight: 600, color: 'oklch(0.32 0.05 167)' }}>林</span>
              </div>
            </Photo>
            <div style={{ flex: 1 }}>
              <div className="lr-serif" style={{ fontSize: 20, fontWeight: 600 }}>林屿</div>
              <div style={{ fontSize: 12.5, color: 'var(--ink-3)', marginTop: 1 }}>已走过 14 城 · 旅人 PRO</div>
            </div>
            <button onClick={onClose} style={{ width: 34, height: 34, borderRadius: 17, border: '1px solid var(--hairline)', background: 'var(--card)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}>
              <Icon name="x" size={18} color="var(--ink-2)" />
            </button>
          </div>
        </div>

        <div style={{ flex: 1, overflow: 'auto', padding: '4px 22px 28px' }}>
          <GroupLabel>账号</GroupLabel>
          <SideRow icon="user" label="个人资料" value="林屿" />
          <SideRow icon="creditCard" label="会员与订阅" value="PRO" color="var(--brand-deep)" />
          <SideRow icon="bell" label="通知" value="开" last />

          <GroupLabel>默认偏好</GroupLabel>
          <SideRow icon="navigation" label="默认出发地" value="上海" />
          <SideRow icon="gauge" label="默认节奏" value="适中" />
          <SideRow icon="sparkles" label="常用主题" value="美食·摄影" />
          <SideRow icon="plane" label="交通偏好" value="飞机" />
          <SideRow icon="bed" label="住宿偏好" value="民宿" />
          <SideRow icon="wallet" label="预算档位" value="舒适" last />

          <GroupLabel>通用</GroupLabel>
          <SideRow icon="globe" label="语言与地区" value="简体 · CNY" />
          <SideRow icon="moon" label="外观" value="跟随系统" />
          <SideRow icon="shield" label="隐私与安全" />
          <SideRow icon="settings" label="关于旅人" value="v2.4" last />

          <button style={{ width: '100%', marginTop: 24, padding: '13px', borderRadius: 14, border: '1px solid var(--hairline-2)', background: 'var(--card)',
            color: 'var(--terra)', fontFamily: 'var(--sans)', fontSize: 14, fontWeight: 600, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 8, cursor: 'pointer' }}>
            <Icon name="logOut" size={17} color="var(--terra)" stroke={2} />退出登录
          </button>
        </div>
      </div>
    </div>
  );
}

Object.assign(window, { MeSidebar });
