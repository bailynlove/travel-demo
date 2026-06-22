// kit.jsx — Freego shared design system: fonts, tokens, icons, phone chrome, primitives.
// Mirrors the Swift prototype DS tokens so the HTML screens stay aligned with the real app.
// Everything exported to window for the per-screen babel scripts.

// ── Fonts + global tokens (one-time injection) ────────────────────────────
if (typeof document !== 'undefined' && !document.getElementById('lr-tokens')) {
  const link = document.createElement('link');
  link.rel = 'stylesheet';
  link.href = 'https://fonts.googleapis.com/css2?family=Noto+Sans+SC:wght@400;500;700&family=Noto+Serif+SC:wght@500;600;700&family=DM+Mono:wght@400;500&display=swap';
  document.head.appendChild(link);

  const s = document.createElement('style');
  s.id = 'lr-tokens';
  s.textContent = `
  :root{
    --paper: #F8F5EE;
    --paper-2: #F0ECE2;
    --card: #FFFDF8;
    --ink: #3B352D;
    --ink-2: #756C60;
    --ink-3: #A39B90;
    --hairline: #E4DDD2;
    --hairline-2: #D5CCC0;
    --brand: #FFDC72;
    --brand-deep: #7A5600;
    --brand-tint: #FFFEB8;
    --brand-tint-2: #FFF6A7;
    --brand-on: #3B352D;
    --icon-yellow: #FFF6A7;
    --icon-orange: #FF8A00;
    --route-blue: #6BAED3;
    --route-blue-tint: #D8EEF6;
    --stamp-red: #B26058;
    --terra: #C07050;
    --terra-tint: #F5E1D6;
    --ochre: #D3AA55;
    --ochre-tint: #F6EBCD;
    --sage: #A8C7B2;
    --sky: #9DC4D9;
    --serif: "Noto Serif SC", serif;
    --sans: "Noto Sans SC", -apple-system, system-ui, sans-serif;
    --mono: "DM Mono", ui-monospace, monospace;
  }
  .lr-screen *{box-sizing:border-box; -webkit-font-smoothing:antialiased;}
  .lr-screen{font-family:var(--sans); color:var(--ink); font-size:15px; line-height:1.45;
    -webkit-font-smoothing:antialiased; letter-spacing:0.01em;}
  .lr-serif{font-family:var(--serif);}
  .lr-mono{font-family:var(--mono); font-feature-settings:"tnum";}
  .lr-tnum{font-variant-numeric:tabular-nums;}
  `;
  document.head.appendChild(s);
}

const T = {
  W: 440, H: 956, statusH: 56, tabH: 92,
};

// ── Icons (inline SVG, feather/lucide geometry) ───────────────────────────
const ICONS = {
  search: '<circle cx="11" cy="11" r="8"/><path d="m21 21-4.3-4.3"/>',
  plus: '<path d="M5 12h14M12 5v14"/>',
  minus: '<path d="M5 12h14"/>',
  arrowRight: '<path d="M5 12h14M12 5l7 7-7 7"/>',
  arrowLeft: '<path d="M19 12H5M12 19l-7-7 7-7"/>',
  arrowUpRight: '<path d="M7 7h10v10M7 17 17 7"/>',
  chevronRight: '<path d="m9 18 6-6-6-6"/>',
  chevronLeft: '<path d="m15 18-6-6 6-6"/>',
  chevronDown: '<path d="m6 9 6 6 6-6"/>',
  mapPin: '<path d="M20 10c0 4.993-5.539 10.193-7.399 11.799a1 1 0 0 1-1.202 0C9.539 20.193 4 14.993 4 10a8 8 0 0 1 16 0"/><circle cx="12" cy="10" r="3"/>',
  calendar: '<path d="M8 2v4M16 2v4"/><rect width="18" height="18" x="3" y="4" rx="2"/><path d="M3 10h18"/>',
  clock: '<circle cx="12" cy="12" r="10"/><path d="M12 6v6l4 2"/>',
  heart: '<path d="M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.29 1.51 4.04 3 5.5l7 7Z"/>',
  bookmark: '<path d="m19 21-7-4-7 4V5a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2z"/>',
  bell: '<path d="M10.268 21a2 2 0 0 0 3.464 0"/><path d="M3.262 15.326A1 1 0 0 0 4 17h16a1 1 0 0 0 .74-1.673C19.41 13.956 18 12.499 18 8A6 6 0 0 0 6 8c0 4.499-1.411 5.956-2.738 7.326"/>',
  user: '<path d="M19 21v-2a4 4 0 0 0-4-4H9a4 4 0 0 0-4 4v2"/><circle cx="12" cy="7" r="4"/>',
  home: '<path d="m3 9 9-7 9 7v11a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/><path d="M9 22V12h6v10"/>',
  compass: '<circle cx="12" cy="12" r="10"/><polygon points="16.24 7.76 14.12 14.12 7.76 16.24 9.88 9.88 16.24 7.76"/>',
  route: '<circle cx="6" cy="19" r="3"/><path d="M9 19h8.5a3.5 3.5 0 0 0 0-7h-11a3.5 3.5 0 0 1 0-7H15"/><circle cx="18" cy="5" r="3"/>',
  plane: '<path d="M17.8 19.2 16 11l3.5-3.5C21 6 21.5 4 21 3c-1-.5-3 0-4.5 1.5L13 8 4.8 6.2c-.5-.1-.9.1-1.1.5l-.3.5c-.2.5-.1 1 .3 1.3L9 12l-2 3H4l-1 1 3 2 2 3 1-1v-3l3-2 3.5 5.3c.3.4.8.5 1.3.3l.5-.2c.4-.3.6-.7.5-1.2z"/>',
  train: '<rect width="16" height="16" x="4" y="3" rx="2"/><path d="M4 11h16M12 3v8"/><path d="m8 19-2 3M18 22l-2-3"/>',
  car: '<path d="M19 17h2c.6 0 1-.4 1-1v-3c0-.9-.7-1.6-1.5-1.9C18.7 10.6 16 10 16 10s-1.3-1.4-2.2-2.3c-.5-.4-1.1-.7-1.8-.7H5c-.6 0-1.1.4-1.4.9l-1.4 2.9A3.7 3.7 0 0 0 2 12v4c0 .6.4 1 1 1h2"/><circle cx="7" cy="17" r="2"/><path d="M9 17h6"/><circle cx="17" cy="17" r="2"/>',
  sailboat: '<path d="M22 18H2a4 4 0 0 0 4 4h12a4 4 0 0 0 4-4Z"/><path d="M21 14 10 2 3 14h18Z"/><path d="M10 2v16"/>',
  bed: '<path d="M2 4v16M2 8h18a2 2 0 0 1 2 2v10M2 17h20M6 8v9"/>',
  utensils: '<path d="M3 2v7c0 1.1.9 2 2 2a2 2 0 0 0 2-2V2M7 2v20M21 15V2a5 5 0 0 0-5 5v6c0 1.1.9 2 2 2h3Zm0 0v7"/>',
  camera: '<path d="M14.5 4h-5L7 7H4a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V9a2 2 0 0 0-2-2h-3l-2.5-3z"/><circle cx="12" cy="13" r="3"/>',
  mountain: '<path d="m8 3 4 8 5-5 5 15H2L8 3z"/>',
  sparkles: '<path d="M9.5 3 11 7.5 15.5 9 11 10.5 9.5 15 8 10.5 3.5 9 8 7.5z"/><path d="M18 14v4M20 16h-4"/>',
  trendingDown: '<path d="M16 17h6v-6"/><path d="m22 17-8.5-8.5-5 5L2 7"/>',
  trendingUp: '<path d="M16 7h6v6"/><path d="m22 7-8.5 8.5-5-5L2 17"/>',
  info: '<circle cx="12" cy="12" r="10"/><path d="M12 16v-4M12 8h.01"/>',
  check: '<path d="M20 6 9 17l-5-5"/>',
  checkCircle: '<circle cx="12" cy="12" r="10"/><path d="m9 12 2 2 4-4"/>',
  x: '<path d="M18 6 6 18M6 6l12 12"/>',
  sliders: '<line x1="21" x2="14" y1="4" y2="4"/><line x1="10" x2="3" y1="4" y2="4"/><line x1="21" x2="12" y1="12" y2="12"/><line x1="8" x2="3" y1="12" y2="12"/><line x1="21" x2="16" y1="20" y2="20"/><line x1="12" x2="3" y1="20" y2="20"/><line x1="14" x2="14" y1="2" y2="6"/><line x1="8" x2="8" y1="10" y2="14"/><line x1="16" x2="16" y1="18" y2="22"/>',
  navigation: '<polygon points="3 11 22 2 13 21 11 13 3 11"/>',
  star: '<polygon points="12 2 15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2"/>',
  share: '<circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><path d="m8.6 13.5 6.8 4M15.4 6.5l-6.8 4"/>',
  image: '<rect width="18" height="18" x="3" y="3" rx="2"/><circle cx="9" cy="9" r="2"/><path d="m21 15-3.1-3.1a2 2 0 0 0-2.8 0L6 21"/>',
  moreH: '<circle cx="12" cy="12" r="1"/><circle cx="19" cy="12" r="1"/><circle cx="5" cy="12" r="1"/>',
  target: '<circle cx="12" cy="12" r="10"/><circle cx="12" cy="12" r="6"/><circle cx="12" cy="12" r="2"/>',
  eye: '<path d="M2 12s3-7 10-7 10 7 10 7-3 7-10 7-10-7-10-7Z"/><circle cx="12" cy="12" r="3"/>',
  filter: '<polygon points="22 3 2 3 10 12.46 10 19 14 21 14 12.46 22 3"/>',
  layers: '<path d="m12.83 2.18 8.59 4.3a1 1 0 0 1 0 1.79l-8.59 4.3a2 2 0 0 1-1.66 0l-8.59-4.3a1 1 0 0 1 0-1.79l8.59-4.3a2 2 0 0 1 1.66 0Z"/><path d="m3 12 8.17 4.09a2 2 0 0 0 1.66 0L21 12M3 17l8.17 4.09a2 2 0 0 0 1.66 0L21 17"/>',
  sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M6.34 17.66l-1.41 1.41M19.07 4.93l-1.41 1.41"/>',
  flag: '<path d="M4 15s1-1 4-1 5 2 8 2 4-1 4-1V3s-1 1-4 1-5-2-8-2-4 1-4 1z"/><path d="M4 22V4"/>',
  wallet: '<path d="M19 7V5a1 1 0 0 0-1-1H5a2 2 0 0 0 0 4h14a1 1 0 0 1 1 1v2"/><path d="M3 7v10a2 2 0 0 0 2 2h14a1 1 0 0 0 1-1v-3a1 1 0 0 0-1-1h-4a2 2 0 0 1 0-4h4a1 1 0 0 0 1-1V9"/><circle cx="16" cy="13" r="1" fill="currentColor" stroke="none"/>',
  gauge: '<path d="m12 14 4-4M3.34 19a10 10 0 1 1 17.32 0"/>',
  folder: '<path d="M4 6.5A2.5 2.5 0 0 1 6.5 4H10l2 2h5.5A2.5 2.5 0 0 1 20 8.5v8A2.5 2.5 0 0 1 17.5 19h-11A2.5 2.5 0 0 1 4 16.5v-10Z"/>',
  docTextMagnify: '<path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h7"/><path d="M14 2v6h6"/><path d="M8 13h4M8 17h2M8 9h1"/><circle cx="17" cy="17" r="3"/><path d="m19.5 19.5 2 2"/>',
  paperPlaneFill: '<path d="M21.5 3.5 2.7 11.2c-.9.4-.9 1.7.1 2l6.4 1.7 1.7 6.4c.3 1 1.6 1.1 2 .1l7.7-18.8c.3-.8-.4-1.5-1.1-1.1Z" fill="currentColor" stroke="none"/><path d="m9.4 14.6 4.8-4.8" stroke="currentColor"/>',
  refreshCcw: '<path d="M3 12a9 9 0 0 1 15.6-6.1L21 8"/><path d="M21 3v5h-5"/><path d="M21 12a9 9 0 0 1-15.6 6.1L3 16"/><path d="M3 21v-5h5"/>',
  chevronUp: '<path d="m18 15-6-6-6 6"/>',
  warningTriangle: '<path d="m21.73 18-8-14a2 2 0 0 0-3.46 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3Z"/><path d="M12 9v4M12 17h.01"/>',
  chartDown: '<path d="M3 3v18h18"/><path d="m19 9-5 5-4-4-5 6"/><path d="M19 13V9h-4"/>',
  planRoute: '<circle cx="6" cy="17.5" r="2.1"/><circle cx="18" cy="6.5" r="2.1"/><path d="M7.4 16.1C9.6 13.9 9.6 12 9.6 12s5-1 6.8-3.8"/><path d="M14.7 7.2 16.4 8.2 17.4 6.5"/>',
  settings: '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z"/>',
  globe: '<circle cx="12" cy="12" r="10"/><path d="M2 12h20M12 2a15.3 15.3 0 0 1 4 10 15.3 15.3 0 0 1-4 10 15.3 15.3 0 0 1-4-10 15.3 15.3 0 0 1 4-10z"/>',
  shield: '<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/>',
  moon: '<path d="M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9z"/>',
  mic: '<rect x="9" y="2" width="6" height="11" rx="3"/><path d="M5 10a7 7 0 0 0 14 0M12 17v4"/>',
  creditCard: '<rect width="20" height="14" x="2" y="5" rx="2"/><path d="M2 10h20"/>',
  logOut: '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4M16 17l5-5-5-5M21 12H9"/>',
};

function Icon({ name, size = 22, color = 'currentColor', stroke = 1.75, fill = 'none', style }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill={fill} stroke={color}
      strokeWidth={stroke} strokeLinecap="round" strokeLinejoin="round"
      style={{ flexShrink: 0, display: 'block', ...style }}
      dangerouslySetInnerHTML={{ __html: ICONS[name] || '' }} />
  );
}

// ── Phone chrome ──────────────────────────────────────────────────────────
function StatusBar({ dark = false, time = '9:41' }) {
  const c = dark ? '#fff' : 'var(--ink)';
  return (
    <div style={{ height: T.statusH, flexShrink: 0, display: 'flex', alignItems: 'flex-end',
      justifyContent: 'space-between', padding: '0 32px 12px', position: 'relative', zIndex: 5 }}>
      <span className="lr-tnum" style={{ fontSize: 17, fontWeight: 600, color: c, letterSpacing: 0.2 }}>{time}</span>
      <div style={{ position: 'absolute', left: '50%', top: 11, transform: 'translateX(-50%)',
        width: 126, height: 36, background: '#000', borderRadius: 20 }} />
      <div style={{ display: 'flex', alignItems: 'center', gap: 7, color: c }}>
        <svg width="19" height="13" viewBox="0 0 19 13" fill={c}><rect x="0" y="8" width="3" height="5" rx="1"/><rect x="5" y="5" width="3" height="8" rx="1"/><rect x="10" y="2.5" width="3" height="10.5" rx="1"/><rect x="15" y="0" width="3" height="13" rx="1" opacity="0.35"/></svg>
        <svg width="18" height="13" viewBox="0 0 18 13" fill={c}><path d="M9 2.5c2.3 0 4.4.9 6 2.3l1.4-1.5A11 11 0 0 0 9 0 11 11 0 0 0 1.6 3.3L3 4.8A8.7 8.7 0 0 1 9 2.5Z"/><path d="M9 6.6c1.2 0 2.3.5 3.1 1.3l1.4-1.5A6.7 6.7 0 0 0 9 4.5c-1.7 0-3.3.7-4.5 1.9l1.4 1.5C6.7 7.1 7.8 6.6 9 6.6Z"/><path d="M9 10.5l1.9-2A2.7 2.7 0 0 0 9 7.7c-.7 0-1.4.3-1.9.8l1.9 2Z"/></svg>
        <svg width="27" height="13" viewBox="0 0 27 13" fill="none"><rect x="0.5" y="0.5" width="22" height="12" rx="3.5" stroke={c} opacity="0.4"/><rect x="2" y="2" width="18" height="9" rx="2" fill={c}/><rect x="24" y="4" width="2" height="5" rx="1" fill={c} opacity="0.4"/></svg>
      </div>
    </div>
  );
}

function HomeIndicator({ dark = false }) {
  return (
    <div style={{ height: 26, flexShrink: 0, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
      <div style={{ width: 140, height: 5, borderRadius: 3, background: dark ? 'rgba(255,255,255,.6)' : 'var(--ink)', opacity: dark ? 1 : 0.85 }} />
    </div>
  );
}

// Bottom tab bar. items: [{icon,label,key}], active key.
function TabBar({ active = 'home', items }) {
  const tabs = items || [
    { key: 'home', icon: 'home', label: '首页' },
    { key: 'watch', icon: 'gauge', label: '盯盘' },
    { key: 'create', icon: 'plus', label: '', big: true },
    { key: 'journal', icon: 'bookmark', label: '游记' },
    { key: 'me', icon: 'user', label: '我的' },
  ];
  return (
    <div style={{ flexShrink: 0, borderTop: '1px solid var(--hairline)', background: 'color-mix(in oklch, var(--card) 86%, transparent)',
      backdropFilter: 'blur(20px)', paddingTop: 10 }}>
      <div style={{ display: 'flex', justifyContent: 'space-around', alignItems: 'center', padding: '0 14px' }}>
        {tabs.map((t) => t.big ? (
          <div key={t.key} style={{ width: 52, height: 52, borderRadius: 18, background: 'var(--brand)',
            display: 'flex', alignItems: 'center', justifyContent: 'center', boxShadow: '0 6px 16px color-mix(in oklch, var(--brand) 40%, transparent)' }}>
            <Icon name="plus" size={26} color="var(--brand-on)" stroke={2.2} />
          </div>
        ) : (
          <div key={t.key} style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 4, width: 60 }}>
            <Icon name={t.icon} size={25} color={active === t.key ? 'var(--brand-deep)' : 'var(--ink-3)'} stroke={active === t.key ? 2.1 : 1.8} />
            <span style={{ fontSize: 10.5, fontWeight: active === t.key ? 600 : 500, color: active === t.key ? 'var(--brand-deep)' : 'var(--ink-3)' }}>{t.label}</span>
          </div>
        ))}
      </div>
      <HomeIndicator />
    </div>
  );
}

// ── Photo placeholder: warm diagonal stripes + mono caption ───────────────
function Photo({ label = 'photo', height = 160, radius = 18, tone = 'sand', style, children, dark }) {
  const tones = {
    sand: ['oklch(0.90 0.04 78)', 'oklch(0.85 0.05 70)'],
    terra: ['oklch(0.82 0.07 46)', 'oklch(0.74 0.09 42)'],
    sage: ['oklch(0.84 0.04 150)', 'oklch(0.77 0.05 152)'],
    sky: ['oklch(0.84 0.045 232)', 'oklch(0.77 0.06 232)'],
    green: ['#FFF6A7', '#FFDC72'],
    brand: ['#FFFEB8', '#FFDC72'],
  };
  const [a, b] = tones[tone] || tones.sand;
  return (
    <div style={{
      height, borderRadius: radius, position: 'relative', overflow: 'hidden',
      background: `repeating-linear-gradient(135deg, ${a} 0 14px, ${b} 14px 28px)`,
      display: 'flex', alignItems: 'flex-end', ...style,
    }}>
      {children}
      {!children && (
        <div style={{ position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column',
          alignItems: 'center', justifyContent: 'center', gap: 7, color: 'oklch(0.34 0.02 60 / 0.6)' }}>
          <Icon name="image" size={20} color="oklch(0.34 0.02 60 / 0.55)" stroke={1.6} />
          <span className="lr-mono" style={{ fontSize: 10.5, letterSpacing: 0.4, textTransform: 'uppercase' }}>{label}</span>
        </div>
      )}
    </div>
  );
}

function FreegoAppIconMark({ size = 42, showsBackground = true, style }) {
  const radius = size * 0.27;
  return (
    <div style={{
      width: size, height: size, borderRadius: radius, position: 'relative', overflow: 'hidden',
      background: showsBackground ? 'var(--icon-yellow)' : 'transparent',
      boxShadow: showsBackground ? '0 4px 12px rgba(59,53,45,.10)' : 'none',
      display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0, ...style,
    }}>
      {showsBackground && <div style={{ position: 'absolute', inset: 0, background: 'rgba(255,255,255,.18)' }} />}
      <span className="lr-serif" style={{ position: 'absolute', zIndex: 0, fontSize: size * 0.46, fontWeight: 700, color: 'var(--brand-deep)' }}>旅</span>
      <img
        src="../ios-prototype/FreegoPrototype/Assets/freego-penguin-cutout.png"
        alt=""
        onError={(e) => { e.currentTarget.style.display = 'none'; }}
        style={{ position: 'relative', zIndex: 1, width: size * (showsBackground ? 0.90 : 0.96), height: size * (showsBackground ? 0.90 : 0.96), objectFit: 'contain', display: 'block' }}
      />
    </div>
  );
}

function FreegoPostmarkStamp({ size = 82, opacity = 0.82, rotation = -7, style }) {
  return (
    <img
      src="../ios-prototype/FreegoPrototype/Assets/freego-complete-stamp.png"
      alt=""
      onError={(e) => {
        if (e.currentTarget.dataset.fallback) return;
        e.currentTarget.dataset.fallback = '1';
        e.currentTarget.src = 'assets/freego-trip-complete-stamp-no-check.png';
      }}
      style={{
        width: size, height: size, objectFit: 'contain', display: 'block',
        opacity, transform: 'rotate(' + rotation + 'deg)', pointerEvents: 'none',
        ...style,
      }}
    />
  );
}

function AvatarButton({ showsName = false, onClick }) {
  return (
    <button onClick={onClick} aria-label="我的" style={{
      display: 'flex', alignItems: 'center', gap: 9, border: 'none', background: 'transparent',
      cursor: 'pointer', padding: 0, fontFamily: 'var(--sans)', color: 'var(--ink)',
    }}>
      <FreegoAppIconMark size={44} showsBackground={false} />
      {showsName && (
        <span style={{ display: 'flex', flexDirection: 'column', alignItems: 'flex-start' }}>
          <span style={{ fontSize: 11, color: 'var(--ink-3)', lineHeight: 1.2 }}>我的</span>
          <span style={{ fontSize: 14, fontWeight: 600, lineHeight: 1.2 }}>林屿</span>
        </span>
      )}
    </button>
  );
}

function IconButton({ icon = 'bell', onClick, label, size = 42, tint = 'var(--ink-2)', style }) {
  return (
    <button onClick={onClick} aria-label={label || icon} style={{
      width: size, height: size, borderRadius: 14, border: '1px solid var(--hairline)',
      background: 'var(--card)', display: 'flex', alignItems: 'center', justifyContent: 'center',
      cursor: 'pointer', color: tint, padding: 0, ...style,
    }}>
      <Icon name={icon} size={size > 42 ? 22 : 20} color={tint} stroke={2} />
    </button>
  );
}

// ── Small primitives ──────────────────────────────────────────────────────
function Chip({ children, active, color = 'var(--brand)', onClick, icon, size = 'md' }) {
  const pad = size === 'sm' ? '6px 11px' : '9px 15px';
  const fs = size === 'sm' ? 12.5 : 13.5;
  return (
    <button onClick={onClick} style={{
      display: 'inline-flex', alignItems: 'center', gap: 6, padding: pad, borderRadius: 999,
      fontFamily: 'var(--sans)', fontSize: fs, fontWeight: 500, cursor: 'pointer', whiteSpace: 'nowrap',
      border: active ? '1.5px solid ' + color : '1.5px solid var(--hairline-2)',
      background: active ? 'color-mix(in oklch, ' + color + ' 12%, var(--card))' : 'var(--card)',
      color: active ? color : 'var(--ink-2)', transition: 'all .15s',
    }}>
      {icon && <Icon name={icon} size={15} stroke={1.9} />}
      {children}
    </button>
  );
}

function Badge({ children, color = 'var(--brand)', soft = true, style }) {
  return (
    <span className="lr-tnum" style={{
      display: 'inline-flex', alignItems: 'center', gap: 4, padding: '3px 9px', borderRadius: 7,
      fontSize: 11.5, fontWeight: 600, letterSpacing: 0.2, lineHeight: 1.4,
      color: soft ? color : '#fff', background: soft ? 'color-mix(in oklch, ' + color + ' 14%, var(--card))' : color, ...style,
    }}>{children}</span>
  );
}

Object.assign(window, { T, Icon, ICONS, StatusBar, HomeIndicator, TabBar, Photo, Chip, Badge, FreegoAppIconMark, FreegoPostmarkStamp, AvatarButton, IconButton });
