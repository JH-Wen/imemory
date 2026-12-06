/**
iMemory 图标族（网页端）。

与移动端 `mobile/lib/imemory/widgets/im_icon.dart` 共用同一套几何：24×24 画布、
1.7 描边、圆头圆角。这里把 Flutter 的绘制命令转成静态 SVG 片段，网页端不再引入
第二套图标库；缺的字形按同一规范补画（server / pulse / key 等）。
*/
export type ImGlyph =
  | 'sun'
  | 'albums'
  | 'faces'
  | 'users'
  | 'lens'
  | 'bookmark'
  | 'leaf'
  | 'chevronRight'
  | 'chevronLeft'
  | 'chevronDown'
  | 'close'
  | 'plus'
  | 'minus'
  | 'share'
  | 'info'
  | 'heart'
  | 'heartFilled'
  | 'trash'
  | 'download'
  | 'play'
  | 'pause'
  | 'sparkle'
  | 'check'
  | 'calendar'
  | 'pin'
  | 'more'
  | 'cloud'
  | 'lock'
  | 'edit'
  | 'grid'
  | 'photo'
  | 'video'
  | 'clock'
  | 'folder'
  | 'aperture'
  | 'scan'
  | 'globe'
  | 'bell'
  | 'moon'
  | 'contrast'
  | 'arrowUpRight'
  | 'refresh'
  | 'server'
  | 'pulse'
  | 'shield'
  | 'key'
  | 'tag'
  | 'archive'
  | 'map'
  | 'layers'
  | 'database'
  | 'settings';

/**
每个字形是一段 SVG 片段。默认由外层 svg 统一提供 stroke / fill=none，
少数实心部分在片段里自行写 `fill="currentColor" stroke="none"`。
*/
export const imGlyphs: Record<ImGlyph, string> = {
  sun: `
    <circle cx="12" cy="12" r="4.1"/>
    <path d="M18.5 12h2.6M16.6 16.6l1.84 1.84M12 18.5v2.6M7.4 16.6l-1.84 1.84M5.5 12H2.9M7.4 7.4 5.56 5.56M12 6.5V3.9M16.6 7.4l1.84-1.84"/>
  `,
  albums: `
    <path d="M8.2 4.2h8.2q2 0 2 2v8.2"/>
    <path d="M5.4 7.3h8.8q2 0 2 2v9.3"/>
    <rect x="3" y="10.2" width="11.6" height="9.6" rx="2.4"/>
    <path d="M5.8 16.8h6"/>
  `,
  faces: `
    <circle cx="10" cy="8.8" r="3.5"/>
    <path d="M4.2 20c0-4.2 2.6-6.6 6-6.6s6 2.4 6 6.6"/>
    <circle cx="17.4" cy="10.2" r="2.5"/>
    <path d="M16.6 14.2c1.4-.5 2.6.4 3.1 1.6q.6 1.6.6 3.4"/>
  `,
  users: `
    <circle cx="10" cy="8.8" r="3.5"/>
    <path d="M4.2 20c0-4.2 2.6-6.6 6-6.6s6 2.4 6 6.6"/>
    <circle cx="17.4" cy="10.2" r="2.5"/>
    <path d="M16.6 14.2c1.4-.5 2.6.4 3.1 1.6q.6 1.6.6 3.4"/>
  `,
  lens: `
    <circle cx="10.4" cy="10.4" r="6.1"/>
    <path d="m15.1 15.1 5.1 5.1M7.6 9.2h4.8"/>
  `,
  bookmark: `<path d="M6.2 4.4h11.6v15.8L12 16.1l-5.8 4.1z"/>`,
  leaf: `
    <path d="M4.8 19.4c0-9.2 6.4-14.6 15.4-14.6 0 9-5.4 15.4-14.6 14.6z"/>
    <path d="M5.4 19c3.8-5.4 7.4-8.8 11.8-11.2"/>
  `,
  chevronRight: `<path d="m9.2 5 6.8 7-6.8 7"/>`,
  chevronLeft: `<path d="M14.8 5 8 12l6.8 7"/>`,
  chevronDown: `<path d="m5.4 9.2 6.6 6.6 6.6-6.6"/>`,
  close: `<path d="m6.2 6.2 11.6 11.6M17.8 6.2 6.2 17.8"/>`,
  plus: `<path d="M12 5v14M5 12h14"/>`,
  minus: `<path d="M5 12h14"/>`,
  share: `
    <circle cx="6.2" cy="12" r="2.3"/>
    <circle cx="17.4" cy="6.4" r="2.3"/>
    <circle cx="17.4" cy="17.6" r="2.3"/>
    <path d="m8.3 10.9 7-3.4M8.3 13.1l7 3.4"/>
  `,
  info: `
    <circle cx="12" cy="12" r="8.2"/>
    <path d="M12 11v5.6"/>
    <circle cx="12" cy="7.7" r=".95" fill="currentColor" stroke="none"/>
  `,
  heart: `<path d="M12 20C6.4 16.1 3.4 12.8 3.4 9.4c0-2.6 2-4.6 4.5-4.6 1.7 0 3.2 1 4.1 2.5.9-1.5 2.4-2.5 4.1-2.5 2.5 0 4.5 2 4.5 4.6 0 3.4-3 6.7-8.6 10.6z"/>`,
  heartFilled: `<path d="M12 20C6.4 16.1 3.4 12.8 3.4 9.4c0-2.6 2-4.6 4.5-4.6 1.7 0 3.2 1 4.1 2.5.9-1.5 2.4-2.5 4.1-2.5 2.5 0 4.5 2 4.5 4.6 0 3.4-3 6.7-8.6 10.6z" fill="currentColor" stroke="none"/>`,
  trash: `
    <path d="M4.6 7.2h14.8M9.2 7V4.9h5.6V7"/>
    <path d="m6.6 7.4 1 11.8h8.8l1-11.8M10.4 10.6l.3 5.4M13.6 10.6l-.3 5.4"/>
  `,
  download: `
    <path d="M12 4.2v10.6m-4.4-4.2 4.4 4.4 4.4-4.4M5 18.6h14"/>
  `,
  play: `<path d="M9 5.8 19.2 12 9 18.2z" fill="currentColor" stroke="none"/>`,
  pause: `<rect x="8.2" y="5.8" width="2.6" height="12.4" rx="1.3" fill="currentColor" stroke="none"/><rect x="13.2" y="5.8" width="2.6" height="12.4" rx="1.3" fill="currentColor" stroke="none"/>`,
  sparkle: `
    <path d="M11.4 3.2c.9 5.4 2.2 6.7 7.6 7.6-5.4.9-6.7 2.2-7.6 7.6-.9-5.4-2.2-6.7-7.6-7.6 5.4-.9 6.7-2.2 7.6-7.6z" fill="currentColor" stroke="none"/>
    <circle cx="18.3" cy="17.6" r="1.3" fill="currentColor" stroke="none"/>
  `,
  check: `<path d="m4.8 12.6 5 4.8L19.4 6.8"/>`,
  calendar: `
    <rect x="4" y="6" width="16" height="14" rx="2.6"/>
    <path d="M4 10h16M8.4 3.6v4M15.6 3.6v4"/>
    <circle cx="8.6" cy="13.8" r=".95" fill="currentColor" stroke="none"/>
    <circle cx="12" cy="13.8" r=".95" fill="currentColor" stroke="none"/>
    <circle cx="15.4" cy="13.8" r=".95" fill="currentColor" stroke="none"/>
    <circle cx="8.6" cy="17" r=".95" fill="currentColor" stroke="none"/>
    <circle cx="12" cy="17" r=".95" fill="currentColor" stroke="none"/>
  `,
  pin: `
    <path d="M12 21s-6.8-6.2-6.8-11.2C5.2 6.1 8.2 3.2 12 3.2s6.8 2.9 6.8 6.6C18.8 14.8 12 21 12 21z"/>
    <circle cx="12" cy="9.7" r="2.4"/>
  `,
  more: `<circle cx="5.8" cy="12" r="1.45" fill="currentColor" stroke="none"/><circle cx="12" cy="12" r="1.45" fill="currentColor" stroke="none"/><circle cx="18.2" cy="12" r="1.45" fill="currentColor" stroke="none"/>`,
  cloud: `<path d="M7.2 18.2h9.6c2.4 0 3.8-1.6 3.8-3.6s-1.4-3.6-3.4-3.7c-.6-3-3-5.1-6.1-5.1-3.4 0-6.1 2.6-6.1 5.8-1.4.6-2 1.6-2 3 0 2.1 1.7 3.6 4.2 3.6z"/>`,
  lock: `
    <rect x="5.2" y="10.4" width="13.6" height="9.6" rx="2.6"/>
    <path d="M8.4 10.2V8c0-2.1 1.6-3.8 3.6-3.8s3.6 1.7 3.6 3.8v2.2"/>
    <circle cx="12" cy="15" r="1.1" fill="currentColor" stroke="none"/>
  `,
  edit: `
    <path d="m4.6 19.4 1-4.4L15.2 5.4q1.4-1.4 2.8 0t0 2.8L8.4 17.8z"/>
    <path d="m13.6 7 3.4 3.4"/>
  `,
  grid: `<rect x="3.6" y="3.6" width="7.2" height="7.2" rx="1.8"/><rect x="13.2" y="3.6" width="7.2" height="7.2" rx="1.8"/><rect x="3.6" y="13.2" width="7.2" height="7.2" rx="1.8"/><rect x="13.2" y="13.2" width="7.2" height="7.2" rx="1.8"/>`,
  photo: `
    <rect x="3.4" y="5" width="17.2" height="14" rx="2.6"/>
    <circle cx="8.5" cy="10" r="1.55"/>
    <path d="m4.4 17.4 4.8-4.8 3.4 3.4 2.6-2.6 4.6 4.6"/>
  `,
  video: `
    <rect x="3.4" y="6" width="13" height="12" rx="2.6"/>
    <path d="m16.4 10 4.2-2.6v9.2l-4.2-2.6z"/>
  `,
  clock: `<circle cx="12" cy="12" r="8.2"/><path d="M12 7v5.4l3.6 2.2"/>`,
  folder: `<path d="M3.4 9.4V7.4q0-2 2-2h3.8l2.2 2.6h7.2q2 0 2 2V17q0 2-2 2H5.4q-2 0-2-2z"/>`,
  aperture: `
    <circle cx="12" cy="12" r="8.4"/>
    <path d="M20.4 12 10.18 15.11M16.2 19.27 8.4 11.98M7.8 19.27l2.4-10.39M3.6 12l10.2-3.12M7.8 4.73 15.6 12M16.2 4.73l-2.4 10.38"/>
    <circle cx="12" cy="12" r="2.2"/>
  `,
  scan: `
    <path d="M4 9V5.6Q4 4 5.6 4H9M15 4h3.4Q20 4 20 5.6V9M20 15v3.4q0 1.6-1.6 1.6H15M9 20H5.6Q4 20 4 18.4V15"/>
  `,
  globe: `
    <circle cx="12" cy="12" r="8.4"/>
    <ellipse cx="12" cy="12" rx="4.8" ry="8.4"/>
    <path d="M3.8 12h16.4M16.1 6.98a6.6 6.4 0 0 1 0 10.04"/>
  `,
  bell: `
    <path d="M5.4 17.2h13.2c-1.2-1.4-1.4-2.8-1.4-5.8 0-3.2-2.2-5.6-5.2-5.6s-5.2 2.4-5.2 5.6c0 3-.2 4.4-1.4 5.8z"/>
    <path d="M10 19.6h4M12 3.4v1"/>
  `,
  moon: `<path d="M20.2 14.6c-1.1.6-2.4 1-3.8 1-4.3 0-7.8-3.5-7.8-7.8 0-1.3.3-2.5.9-3.6-3.9 1.2-6.3 4.7-6.3 8.4 0 4.9 3.9 8.8 8.8 8.8 3.4 0 6.2-1.8 8.2-6.8z"/>`,
  contrast: `
    <circle cx="12" cy="12" r="8.4"/>
    <path d="M12 3.6v16.8A8.4 8.4 0 0 0 12 3.6z" fill="currentColor" stroke="none"/>
  `,
  arrowUpRight: `<path d="m6.6 17.4 10.8-10.8M9.2 6.6h8.2v8.2"/>`,
  refresh: `
    <path d="M15.63 4.87A8 8 0 1 1 5.53 7.3"/>
    <path d="m18.6 4.4.4 5-4.8-1.2"/>
  `,
  server: `
    <rect x="3.6" y="4.2" width="16.8" height="6.4" rx="2"/>
    <rect x="3.6" y="13.4" width="16.8" height="6.4" rx="2"/>
    <circle cx="7.2" cy="7.4" r=".95" fill="currentColor" stroke="none"/>
    <circle cx="7.2" cy="16.6" r=".95" fill="currentColor" stroke="none"/>
  `,
  pulse: `<path d="M3.4 12.4h3.4l2.4-6.2 4.2 12 2.6-5.8h4.6"/>`,
  shield: `<path d="M12 3.4c2.5 1.4 5 2.2 7.4 2.4v5.4c0 4.8-3 8.1-7.4 9.6-4.4-1.5-7.4-4.8-7.4-9.6V5.8c2.4-.2 4.9-1 7.4-2.4z"/>`,
  key: `
    <circle cx="8" cy="15.2" r="3.6"/>
    <path d="m10.6 12.6 8-8M16 6.4l2.6 2.6M13.6 8.8l2.2 2.2"/>
  `,
  tag: `
    <path d="M3.8 11.8 11.8 3.8h7.4v7.4l-8 8z"/>
    <circle cx="15.8" cy="7.4" r="1.3"/>
  `,
  archive: `
    <rect x="3.6" y="4.4" width="16.8" height="4.2" rx="1.6"/>
    <path d="M5.6 8.8v9.2q0 1.8 1.8 1.8h9.2q1.8 0 1.8-1.8V8.8M10 12.6h4"/>
  `,
  map: `
    <path d="M3.6 6.4 9.2 4.2l5.6 2.2 5.6-2.2v13.4l-5.6 2.2-5.6-2.2-5.6 2.2z"/>
    <path d="M9.2 4.2v13.4M14.8 6.4v13.4"/>
  `,
  layers: `
    <path d="M12 3.6 20.4 8.4 12 13.2 3.6 8.4z"/>
    <path d="m4.6 12.4 7.4 4.2 7.4-4.2M4.6 16 12 20.2l7.4-4.2"/>
  `,
  database: `
    <ellipse cx="12" cy="6.4" rx="7.6" ry="2.8"/>
    <path d="M4.4 6.4v11.2c0 1.5 3.4 2.8 7.6 2.8s7.6-1.3 7.6-2.8V6.4"/>
    <path d="M4.4 12c0 1.5 3.4 2.8 7.6 2.8s7.6-1.3 7.6-2.8"/>
  `,
  settings: `
    <circle cx="12" cy="12" r="3.1"/>
    <path d="M12 3.2 13.6 5l2.2-.5.9 2.1 2.2.9-.5 2.2L20.8 12l-1.5 1.8.5 2.2-2.1.9-.9 2.2-2.2-.5L12 20.8l-1.8-1.5-2.2.5-.9-2.1-2.2-.9.5-2.2L3.2 12l1.5-1.8-.5-2.2 2.1-.9.9-2.2 2.2.5z"/>
  `,
};
