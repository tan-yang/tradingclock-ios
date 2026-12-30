#!/usr/bin/env node
// Generates Sources/TradingClockCore/ExchangeData.swift and I18nData.swift
// from the Chrome extension source (single source of truth for calendars and copy).
//
// Usage: node tools/gen-core-data.mjs [path-to-crx-src]   (default: ../28.tradingclock_crx/src)
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, '..');
const crxSrc = resolve(process.argv[2] || join(root, '..', '28.tradingclock_crx', 'src'));
const outDir = join(root, 'Sources', 'TradingClockCore');
mkdirSync(outDir, { recursive: true });

// ── helpers ──────────────────────────────────────────────────────────────────
const swiftStr = (s) => '"' + String(s)
  .replace(/\\/g, '\\\\')
  .replace(/"/g, '\\"')
  .replace(/\n/g, '\\n')
  .replace(/\r/g, '\\r')
  .replace(/\t/g, '\\t') + '"';

const swiftArray = (arr, indent) =>
  '[' + arr.map((v) => swiftStr(v)).join(', ') + ']';

const swiftDict = (obj, indent = '') => {
  const keys = Object.keys(obj || {}).sort();
  if (keys.length === 0) return '[:]';
  const inner = keys.map((k) => `${indent}  ${swiftStr(k)}: ${swiftStr(obj[k])},`).join('\n');
  return `[\n${inner}\n${indent}]`;
};

/** Extract `const NAME = <object literal>;` and evaluate it. */
function extractObject(source, name) {
  const marker = `const ${name} = `;
  const start = source.indexOf(marker);
  if (start < 0) throw new Error(`cannot find ${name}`);
  let i = start + marker.length;
  const begin = i;
  let depth = 0;
  let inString = null;
  let inLineComment = false;
  let inBlockComment = false;
  for (; i < source.length; i++) {
    const ch = source[i];
    const next = source[i + 1];
    if (inLineComment) { if (ch === '\n') inLineComment = false; continue; }
    if (inBlockComment) { if (ch === '*' && next === '/') { inBlockComment = false; i++; } continue; }
    if (inString) {
      if (ch === '\\') { i++; continue; }
      if (ch === inString) inString = null;
      continue;
    }
    if (ch === '/' && next === '/') { inLineComment = true; i++; continue; }
    if (ch === '/' && next === '*') { inBlockComment = true; i++; continue; }
    if (ch === "'" || ch === '"' || ch === '`') { inString = ch; continue; }
    if (ch === '{' || ch === '[' || ch === '(') depth++;
    if (ch === '}' || ch === ']' || ch === ')') {
      depth--;
      if (depth === 0) { i++; break; }
    }
  }
  const literal = source.slice(begin, i);
  return new Function(`return (${literal});`)();
}

function flatten(obj, prefix = '', out = {}, arrays = {}) {
  for (const [k, v] of Object.entries(obj)) {
    const key = prefix ? `${prefix}.${k}` : k;
    if (Array.isArray(v)) (arrays[key] ||= []).push(v.map((x) => String(x)));
    else if (v && typeof v === 'object') flatten(v, key, out, arrays);
    else out[key] = String(v);
  }
  return { out, arrays };
}

// ── Exchanges ────────────────────────────────────────────────────────────────
const { exchanges } = await import(pathToFileURL(join(crxSrc, 'data', 'exchanges.js')).href);

// The extension falls back to "City ID" for English (e.g. "New York NYSE")
// because it is only a fallback there. The iOS app shows English as a full
// locale, so it ships proper English names in the same `names` table.
const EN_NAMES = {
  NYSE: 'New York Stock Exchange',
  NASDAQ: 'NASDAQ',
  SSE: 'Shanghai Stock Exchange',
  SZSE: 'Shenzhen Stock Exchange',
  HKEX: 'Hong Kong Stock Exchange',
  TSE: 'Tokyo Stock Exchange',
  KRX: 'Korea Exchange',
  SGX: 'Singapore Exchange',
  NSE: 'National Stock Exchange of India',
  ASX: 'Australian Securities Exchange',
  TWSE: 'Taiwan Stock Exchange',
  SET: 'Stock Exchange of Thailand',
  TSX: 'Toronto Stock Exchange',
  B3: 'B3 Stock Exchange',
  LSE: 'London Stock Exchange',
  XETRA: 'Frankfurt Stock Exchange',
  EURONEXT: 'Euronext',
  SIX: 'SIX Swiss Exchange',
  MOEX: 'Moscow Exchange',
  JPX: 'Osaka Exchange',
};

const sessionType = (t) => `.${t}`;

function emitRule(rule) {
  switch (rule.type) {
    case 'fixed':
      return `.fixed(month: ${rule.month}, day: ${rule.day}, noObserve: ${rule.noObserve === true}, exchangeOnly: ${rule.kind === 'exchange'})`;
    case 'nth-weekday':
      return `.nthWeekday(month: ${rule.month}, week: ${rule.week}, weekday: ${rule.weekday})`;
    case 'last-weekday':
      return `.lastWeekday(month: ${rule.month}, weekday: ${rule.weekday})`;
    case 'weekday-before':
      return `.weekdayBefore(month: ${rule.month}, day: ${rule.day}, weekday: ${rule.weekday})`;
    case 'good-friday':
      return `.goodFriday`;
    case 'easter-monday':
      return `.easterMonday`;
    case 'easter-offset':
      return `.easterOffset(days: ${rule.days})`;
    case 'equinox':
      return `.equinox(season: .${rule.season})`;
    default:
      throw new Error(`unknown rule type: ${rule.type}`);
  }
}

function emitExchange(ex) {
  const h = ex.holidays || {};
  const observed = h.observed || 'none';
  const ruleLines = (h.rules || []).map((r) => `            ${emitRule(r)},`).join('\n');
  const fixedLines = (h.fixedDays || []).map((d) => `              ${swiftStr(d)},`).join('\n');
  const halfDayRules = (h.halfDayRules || [])
    .map((r) => `HalfDayRule(month: ${r.month}, day: ${r.day}, close: ${swiftStr(r.close)})`).join(', ');
  const sessionLines = ex.sessions.map((s) =>
    `      TradingSession(label: ${swiftStr(s.label)}, start: ${swiftStr(s.start)}, end: ${swiftStr(s.end)}, type: ${sessionType(s.type)}),`).join('\n');

  const holidayBlock = [
    `      observed: .${observed === 'next-day' ? 'nextDay' : observed},`,
    ruleLines ? `      rules: [\n${ruleLines}\n      ],` : '      rules: [],',
    fixedLines ? `      fixedDays: [\n${fixedLines}\n      ],` : '      fixedDays: [],',
    `      halfDays: ${swiftDict(h.halfDays || {}, '      ')},`,
    halfDayRules ? `      halfDayRules: [${halfDayRules}],` : '      halfDayRules: [],',
  ].join('\n');

  const names = { ...(ex.names || {}) };
  if (EN_NAMES[ex.id]) names.en = EN_NAMES[ex.id];
  const namesKeys = Object.keys(names).sort();
  const namesLit = namesKeys.length
    ? `[\n${namesKeys.map((k) => `      ${swiftStr(k)}: ${swiftStr(names[k])},`).join('\n')}\n    ]`
    : '[:]';

  return `  Exchange(
    id: ${swiftStr(ex.id)},
    name: ${swiftStr(ex.name)},
    city: ${swiftStr(ex.city)},
    country: ${swiftStr(ex.country)},
    flag: ${swiftStr(ex.flag)},
    timezone: ${swiftStr(ex.timezone)},
    localShortName: ${swiftStr(ex.localShortName)},
    calendarCoveredThrough: ${ex.calendarCoveredThrough == null ? 'nil' : swiftStr(ex.calendarCoveredThrough)},
    calendarUnknownDays: ${swiftArray(ex.calendarUnknownDays || [])},
    names: ${namesLit},
    sessions: [
${sessionLines}
    ],
    holidays: HolidayCalendar(
${holidayBlock}
    ),
    lateOpen: ${swiftDict(ex.lateOpen || {}, '    ')},
    weekendSessions2027: ${ex.weekendSessions2027 === true},
    weekendClosed2027: ${swiftArray(ex.weekendClosed2027 || [])},
    specialSessions2027: ${swiftArray(ex.specialSessions2027 || [])},
    tradedDays: ${swiftArray(ex.tradedDays || [])},
    carryNightAcrossClosedDays: ${ex.carryNightAcrossClosedDays === true}
  ),`;
}

const exchangeSwift = `// Generated by tools/gen-core-data.mjs from 28.tradingclock_crx/src/data/exchanges.js
// Do not edit by hand. Re-run the generator when the extension calendars change.

public let exchangeData: [Exchange] = [
${exchanges.map(emitExchange).join('\n')}
]
`;
writeFileSync(join(outDir, 'ExchangeData.swift'), exchangeSwift);

// ── i18n ─────────────────────────────────────────────────────────────────────
const i18nSrcText = readFileSync(join(crxSrc, 'i18n.js'), 'utf8');
const I18N = extractObject(i18nSrcText, 'I18N');
const ACTIVE_TEMPLATES = extractObject(i18nSrcText, 'ACTIVE_TEMPLATES');
const langOrder = ['en', 'zh', 'zh_TW', 'ja', 'ko', 'fr', 'de'];

const flattened = Object.fromEntries(langOrder.map((code) => [code, flatten(I18N[code])]));
const arrayKeys = [...new Set(langOrder.flatMap((code) => Object.keys(flattened[code].arrays)))].sort();

const tableLines = langOrder.map((code) => {
  const flat = flattened[code].out;
  const keys = Object.keys(flat).sort();
  return `    ${swiftStr(code)}: [\n${keys.map((k) => `      ${swiftStr(k)}: ${swiftStr(flat[k])},`).join('\n')}\n    ],`;
}).join('\n');

const arrayLines = arrayKeys.map((key) => {
  const byLang = langOrder.map((code) => {
    const arr = flattened[code].arrays[key]?.[0] || [];
    return `      ${swiftStr(code)}: [${arr.map(swiftStr).join(', ')}],`;
  }).join('\n');
  return `    ${swiftStr(key)}: [\n${byLang}\n    ],`;
}).join('\n');

// Derive prefix/suffix around the highlighted active-market count from the
// HTML template functions, using sentinel numbers that cannot collide.
const activeLines = langOrder.map((code) => {
  const html = ACTIVE_TEMPLATES[code](111111, 222222);
  const a = html.indexOf('111111');
  const b = html.indexOf('222222');
  const stripTags = (s) => s.replace(/<[^>]+>/g, '');
  const prefix = stripTags(html.slice(0, a));
  const suffix = stripTags(html.slice(b + '222222'.length));
  return `    ${swiftStr(code)}: (prefix: ${swiftStr(prefix)}, suffix: ${swiftStr(suffix)}),`;
}).join('\n');

const i18nSwift = `// Generated by tools/gen-core-data.mjs from 28.tradingclock_crx/src/i18n.js
// Do not edit by hand. Re-run the generator when the extension copy changes.

extension I18n {
  static let table: [String: [String: String]] = [
${tableLines}
  ]

  static let activeTemplates: [String: (prefix: String, suffix: String)] = [
${activeLines}
  ]

  static let arrayTable: [String: [String: [String]]] = [
${arrayLines}
  ]
}
`;
writeFileSync(join(outDir, 'I18nData.swift'), i18nSwift);

console.log(`Generated ExchangeData.swift (${exchanges.length} exchanges) and I18nData.swift (${langOrder.length} languages) in ${outDir}`);
