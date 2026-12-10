/**
 * Host half of the local reminder bundle.
 *
 * Owns four things, all local to this Mac:
 * - a JSON data file under the DSH home directory (`~/.dsh/todo-birthday-reminders/`),
 * - a same-origin HTTP route the Settings panel and the widget page use,
 * - a timer that turns due items into macOS notifications through `osascript`,
 * - a macOS menu-bar item and an always-on-top widget window, plus agent tools.
 *
 * No network access and no cloud storage.
 */
import { execFile } from 'node:child_process'
import { existsSync } from 'node:fs'
import { mkdir, readFile, readdir, rename, stat, unlink, writeFile } from 'node:fs/promises'
import { createRequire } from 'node:module'
import { fileURLToPath } from 'node:url'
import { randomUUID } from 'node:crypto'
import { dirname, join } from 'node:path'
import { homedir } from 'node:os'

/** Electron is present only when the Host runs inside the Desktop app. */
let electron
try {
  electron = createRequire(import.meta.url)('electron')
} catch {
  electron = undefined
}

/** Bundle-local id used for the route, data directory, and tool names. */
const PLUGIN_ID = 'todo-birthday-reminders'
/** Same-origin endpoint consumed by the Settings panel and the desktop widget. */
const ROUTE = `/${PLUGIN_ID}/api`
/** Standalone desktop-widget page hosted in its own window. */
const WIDGET_ROUTE = `/${PLUGIN_ID}/widget`
/** How often the Host looks for due reminders. */
const TICK_MS = 30_000
/** A reminder fires only inside this window after its scheduled instant. */
const FIRE_WINDOW_MS = 24 * 60 * 60 * 1000
/** Fired keys older than this are pruned from the data file. */
const FIRED_RETENTION_MS = 60 * 24 * 60 * 60 * 1000
const DAY_MS = 24 * 60 * 60 * 1000

/** Live Host context and the menu-bar install target. */
let pluginCtx
const MENU_APP = join(homedir(), 'Applications', 'TodoBirthday.app')

/** Menubar snapshot shared with the native helper app. */
function menuFile() {
  return join(dirname(dataFile()), 'menu.json')
}

/** Live menu bar / overlay controller; apply() replaces this stub. */
let desktopRuntime = {
  caps: { electron: false, tray: false, overlay: false },
  refresh() {},
  openOverlay() { return false },
  setLaunchAtLogin() {},
}

/** Defaults for the user-editable behavior settings; the panel writes overrides. */
const DEFAULT_SETTINGS = {
  notify: true,
  leadMinutes: 30,
  dailyAt: '09:00',
  birthdayLeadDays: 1,
  sound: 'Glass',
  launchAtLogin: false,
  overdueDaily: true,
  /** Floating panel: which counter sits on the right of each birthday row. */
  widgetBirthdayMode: 'countdown',
  /** Floating panel: show the detail card when the pointer rests on a row. */
  widgetTooltip: true,
  widgetShowTodos: true,
  widgetShowEvents: true,
}

/** Allowed values for the birthday counter setting. */
const BIRTHDAY_MODES = ['countdown', 'elapsed', 'date', 'all']

/** Services this plugin cannot work without. */
export const inject = ['tools', 'webServer', 'timer']

/** The data file path: the active profile when the Host knows it, else the DSH home. */
function dataFile() {
  const profile = process.env.DSH_PROFILE_DIR
  const base = profile !== undefined && profile.trim() !== ''
    ? profile
    : join(homedir(), '.dsh')
  return join(base, PLUGIN_ID, 'data.json')
}

/** Read one local `HH:MM` value; returns the hour and minute. */
function parseClock(text) {
  const match = /^([01]\d|2[0-3]):([0-5]\d)$/.exec(String(text ?? ''))
  if (match === null) return { hour: 9, minute: 0 }
  return { hour: Number(match[1]), minute: Number(match[2]) }
}

/** Format a date as local `YYYY-MM-DD`. */
function localDate(date) {
  const year = date.getFullYear()
  const month = String(date.getMonth() + 1).padStart(2, '0')
  const day = String(date.getDate()).padStart(2, '0')
  return `${year}-${month}-${day}`
}

/** Calendar days in one 1-based month. */
function daysInMonth(year, month) {
  return new Date(year, month, 0).getDate()
}

/** Parse a stored due value: `YYYY-MM-DD` or `YYYY-MM-DDTHH:mm`, local time. */
function parseDue(due) {
  if (typeof due !== 'string') return undefined
  const match = /^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2}))?$/.exec(due.trim())
  if (match === null) return undefined
  const year = Number(match[1])
  const month = Number(match[2])
  const day = Number(match[3])
  if (month < 1 || month > 12 || day < 1 || day > daysInMonth(year, month)) return undefined
  if (match[4] === undefined) {
    return { allDay: true, date: new Date(year, month - 1, day), text: localDate(new Date(year, month - 1, day)) }
  }
  const hour = Number(match[4])
  const minute = Number(match[5])
  if (hour > 23 || minute > 59) return undefined
  const date = new Date(year, month - 1, day, hour, minute)
  return { allDay: false, date, text: `${localDate(date)}T${String(hour).padStart(2, '0')}:${String(minute).padStart(2, '0')}` }
}

/** Clamp a birthday to a real solar calendar day (Feb 29 falls back to Feb 28 in common years). */
function birthdayDate(entry, year, clock) {
  const month = Math.min(12, Math.max(1, Number(entry.month) || 1))
  const day = Math.min(daysInMonth(year, month), Math.max(1, Number(entry.day) || 1))
  return new Date(year, month - 1, day, clock.hour, clock.minute, 0, 0)
}

/**
 * Chinese lunar calendar helpers over the ICU `ca-chinese` calendar.
 * No lookup table is embedded: solar -> lunar reads the platform calendar, and
 * lunar -> solar scans one lunar year, which is cached per requested date.
 */
const LUNAR_MONTHS = ['正月', '二月', '三月', '四月', '五月', '六月', '七月', '八月', '九月', '十月', '十一月', '腊月']
const LUNAR_DAYS = [
  '初一', '初二', '初三', '初四', '初五', '初六', '初七', '初八', '初九', '初十',
  '十一', '十二', '十三', '十四', '十五', '十六', '十七', '十八', '十九', '二十',
  '廿一', '廿二', '廿三', '廿四', '廿五', '廿六', '廿七', '廿八', '廿九', '三十',
]
const lunarFormat = (() => {
  try {
    return new Intl.DateTimeFormat('en-u-ca-chinese', { month: 'numeric', day: 'numeric' })
  } catch {
    return undefined
  }
})()
const lunarDateCache = new Map()
const lunarNewYearCache = new Map()

/** Read the Chinese lunar month/day of one solar date. */
function lunarParts(date) {
  if (lunarFormat === undefined) return undefined
  try {
    const parts = lunarFormat.formatToParts(date)
    const monthText = parts.find(part => part.type === 'month')?.value ?? ''
    const day = Number(parts.find(part => part.type === 'day')?.value ?? '')
    const leap = monthText.endsWith('bis')
    const month = Number(monthText.replace('bis', ''))
    if (!Number.isInteger(month) || month < 1 || month > 12 || !Number.isInteger(day) || day < 1 || day > 30) return undefined
    return { month, day, leap }
  } catch {
    return undefined
  }
}

/** Format one solar date as a Chinese lunar label, e.g. `闰六月廿五`. */
function lunarLabel(date) {
  const parts = lunarParts(date)
  if (parts === undefined) return ''
  return `${parts.leap ? '闰' : ''}${LUNAR_MONTHS[parts.month - 1]}${LUNAR_DAYS[parts.day - 1]}`
}

/** Midnight of the Chinese New Year for one Gregorian year. */
function chineseNewYear(gregYear) {
  if (lunarNewYearCache.has(gregYear)) return lunarNewYearCache.get(gregYear)
  let found
  for (let offset = 0; offset <= 60; offset += 1) {
    const date = new Date(gregYear, 0, 15 + offset)
    if (date.getFullYear() !== gregYear || date.getMonth() > 1) break
    const parts = lunarParts(date)
    if (parts !== undefined && parts.month === 1 && parts.day === 1 && !parts.leap) {
      found = date
      break
    }
  }
  lunarNewYearCache.set(gregYear, found)
  return found
}

/** The Chinese lunar year that contains one solar date. */
function lunarYearOf(date) {
  const newYear = chineseNewYear(date.getFullYear())
  if (newYear === undefined) return date.getFullYear()
  const today = new Date(date.getFullYear(), date.getMonth(), date.getDate())
  return today.getTime() >= newYear.getTime() ? date.getFullYear() : date.getFullYear() - 1
}

/**
 * Convert a lunar month/day of one lunar year to its solar date at midnight.
 * A day that does not exist in that year (for example the 30th of a short
 * month) falls back to the last day of that lunar month.
 */
function lunarToSolar(lunarYear, month, day, leap = false) {
  const key = `${lunarYear}-${month}-${day}-${leap ? 'L' : 'N'}`
  if (lunarDateCache.has(key)) return lunarDateCache.get(key)
  const start = chineseNewYear(lunarYear)
  const end = chineseNewYear(lunarYear + 1)
  let found
  let lastOfMonth
  if (start !== undefined && end !== undefined) {
    for (let time = start.getTime(); time < end.getTime(); time += DAY_MS) {
      const date = new Date(time)
      const parts = lunarParts(date)
      if (parts === undefined || parts.leap !== leap || parts.month !== month) continue
      if (parts.day === day) {
        found = date
        break
      }
      if (lastOfMonth === undefined || parts.day > lastOfMonth.day) lastOfMonth = { date, day: parts.day }
    }
  }
  const result = found ?? lastOfMonth?.date
  lunarDateCache.set(key, result)
  return result
}

/** A birthday's lunar date in one lunar year; a leap-month birthday falls back to the regular month. */
function lunarOccurrence(entry, lunarYear) {
  const leap = entry.leap === true
  let date = lunarToSolar(lunarYear, entry.month, entry.day, leap)
  if (date === undefined && leap) date = lunarToSolar(lunarYear, entry.month, entry.day, false)
  return date
}

/** One birthday's most recent occurrence on or before today, for the elapsed-day counter. */
function birthdayPrev(entry, now) {
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate())
  if (entry.calendar === 'lunar') {
    const lunarYear = lunarYearOf(now)
    let date = lunarOccurrence(entry, lunarYear)
    if (date === undefined || date.getTime() > today.getTime()) date = lunarOccurrence(entry, lunarYear - 1)
    return date
  }
  const year = now.getFullYear()
  let date = new Date(year, entry.month - 1, Math.min(daysInMonth(year, entry.month), entry.day))
  if (date.getTime() > today.getTime()) {
    date = new Date(year - 1, entry.month - 1, Math.min(daysInMonth(year - 1, entry.month), entry.day))
  }
  return date
}

/** One birthday's next occurrence at midnight, or undefined when it cannot be resolved. */
function birthdayNext(entry, now) {
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate())
  if (entry.calendar === 'lunar') {
    const lunarYear = lunarYearOf(now)
    let date = lunarOccurrence(entry, lunarYear)
    if (date === undefined || date.getTime() < today.getTime()) date = lunarOccurrence(entry, lunarYear + 1)
    return date
  }
  const year = now.getFullYear()
  let date = new Date(year, entry.month - 1, Math.min(daysInMonth(year, entry.month), entry.day))
  if (date.getTime() < today.getTime()) {
    date = new Date(year + 1, entry.month - 1, Math.min(daysInMonth(year + 1, entry.month), entry.day))
  }
  return date
}

/** The two reminder instants (lead and on the day) a birthday can produce around now. */
function birthdayOccurrences(entry, now, clock) {
  const occurrences = []
  if (entry.calendar === 'lunar') {
    const lunarYear = lunarYearOf(now)
    for (const year of [lunarYear - 1, lunarYear, lunarYear + 1]) {
      const date = lunarOccurrence(entry, year)
      if (date !== undefined) occurrences.push(new Date(date.getFullYear(), date.getMonth(), date.getDate(), clock.hour, clock.minute, 0, 0))
    }
  } else {
    for (const year of [now.getFullYear() - 1, now.getFullYear(), now.getFullYear() + 1]) {
      occurrences.push(new Date(year, entry.month - 1, Math.min(daysInMonth(year, entry.month), entry.day), clock.hour, clock.minute, 0, 0))
    }
  }
  return occurrences
}

/** Parse one stored `YYYY-MM-DD` value as local midnight. */
function parseDateText(text) {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(text ?? ''))
  if (match === null) return undefined
  const year = Number(match[1])
  const month = Number(match[2])
  const day = Number(match[3])
  if (month < 1 || month > 12 || day < 1 || day > daysInMonth(year, month)) return undefined
  return new Date(year, month - 1, day)
}

/** Midnight of one local date. */
function startOfDay(date) {
  return new Date(date.getFullYear(), date.getMonth(), date.getDate())
}

/** Normalize one anniversary / history record. */
function normalizeEvent(raw) {
  if (typeof raw !== 'object' || raw === null) return undefined
  const title = typeof raw.title === 'string' ? raw.title.trim().slice(0, 120) : ''
  const date = parseDateText(raw.date)
  if (title === '' || date === undefined) return undefined
  return {
    id: typeof raw.id === 'string' && raw.id !== '' ? raw.id : randomUUID(),
    title,
    date: localDate(date),
    repeat: raw.repeat === 'yearly' ? 'yearly' : 'none',
    milestones: normalizeMilestones(raw.milestones),
    createdAt: typeof raw.createdAt === 'string' ? raw.createdAt : new Date().toISOString(),
  }
}

/** The anniversary date in one Gregorian year, clamped for Feb 29. */
function eventOccurrence(event, year) {
  const base = parseDateText(event.date)
  if (base === undefined) return undefined
  const month = base.getMonth() + 1
  const day = Math.min(daysInMonth(year, month), base.getDate())
  return new Date(year, month - 1, day, 0, 0, 0, 0)
}

/** The next occurrence of a repeating anniversary, or the single date itself. */
function eventNext(event, now) {
  const base = parseDateText(event.date)
  if (base === undefined) return undefined
  if (event.repeat !== 'yearly') return base
  const today = startOfDay(now)
  let occurrence = eventOccurrence(event, now.getFullYear())
  if (occurrence === undefined || occurrence.getTime() < today.getTime()) {
    occurrence = eventOccurrence(event, now.getFullYear() + 1)
  }
  return occurrence
}

/** Whole days from one local midnight to another. */
function dayGap(from, to) {
  return Math.round((startOfDay(to).getTime() - startOfDay(from).getTime()) / DAY_MS)
}

/**
 * Every node still ahead for one anniversary, nearest first.
 * A node is either a fixed day count (第 100 天) or a calendar anniversary (1 周年);
 * the calendar flavour is what "每年" means, so both live in one list.
 */
function eventMarkers(event, now) {
  const base = parseDateText(event.date)
  if (base === undefined) return []
  const today = startOfDay(now)
  const byDay = new Map()
  const push = (date, label, wins = false) => {
    const inDays = dayGap(today, date)
    if (inDays < 0) return
    const key = localDate(date)
    if (byDay.has(key) && !wins) return
    byDay.set(key, { date, label, inDays })
  }
  push(base, '纪念日')
  for (const days of Array.isArray(event.milestones) ? event.milestones : []) {
    if (!(days > 0)) continue
    push(new Date(base.getFullYear(), base.getMonth(), base.getDate() + days), `第 ${days} 天`)
  }
  if (event.repeat === 'yearly') {
    for (let step = 0; step < 3; step += 1) {
      const occurrence = eventOccurrence(event, today.getFullYear() + step)
      if (occurrence === undefined) continue
      if (occurrence.getTime() < base.getTime() || occurrence.getTime() < today.getTime()) continue
      const age = occurrence.getFullYear() - base.getFullYear()
      // The yearly mark wins the day, so an old 365-day milestone never doubles it.
      push(occurrence, age > 0 ? `${age} 周年` : '纪念日', true)
      break
    }
  }
  return Array.from(byDay.values()).sort((left, right) => left.inDays - right.inDays)
}

/** One short counter label shared by the menu bar and agent reports. */
function eventSummary(event, now) {
  const base = parseDateText(event.date)
  if (base === undefined) return ''
  const elapsed = dayGap(base, now)
  const parts = [elapsed >= 0 ? `已过 ${elapsed} 天` : `还有 ${-elapsed} 天`]
  const marker = eventMarkers(event, now)[0]
  if (marker !== undefined) {
    if (marker.label === '纪念日') {
      // The date itself is already covered by the counter above.
      if (marker.inDays === 0) parts[0] = '今天'
    } else {
      parts.push(marker.inDays === 0 ? `${marker.label}（今天）` : `${marker.label} · 还有 ${marker.inDays} 天`)
    }
  }
  return parts.join(' · ')
}

/** Sorted, de-duplicated milestone day counts (30, 60, 100 …). */
function normalizeMilestones(raw) {
  if (!Array.isArray(raw)) return []
  const values = raw
    .map(value => Number(value))
    .filter(value => Number.isInteger(value) && value > 0 && value <= 3650)
  return Array.from(new Set(values)).sort((left, right) => left - right)
}

function normalizeTodo(raw) {
  if (typeof raw !== 'object' || raw === null) return undefined
  const title = typeof raw.title === 'string' ? raw.title.trim().slice(0, 200) : ''
  if (title === '') return undefined
  const due = parseDue(raw.due)
  return {
    id: typeof raw.id === 'string' && raw.id !== '' ? raw.id : randomUUID(),
    title,
    due: due === undefined ? '' : due.text,
    done: raw.done === true,
    repeat: raw.repeat === 'weekly' || raw.repeat === 'monthly' ? raw.repeat : 'none',
    auto: raw.auto === true,
    createdAt: typeof raw.createdAt === 'string' ? raw.createdAt : new Date().toISOString(),
    doneAt: typeof raw.doneAt === 'string' ? raw.doneAt : '',
  }
}

/** Normalize one birthday record. */
function normalizeBirthday(raw) {
  if (typeof raw !== 'object' || raw === null) return undefined
  const name = typeof raw.name === 'string' ? raw.name.trim().slice(0, 80) : ''
  const month = Number(raw.month)
  const day = Number(raw.day)
  const calendar = raw.calendar === 'lunar' ? 'lunar' : 'solar'
  if (name === '' || !Number.isInteger(month) || month < 1 || month > 12) return undefined
  const maxDay = calendar === 'lunar' ? 30 : daysInMonth(2024, month)
  if (!Number.isInteger(day) || day < 1 || day > maxDay) return undefined
  const year = Number(raw.year)
  return {
    id: typeof raw.id === 'string' && raw.id !== '' ? raw.id : randomUUID(),
    name,
    calendar,
    month,
    day,
    year: Number.isInteger(year) && year >= 1900 && year <= 2100 ? year : 0,
    leap: calendar === 'lunar' && raw.leap === true,
    createdAt: typeof raw.createdAt === 'string' ? raw.createdAt : new Date().toISOString(),
  }
}

/** Coerce one settings patch onto the defaults, ignoring unknown keys. */
function normalizeSettings(raw) {
  const next = { ...DEFAULT_SETTINGS }
  if (typeof raw !== 'object' || raw === null) return next
  if (typeof raw.notify === 'boolean') next.notify = raw.notify
  if (Number.isFinite(raw.leadMinutes)) next.leadMinutes = Math.min(24 * 60, Math.max(0, Math.round(raw.leadMinutes)))
  if (typeof raw.dailyAt === 'string') {
    const clock = parseClock(raw.dailyAt)
    next.dailyAt = `${String(clock.hour).padStart(2, '0')}:${String(clock.minute).padStart(2, '0')}`
  }
  if (Number.isFinite(raw.birthdayLeadDays)) next.birthdayLeadDays = Math.min(30, Math.max(0, Math.round(raw.birthdayLeadDays)))
  if (typeof raw.sound === 'string') next.sound = raw.sound.trim().slice(0, 60)
  if (typeof raw.launchAtLogin === 'boolean') next.launchAtLogin = raw.launchAtLogin
  if (typeof raw.widgetBirthdayMode === 'string' && BIRTHDAY_MODES.includes(raw.widgetBirthdayMode)) {
    next.widgetBirthdayMode = raw.widgetBirthdayMode
  }
  if (typeof raw.widgetTooltip === 'boolean') next.widgetTooltip = raw.widgetTooltip
  if (typeof raw.widgetShowTodos === 'boolean') next.widgetShowTodos = raw.widgetShowTodos
  if (typeof raw.widgetShowEvents === 'boolean') next.widgetShowEvents = raw.widgetShowEvents
  if (typeof raw.overdueDaily === 'boolean') next.overdueDaily = raw.overdueDaily
  return next
}

/** Build a fresh empty state. */
function emptyState() {
  return {
    version: 2,
    todos: [],
    birthdays: [],
    events: [],
    fired: {},
    settings: { ...DEFAULT_SETTINGS },
  }
}

/** Fold an untrusted parsed file into a valid state. */
function normalizeState(raw) {
  const state = emptyState()
  if (typeof raw !== 'object' || raw === null) return state
  if (Array.isArray(raw.todos)) {
    state.todos = raw.todos.map(normalizeTodo).filter(item => item !== undefined)
  }
  if (Array.isArray(raw.birthdays)) {
    state.birthdays = raw.birthdays.map(normalizeBirthday).filter(item => item !== undefined)
  }
  if (Array.isArray(raw.events)) {
    state.events = raw.events.map(normalizeEvent).filter(item => item !== undefined)
  }
  if (typeof raw.fired === 'object' && raw.fired !== null) {
    const fired = {}
    for (const [key, value] of Object.entries(raw.fired)) {
      if (typeof value === 'number' && Number.isFinite(value)) fired[key] = value
    }
    state.fired = fired
  }
  state.settings = normalizeSettings(raw.settings)
  return state
}

/** Durable JSON store with serialized writes and an atomic replace. */
class Store {
  constructor(file) {
    this.file = file
    this.state = emptyState()
    this.queue = Promise.resolve()
    this.recovered = false
    /** Size + mtime of the version last read or written, to detect external writers. */
    this.stamp = ''
  }

  /** `size:mtime` for the data file, or `missing` when it is not there yet. */
  async fileStamp() {
    try {
      const info = await stat(this.file)
      return `${info.size}:${info.mtimeMs}`
    } catch {
      return 'missing'
    }
  }

  /**
   * Re-read the file when another process wrote it (the menu-bar app writes the same
   * file). Without this, a stale snapshot would overwrite the other side's edit.
   */
  async refresh() {
    const current = await this.fileStamp()
    if (current === this.stamp || current === 'missing') return
    await this.load()
  }

  /** Load from disk, backing up a corrupt file instead of discarding it silently. */
  async load() {
    try {
      const text = await readFile(this.file, 'utf8')
      this.state = normalizeState(JSON.parse(text))
      this.stamp = await this.fileStamp()
    } catch (error) {
      if (error !== null && typeof error === 'object' && error.code === 'ENOENT') {
        await this.save()
        return
      }
      const backup = `${this.file}.corrupt-${Date.now()}`
      try {
        await rename(this.file, backup)
      } catch {
        // Nothing to back up: the file was never readable.
      }
      this.state = emptyState()
      this.recovered = true
      console.error(`[${PLUGIN_ID}] data file could not be read; started a fresh one (backup: ${backup})`, error)
      await this.save()
    }
  }

  /** Persist the current state. */
  async save() {
    await mkdir(dirname(this.file), { recursive: true })
    const temporary = `${this.file}.tmp`
    await writeFile(temporary, `${JSON.stringify(this.state, null, 2)}\n`, 'utf8')
    await rename(temporary, this.file)
    this.stamp = await this.fileStamp()
  }

  /** Run one mutation and persist it, serialized against other mutations. */
  mutate(change) {
    const run = this.queue.then(async () => {
      await this.refresh()
      await change(this.state)
      await this.save()
      return this.state
    })
    this.queue = run.then(() => undefined, () => undefined)
    return run
  }
}

/** The client-safe projection: fired bookkeeping stays on the Host. */
function publicState(store) {
  const state = store.state
  const now = new Date()
  return {
    version: state.version,
    todos: state.todos,
    birthdays: state.birthdays.map(birthday => {
      const next = birthdayNext(birthday, now)
      const prev = birthdayPrev(birthday, now)
      const occurrenceYear = next === undefined
        ? 0
        : birthday.calendar === 'lunar' ? lunarYearOf(next) : next.getFullYear()
      const age = birthday.year > 0 && occurrenceYear > 0 ? occurrenceYear - birthday.year : 0
      return {
        ...birthday,
        next: next === undefined ? '' : localDate(next),
        nextLunar: next === undefined ? '' : lunarLabel(next),
        nextAge: age > 0 ? age : 0,
        nextDays: next === undefined ? 0 : dayGap(now, next),
        prev: prev === undefined ? '' : localDate(prev),
        prevLunar: prev === undefined ? '' : lunarLabel(prev),
        elapsedDays: prev === undefined ? 0 : Math.max(0, dayGap(prev, now)),
      }
    }),
    events: state.events,
    settings: state.settings,
    dataFile: store.file,
    recovered: store.recovered,
    caps: { ...desktopRuntime.caps, menuBar: { installed: existsSync(MENU_APP), appPath: MENU_APP } },
    today: localDate(now),
    todayLunar: lunarLabel(now),
    now: now.toISOString(),
  }
}

/** Escape one value for an AppleScript string literal. */
function appleScriptString(value) {
  return String(value).replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/[\r\n]+/g, ' ').slice(0, 240)
}

/** Deliver one macOS notification and report the exact failure to the caller. */
function notifyNow(title, body, sound) {
  const parts = [`display notification "${appleScriptString(body)}"`, `with title "${appleScriptString(title)}"`]
  if (typeof sound === 'string' && sound !== '') parts.push(`sound name "${appleScriptString(sound)}"`)
  const script = parts.join(' ')
  return new Promise((resolve, reject) => {
    execFile('osascript', ['-e', script], { timeout: 15_000 }, error => {
      if (error === null) resolve()
      else reject(error)
    })
  })
}

/** Deliver one macOS notification; failures are logged, never fatal. */
function notify(title, body, sound) {
  notifyNow(title, body, sound).catch(error => {
    console.error(`[${PLUGIN_ID}] notification failed`, error instanceof Error ? error.message : String(error))
  })
}


/**
 * The compact relative label for one to-do: 逾期 2 天 / 今天 09:00 / 后天 / 18 天后.
 * Anything past two months falls back to a date, where a countdown stops being useful.
 */
function todoWhen(todo, now) {
  const due = parseDue(todo.due)
  if (due === undefined) return { label: '', tone: '' }
  const delta = dayGap(now, due.date)
  if (delta < 0) return { label: `逾期 ${-delta} 天`, tone: 'late' }
  const time = due.allDay ? '' : ` ${String(due.date.getHours()).padStart(2, '0')}:${String(due.date.getMinutes()).padStart(2, '0')}`
  if (delta === 0) return { label: `今天${time}`, tone: due.allDay || due.date.getTime() > now.getTime() ? 'soon' : 'late' }
  if (delta === 1) return { label: `明天${time}`, tone: '' }
  if (delta === 2) return { label: `后天${time}`, tone: '' }
  if (delta <= 60) return { label: `${delta} 天后`, tone: '' }
  return { label: `${due.date.getMonth() + 1}/${due.date.getDate()}${time}`, tone: '' }
}

/** The origin the native menu-bar helper posts to. */
function originNow() {
  try {
    return pluginCtx === undefined ? '' : pluginCtx.webServer.getOrigin()
  } catch {
    return ''
  }
}

/** One compact snapshot the native menu-bar helper renders. */
function buildMenuSnapshot(store) {
  const now = new Date()
  const today = localDate(now)
  const open = store.state.todos
    .filter(todo => !todo.done)
    .sort((left, right) => ((left.due === '' ? '9999' : left.due) < (right.due === '' ? '9999' : right.due) ? -1 : 1))
  const dueToday = open.filter(todo => todo.due.slice(0, 10) === today)
  const birthdays = store.state.birthdays
    .map(birthday => ({ birthday, next: birthdayNext(birthday, now) }))
    .filter(item => item.next !== undefined)
    .sort((left, right) => left.next - right.next)
    .slice(0, 3)
    .map(({ birthday, next }) => {
      const days = dayGap(now, next)
      const lunar = lunarLabel(next)
      return {
        name: birthday.name,
        when: days === 0 ? '今天' : `${days} 天后`,
        detail: `${next.getMonth() + 1} 月 ${next.getDate()} 日${lunar === '' ? '' : ` · 农历${lunar}`}`,
      }
    })
  const events = store.state.events
    .map(event => ({ event, next: eventNext(event, now) }))
    .filter(item => item.next !== undefined)
    .sort((left, right) => left.next - right.next)
    .slice(0, 3)
    .map(({ event }) => ({
      title: event.title,
      summary: eventSummary(event, now),
      detail: `${event.date}${event.repeat === 'yearly' ? ' · 每年' : ''}`,
    }))
  return {
    updatedAt: now.toISOString(),
    today,
    dateLabel: now.toLocaleDateString('zh-CN', { month: 'long', day: 'numeric', weekday: 'long' }),
    lunar: lunarLabel(now),
    origin: originNow(),
    counts: {
      open: open.length,
      dueToday: dueToday.length,
      birthdays: store.state.birthdays.length,
      events: store.state.events.length,
    },
    todos: open.slice(0, 8).map(todo => ({ id: todo.id, title: todo.title, ...todoWhen(todo, now) })),
    birthdays,
    events,
  }
}

/** Persist the menu snapshot; failures never interrupt a mutation. */
let snapshotQueue = Promise.resolve()

/** Serialize snapshot writes so concurrent mutations cannot lose the latest one. */
function scheduleMenuSnapshot(store) {
  snapshotQueue = snapshotQueue.then(() => writeMenuSnapshot(store)).catch(() => {})
}

async function writeMenuSnapshot(store) {
  try {
    const file = menuFile()
    await mkdir(dirname(file), { recursive: true })
    const temporary = `${file}.${process.pid}.${Date.now()}.tmp`
    await writeFile(temporary, `${JSON.stringify(buildMenuSnapshot(store), null, 2)}\n`, 'utf8')
    await rename(temporary, file)
  } catch (error) {
    console.error(`[${PLUGIN_ID}] menu snapshot failed`, error)
  }
}

/** Run one short-lived command and surface its stderr. */
function execFileAsync(command, args, options = {}) {
  return new Promise((resolve, reject) => {
    execFile(command, args, { timeout: 120000, ...options }, (error, stdout, stderr) => {
      if (error === null) resolve(stdout)
      else reject(new Error((stderr === '' ? error.message : stderr).trim()))
    })
  })
}

/** Build and launch the native menu-bar helper from the bundled sources. */
async function installMenuBarApp() {
  const script = fileURLToPath(new URL('./standalone/build.sh', import.meta.url))
  await mkdir(join(homedir(), 'Applications'), { recursive: true })
  try {
    await execFileAsync('/usr/bin/pkill', ['-f', MENU_APP], { timeout: 5000 })
  } catch {
    // Nothing was running.
  }
  await execFileAsync('/bin/bash', [script, MENU_APP], { timeout: 240000 })
  await execFileAsync('/usr/bin/open', [MENU_APP])
  return {}
}

function todoRemindAt(todo, settings) {
  const due = parseDue(todo.due)
  if (due === undefined) return undefined
  const clock = parseClock(settings.dailyAt)
  if (due.allDay) {
    // All-day items fire at the configured reminder time; the lead applies to timed items only.
    return new Date(due.date.getFullYear(), due.date.getMonth(), due.date.getDate(), clock.hour, clock.minute, 0, 0).getTime()
  }
  return due.date.getTime() - settings.leadMinutes * 60_000
}

/** Next due value for a repeating to-do: the first occurrence strictly in the future. */
function nextDue(text, repeat) {
  const parsed = parseDue(text)
  if (parsed === undefined || (repeat !== 'weekly' && repeat !== 'monthly')) return ''
  const base = parsed.date
  let cursor = new Date(base.getTime())
  const advance = () => {
    if (repeat === 'monthly') {
      const month = cursor.getMonth() + 1
      const day = Math.min(base.getDate(), daysInMonth(cursor.getFullYear(), month + 1))
      cursor = new Date(cursor.getFullYear(), month, day, base.getHours(), base.getMinutes())
    } else {
      cursor = new Date(cursor.getTime() + 7 * DAY_MS)
    }
  }
  advance()
  let guard = 0
  while (cursor.getTime() <= Date.now() && guard < 500) {
    advance()
    guard += 1
  }
  const year = cursor.getFullYear()
  const month = String(cursor.getMonth() + 1).padStart(2, '0')
  const day = String(cursor.getDate()).padStart(2, '0')
  if (parsed.allDay) return `${year}-${month}-${day}`
  return `${year}-${month}-${day}T${String(cursor.getHours()).padStart(2, '0')}:${String(cursor.getMinutes()).padStart(2, '0')}`
}

/** Format one Date as a stored due value. */
function dueText(date, allDay) {
  const year = date.getFullYear()
  const month = String(date.getMonth() + 1).padStart(2, '0')
  const day = String(date.getDate()).padStart(2, '0')
  if (allDay) return `${year}-${month}-${day}`
  return `${year}-${month}-${day}T${String(date.getHours()).padStart(2, '0')}:${String(date.getMinutes()).padStart(2, '0')}`
}

/** Collect every reminder that is due now and has not fired yet. */
function collectDue(state, now) {
  const settings = state.settings
  const due = []
  const nowMs = now.getTime()
  for (const todo of state.todos) {
    if (todo.done) continue
    const remindAt = todoRemindAt(todo, settings)
    if (remindAt === undefined) continue
    const key = `t:${todo.id}:${todo.due}`
    if (state.fired[key] !== undefined) continue
    const age = nowMs - remindAt
    if (age < 0 || age > FIRE_WINDOW_MS) continue
    const late = age > 5 * 60_000
    const dueDate = parseDue(todo.due)
    const when = `${String(dueDate.date.getMonth() + 1).padStart(2, '0')}-${String(dueDate.date.getDate()).padStart(2, '0')}`
    const at = dueDate.allDay ? settings.dailyAt : `${String(dueDate.date.getHours()).padStart(2, '0')}:${String(dueDate.date.getMinutes()).padStart(2, '0')}`
    due.push({
      key,
      title: '待办提醒',
      body: `${todo.title} · ${when} ${at} 到期${late ? '（补发）' : ''}`,
    })
  }
  // A to-do that is still unticked must not go quiet after its single banner: one digest
  // a day, at the daily clock, so 逾期 keeps showing up until it is done or rescheduled.
  if (settings.overdueDaily !== false) {
    const clock = parseClock(settings.dailyAt)
    const digestAt = new Date(now.getFullYear(), now.getMonth(), now.getDate(), clock.hour, clock.minute, 0, 0)
    const digestAge = nowMs - digestAt.getTime()
    if (digestAge >= 0 && digestAge <= FIRE_WINDOW_MS) {
      const key = `o:${localDate(now)}`
      if (state.fired[key] === undefined) {
        const overdue = state.todos
          .filter(todo => !todo.done)
          .map(todo => ({ todo, parsed: parseDue(todo.due) }))
          .filter(item => item.parsed !== undefined)
          .map(item => ({ title: item.todo.title, days: dayGap(item.parsed.date, now) }))
          .filter(item => item.days >= 1)
          .sort((left, right) => right.days - left.days)
        if (overdue.length > 0) {
          const names = overdue.slice(0, 3).map(item => `${item.title}（${item.days} 天）`).join('、')
          const more = overdue.length > 3 ? ` 等 ${overdue.length} 项` : ''
          due.push({ key, title: '待办逾期', body: `${names}${more}` })
        }
      }
    }
  }
  const clock = parseClock(settings.dailyAt)
  for (const birthday of state.birthdays) {
    const lead = settings.birthdayLeadDays
    for (const occurrence of birthdayOccurrences(birthday, now, clock)) {
      const items = [{ kind: 'day', days: 0 }, ...(lead > 0 ? [{ kind: 'lead', days: lead }] : [])]
      for (const item of items) {
        const at = occurrence.getTime() - item.days * DAY_MS
        const age = nowMs - at
        if (age < 0 || age > FIRE_WINDOW_MS) continue
        const key = `b:${birthday.id}:${localDate(occurrence)}:${item.kind}`
        if (state.fired[key] !== undefined) continue
        const month = occurrence.getMonth() + 1
        const day = occurrence.getDate()
        const lunar = lunarLabel(occurrence)
        due.push({
          key,
          title: '生日提醒',
          body: item.kind === 'day'
            ? `今天是 ${birthday.name} 的生日 🎂${birthday.calendar === 'lunar' && lunar !== '' ? `（农历${lunar}）` : ''}`
            : `${birthday.name} 的生日还有 ${item.days} 天（${month} 月 ${day} 日${lunar !== '' ? `，农历${lunar}` : ''}）`,
        })
      }
    }
  }
  for (const event of state.events) {
    const lead = settings.birthdayLeadDays
    const base = parseDateText(event.date)
    if (base === undefined) continue
    const yearly = event.repeat === 'yearly'
    const years = yearly ? [now.getFullYear() - 1, now.getFullYear(), now.getFullYear() + 1] : [base.getFullYear()]
    // Days the yearly announcement already covers, so a leftover 365-day milestone
    // stored by an older version cannot notify twice on the same day.
    const announced = new Set()
    for (const year of years) {
      const occurrence = yearly ? eventOccurrence(event, year) : base
      if (occurrence === undefined) continue
      const at = new Date(occurrence.getFullYear(), occurrence.getMonth(), occurrence.getDate(), clock.hour, clock.minute, 0, 0)
      announced.add(localDate(at))
      const ageYears = at.getFullYear() - base.getFullYear()
      const items = [{ kind: 'day', days: 0 }, ...(lead > 0 ? [{ kind: 'lead', days: lead }] : [])]
      for (const item of items) {
        const remindAt = at.getTime() - item.days * DAY_MS
        const age = nowMs - remindAt
        if (age < 0 || age > FIRE_WINDOW_MS) continue
        const key = `e:${event.id}:${localDate(at)}:${item.kind}`
        if (state.fired[key] !== undefined) continue
        due.push({
          key,
          title: '纪念日提醒',
          body: item.kind === 'day'
            ? (ageYears > 0 ? `今天是 ${event.title} 的 ${ageYears} 周年 🎉` : `今天是 ${event.title} 🎉`)
            : `${event.title} 还有 ${item.days} 天（${at.getMonth() + 1} 月 ${at.getDate()} 日）`,
        })
      }
    }
    for (const milestone of Array.isArray(event.milestones) ? event.milestones : []) {
      if (!(milestone > 0)) continue
      const at = new Date(base.getFullYear(), base.getMonth(), base.getDate() + milestone, clock.hour, clock.minute, 0, 0)
      const age = nowMs - at.getTime()
      if (age < 0 || age > FIRE_WINDOW_MS) continue
      if (announced.has(localDate(at))) continue
      const key = `m:${event.id}:${milestone}`
      if (state.fired[key] !== undefined) continue
      due.push({ key, title: '纪念日提醒', body: `今天是「${event.title}」的第 ${milestone} 天` })
    }
  }
  return due
}

/** Run one check: mark fired first, then announce, so a failure never duplicates. */
async function tick(store) {
  const now = new Date()
  const state = store.state
  if (state.settings.notify !== true) return
  const due = collectDue(state, now)
  if (due.length === 0) return
  await store.mutate(current => {
    const stamp = Date.now()
    for (const item of due) current.fired[item.key] = stamp
    for (const [key, value] of Object.entries(current.fired)) {
      if (stamp - value > FIRED_RETENTION_MS) delete current.fired[key]
    }
  })
  for (const item of due) notify(item.title, item.body, state.settings.sound)
}

/** Read a JSON request body with a hard size cap. */
function readBody(request) {
  return new Promise((resolve, reject) => {
    const chunks = []
    let size = 0
    request.on('data', chunk => {
      size += chunk.length
      if (size > 256 * 1024) {
        reject(new Error('request body too large'))
        request.destroy()
        return
      }
      chunks.push(chunk)
    })
    request.on('end', () => {
      const text = Buffer.concat(chunks).toString('utf8')
      if (text.trim() === '') {
        resolve({})
        return
      }
      try {
        resolve(JSON.parse(text))
      } catch {
        reject(new Error('invalid JSON body'))
      }
    })
    request.on('error', reject)
  })
}

/** One rejected request, carrying a stable code the panel localizes. */
class RequestError extends Error {
  constructor(code, message) {
    super(message)
    this.name = 'RequestError'
    this.code = code
  }
}

/** Answer one request with JSON; the route stays same-origin, so no CORS grant is sent. */
function sendJson(response, status, value) {
  const body = JSON.stringify(value)
  response.writeHead(status, {
    'content-type': 'application/json; charset=utf-8',
    'cache-control': 'no-store',
    'content-length': Buffer.byteLength(body),
    'x-content-type-options': 'nosniff',
  })
  response.end(body)
}

/** Copy the data file into `backups/` once a day, keeping the last 14 copies. */
let backupDay = ''
async function backupIfNeeded(file) {
  const today = localDate(new Date())
  if (backupDay === today) return
  backupDay = today
  try {
    if (!existsSync(file)) return
    const dir = join(dirname(file), 'backups')
    await mkdir(dir, { recursive: true })
    const target = join(dir, `data-${today}.json`)
    if (!existsSync(target)) await writeFile(target, await readFile(file, 'utf8'), 'utf8')
    const names = (await readdir(dir)).filter(name => name.startsWith('data-')).sort()
    for (const name of names.slice(0, Math.max(0, names.length - 14))) await unlink(join(dir, name))
  } catch {
    // A backup is best-effort; never block a user action on it.
  }
}

/** Validate and apply one panel/tool mutation, then refresh the menu bar. */
async function applyAction(store, action, payload) {
  const result = await applyActionInner(store, action, payload)
  void backupIfNeeded(store.file)
  desktopRuntime.refresh()
  scheduleMenuSnapshot(store)
  return result
}

/** The mutation switch itself. */
async function applyActionInner(store, action, payload) {
  const now = new Date()
  switch (action) {
    case 'addTodo': {
      const title = typeof payload.title === 'string' ? payload.title.trim() : ''
      if (title === '') throw new RequestError('emptyTitle', '待办内容不能为空')
      const due = payload.due === undefined || payload.due === '' ? undefined : parseDue(payload.due)
      if (payload.due !== undefined && payload.due !== '' && due === undefined) {
        throw new RequestError('invalidDue', '截止时间格式无效')
      }
      const todo = {
        id: randomUUID(),
        title: title.slice(0, 200),
        due: due === undefined ? '' : due.text,
        done: false,
        repeat: payload.repeat === 'weekly' || payload.repeat === 'monthly' ? payload.repeat : 'none',
        createdAt: now.toISOString(),
        doneAt: '',
      }
      await store.mutate(state => { state.todos.push(todo) })
      return { id: todo.id }
    }
    case 'toggleTodo': {
      const id = String(payload.id ?? '')
      const done = payload.done === true
      let found = false
      await store.mutate(state => {
        const todo = state.todos.find(item => item.id === id)
        if (todo === undefined) return
        todo.done = done
        todo.doneAt = done ? new Date().toISOString() : ''
        if (done && todo.due !== '' && (todo.repeat === 'weekly' || todo.repeat === 'monthly')) {
          const upcoming = nextDue(todo.due, todo.repeat)
          if (upcoming !== '') {
            state.todos.push({
              id: randomUUID(),
              title: todo.title,
              due: upcoming,
              done: false,
              repeat: todo.repeat,
              auto: true,
              createdAt: new Date().toISOString(),
              doneAt: '',
            })
          }
        }
        if (!done) {
          // Reopening earns a fresh reminder for the same due value.
          for (const key of Object.keys(state.fired)) {
            if (key.startsWith(`t:${id}:`)) delete state.fired[key]
          }
        }
        found = true
      })
      if (!found) throw new RequestError('notFound', '找不到这条待办')
      return { id }
    }
    case 'removeTodo':
    case 'removeBirthday':
    case 'removeEvent': {
      const id = String(payload.id ?? '')
      const list = action === 'removeTodo' ? 'todos' : action === 'removeBirthday' ? 'birthdays' : 'events'
      let removed = false
      await store.mutate(state => {
        const before = state[list].length
        state[list] = state[list].filter(item => item.id !== id)
        removed = state[list].length !== before
      })
      if (!removed) throw new RequestError('notFound', '找不到这条记录')
      return { id }
    }
    case 'clearDone': {
      await store.mutate(state => { state.todos = state.todos.filter(item => !item.done) })
      return {}
    }
    case 'addBirthday': {
      const name = typeof payload.name === 'string' ? payload.name.trim() : ''
      const month = Number(payload.month)
      const day = Number(payload.day)
      const calendar = payload.calendar === 'lunar' ? 'lunar' : 'solar'
      const year = payload.year === undefined || payload.year === '' ? 0 : Number(payload.year)
      if (name === '') throw new RequestError('emptyName', '生日需要填写名字')
      if (!Number.isInteger(month) || month < 1 || month > 12) throw new RequestError('invalidMonth', '月份无效')
      const maxDay = calendar === 'lunar' ? 30 : daysInMonth(2024, month)
      if (!Number.isInteger(day) || day < 1 || day > maxDay) {
        throw new RequestError('invalidDay', '日期无效')
      }
      if (year !== 0 && (!Number.isInteger(year) || year < 1900 || year > 2100)) {
        throw new RequestError('invalidYear', '年份无效')
      }
      const birthday = {
        id: randomUUID(),
        name: name.slice(0, 80),
        calendar,
        month,
        day,
        year,
        leap: calendar === 'lunar' && payload.leap === true,
        createdAt: now.toISOString(),
      }
      await store.mutate(state => { state.birthdays.push(birthday) })
      return { id: birthday.id }
    }
    case 'addEvent': {
      const title = typeof payload.title === 'string' ? payload.title.trim() : ''
      const date = parseDateText(payload.date)
      const repeat = payload.repeat === 'yearly' ? 'yearly' : 'none'
      if (title === '') throw new RequestError('emptyEventTitle', '纪念日需要填写名称')
      if (date === undefined) throw new RequestError('invalidDate', '日期格式无效')
      const event = {
        id: randomUUID(),
        title: title.slice(0, 120),
        date: localDate(date),
        repeat,
        milestones: normalizeMilestones(payload.milestones),
        createdAt: now.toISOString(),
      }
      await store.mutate(state => { state.events.push(event) })
      return { id: event.id }
    }
    case 'updateTodo': {
      const id = String(payload.id ?? '')
      const title = typeof payload.title === 'string' ? payload.title.trim() : ''
      if (title === '') throw new RequestError('emptyTitle', '待办内容不能为空')
      const due = payload.due === undefined || payload.due === '' ? undefined : parseDue(payload.due)
      if (payload.due !== undefined && payload.due !== '' && due === undefined) {
        throw new RequestError('invalidDue', '截止时间格式无效')
      }
      let found = false
      await store.mutate(state => {
        const todo = state.todos.find(item => item.id === id)
        if (todo === undefined) return
        todo.title = title.slice(0, 200)
        todo.due = due === undefined ? '' : due.text
        if (payload.repeat === 'none' || payload.repeat === 'weekly' || payload.repeat === 'monthly') {
          todo.repeat = payload.repeat
        }
        // A new deadline earns a fresh reminder for the same entry.
        for (const key of Object.keys(state.fired)) {
          if (key.startsWith(`t:${id}:`)) delete state.fired[key]
        }
        found = true
      })
      if (!found) throw new RequestError('notFound', '找不到这条待办')
      return { id }
    }
    case 'updateBirthday': {
      const id = String(payload.id ?? '')
      const name = typeof payload.name === 'string' ? payload.name.trim() : ''
      const month = Number(payload.month)
      const day = Number(payload.day)
      const calendar = payload.calendar === 'lunar' ? 'lunar' : 'solar'
      const year = payload.year === undefined || payload.year === '' ? 0 : Number(payload.year)
      if (name === '') throw new RequestError('emptyName', '生日需要填写名字')
      if (!Number.isInteger(month) || month < 1 || month > 12) throw new RequestError('invalidMonth', '月份无效')
      const maxDay = calendar === 'lunar' ? 30 : daysInMonth(2024, month)
      if (!Number.isInteger(day) || day < 1 || day > maxDay) throw new RequestError('invalidDay', '日期无效')
      if (year !== 0 && (!Number.isInteger(year) || year < 1900 || year > 2100)) {
        throw new RequestError('invalidYear', '年份无效')
      }
      let found = false
      await store.mutate(state => {
        const birthday = state.birthdays.find(item => item.id === id)
        if (birthday === undefined) return
        birthday.name = name.slice(0, 80)
        birthday.calendar = calendar
        birthday.month = month
        birthday.day = day
        birthday.year = year
        birthday.leap = calendar === 'lunar' && payload.leap === true
        for (const key of Object.keys(state.fired)) {
          if (key.startsWith(`b:${id}:`)) delete state.fired[key]
        }
        found = true
      })
      if (!found) throw new RequestError('notFound', '找不到这条生日')
      return { id }
    }
    case 'updateEvent': {
      const id = String(payload.id ?? '')
      const title = typeof payload.title === 'string' ? payload.title.trim() : ''
      const date = parseDateText(payload.date)
      const repeat = payload.repeat === 'yearly' ? 'yearly' : 'none'
      if (title === '') throw new RequestError('emptyEventTitle', '纪念日需要填写名称')
      if (date === undefined) throw new RequestError('invalidDate', '日期格式无效')
      let found = false
      await store.mutate(state => {
        const event = state.events.find(item => item.id === id)
        if (event === undefined) return
        event.title = title.slice(0, 120)
        event.date = localDate(date)
        event.repeat = repeat
        event.milestones = normalizeMilestones(payload.milestones)
        for (const key of Object.keys(state.fired)) {
          if (key.startsWith(`e:${id}:`) || key.startsWith(`m:${id}:`)) delete state.fired[key]
        }
        found = true
      })
      if (!found) throw new RequestError('notFound', '找不到这条纪念日')
      return { id }
    }
    case 'snoozeTodo': {
      const id = String(payload.id ?? '')
      const mode = payload.mode === 'week' ? 'week' : payload.mode === 'tomorrow' ? 'tomorrow' : 'hour'
      let updated
      await store.mutate(state => {
        const todo = state.todos.find(item => item.id === id)
        if (todo === undefined) return
        const now = new Date()
        const current = parseDue(todo.due)
        let next
        let allDay
        if (mode === 'hour') {
          next = new Date(now.getTime() + 60 * 60_000)
          allDay = false
        } else {
          const clock = parseClock(state.settings.dailyAt)
          const target = new Date(now.getFullYear(), now.getMonth(), now.getDate() + (mode === 'week' ? 7 : 1))
          allDay = current === undefined || current.allDay
          const hour = allDay ? clock.hour : current.date.getHours()
          const minute = allDay ? clock.minute : current.date.getMinutes()
          next = new Date(target.getFullYear(), target.getMonth(), target.getDate(), hour, minute)
        }
        todo.due = dueText(next, allDay)
        for (const key of Object.keys(state.fired)) {
          if (key.startsWith(`t:${id}:`)) delete state.fired[key]
        }
        updated = todo.due
      })
      if (updated === undefined) throw new RequestError('notFound', '找不到这条待办')
      return { due: updated }
    }
    case 'updateSettings': {
      const patch = typeof payload.settings === 'object' && payload.settings !== null ? payload.settings : {}
      await store.mutate(state => { state.settings = normalizeSettings({ ...state.settings, ...patch }) })
      if (typeof patch.launchAtLogin === 'boolean') desktopRuntime.setLaunchAtLogin(patch.launchAtLogin)
      return {}
    }
    case 'installMenuBarApp': {
      return installMenuBarApp()
    }
    case 'launchMenuBarApp': {
      if (!existsSync(MENU_APP)) throw new RequestError('menuAppMissing', '菜单栏应用还没安装')
      await execFileAsync('/usr/bin/open', [MENU_APP])
      return {}
    }
    case 'openOverlay': {
      if (!desktopRuntime.openOverlay()) throw new RequestError('overlayUnavailable', '当前环境无法打开置顶窗口')
      return {}
    }
    case 'testNotification': {
      try {
        await notifyNow('待办与生日提醒', '这是一条测试通知，说明 macOS 通知通道可用。', store.state.settings.sound)
      } catch (error) {
        const reason = error instanceof Error ? error.message : String(error)
        throw new RequestError('notifyFailed', `系统通知发送失败：${reason}`)
      }
      return {}
    }
    default:
      throw new RequestError('unknownAction', `unknown action ${String(action)}`)
  }
}

/** The standalone desktop-widget page: one compact card, polling the same local API. */
function widgetHtml() {
  return `<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light dark">
<title>待办与生日</title>
<style>
:root { color-scheme: light dark; --bg: #F5F0E8; --card: #FFFCF7; --text: #221E19; --muted: #6E6455; --faint: #A1937F; --border: rgba(74, 60, 44, 0.10); --wash: rgba(74, 60, 44, 0.045); --accent: #B4562F; --terra-soft: rgba(180, 86, 47, 0.10); --late: #A63A2A; --soon: #9C6A1E; }
@media (prefers-color-scheme: dark) { :root { --bg: #161210; --card: #221D18; --text: #F2ECE3; --muted: #B3A693; --faint: #7E7263; --border: rgba(242, 236, 227, 0.09); --wash: rgba(242, 236, 227, 0.05); --accent: #D4845A; --terra-soft: rgba(212, 132, 90, 0.16); --late: #E39884; --soon: #D8B07A; } }
* { box-sizing: border-box; }
html, body { height: 100%; }
body { margin: 0; padding: 12px; background: var(--bg); color: var(--text); font: 12.5px/1.55 -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Helvetica Neue", sans-serif; display: flex; justify-content: center; -webkit-font-smoothing: antialiased; }
main { width: 100%; max-width: 380px; align-self: flex-start; background: var(--card); border: 1px solid var(--border); border-radius: 18px; padding: 16px; display: flex; flex-direction: column; gap: 14px; box-shadow: 0 1px 2px rgba(60, 45, 30, 0.04), 0 10px 28px rgba(60, 45, 30, 0.06); }
header { display: flex; align-items: center; gap: 12px; }
.big { font-family: "Iowan Old Style", "Songti SC", Georgia, serif; font-size: 46px; font-weight: 500; line-height: 1; letter-spacing: -0.02em; font-variant-numeric: tabular-nums; border-bottom: 3px solid var(--accent); padding-bottom: 5px; }
.meta { display: flex; flex-direction: column; gap: 1px; }
.month { font-size: 12px; color: var(--muted); }
.weekday { font-size: 14px; font-weight: 550; }
.lunar { margin-left: auto; font-size: 11px; color: var(--muted); text-align: right; max-width: 120px; }
h2 { margin: 0 0 6px; font-size: 10.5px; font-weight: 600; letter-spacing: 0.16em; color: var(--faint); display: flex; justify-content: space-between; }
ul { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; }
li { display: flex; align-items: center; gap: 8px; padding: 6px 0; border-bottom: 1px solid var(--border); min-height: 30px; }
li:last-child { border-bottom: 0; }
label.check { display: flex; align-items: center; gap: 8px; flex: 1; min-width: 0; cursor: pointer; }
input[type="checkbox"] { appearance: none; width: 15px; height: 15px; border: 1.4px solid var(--border); border-radius: 50%; background: transparent; margin: 0; flex: none; cursor: pointer; position: relative; transition: background .16s, border-color .16s; }
input[type="checkbox"]:hover { border-color: var(--accent); }
input[type="checkbox"]:checked { background: var(--accent); border-color: var(--accent); }
input[type="checkbox"]:checked::after { content: ""; position: absolute; left: 4px; top: 2px; width: 4px; height: 7px; border: solid var(--card); border-width: 0 1.6px 1.6px 0; transform: rotate(42deg); }
.name { overflow-wrap: anywhere; }
.check .name { display: flex; flex-direction: column; gap: 1px; min-width: 0; }
.check .name small { color: var(--faint); font-size: 10.5px; letter-spacing: 0.02em; }
.due { flex: none; font-size: 10.5px; color: var(--muted); background: var(--wash); padding: 2px 8px; border-radius: 999px; letter-spacing: 0.03em; }
.due.late { color: var(--late); background: var(--terra-soft); font-weight: 500; }
.due.soon { color: var(--soon); }
.birthday { display: flex; flex-direction: column; gap: 1px; flex: 1; min-width: 0; }
.birthday small { color: var(--faint); font-size: 10.5px; letter-spacing: 0.02em; }
.empty { color: var(--muted); font-size: 12px; padding: 6px 0; justify-content: flex-start; }
form { display: flex; gap: 6px; }
input[type="text"] { flex: 1; min-width: 0; height: 30px; padding: 0 10px; border: 1px solid var(--border); border-radius: 9px; background: var(--bg); color: var(--text); font: inherit; font-size: 12px; outline: none; }
input[type="text"]:focus { border-color: var(--accent); box-shadow: 0 0 0 3px var(--terra-soft); }
input[type="text"]:focus-visible, button:focus-visible { outline: 2px solid var(--accent); outline-offset: 1px; }
input[type="text"]::placeholder { color: var(--faint); }
button { appearance: none; height: 30px; padding: 0 12px; border: 0; border-radius: 9px; background: var(--accent); color: var(--card); font: inherit; font-size: 12px; cursor: pointer; }
button.ghost { border: 1px solid var(--border); background: transparent; color: var(--muted); height: 24px; padding: 0 9px; font-size: 11px; }
button.ghost:hover { background: var(--wash); }
footer { display: flex; align-items: center; justify-content: space-between; gap: 8px; }
.updated { color: var(--muted); font-size: 10px; }
#error { border: 1px solid var(--late); color: var(--late); border-radius: 9px; padding: 6px 9px; font-size: 11px; }
#error[hidden] { display: none; }
</style>
</head>
<body>
<main>
  <header>
    <div class="big" id="day">--</div>
    <div class="meta"><div class="month" id="month"></div><div class="weekday" id="weekday"></div></div>
    <div class="lunar" id="lunar"></div>
  </header>
  <div id="error" hidden></div>
  <section>
    <h2><span>待办</span><span id="open"></span></h2>
    <ul id="todos"><li class="empty">加载中…</li></ul>
    <form id="add-form">
      <input type="text" id="add-input" maxlength="200" placeholder="添加待办…" autocomplete="off">
      <button type="submit">添加</button>
    </form>
  </section>
  <section>
    <h2><span>近期生日</span></h2>
    <ul id="birthdays"><li class="empty">加载中…</li></ul>
  </section>
  <section>
    <h2><span>纪念日</span></h2>
    <ul id="events"><li class="empty">加载中…</li></ul>
  </section>
  <footer>
    <button type="button" class="ghost" id="refresh">刷新</button>
    <span class="updated" id="updated"></span>
  </footer>
</main>
<script>
(function () {
  'use strict';
  var API = '/todo-birthday-reminders/api';
  var state = null;
  function byId(id) { return document.getElementById(id); }
  function esc(value) {
    return String(value).replace(/[&<>"']/g, function (char) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[char];
    });
  }
  function parseDate(text) {
    var match = /^(\\d{4})-(\\d{2})-(\\d{2})/.exec(String(text || ''));
    return match ? new Date(Number(match[1]), Number(match[2]) - 1, Number(match[3])) : null;
  }
  function dayDelta(from, to) {
    var start = new Date(from.getFullYear(), from.getMonth(), from.getDate());
    var end = new Date(to.getFullYear(), to.getMonth(), to.getDate());
    return Math.round((end.getTime() - start.getTime()) / 86400000);
  }
  function dueInfo(todo) {
    if (!todo.due) return { text: '', when: '', tone: '' };
    var date = todo.due.slice(0, 10);
    var time = todo.due.length > 10 ? todo.due.slice(11, 16) : '';
    var dueDate = parseDate(date);
    var today = parseDate(state.today);
    if (!dueDate || !today) return { text: '', when: '', tone: '' };
    var delta = dayDelta(today, dueDate);
    var when = delta < 0 ? '逾期 ' + (-delta) + ' 天'
      : delta === 0 ? '今天' + (time ? ' ' + time : '')
      : delta === 1 ? '明天' + (time ? ' ' + time : '')
      : delta === 2 ? '后天' + (time ? ' ' + time : '')
      : delta <= 60 ? delta + ' 天后'
      : (dueDate.getMonth() + 1) + '/' + dueDate.getDate() + (time ? ' ' + time : '');
    var year = dueDate.getFullYear() === today.getFullYear() ? '' : dueDate.getFullYear() + ' 年 ';
    return {
      text: year + (dueDate.getMonth() + 1) + ' 月 ' + dueDate.getDate() + ' 日' + (time ? ' ' + time : ''),
      when: when,
      tone: delta < 0 ? 'late' : delta === 0 ? 'soon' : '',
    };
  }
  function eventMarks(event, today) {
    var base = parseDate(event.date);
    if (!base || !today) return [];
    var byDay = {};
    var order = [];
    var add = function (date, label, wins) {
      var gap = dayDelta(today, date);
      if (gap < 0) return;
      var key = date.getFullYear() + '-' + (date.getMonth() + 1) + '-' + date.getDate();
      if (byDay[key] && !wins) return;
      if (!byDay[key]) order.push(key);
      byDay[key] = { label: label, inDays: gap };
    };
    add(base, '纪念日', false);
    (event.milestones || []).forEach(function (days) {
      if (!(days > 0)) return;
      add(new Date(base.getFullYear(), base.getMonth(), base.getDate() + days), '第 ' + days + ' 天', false);
    });
    if (event.repeat === 'yearly') {
      for (var step = 0; step < 3; step += 1) {
        var year = today.getFullYear() + step;
        var month = base.getMonth();
        var occurrence = new Date(year, month, Math.min(base.getDate(), new Date(year, month + 1, 0).getDate()));
        if (occurrence.getTime() < base.getTime()) continue;
        if (dayDelta(today, occurrence) < 0) continue;
        var age = occurrence.getFullYear() - base.getFullYear();
        add(occurrence, age > 0 ? age + ' 周年' : '纪念日', true);
        break;
      }
    }
    return order.map(function (key) { return byDay[key]; }).sort(function (left, right) { return left.inDays - right.inDays; });
  }
  function eventInfo(event, today) {
    var base = parseDate(event.date);
    if (!base || !today) return { main: '', detail: '' };
    var marks = eventMarks(event, today);
    var nearest = marks.length > 0 ? marks[0] : null;
    var elapsed = dayDelta(base, today);
    var bits = [(base.getMonth() + 1) + ' 月 ' + base.getDate() + ' 日'];
    if (elapsed >= 0) bits.push('已过 ' + elapsed + ' 天');
    if (nearest && nearest.label !== '纪念日') bits.push(nearest.label);
    if (event.repeat === 'yearly') bits.push('每年');
    return {
      main: nearest ? (nearest.inDays === 0 ? '今天' : '还有 ' + nearest.inDays + ' 天') : '已过 ' + Math.max(0, elapsed) + ' 天',
      detail: bits.join(' · '),
    };
  }

  function render() {
    if (!state) return;
    var now = new Date(state.now);
    byId('day').textContent = String(now.getDate());
    byId('month').textContent = (now.getMonth() + 1) + ' 月';
    byId('weekday').textContent = now.toLocaleDateString('zh-CN', { weekday: 'long' });
    byId('lunar').textContent = state.todayLunar ? '农历 ' + state.todayLunar : '';
    var todos = state.todos.filter(function (todo) { return !todo.done; }).sort(function (a, b) {
      var left = a.due || '9999-12-31';
      var right = b.due || '9999-12-31';
      if (left !== right) return left < right ? -1 : 1;
      return String(a.title || '').localeCompare(String(b.title || ''), 'zh-CN');
    });
    byId('open').textContent = todos.length > 0 ? String(todos.length) : '';
    byId('todos').innerHTML = todos.length === 0
      ? '<li class="empty">还没有待办</li>'
      : todos.map(function (todo) {
        var info = dueInfo(todo);
        // The exact date stays visible; the countdown is the glance answer on the right.
        return '<li data-due="' + esc(todo.due) + '"><label class="check"><input type="checkbox" data-id="' + esc(todo.id) + '"><span class="name">' + esc(todo.title)
          + (info.text ? '<small>' + esc(info.text) + '</small>' : '') + '</span></label>'
          + (info.when ? '<span class="due ' + info.tone + '">' + esc(info.when) + '</span>' : '') + '</li>';
      }).join('');
    var birthdays = state.birthdays.slice().sort(function (a, b) {
      return (a.next || '9999') < (b.next || '9999') ? -1 : 1;
    }).slice(0, 3);
    byId('birthdays').innerHTML = birthdays.length === 0
      ? '<li class="empty">还没有生日</li>'
      : birthdays.map(function (birthday) {
        var next = parseDate(birthday.next);
        var today = parseDate(state.today);
        var delta = next && today ? dayDelta(today, next) : null;
        var mode = (state.settings && state.settings.widgetBirthdayMode) || 'countdown';
        var when;
        if (mode === 'date') when = next ? (next.getMonth() + 1) + ' 月 ' + next.getDate() + ' 日' : '';
        else if (mode === 'elapsed') when = '已过 ' + (birthday.elapsedDays || 0) + ' 天';
        else if (mode === 'all') when = next ? (next.getMonth() + 1) + ' 月 ' + next.getDate() + ' 日 · 还有 ' + delta + ' 天' : '';
        else when = delta === 0 ? '今天' : delta === null ? '' : '还有 ' + delta + ' 天';
        var parts = [];
        if (birthday.next) parts.push(birthday.next.slice(5).replace('-', ' 月 ') + ' 日');
        if (birthday.nextLunar) parts.push('农历' + birthday.nextLunar);
        if (birthday.nextAge > 0) parts.push(birthday.nextAge + ' 岁');
        var detail = parts.join(' · ');
        var tip = (state.settings && state.settings.widgetTooltip === false) ? '' : [
          '公历 ' + (birthday.month || 0) + ' 月 ' + (birthday.day || 0) + ' 日',
          birthday.nextLunar ? '农历' + birthday.nextLunar : '',
          '还有 ' + (birthday.nextDays || 0) + ' 天',
          '已过 ' + (birthday.elapsedDays || 0) + ' 天',
        ].filter(function (line) { return line !== '' }).join('\\n');
        return '<li' + (tip === '' ? '' : ' title="' + esc(tip) + '"') + '><span class="birthday"><span class="name">' + esc(birthday.name) + '</span>'
          + (detail ? '<small>' + esc(detail) + '</small>' : '') + '</span>'
          + '<span class="due ' + (delta === 0 ? 'soon' : '') + '">' + esc(when) + '</span></li>';
      }).join('');
    var events = state.events || [];
    byId('events').innerHTML = events.length === 0
      ? '<li class="empty">还没有纪念日</li>'
      : events.slice(0, 4).map(function (event) {
        var info = eventInfo(event, parseDate(state.today));
        return '<li><span class="birthday"><span class="name">' + esc(event.title) + '</span>'
          + (info.detail ? '<small>' + esc(info.detail) + '</small>' : '') + '</span>'
          + '<span class="due">' + esc(info.main) + '</span></li>';
      }).join('');
    byId('updated').textContent = '更新于 ' + now.toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit' });
  }
  function showError(message) {
    var box = byId('error');
    box.textContent = message;
    box.hidden = message === '';
  }
  function load() {
    return fetch(API, { headers: { accept: 'application/json' } })
      .then(function (response) { return response.json(); })
      .then(function (data) {
        if (!data.ok) throw new Error('读取失败');
        state = data.state;
        showError('');
        render();
      })
      .catch(function () { showError('无法连接本地服务，请确认 DSH 正在运行。'); });
  }
  function change(action, payload) {
    return fetch(API, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify(Object.assign({ action: action }, payload || {})),
    }).then(function (response) { return response.json(); }).then(function (data) {
      if (!data.ok) throw new Error(data.error || '保存失败');
      state = data.state;
      showError('');
      render();
      return true;
    }).catch(function (error) {
      showError(error && error.message ? error.message : '保存失败');
      return false;
    });
  }
  byId('todos').addEventListener('change', function (event) {
    var id = event.target && event.target.getAttribute ? event.target.getAttribute('data-id') : null;
    if (id) change('toggleTodo', { id: id, done: true });
  });
  byId('add-form').addEventListener('submit', function (event) {
    event.preventDefault();
    var input = byId('add-input');
    var title = input.value.trim();
    if (!title) return;
    change('addTodo', { title: title }).then(function (ok) { if (ok) input.value = ''; });
  });
  byId('refresh').addEventListener('click', function () { load(); });
  document.addEventListener('visibilitychange', function () { if (!document.hidden) load(); });
  load();
  setInterval(function () { if (!document.hidden) load(); }, 30000);
})();
</script>
</body>
</html>`
}

/** Build the macOS menu-bar item and the always-on-top widget window. */
function createDesktop(ctx, store) {
  const caps = { electron: false, tray: false, overlay: false }
  const unavailable = { caps, refresh() {}, openOverlay() { return false }, setLaunchAtLogin() {}, dispose() {} }
  if (electron === undefined || electron.app === undefined || process.versions.electron === undefined) return unavailable
  caps.electron = true
  caps.overlay = typeof electron.BrowserWindow === 'function'
  let tray
  let overlay
  let disposed = false

  const origin = () => {
    try {
      return ctx.webServer.getOrigin()
    } catch {
      return undefined
    }
  }

  const openOverlay = () => {
    const base = origin()
    if (base === undefined || typeof electron.BrowserWindow !== 'function') return false
    if (overlay !== undefined && !overlay.isDestroyed()) {
      overlay.show()
      overlay.focus()
      return true
    }
    try {
      overlay = new electron.BrowserWindow({
        width: 400,
        height: 700,
        minWidth: 320,
        minHeight: 420,
        title: '待办与生日',
        alwaysOnTop: true,
        fullscreenable: false,
        webPreferences: { contextIsolation: true, nodeIntegration: false, sandbox: true },
      })
      overlay.setAlwaysOnTop(true, 'floating')
      overlay.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true })
      void overlay.loadURL(`${base}${WIDGET_ROUTE}`)
      overlay.on('closed', () => { overlay = undefined })
      return true
    } catch (error) {
      console.error(`[${PLUGIN_ID}] overlay window failed`, error)
      caps.overlayError = error instanceof Error ? error.message : String(error)
      return false
    }
  }

  const openWeb = () => {
    const base = origin()
    if (base !== undefined) void electron.shell.openExternal(`${base}${WIDGET_ROUTE}`)
  }

  const loginEnabled = () => {
    try {
      return electron.app.getLoginItemSettings().openAtLogin === true
    } catch {
      return store.state.settings.launchAtLogin === true
    }
  }

  const setLaunchAtLogin = enabled => {
    const next = enabled === true
    try {
      electron.app.setLoginItemSettings({ openAtLogin: next, openAsHidden: true })
    } catch (error) {
      console.error(`[${PLUGIN_ID}] login item change failed`, error)
    }
    if (store.state.settings.launchAtLogin !== next) {
      void store.mutate(state => { state.settings.launchAtLogin = next }).catch(() => {})
    }
  }

  const shorten = (text, max) => (text.length > max ? `${text.slice(0, max - 1)}…` : text)

  const buildMenu = () => {
    const now = new Date()
    const today = localDate(now)
    const open = store.state.todos.filter(todo => !todo.done)
    const dueToday = open.filter(todo => todo.due.slice(0, 10) === today)
    const items = [
      { label: `待办 ${open.length} 项 · 今天 ${dueToday.length} 项`, enabled: false },
      { type: 'separator' },
    ]
    const shown = [...dueToday, ...open.filter(todo => !dueToday.includes(todo))].slice(0, 5)
    if (shown.length === 0) items.push({ label: '没有未完成待办', enabled: false })
    for (const todo of shown) {
      const due = todo.due === '' ? '' : ` · ${todo.due.slice(5, 10).replace('-', '/')}`
      items.push({
        label: `○ ${shorten(todo.title, 34)}${due}`,
        click: () => { void applyAction(store, 'toggleTodo', { id: todo.id, done: true }).catch(() => {}) },
      })
    }
    const birthdays = store.state.birthdays
      .map(birthday => ({ birthday, next: birthdayNext(birthday, now) }))
      .filter(item => item.next !== undefined)
      .sort((left, right) => left.next - right.next)
      .slice(0, 3)
    if (birthdays.length > 0) {
      items.push({ type: 'separator' })
      for (const { birthday, next } of birthdays) {
        const days = dayGap(now, next)
        items.push({ label: `🎂 ${shorten(birthday.name, 20)} · ${days === 0 ? '今天' : `${days} 天后`}`, enabled: false })
      }
    }
    const events = store.state.events
      .map(event => ({ event, next: eventNext(event, now) }))
      .filter(item => item.next !== undefined)
      .sort((left, right) => left.next - right.next)
      .slice(0, 3)
    if (events.length > 0) {
      items.push({ type: 'separator' })
      for (const { event } of events) items.push({ label: `📅 ${shorten(event.title, 20)} · ${eventSummary(event, now)}`, enabled: false })
    }
    items.push({ type: 'separator' })
    items.push({ label: '置顶悬浮窗', click: () => { if (!openOverlay()) openWeb() } })
    items.push({ label: '在浏览器打开', click: openWeb })
    items.push({ label: '刷新', click: () => { refresh() } })
    items.push({ type: 'separator' })
    items.push({
      label: '登录时启动 DSH',
      type: 'checkbox',
      checked: loginEnabled(),
      click: item => { setLaunchAtLogin(item.checked) },
    })
    return electron.Menu.buildFromTemplate(items)
  }

  const refresh = () => {
    if (tray === undefined || disposed) return
    try {
      tray.setContextMenu(buildMenu())
    } catch (error) {
      console.error(`[${PLUGIN_ID}] menu refresh failed`, error)
    }
  }

  try {
    const iconPath = fileURLToPath(new URL('./assets/trayTemplate.png', import.meta.url))
    const image = electron.nativeImage.createFromPath(iconPath)
    if (!image.isEmpty()) image.setTemplateImage(true)
    tray = new electron.Tray(image)
    tray.setToolTip('待办与生日')
    tray.setContextMenu(buildMenu())
    caps.tray = true
  } catch (error) {
    console.error(`[${PLUGIN_ID}] menu bar item failed`, error)
    caps.trayError = error instanceof Error ? error.message : String(error)
    tray = undefined
  }

  if (store.state.settings.launchAtLogin === true) setLaunchAtLogin(true)

  return {
    caps,
    refresh,
    openOverlay,
    setLaunchAtLogin,
    dispose() {
      disposed = true
      try {
        if (tray !== undefined) tray.destroy()
      } catch {
        // The tray is already gone.
      }
      try {
        if (overlay !== undefined && !overlay.isDestroyed()) overlay.destroy()
      } catch {
        // The overlay is already gone.
      }
    },
  }
}

/** Serve the standalone widget page. */
function registerWidget(ctx) {
  const handler = (request, response) => {
    if (request.method !== 'GET' && request.method !== 'HEAD') {
      response.writeHead(405, { allow: 'GET, HEAD', 'content-type': 'text/plain; charset=utf-8' })
      response.end('method not allowed')
      return
    }
    const body = widgetHtml()
    response.writeHead(200, {
      'content-type': 'text/html; charset=utf-8',
      'cache-control': 'no-store',
      'content-length': Buffer.byteLength(body),
      'x-content-type-options': 'nosniff',
    })
    response.end(request.method === 'HEAD' ? undefined : body)
  }
  const dispose = ctx.webServer.register({ kind: 'exact', path: WIDGET_ROUTE, handler })
  ctx.effect(() => dispose, `${PLUGIN_ID}: widget page`)
}

/** Register the HTTP route the Settings panel talks to. */
function registerRoute(ctx, store) {
  const handler = async (request, response) => {
    try {
      if (request.method === 'OPTIONS') {
        sendJson(response, 204, {})
        return
      }
      if (request.method === 'GET') {
        await store.refresh()
        sendJson(response, 200, { ok: true, state: publicState(store) })
        return
      }
      if (request.method !== 'POST') {
        sendJson(response, 405, { ok: false, code: 'methodNotAllowed', error: 'method not allowed' })
        return
      }
      const body = await readBody(request)
      const action = typeof body.action === 'string' ? body.action : ''
      const { action: _ignored, ...payload } = body
      await applyAction(store, action, payload)
      sendJson(response, 200, { ok: true, state: publicState(store) })
    } catch (error) {
      const code = error instanceof RequestError ? error.code : 'internal'
      const message = error instanceof Error ? error.message : String(error)
      try {
        sendJson(response, 400, { ok: false, code, error: message })
      } catch {
        // The socket is already gone (for example after a rejected oversized body).
      }
    }
  }
  const dispose = ctx.webServer.register({ kind: 'exact', path: ROUTE, handler })
  ctx.effect(() => dispose, `${PLUGIN_ID}: http route`)
}

/** Text report shared by the list tool and the panel's "复制" affordances. */
function describeState(state, includeDone) {
  const lines = []
  const open = state.todos.filter(todo => !todo.done)
  const done = state.todos.filter(todo => todo.done)
  if (open.length === 0) {
    lines.push('待办：暂无未完成事项')
  } else {
    lines.push(`待办（${open.length} 项未完成）：`)
    for (const todo of open) {
      const repeatText = todo.repeat === 'weekly' ? ' · 每周' : todo.repeat === 'monthly' ? ' · 每月' : ''
      lines.push(`- [${todo.id}] ${todo.title}${todo.due === '' ? '（无截止时间）' : ` · 截止 ${todo.due}`}${repeatText}`)
    }
  }
  if (includeDone && done.length > 0) {
    lines.push(`已完成（${done.length} 项）：`)
    for (const todo of done) lines.push(`- [${todo.id}] ${todo.title}`)
  }
  if (state.birthdays.length === 0) {
    lines.push('生日：暂无记录')
  } else {
    lines.push(`生日（${state.birthdays.length} 条）：`)
    const now = new Date()
    for (const birthday of state.birthdays) {
      const year = birthday.year === 0 ? '' : `（${birthday.year} 年出生）`
      const next = birthdayNext(birthday, now)
      const nextText = next === undefined ? '' : `，下次 ${localDate(next)}${lunarLabel(next) === '' ? '' : `（农历${lunarLabel(next)}）`}`
      const leapText = birthday.leap === true ? '闰' : ''
      lines.push(`- [${birthday.id}] ${birthday.name} · ${birthday.calendar === 'lunar' ? `农历${leapText}` : '公历'} ${birthday.month} 月 ${birthday.day} 日${year}${nextText}`)
    }
  }
  if (state.events.length === 0) {
    lines.push('纪念日：暂无记录')
  } else {
    const now = new Date()
    lines.push(`纪念日（${state.events.length} 条）：`)
    for (const event of state.events) {
      lines.push(`- [${event.id}] ${event.title} · ${event.date}${event.repeat === 'yearly' ? '（每年）' : ''} · ${eventSummary(event, now)}`)
    }
  }
  return lines.join('\n')
}

/** Register the four agent tools that share the panel's operations. */
function registerTools(ctx, store) {
  const listTool = {
    name: 'reminders_list',
    description: 'Read the local to-do list, birthday calendar, and anniversary counters stored on this Mac. Use it when the user asks what tasks, reminders, birthdays, or anniversaries they have.',
    parameters: {
      type: 'object',
      properties: {
        includeDone: { type: 'boolean', description: 'Include completed to-dos (default false).' },
      },
      additionalProperties: false,
    },
    output: {
      schema: { type: 'object', additionalProperties: true, properties: { text: { type: 'string' } } },
      render: (_args, value) => [{ type: 'text', text: String(value.text ?? '') }],
    },
    isConcurrencySafe: () => true,
    execute(args) {
      if (args.includeDone !== undefined && typeof args.includeDone !== 'boolean') {
        throw new Error('includeDone must be a boolean')
      }
      const text = describeState(store.state, args.includeDone === true)
      return Promise.resolve({ text })
    },
    presentCall: () => ({ card: 'generic', title: 'Read local reminders', kind: 'read' }),
  }

  const addTool = {
    name: 'reminders_add',
    description: 'Add one local to-do or birthday. To-dos accept an optional local due value; birthdays need month and day. The entry is stored only on this Mac and reminder notifications are delivered by macOS.',
    parameters: {
      type: 'object',
      properties: {
        kind: { type: 'string', enum: ['todo', 'birthday', 'event'], description: 'todo: a task; birthday: a recurring birthday; event: an anniversary or a date to count from/to.' },
        title: { type: 'string', description: 'To-do text, or the birthday person\'s name.' },
        due: { type: 'string', description: 'To-do only: local `YYYY-MM-DD`, or `YYYY-MM-DDTHH:mm` for a specific time. Omit for no reminder.' },
        month: { type: 'integer', description: 'Birthday only: month 1-12.' },
        day: { type: 'integer', description: 'Birthday only: day of month.' },
        calendar: { type: 'string', enum: ['solar', 'lunar'], description: 'Birthday only: solar (Gregorian) or lunar (Chinese lunar calendar); defaults to solar.' },
        date: { type: 'string', description: 'Event only: local date `YYYY-MM-DD`. Past dates count up; future dates count down.' },
        repeat: { type: 'string', enum: ['none', 'yearly'], description: 'Event only: yearly also counts calendar anniversaries (1 周年, 2 周年 …); defaults to none.' },
        milestones: { type: 'array', items: { type: 'integer' }, description: 'Event only: day-count nodes to be reminded of, e.g. [30, 100, 520, 1000].' },
        year: { type: 'integer', description: 'Birthday only: birth year in that calendar, optional; used to show the age.' },
        repeat: { type: 'string', enum: ['none', 'weekly', 'monthly'], description: 'To-do only: weekly or monthly rolls the deadline forward each time it is completed.' },
        leap: { type: 'boolean', description: 'Birthday only: the date falls in a leap lunar month.' },
      },
      required: ['kind', 'title'],
      additionalProperties: false,
    },
    output: {
      schema: { type: 'object', additionalProperties: true, properties: { text: { type: 'string' } } },
      render: (_args, value) => [{ type: 'text', text: String(value.text ?? '') }],
    },
    async execute(args) {
      const title = typeof args.title === 'string' ? args.title.trim() : ''
      if (title === '') throw new Error('title is required')
      if (args.kind === 'todo') {
        const result = await applyAction(store, 'addTodo', { title, due: args.due, repeat: args.repeat })
        return {
          text: args.due ? `已添加待办「${title}」，截止 ${args.due}。` : `已添加待办「${title}」。`,
          id: result.id,
        }
      }
      if (args.kind === 'event') {
        const repeat = args.repeat === 'yearly' ? 'yearly' : 'none'
        const result = await applyAction(store, 'addEvent', { title, date: args.date, repeat, milestones: args.milestones })
        return { text: `已添加纪念日：${title} · ${args.date}${repeat === 'yearly' ? '（每年）' : ''}。`, id: result.id }
      }
      if (args.kind !== 'birthday') throw new Error('kind must be "todo", "birthday" or "event"')
      const calendar = args.calendar === 'lunar' ? 'lunar' : 'solar'
      const result = await applyAction(store, 'addBirthday', { name: title, month: args.month, day: args.day, year: args.year, calendar })
      return { text: `已添加生日：${title} · ${calendar === 'lunar' ? '农历' : '公历'} ${args.month} 月 ${args.day} 日。`, id: result.id }
    },
    presentCall: args => ({ card: 'generic', title: 'Add local reminder', kind: 'other', rawInput: args }),
  }

  const completeTool = {
    name: 'reminders_complete',
    description: 'Mark one local to-do as done, or reopen it. Use the id reported by reminders_list.',
    parameters: {
      type: 'object',
      properties: {
        id: { type: 'string', description: 'To-do id from reminders_list.' },
        done: { type: 'boolean', description: 'true marks it done; false reopens it. Defaults to true.' },
      },
      required: ['id'],
      additionalProperties: false,
    },
    output: {
      schema: { type: 'object', additionalProperties: true, properties: { text: { type: 'string' } } },
      render: (_args, value) => [{ type: 'text', text: String(value.text ?? '') }],
    },
    async execute(args) {
      const done = args.done === false ? false : true
      const todo = store.state.todos.find(item => item.id === args.id)
      if (todo === undefined) throw new Error(`no to-do with id ${String(args.id)}`)
      await applyAction(store, 'toggleTodo', { id: args.id, done })
      return { text: `${done ? '已完成' : '已重新打开'}待办「${todo.title}」。` }
    },
    presentCall: () => ({ card: 'generic', title: 'Complete local to-do', kind: 'other' }),
  }

  const removeTool = {
    name: 'reminders_remove',
    description: 'Delete one local to-do, birthday, or anniversary entry. Use the id reported by reminders_list.',
    parameters: {
      type: 'object',
      properties: {
        kind: { type: 'string', enum: ['todo', 'birthday', 'event'], description: 'Which list the id belongs to.' },
        id: { type: 'string', description: 'Entry id from reminders_list.' },
      },
      required: ['kind', 'id'],
      additionalProperties: false,
    },
    output: {
      schema: { type: 'object', additionalProperties: true, properties: { text: { type: 'string' } } },
      render: (_args, value) => [{ type: 'text', text: String(value.text ?? '') }],
    },
    async execute(args) {
      if (args.kind !== 'todo' && args.kind !== 'birthday' && args.kind !== 'event') throw new Error('kind must be "todo", "birthday" or "event"')
      const removeAction = args.kind === 'todo' ? 'removeTodo' : args.kind === 'birthday' ? 'removeBirthday' : 'removeEvent'
      await applyAction(store, removeAction, { id: args.id })
      const label = args.kind === 'todo' ? '待办' : args.kind === 'birthday' ? '生日' : '纪念日'
      return { text: `已删除${label}记录 ${String(args.id)}。` }
    },
    presentCall: () => ({ card: 'generic', title: 'Remove local reminder', kind: 'delete' }),
  }

  const updateTool = {
    name: 'reminders_update',
    description: 'Change an existing local to-do, birthday, or anniversary in place. Call reminders_list first to get the id. Any field left out keeps its current value.',
    parameters: {
      type: 'object',
      properties: {
        kind: { type: 'string', enum: ['todo', 'birthday', 'event'] },
        id: { type: 'string', description: 'Entry id from reminders_list.' },
        title: { type: 'string', description: 'New to-do text, birthday name, or anniversary title.' },
        due: { type: 'string', description: 'To-do only: `YYYY-MM-DD` or `YYYY-MM-DDTHH:mm` in local time; send an empty string to remove the deadline.' },
        month: { type: 'integer', description: 'Birthday only: month 1-12.' },
        day: { type: 'integer', description: 'Birthday only: day of month.' },
        calendar: { type: 'string', enum: ['solar', 'lunar'], description: 'Birthday only: solar or Chinese lunar.' },
        year: { type: 'integer', description: 'Birthday only: birth year, 0 clears it.' },
        date: { type: 'string', description: 'Event only: local date `YYYY-MM-DD`.' },
        repeat: { type: 'string', enum: ['none', 'yearly', 'weekly', 'monthly'], description: 'Event: yearly adds calendar anniversaries. To-do: weekly or monthly.' },
        milestones: { type: 'array', items: { type: 'integer' }, description: 'Event only: day-count nodes, e.g. [30, 100, 520]. Pass [] to clear.' },
        leap: { type: 'boolean', description: 'Birthday only: the date falls in a leap lunar month.' },
        snooze: { type: 'string', enum: ['hour', 'tomorrow', 'week'], description: 'To-do only: push the deadline out instead of editing it (1 hour, tomorrow, or next week).' },
      },
      required: ['kind', 'id'],
      additionalProperties: false,
    },
    output: {
      schema: { type: 'object', additionalProperties: true, properties: { text: { type: 'string' } } },
      render: (_args, value) => [{ type: 'text', text: String(value.text ?? '') }],
    },
    async execute(args) {
      const id = String(args.id ?? '')
      if (args.kind === 'todo') {
        const current = store.state.todos.find(item => item.id === id)
        if (current === undefined) throw new Error('todo not found')
        if (args.snooze === 'hour' || args.snooze === 'tomorrow' || args.snooze === 'week') {
          const result = await applyAction(store, 'snoozeTodo', { id, mode: args.snooze })
          const label = args.snooze === 'hour' ? '一小时后' : args.snooze === 'tomorrow' ? '明天' : '下周'
          return { text: `已把「${current.title}」延后到${label}（${result.due}）。` }
        }
        const title = typeof args.title === 'string' ? args.title : current.title
        await applyAction(store, 'updateTodo', {
          id,
          title,
          due: args.due === undefined ? current.due : args.due,
          repeat: args.repeat === undefined ? current.repeat : args.repeat,
        })
        return { text: `已更新待办「${title}」。` }
      }
      if (args.kind === 'birthday') {
        const current = store.state.birthdays.find(item => item.id === id)
        if (current === undefined) throw new Error('birthday not found')
        const name = typeof args.title === 'string' ? args.title : current.name
        await applyAction(store, 'updateBirthday', {
          id,
          name,
          calendar: args.calendar === undefined ? current.calendar : args.calendar,
          month: args.month === undefined ? current.month : args.month,
          day: args.day === undefined ? current.day : args.day,
          year: args.year === undefined ? current.year : args.year,
          leap: args.leap === undefined ? current.leap === true : args.leap,
        })
        return { text: `已更新生日「${name}」。` }
      }
      if (args.kind === 'event') {
        const current = store.state.events.find(item => item.id === id)
        if (current === undefined) throw new Error('event not found')
        const title = typeof args.title === 'string' ? args.title : current.title
        await applyAction(store, 'updateEvent', {
          id,
          title,
          date: args.date === undefined ? current.date : args.date,
          repeat: args.repeat === undefined ? current.repeat : args.repeat,
          milestones: args.milestones === undefined ? current.milestones : args.milestones,
        })
        return { text: `已更新纪念日「${title}」。` }
      }
      throw new Error('kind must be todo, birthday, or event')
    },
    presentCall: () => ({ card: 'generic', title: 'Update local reminder', kind: 'write' }),
  }

  for (const tool of [listTool, addTool, updateTool, completeTool, removeTool]) {
    ctx.effect(() => ctx.tools.register(tool), `${PLUGIN_ID}: tool ${tool.name}`)
  }
}

/**
 * Start the local store, the panel endpoint, the reminder timer, and the agent tools.
 * @param ctx - Host plugin context carrying the tool registry and web server.
 */
export async function apply(ctx) {
  const store = new Store(dataFile())
  await store.load()
  pluginCtx = ctx
  desktopRuntime = createDesktop(ctx, store)
  ctx.effect(() => () => { desktopRuntime.dispose() }, `${PLUGIN_ID}: menu bar and overlay`)
  registerRoute(ctx, store)
  registerWidget(ctx)
  registerTools(ctx, store)
  // One check at a time: an osascript call must never let the next tick race the fired keys.
  let running = false
  const check = async (label) => {
    if (running) return
    running = true
    try {
      await tick(store)
    } catch (error) {
      console.error(`[${PLUGIN_ID}] ${label}`, error)
    } finally {
      running = false
      desktopRuntime.refresh()
      scheduleMenuSnapshot(store)
    }
  }
  ctx.effect(() => ctx.interval(() => { void check('reminder tick failed') }, TICK_MS), `${PLUGIN_ID}: reminder timer`)
  void check('initial reminder check failed')
  scheduleMenuSnapshot(store)
}
