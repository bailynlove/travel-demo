// sidebar.jsx — 我的 · 侧边栏（从左滑入 / 点击左上角图标）
const { Icon, FreegoAppIconMark } = window;

function SidebarRow({ icon, label, value, last }) {
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '11px 13px',
      borderBottom: last ? 'none' : '1px solid var(--hairline)' }}>
      <div style={{ width: 32, height: 32, borderRadius: 10, background: 'var(--brand-tint)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
        <Icon name={icon} size={17} color="var(--brand-deep)" stroke={2} />
      </div>
      <span style={{ flex: 1, fontSize: 14.5, fontWeight: 700, color: 'var(--ink)' }}>{label}</span>
      {value && <span style={{ fontSize: 12.5, color: 'var(--ink-3)', whiteSpace: 'nowrap', fontWeight: 600 }}>{value}</span>}
    </div>
  );
}

function SidebarToggleRow({ icon, label, on = false, last }) {
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '11px 13px',
      borderBottom: last ? 'none' : '1px solid var(--hairline)' }}>
      <div style={{ width: 32, height: 32, borderRadius: 10, background: 'var(--brand-tint)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
        <Icon name={icon} size={17} color="var(--brand-deep)" stroke={2} />
      </div>
      <span style={{ flex: 1, fontSize: 14.5, fontWeight: 700, color: 'var(--ink)' }}>{label}</span>
      <span style={{ width: 42, height: 25, borderRadius: 13, background: on ? 'var(--brand)' : 'var(--hairline)', position: 'relative', display: 'inline-block' }}>
        <span style={{ position: 'absolute', top: 3, left: on ? 20 : 3, width: 19, height: 19, borderRadius: 10, background: 'var(--card)', boxShadow: '0 1px 4px rgba(59,53,45,.18)' }} />
      </span>
    </div>
  );
}

function SidebarGroup({ title, children }) {
  return (
    <div style={{ marginBottom: 18 }}>
      <div style={{ fontSize: 11.5, fontWeight: 800, color: 'var(--ink-3)', letterSpacing: '0.12em', margin: '0 20px 8px' }}>{title}</div>
      <div style={{ margin: '0 20px', background: 'var(--card)', border: '1px solid var(--hairline)', borderRadius: 16, overflow: 'hidden' }}>
        {children}
      </div>
    </div>
  );
}

function MeProfileStat({ title, value }) {
  return (
    <div style={{ flex: 1, height: 58, borderRadius: 15, background: 'var(--card)', border: '1px solid var(--hairline)', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 3 }}>
      <div className="lr-tnum" style={{ fontSize: 18, fontWeight: 800, color: 'var(--ink)' }}>{value}</div>
      <div style={{ fontSize: 11, fontWeight: 700, color: 'var(--ink-3)' }}>{title}</div>
    </div>
  );
}

// open: boolean, onClose
function MeSidebar({ open, onClose, dragX = null }) {
  const W = 320;
  const x = dragX != null ? dragX : (open ? W : 0);
  const t = Math.max(0, Math.min(1, x / W));
  return (
    <div style={{ position: 'absolute', inset: 0, zIndex: 60, pointerEvents: open || dragX ? 'auto' : 'none' }}>
      <div onClick={onClose} style={{ position: 'absolute', inset: 0, background: 'rgba(0,0,0,' + (0.28 * t).toFixed(3) + ')',
        transition: dragX != null ? 'none' : 'background .32s ease' }} />
      <div style={{ position: 'absolute', top: 0, bottom: 0, left: 0, width: W,
        transform: 'translateX(' + (-W + x) + 'px)', transition: dragX != null ? 'none' : 'transform .34s cubic-bezier(.32,.72,0,1)',
        background: 'var(--paper)', boxShadow: '12px 0 28px rgba(59,53,45,.18)', display: 'flex', flexDirection: 'column', overflow: 'hidden' }}>
        <div style={{ padding: '60px 20px 14px', flexShrink: 0 }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
            <FreegoAppIconMark size={58} />
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: 18.5, fontWeight: 800, color: 'var(--ink)', lineHeight: 1.18, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>Freego 旅行档案</div>
              <div style={{ fontSize: 11.5, fontWeight: 600, color: 'var(--ink-3)', marginTop: 3, lineHeight: 1.35 }}>攻略、盯盘和旅后邮册都在这里</div>
            </div>
            <button onClick={onClose} style={{ width: 34, height: 34, borderRadius: 17, border: '1px solid var(--hairline)', background: 'var(--card)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', flexShrink: 0 }}>
              <Icon name="x" size={18} color="var(--ink-2)" />
            </button>
          </div>
        </div>

        <div style={{ display: 'flex', gap: 8, padding: '0 20px 20px' }}>
          <MeProfileStat title="旅行" value="8" />
          <MeProfileStat title="收藏" value="26" />
          <MeProfileStat title="盯盘" value="3" />
        </div>

        <div style={{ flex: 1, overflow: 'auto' }}>
          <SidebarGroup title="旅行">
            <SidebarRow icon="route" label="我的旅行" value="8 段" />
            <SidebarRow icon="bookmark" label="收藏地点" value="26" />
            <SidebarRow icon="image" label="旅行邮册" value="4 本" last />
          </SidebarGroup>

          <SidebarGroup title="偏好">
            <SidebarRow icon="sparkles" label="模型记忆" value="已同步" />
            <SidebarRow icon="sliders" label="旅行偏好" value="慢游" />
            <SidebarRow icon="bell" label="通知与盯盘" value="3 项" />
            <SidebarToggleRow icon="settings" label="开发者模式" on={false} last />
          </SidebarGroup>
        </div>

        <button style={{ margin: '0 20px 24px', padding: 14, borderRadius: 14, border: '1px solid var(--hairline)', background: 'var(--card)',
          color: 'var(--ink-2)', fontFamily: 'var(--sans)', fontSize: 14.5, fontWeight: 800, display: 'flex', alignItems: 'center', gap: 10, cursor: 'pointer' }}>
          <Icon name="settings" size={17} color="var(--ink-2)" stroke={2} />
          <span>设置</span>
          <span style={{ flex: 1 }} />
          <Icon name="chevronRight" size={15} color="var(--ink-3)" stroke={2.2} />
        </button>
      </div>
    </div>
  );
}

Object.assign(window, { MeSidebar });
