// tripdata.jsx — 旅程数据模型（“一次旅行 = 一张专辑”）。含真实“今天”计算、每日地点、行程腿、地点详情与大模型引用。
const transMeta = {
  步行: { icon: 'navigation', color: 'var(--ink-3)' },
  公交: { icon: 'train', color: 'var(--ink-3)' },
  电车: { icon: 'train', color: 'var(--ink-3)' },
  打车: { icon: 'car', color: 'var(--ink-3)' },
};
const catIcon = { 景点: 'mapPin', 餐厅: 'utensils', 住宿: 'bed', 交通: 'train', 自然: 'mountain' };
const catColor = { 景点: 'var(--terra)', 餐厅: 'var(--ochre)', 住宿: 'var(--sky)', 交通: 'var(--brand)', 自然: 'var(--sage)' };

// default cited links generator (大模型引用，图文块)
function defLinks(name) {
  return [
    { title: name + ' · 官方参观指南', source: 'official.jp', tone: 'sage', snippet: '开放时间、门票与季节活动的权威信息。' },
    { title: '在地达人：' + name + ' 这样逛最顺', source: '小红书 · 笔记', tone: 'terra', snippet: '动线、机位与避峰时段的真实经验分享。' },
  ];
}
function place(desc, links) { return { desc, links }; }

// stop: { time, cat, name, dur, tone, meta, watch?, leg?(进入此点的交通腿), place }
const TRIP = {
  title: '关西の初夏',
  subtitle: '大阪 · 京都 · 奈良',
  meta: '6 天 · 旅人 AI 规划 · 2026',
  coverTone: 'terra',
  todayIndex: 2, // 第 3 天 = 今天（由 startOffset 推出）
  startOffsetDays: -2,
  days: [
    {
      city: '大阪', theme: '初到 · 道顿堀的夜', tone: 'terra',
      pins: [[88, 150], [200, 110], [300, 175], [360, 240]],
      stops: [
        { time: '14:30', cat: '交通', name: '关西机场 → 难波', dur: '50m', tone: 'sky', meta: '南海电铁 特急', place: place('落地后从关西机场乘南海电铁特急约 50 分钟直达难波，是进入大阪市区最省心的方式。') },
        { time: '16:00', cat: '住宿', name: '难波 · 町家民宿', dur: '入住', tone: 'sand', meta: '步行 3 分到地铁', leg: { mode: '电车', dist: '38km', time: '50 分' }, place: place('改造自昭和町家的小型民宿，位置安静却紧邻难波核心，放下行李即可步行觅食。') },
        { time: '18:30', cat: '餐厅', name: '道顿堀 · 章鱼烧巡礼', dur: '2h', tone: 'ochre', meta: '评分 4.6 · 已验证', verified: true, leg: { mode: '步行', dist: '600m', time: '8 分' }, place: place('从固力果跑道到法善寺横丁，沿河一路吃过去：章鱼烧、串炸、金龙拉面，大阪的第一夜交给胃。') },
      ],
    },
    {
      city: '大阪', theme: '环球的尖叫一日', tone: 'sky',
      pins: [[120, 130], [220, 180], [320, 150]],
      stops: [
        { time: '09:00', cat: '景点', name: '日本环球影城', dur: '全天', tone: 'sky', meta: '建议买快速通行', watch: true, place: place('提前购票并用 App 预约抽选，优先哈利波特魔法世界与任天堂世界，午后人流高峰转室内项目。') },
        { time: '13:00', cat: '餐厅', name: '园区 · 三丽鸥午餐', dur: '1h', tone: 'ochre', meta: '错峰就餐', leg: { mode: '步行', dist: '园区内', time: '5 分' }, place: place('避开 12 点高峰，13 点后入座几乎无需排队，主题餐点适合拍照打卡。') },
        { time: '20:00', cat: '住宿', name: '难波 · 町家民宿', dur: '返回', tone: 'sand', meta: '环球 → 难波 25 分', leg: { mode: '电车', dist: '12km', time: '25 分' }, place: place('看完夜间巡游与城堡光影秀，乘 JR 环状线返回难波休息。') },
      ],
    },
    {
      city: '京都', theme: '京都，慢走东山', tone: 'terra',
      pins: [[80, 160], [180, 120], [250, 200], [360, 230]],
      stops: [
        { time: '09:00', cat: '景点', name: '清水寺', dur: '1.5h', tone: 'terra', meta: '建议早到避人 · ¥40', watch: true,
          place: place('清晨开门即入，沿清水坂拾级而上，木造舞台凌空俯瞰京都市景，是东山最经典的开场。',
            [{ title: '清水寺 · 官方参拜指南', source: 'kiyomizudera.or.jp', tone: 'sage', snippet: '开放时间 6:00–18:00，夜间特别拜观期另计。' },
             { title: '京都摄影：清水舞台怎么拍', source: '马蜂窝 · 攻略', tone: 'terra', snippet: '子安塔方向回望舞台，晴天上午顺光最佳。' },
             { title: '清水寺周边和服租赁对比', source: '小红书 · 笔记', tone: 'ochre', snippet: '二年坂沿线 3 家口碑店铺与取还流程。' }]) },
        { time: '11:00', cat: '景点', name: '二年坂 · 三年坂', dur: '1h', tone: 'sand', meta: '老街 · 摄影出片',
          leg: { mode: '步行', dist: '800m', time: '12 分' },
          place: place('石板坂道两侧是百年町家与小店，慢慢逛、慢慢拍；注意陡坡湿滑，和服拍照的好去处。') },
        { time: '12:30', cat: '餐厅', name: '京豆庵 · 汤豆腐', dur: '1h', tone: 'sage', meta: '评分 4.6 · 已验证真实', verified: true,
          leg: { mode: '步行', dist: '300m', time: '5 分' },
          place: place('东山脚下的老牌汤豆腐，清淡却有层次，午市需稍候；点一份招牌绢豆腐与季节天妇罗。') },
        { time: '15:00', cat: '景点', name: '伏见稻荷大社', dur: '2h', tone: 'terra', meta: '千本鸟居',
          leg: { mode: '电车', dist: '6km', time: '18 分' },
          place: place('朱红千本鸟居一路向山，越往上越安静；走到四ツ辻可俯瞰京都，体力允许再上奥社。',
            [{ title: '伏见稻荷大社 · 参道地图', source: 'inari.jp', tone: 'sage', snippet: '全程登顶约 2 小时，四ツ辻为折返点。' },
             { title: '避开人潮：千本鸟居空镜时段', source: '知乎 · 回答', tone: 'terra', snippet: '清晨与日落后人最少，山腰段反而清净。' }]) },
        { time: '18:00', cat: '住宿', name: '祇园 · 设计旅宿', dur: '入住', tone: 'sand', meta: '近八坂神社',
          leg: { mode: '电车', dist: '5km', time: '15 分' },
          place: place('落脚祇园，晚上可步行到八坂神社与花见小路，感受夜色里的京都。') },
      ],
    },
    {
      city: '京都', theme: '岚山与竹林深处', tone: 'sage',
      pins: [[100, 140], [200, 190], [320, 160]],
      stops: [
        { time: '08:30', cat: '自然', name: '岚山竹林小径', dur: '1h', tone: 'sage', meta: '趁早人少', place: place('清晨的竹林光影最美，避开旅行团从北门进入，安静穿行。') },
        { time: '10:00', cat: '景点', name: '天龙寺 · 曹源池庭园', dur: '1h', tone: 'terra', meta: '世界遗产', leg: { mode: '步行', dist: '400m', time: '6 分' }, place: place('回游式庭园借岚山为景，四季皆宜，方丈坐观池景最佳。') },
        { time: '12:00', cat: '景点', name: '渡月桥', dur: '40m', tone: 'sky', meta: '桂川风光', leg: { mode: '步行', dist: '700m', time: '10 分' }, place: place('横跨桂川的标志性木桥，沿河散步或租自行车都惬意。') },
      ],
    },
    {
      city: '奈良', theme: '与鹿同行的午后', tone: 'ochre',
      pins: [[110, 150], [220, 120], [330, 200]],
      stops: [
        { time: '10:00', cat: '景点', name: '奈良公园', dur: '1.5h', tone: 'sage', meta: '鹿仙贝 ¥200', place: place('上千头野生梅花鹿自由穿行，买鹿仙贝时举手示意它们会鞠躬讨食。') },
        { time: '12:00', cat: '景点', name: '东大寺 · 大佛殿', dur: '1h', tone: 'terra', meta: '世界最大木造', leg: { mode: '步行', dist: '900m', time: '13 分' }, place: place('世界最大的木造建筑之一，殿内卢舍那大佛庄严震撼，柱洞钻洞祈福是经典体验。') },
        { time: '14:00', cat: '自然', name: '春日大社', dur: '1h', tone: 'sage', meta: '三千石灯笼', leg: { mode: '步行', dist: '1.2km', time: '18 分' }, place: place('参道两旁苔藓石灯笼成林，万灯节时全部点亮，平日亦古意盎然。') },
      ],
    },
    {
      city: '奈良 → 返程', theme: '慢慢说再见', tone: 'sand',
      pins: [[120, 160], [260, 140]],
      stops: [
        { time: '09:30', cat: '餐厅', name: '奈良町 · 早餐与手信', dur: '1.5h', tone: 'ochre', meta: '柿叶寿司', place: place('在老町巷弄吃顿从容早餐，带些柿叶寿司与奈良渍作手信。') },
        { time: '13:00', cat: '交通', name: '关西机场 · 返程', dur: '值机', tone: 'sky', meta: 'HARUKA 特急', leg: { mode: '电车', dist: '70km', time: '75 分' }, place: place('从京都/奈良乘 HARUKA 特急直达关西机场，预留 3 小时办理退税与值机。') },
      ],
    },
  ],
};

// 真实“今天” → 各日绝对日期
function tripDates() {
  const today = new Date();
  const start = new Date(today);
  start.setDate(today.getDate() + TRIP.startOffsetDays);
  return TRIP.days.map((_, i) => {
    const d = new Date(start);
    d.setDate(start.getDate() + i);
    return d;
  });
}
function fmtDate(d) {
  const w = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'][d.getDay()];
  return (d.getMonth() + 1) + '月' + d.getDate() + '日 ' + w;
}

Object.assign(window, { TRIP, transMeta, catIcon, catColor, defLinks, tripDates, fmtDate });
