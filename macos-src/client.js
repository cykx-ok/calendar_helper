/**
 * Browser half of the local to-do and birthday reminder bundle.
 *
 * Registers one page in Settings -> To-dos & birthdays. The page reads and
 * writes the Host's local JSON file through the same-origin
 * `/todo-birthday-reminders/api` route and never touches the network.
 */
window.__ModuleLoader__.load({
  id: '@local/todo-birthday-reminders',
  factory(require) {
    const React = require('react')
    const h = React.createElement

    /** Same-origin endpoint owned by this bundle's Host half. */
    const API = '/todo-birthday-reminders/api'
    /** Standalone widget page served by this bundle's Host half. */
    const WIDGET_PATH = '/todo-birthday-reminders/widget'
    /** Locale namespace owned by this plugin. */
    const NS = 'plugin.todoBirthdayReminders'
    const DAY = 24 * 60 * 60 * 1000
    const REFRESH_MS = 20000

    const EN = {
      title: 'To-dos & birthdays',
      subtitle: 'Saved on this Mac in DSH\'s data folder. Solar and lunar birthdays; reminders arrive as macOS notifications while DSH is running.',
      tabTodos: 'To-dos',
      tabBirthdays: 'Birthdays',
      tabEvents: 'Anniversaries',
      tabSettings: 'Notifications',
      add: 'Add',
      todoPlaceholder: 'What needs doing?',
      dueDate: 'Due date',
      dueTime: 'Due time',
      emptyTodos: 'No open to-dos yet.',
      completed: 'Completed ({n})',
      clearDone: 'Clear completed',
      confirmClear: 'Delete every completed to-do?',
      remove: 'Remove',
      emptyBirthdays: 'No birthdays yet.',
      emptyEvents: 'No anniversaries yet.',
      birthdayName: 'Name',
      month: 'Month',
      dayPlaceholder: 'Day',
      yearPlaceholder: 'Year',
      addBirthday: 'Add birthday',
      eventTitle: 'Anniversary name',
      eventDate: 'Date',
      once: 'One-off',
      yearly: 'Every year',
      eventToday: 'Today',
      eventElapsed: 'Day {n} counted',
      eventSince: 'Day {n}',
      eventYears: '{n} years',
      eventNode: 'The date itself',
      eventCountOnly: 'Only count days',
      eventHint: 'One date, plus the nodes you want to be reminded of: day counts (第 100 天 …) and \'Every year\' for calendar anniversaries. Day nodes are picked in the floating panel.',
      calendar: 'Calendar',
      solar: 'Solar',
      lunar: 'Lunar',
      lunarDate: 'Lunar {label}',
      birthdayHint: 'Either calendar works. The birth year is optional and only used to show the age.',
      today: 'Today',
      tomorrow: 'Tomorrow',
      yesterday: 'Yesterday',
      overdue: 'Overdue {n} day(s)',
      overdueHours: 'Overdue {n} h',
      overdueMinutes: 'Overdue {n} min',
      daysLeft: 'In {n} day(s)',
      birthdayToday: 'Today 🎂',
      age: 'Turns {n}',
      lead: 'Remind me before a to-do is due',
      minutesBefore: '{n} min before',
      dailyAt: 'Default reminder time for all-day items',
      birthdayLead: 'Remind me before a birthday',
      daysBefore: '{n} day(s) before',
      notifyEnabled: 'Send macOS notifications',
      sendTest: 'Send test notification',
      testSent: 'Test notification sent. If nothing appears, allow notifications for "Script Editor" in System Settings → Notifications.',
      savedNotice: 'Saved',
      dataPath: 'Data file',
      menuBarTitle: 'Menu bar app',
      menuBarHint: 'A tiny native app keeps an icon in the menu bar and can open the floating window. It reads the same local data; reminders still need DSH running.',
      installMenuBar: 'Install / update',
      launchMenuBar: 'Launch',
      menuBarInstalledNotice: 'Menu bar app installed and launched.',
      widgetTitle: 'Desktop widget',
      widgetHint: '打开一个独立小页面；想要置顶悬浮窗，用下面的菜单栏应用。',
      widgetBirthdayMode: '生日右侧显示',
      widgetBirthdayHint: '悬浮窗里每条生日右侧显示什么。',
      widgetModeCountdown: '还有多少天',
      widgetModeElapsed: '已经过了多少天',
      widgetModeDate: '哪一天',
      widgetModeAll: '日期 + 两个天数',
      widgetTooltip: '悬停显示细节',
      openWidget: 'Open widget',
      openInBrowser: 'Open in browser',
      launchAtLogin: 'Launch DSH at login',
      launchHint: 'Keeps the menu bar icon available after you log in.',
      trayHint: 'No menu bar icon in this environment; the floating window and browser page still work.',
      needsRunning: 'Notifications come from the DSH background process, so DSH must stay running. Reminders missed while it was closed are delivered once when it starts again, within 24 hours.',
      loadFailed: 'Could not reach the local reminder service.',
      fileHint: 'The page was opened from a file:// URL, so it cannot call the local service. Use the DSH app window instead.',
      retry: 'Retry',
      loading: 'Loading…',
      recovered: 'The data file could not be read. A fresh one was started and the previous file was kept beside it.',
      errEmptyTitle: 'Enter some text first.',
      errInvalidDue: 'Pick a due date before setting a time.',
      errInvalidDate: 'Pick a date first.',
      errNotFound: 'That entry no longer exists.',
      errEmptyName: 'Enter a name for the birthday.',
      errInvalidMonth: 'Pick a valid month.',
      errInvalidDay: 'Pick a valid day.',
      errInvalidYear: 'The year must be between 1900 and 2100.',
      errNotifyFailed: 'macOS refused the notification. Allow notifications for "Script Editor" in System Settings → Notifications.',
      errRequest: 'The change could not be saved.',
    }

    const ZH = {
      title: '待办与生日提醒',
      subtitle: '数据保存在这台 Mac 的 DSH 数据目录里；支持公历和农历生日，到点弹出 macOS 系统通知。',
      tabTodos: '待办',
      tabBirthdays: '生日',
      tabEvents: '纪念日',
      tabSettings: '通知设置',
      add: '添加',
      todoPlaceholder: '要做什么？',
      dueDate: '截止日期',
      dueTime: '时间',
      emptyTodos: '还没有未完成的待办。',
      completed: '已完成（{n}）',
      clearDone: '清除已完成',
      confirmClear: '确定删除所有已完成的待办吗？',
      remove: '删除',
      emptyBirthdays: '还没有生日记录。',
      emptyEvents: '还没有纪念日。',
      birthdayName: '名字',
      month: '月',
      dayPlaceholder: '日',
      yearPlaceholder: '年',
      addBirthday: '添加生日',
      eventTitle: '纪念日名称',
      eventDate: '日期',
      once: '单次',
      yearly: '每年',
      eventToday: '就是今天',
      eventElapsed: '已过 {n} 天',
      eventSince: '第 {n} 天',
      eventYears: '{n} 周年',
      eventNode: '纪念日本身',
      eventCountOnly: '只数天数',
      eventHint: '一个日期就够了，其余是提醒节点：按天数（第 100 天 …）和「每年」的周年。天数节点在悬浮窗里勾选。',
      calendar: '日历',
      solar: '公历',
      lunar: '农历',
      lunarDate: '农历{label}',
      birthdayHint: '公历或农历都可以；年份可选，只用于显示年龄。',
      today: '今天',
      tomorrow: '明天',
      yesterday: '昨天',
      overdue: '已逾期 {n} 天',
      overdueHours: '已逾期 {n} 小时',
      overdueMinutes: '已逾期 {n} 分钟',
      daysLeft: '还有 {n} 天',
      birthdayToday: '就是今天 🎂',
      age: '{n} 岁',
      lead: '待办到期前提醒',
      minutesBefore: '提前 {n} 分钟',
      dailyAt: '全天事项的提醒时间',
      birthdayLead: '生日提前提醒',
      daysBefore: '提前 {n} 天',
      notifyEnabled: '开启 macOS 通知',
      sendTest: '发送测试通知',
      testSent: '测试通知已发送。如果没弹出，请在「系统设置 → 通知」里允许「脚本编辑器」发送通知。',
      savedNotice: '已保存',
      dataPath: '数据文件',
      menuBarTitle: '菜单栏应用',
      menuBarHint: '独立小应用，常驻菜单栏，可打开置顶悬浮窗；读同一份本地数据，提醒仍需 DSH 运行。',
      installMenuBar: '安装 / 更新',
      launchMenuBar: '启动',
      menuBarInstalledNotice: '菜单栏应用已安装并启动。',
      widgetTitle: '桌面组件',
      widgetHint: '打开一个独立小页面；想要置顶悬浮窗，用下面的菜单栏应用。',
      widgetBirthdayMode: '生日右侧显示',
      widgetBirthdayHint: '悬浮窗里每条生日右侧显示什么。',
      widgetModeCountdown: '还有多少天',
      widgetModeElapsed: '已经过了多少天',
      widgetModeDate: '哪一天',
      widgetModeAll: '日期 + 两个天数',
      widgetTooltip: '悬停显示细节',
      openWidget: '打开桌面组件',
      openInBrowser: '在浏览器打开',
      launchAtLogin: '登录时自动启动 DSH',
      launchHint: '让 DSH 随登录常驻，菜单栏图标才会一直在。',
      trayHint: '当前环境没有菜单栏图标；置顶悬浮窗和浏览器页面仍然可用。',
      needsRunning: '通知由 DSH 后台进程发送，所以 DSH 需要保持运行；关闭期间错过的提醒会在下次启动后 24 小时内补发一次。',
      loadFailed: '无法连接本地提醒服务。',
      fileHint: '页面是通过 file:// 打开的，无法调用本地服务。请改用 DSH 应用窗口里的网页界面。',
      retry: '重试',
      loading: '加载中…',
      recovered: '数据文件无法读取，已重新建立空文件，原文件保留在同一目录。',
      errEmptyTitle: '请先填写内容。',
      errInvalidDue: '请先选择截止日期再填写时间。',
      errInvalidDate: '请先选择日期。',
      errNotFound: '这条记录已经不存在了。',
      errEmptyName: '请填写生日对应的名字。',
      errInvalidMonth: '月份无效。',
      errInvalidDay: '日期无效。',
      errInvalidYear: '年份需要在 1900 到 2100 之间。',
      errNotifyFailed: 'macOS 拒绝了通知，请在「系统设置 → 通知」里允许「脚本编辑器」。',
      errRequest: '保存失败，请重试。',
    }

    /** Chinese lunar month names used by the birthday month picker. */
    const LUNAR_MONTHS = ['正月', '二月', '三月', '四月', '五月', '六月', '七月', '八月', '九月', '十月', '十一月', '腊月']

    const STYLE = `
.lrm-panel { display: flex; flex-direction: column; gap: 14px; width: 100%; max-width: 760px; padding: 4px 0 36px; color: var(--dsw-alias-label-primary); font-size: 13px; }
.lrm-head { display: flex; flex-direction: column; gap: 4px; }
.lrm-title { margin: 0; font-size: 16px; font-weight: 600; line-height: 1.4; }
.lrm-sub { margin: 0; color: var(--dsw-alias-label-secondary); font-size: 12px; line-height: 1.6; }
.lrm-tabs { display: inline-flex; align-self: flex-start; gap: 2px; padding: 3px; border: 1px solid var(--dsw-alias-border-l2); border-radius: 999px; background: var(--dsw-alias-bg-layer-2); }
.lrm-tab { appearance: none; border: 0; border-radius: 999px; padding: 5px 13px; background: transparent; color: var(--dsw-alias-label-secondary); font: inherit; font-size: 12px; cursor: pointer; }
.lrm-tab:hover { color: var(--dsw-alias-label-primary); }
.lrm-tab[aria-pressed='true'] { background: var(--dsw-alias-label-primary); color: var(--dsw-alias-bg-base); font-weight: 500; }
.lrm-card { display: flex; flex-direction: column; gap: 2px; padding: 4px 14px; border: 1px solid var(--dsw-alias-border-l2); border-radius: 12px; background: var(--dsw-alias-bg-layer-1); }
.lrm-add { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; padding: 10px 0; }
.lrm-input { box-sizing: border-box; min-width: 0; height: 30px; padding: 0 10px; border: 1px solid var(--dsw-alias-border-l2); border-radius: 8px; background: var(--dsw-alias-bg-base); color: var(--dsw-alias-label-primary); font: inherit; font-size: 13px; outline: none; }
.lrm-input::placeholder { color: var(--dsw-alias-label-secondary); }
.lrm-input[type='number'] { width: 62px; }
.lrm-input[type='date'] { width: 136px; }
.lrm-input[type='time'] { width: 96px; }
.lrm-grow { flex: 1 1 180px; }
.lrm-btn { appearance: none; height: 30px; padding: 0 14px; border: 1px solid transparent; border-radius: 8px; background: var(--dsw-alias-label-primary); color: var(--dsw-alias-bg-base); font: inherit; font-size: 12px; cursor: pointer; white-space: nowrap; }
.lrm-btn:hover { opacity: 0.88; }
.lrm-btn:disabled { opacity: 0.45; cursor: default; }
.lrm-btn-ghost { border-color: var(--dsw-alias-border-l2); background: transparent; color: var(--dsw-alias-label-primary); }
.lrm-btn-ghost:hover { background: var(--dsw-alias-border-l1); opacity: 1; }
.lrm-list { display: flex; flex-direction: column; }
.lrm-row { display: flex; align-items: center; gap: 10px; min-height: 38px; padding: 6px 0; border-bottom: 1px solid var(--dsw-alias-border-l1); }
.lrm-list > .lrm-row:last-child { border-bottom: 0; }
.lrm-check { width: 15px; height: 15px; margin: 0; accent-color: var(--dsw-alias-label-primary); cursor: pointer; flex: none; }
.lrm-body { display: flex; flex-direction: column; gap: 2px; min-width: 0; flex: 1; }
.lrm-name { font-size: 13px; line-height: 1.45; overflow-wrap: anywhere; }
.lrm-row[data-done='true'] .lrm-name { color: var(--dsw-alias-label-secondary); text-decoration: line-through; }
.lrm-meta { color: var(--dsw-alias-label-secondary); font-size: 11px; line-height: 1.5; }
.lrm-meta[data-tone='late'] { color: var(--dsw-alias-state-error-primary); }
.lrm-meta[data-tone='soon'] { color: var(--dsw-alias-state-warn-primary); }
.lrm-icon { appearance: none; width: 24px; height: 24px; display: inline-flex; align-items: center; justify-content: center; flex: none; border: 0; border-radius: 6px; background: transparent; color: var(--dsw-alias-label-secondary); font: inherit; font-size: 14px; line-height: 1; cursor: pointer; }
.lrm-icon:hover { background: var(--dsw-alias-border-l1); color: var(--dsw-alias-state-error-primary); }
.lrm-empty { padding: 16px 0; color: var(--dsw-alias-label-secondary); font-size: 12px; }
.lrm-group { display: flex; align-items: center; justify-content: space-between; gap: 8px; padding: 12px 0 2px; }
.lrm-group-title { color: var(--dsw-alias-label-secondary); font-size: 11px; letter-spacing: 0.02em; }
.lrm-errorbox { display: flex; align-items: center; gap: 10px; padding: 8px 12px; border: 1px solid var(--dsw-alias-state-error-primary); border-radius: 10px; color: var(--dsw-alias-state-error-primary); font-size: 12px; }
.lrm-errorbox span { flex: 1; overflow-wrap: anywhere; }
.lrm-notice { align-self: flex-start; padding: 5px 10px; border-radius: 8px; background: var(--dsw-alias-border-l1); color: var(--dsw-alias-label-secondary); font-size: 12px; }
.lrm-notice[data-tone='warn'] { color: var(--dsw-alias-state-warn-primary); }
.lrm-field { display: flex; align-items: center; justify-content: space-between; gap: 16px; padding: 11px 0; border-bottom: 1px solid var(--dsw-alias-border-l1); }
.lrm-field:last-of-type { border-bottom: 0; }
.lrm-field-label { display: flex; flex-direction: column; gap: 2px; min-width: 0; }
.lrm-field-hint { color: var(--dsw-alias-label-secondary); font-size: 11px; line-height: 1.5; overflow-wrap: anywhere; }
.lrm-field-control { display: flex; align-items: center; gap: 8px; flex: none; }
.lrm-select { height: 30px; padding: 0 8px; border: 1px solid var(--dsw-alias-border-l2); border-radius: 8px; background: var(--dsw-alias-bg-base); color: var(--dsw-alias-label-primary); font: inherit; font-size: 12px; }
.lrm-switch { width: 17px; height: 17px; margin: 0; accent-color: var(--dsw-alias-label-primary); cursor: pointer; }
.lrm-note { margin: 0; color: var(--dsw-alias-label-secondary); font-size: 11px; line-height: 1.6; }
.lrm-input:focus-visible, .lrm-btn:focus-visible, .lrm-select:focus-visible, .lrm-icon:focus-visible, .lrm-tab:focus-visible, .lrm-check:focus-visible, .lrm-switch:focus-visible { outline: 2px solid var(--dsw-alias-brand-primary); outline-offset: 1px; }
`

    /** Locale tag the visible copy should follow. */
    function activeLanguage(locale) {
      if (locale !== undefined) {
        try {
          return String(locale.getSnapshot().active || 'en')
        } catch {
          return 'en'
        }
      }
      return typeof navigator === 'object' && typeof navigator.language === 'string' ? navigator.language : 'en'
    }

    /** True when the language reads best with Chinese month/day wording. */
    function isChinese(lang) {
      return String(lang).toLowerCase().startsWith('zh')
    }

    /** Format one local date as a compact label. */
    function formatDate(date, lang) {
      if (isChinese(lang)) return `${date.getMonth() + 1} 月 ${date.getDate()} 日`
      return date.toLocaleDateString('en-US', { month: 'short', day: 'numeric' })
    }

    /** Format one local time as a compact label. */
    function formatTime(date, lang) {
      const minutes = String(date.getMinutes()).padStart(2, '0')
      if (isChinese(lang)) return `${String(date.getHours()).padStart(2, '0')}:${minutes}`
      const hour = date.getHours() % 12 === 0 ? 12 : date.getHours() % 12
      return `${hour}:${minutes} ${date.getHours() < 12 ? 'AM' : 'PM'}`
    }

    /** Midnight of one local day. */
    function startOfDay(date) {
      return new Date(date.getFullYear(), date.getMonth(), date.getDate())
    }

    /** Parse a stored `YYYY-MM-DD` or `YYYY-MM-DDTHH:mm` value as local time. */
    function parseDue(due) {
      const match = /^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2}))?$/.exec(String(due ?? ''))
      if (match === null) return undefined
      const allDay = match[4] === undefined
      return {
        allDay,
        date: new Date(Number(match[1]), Number(match[2]) - 1, Number(match[3]), allDay ? 0 : Number(match[4]), allDay ? 0 : Number(match[5])),
      }
    }

    /** Days between two local midnights. */
    function dayDelta(from, to) {
      return Math.round((startOfDay(to).getTime() - startOfDay(from).getTime()) / DAY)
    }

    /** Parse one stored date-only value as local midnight. */
    function parseDateOnly(text) {
      const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(text ?? ''))
      return match === null ? undefined : new Date(Number(match[1]), Number(match[2]) - 1, Number(match[3]))
    }

    /** Build the client-side view; the panel is Chinese only. */
    function apply(ctx) {
      /** Translate one key with optional `{name}` interpolation. */
      function makeT() {
        return (key, vars) => {
          let text = ZH[key] ?? EN[key] ?? key
          for (const [name, value] of Object.entries(vars ?? {})) text = text.replace(`{${name}}`, String(value))
          return text
        }
      }

      function Panel() {
        const t = React.useMemo(() => makeT(), [])
        const lang = 'zh'
        const [state, setState] = React.useState(null)
        const [loadError, setLoadError] = React.useState('')
        const [actionError, setActionError] = React.useState('')
        const [notice, setNotice] = React.useState('')
        const [tab, setTab] = React.useState('todos')
        const [busy, setBusy] = React.useState(false)
        const busyRef = React.useRef(false)
        const refreshSeq = React.useRef(0)
        const [todoTitle, setTodoTitle] = React.useState('')
        const [todoDate, setTodoDate] = React.useState('')
        const [todoTime, setTodoTime] = React.useState('')
        const [birthdayName, setBirthdayName] = React.useState('')
        const [birthdayMonth, setBirthdayMonth] = React.useState(1)
        const [birthdayDay, setBirthdayDay] = React.useState(1)
        const [birthdayYear, setBirthdayYear] = React.useState('')
        const [birthdayCalendar, setBirthdayCalendar] = React.useState('solar')
        const [eventTitle, setEventTitle] = React.useState('')
        const [eventDate, setEventDate] = React.useState('')
        const [eventRepeat, setEventRepeat] = React.useState('none')

        /** Map one Host error code onto localized copy. */
        const errorText = (code) => {
          if (typeof code !== 'string' || code === '') return t('errRequest')
          const key = `err${code.charAt(0).toUpperCase()}${code.slice(1)}`
          const text = t(key)
          return text === key ? t('errRequest') : text
        }

        /** Re-read the Host state; stale responses lose to newer mutations. */
        const refresh = React.useCallback(async () => {
          if (busyRef.current) return
          const seq = ++refreshSeq.current
          try {
            const response = await fetch(API, { headers: { accept: 'application/json' } })
            const data = await response.json()
            if (seq !== refreshSeq.current) return
            if (data.ok !== true) throw new Error('state request failed')
            setState(data.state)
            setLoadError('')
          } catch {
            if (seq !== refreshSeq.current) return
            setLoadError(typeof window === 'object' && window.location.protocol === 'file:' ? t('fileHint') : t('loadFailed'))
          }
        }, [t])

        React.useEffect(() => {
          void refresh()
          const timer = setInterval(() => { void refresh() }, REFRESH_MS)
          const onVisible = () => { if (document.visibilityState === 'visible') void refresh() }
          document.addEventListener('visibilitychange', onVisible)
          return () => {
            clearInterval(timer)
            document.removeEventListener('visibilitychange', onVisible)
          }
        }, [refresh])

        React.useEffect(() => {
          if (notice === '') return undefined
          const timer = setTimeout(() => setNotice(''), 3200)
          return () => clearTimeout(timer)
        }, [notice])

        /** Send one mutation and adopt the returned state. */
        const send = async (action, payload = {}) => {
          busyRef.current = true
          setBusy(true)
          setActionError('')
          try {
            const response = await fetch(API, {
              method: 'POST',
              headers: { 'content-type': 'application/json' },
              body: JSON.stringify({ action, ...payload }),
            })
            const data = await response.json()
            if (data.ok !== true) {
              setActionError(errorText(data.code))
              return false
            }
            refreshSeq.current += 1
            setState(data.state)
            setLoadError('')
            return true
          } catch {
            setActionError(t('errRequest'))
            return false
          } finally {
            busyRef.current = false
            setBusy(false)
          }
        }

        const now = state === null ? new Date() : new Date(state.now)
        const today = parseDateOnly(state === null ? '' : state.today)
        const loaded = state !== null
        const frozen = !loaded || busy
        const shownError = loadError !== '' ? loadError : actionError

        /** One segmented tab button. */
        const tabButton = (id, label) => h('button', {
          type: 'button',
          className: 'lrm-tab',
          'aria-pressed': tab === id ? 'true' : 'false',
          onClick: () => setTab(id),
        }, label)

        /** Due metadata plus its tone. */
        /** Absolute date first, then how far away it is: 12 月 22 日 · 还有 18 天. */
        const todoMeta = todo => {
          const due = parseDue(todo.due)
          if (due === undefined) return null
          const delta = dayDelta(now, due.date)
          const date = due.date.getFullYear() === now.getFullYear()
            ? formatDate(due.date, lang)
            : (isChinese(lang) ? `${due.date.getFullYear()} 年 ${formatDate(due.date, lang)}` : `${due.date.getFullYear()} ${formatDate(due.date, lang)}`)
          const absolute = `${date}${due.allDay ? '' : ` ${formatTime(due.date, lang)}`}`
          let relative = ''
          let tone = ''
          if (todo.done) {
            relative = delta < 0 ? t('overdue', { n: -delta }) : ''
          } else if (delta < 0) {
            relative = t('overdue', { n: -delta })
            tone = 'late'
          } else if (!due.allDay && due.date.getTime() < now.getTime()) {
            const lateMs = now.getTime() - due.date.getTime()
            relative = lateMs >= 60 * 60 * 1000
              ? t('overdueHours', { n: Math.round(lateMs / (60 * 60 * 1000)) })
              : t('overdueMinutes', { n: Math.max(1, Math.round(lateMs / 60000)) })
            tone = 'late'
          } else if (delta === 0) {
            relative = t('today')
            tone = 'soon'
          } else if (delta === 1) {
            relative = t('tomorrow')
          } else if (delta <= 60) {
            relative = t('daysLeft', { n: delta })
          }
          return { label: relative === '' ? absolute : `${absolute} · ${relative}`, tone }
        }

        /** Every node ahead for one anniversary, nearest first: day counts and the yearly mark. */
        const eventMarks = event => {
          const base = parseDateOnly(event.date)
          if (base === undefined || today === undefined) return []
          const byDay = {}
          const order = []
          const add = (date, label, wins) => {
            const gap = dayDelta(today, date)
            if (gap < 0) return
            const key = `${date.getFullYear()}-${date.getMonth()}-${date.getDate()}`
            if (byDay[key] !== undefined && !wins) return
            if (byDay[key] === undefined) order.push(key)
            byDay[key] = { label, gap }
          }
          add(base, t('eventNode'), false)
          for (const days of Array.isArray(event.milestones) ? event.milestones : []) {
            if (!(days > 0)) continue
            add(new Date(base.getFullYear(), base.getMonth(), base.getDate() + days), t('eventSince', { n: days }), false)
          }
          if (event.repeat === 'yearly') {
            for (let step = 0; step < 3; step += 1) {
              const year = today.getFullYear() + step
              const occurrence = new Date(year, base.getMonth(), Math.min(base.getDate(), new Date(year, base.getMonth() + 1, 0).getDate()))
              if (occurrence.getTime() < base.getTime()) continue
              if (dayDelta(today, occurrence) < 0) continue
              const age = occurrence.getFullYear() - base.getFullYear()
              add(occurrence, age > 0 ? t('eventYears', { n: age }) : t('eventNode'), true)
              break
            }
          }
          return order.map(key => byDay[key]).sort((left, right) => left.gap - right.gap)
        }

        /** Anniversary counter: elapsed days on the left, the nearest node's countdown on the right. */
        const eventInfo = event => {
          const base = parseDateOnly(event.date)
          if (base === undefined || today === undefined) return { label: '', sub: '', tone: '' }
          const elapsed = dayDelta(base, today)
          const marks = eventMarks(event)
          const nearest = marks.length > 0 ? marks[0] : undefined
          if (nearest === undefined) {
            // Nothing ahead: the elapsed counter is the whole story.
            return { label: t('eventElapsed', { n: Math.max(0, elapsed) }), sub: '', tone: '' }
          }
          const sub = []
          if (elapsed >= 0) sub.push(t('eventElapsed', { n: elapsed }))
          if (nearest.label !== t('eventNode')) sub.push(nearest.label)
          if (event.repeat === 'yearly') sub.push(t('yearly'))
          return {
            label: nearest.gap === 0 ? t('eventToday') : t('daysLeft', { n: nearest.gap }),
            sub: sub.filter(part => part !== '').join(' · '),
            tone: nearest.gap === 0 ? 'soon' : '',
          }
        }

        const todosView = () => {
          const todos = state === null ? [] : state.todos
          const open = todos.filter(todo => !todo.done).sort((a, b) => {
            const left = a.due || ''
            const right = b.due || ''
            if (left === '' && right !== '') return 1
            if (left !== '' && right === '') return -1
            if (left !== right) return left.localeCompare(right)
            return String(a.title || '').localeCompare(String(b.title || ''), lang)
          })
          const done = todos.filter(todo => todo.done)
          return h(React.Fragment, null,
            h('div', { className: 'lrm-card' },
              h('form', {
                className: 'lrm-add',
                onSubmit: async event => {
                  event.preventDefault()
                  const title = todoTitle.trim()
                  if (title === '') { setActionError(t('errEmptyTitle')); return }
                  if (todoTime !== '' && todoDate === '') { setActionError(t('errInvalidDue')); return }
                  const due = todoDate === '' ? '' : (todoTime === '' ? todoDate : `${todoDate}T${todoTime}`)
                  if (await send('addTodo', { title, due })) {
                    setTodoTitle('')
                    setTodoDate('')
                    setTodoTime('')
                  }
                },
              },
                h('input', {
                  className: 'lrm-input lrm-grow',
                  placeholder: t('todoPlaceholder'),
                  value: todoTitle,
                  maxLength: 200,
                  onChange: event => setTodoTitle(event.target.value),
                  'aria-label': t('todoPlaceholder'),
                }),
                h('input', {
                  className: 'lrm-input',
                  type: 'date',
                  value: todoDate,
                  title: t('dueDate'),
                  'aria-label': t('dueDate'),
                  onChange: event => setTodoDate(event.target.value),
                }),
                h('input', {
                  className: 'lrm-input',
                  type: 'time',
                  value: todoTime,
                  title: t('dueTime'),
                  'aria-label': t('dueTime'),
                  onChange: event => setTodoTime(event.target.value),
                }),
                h('button', { className: 'lrm-btn', type: 'submit', disabled: busy }, t('add')),
              ),
              h('div', { className: 'lrm-list' },
                open.length === 0 ? h('div', { className: 'lrm-empty' }, t('emptyTodos')) : null,
                ...open.map(todo => {
                  const meta = todoMeta(todo)
                  return h('div', { className: 'lrm-row', key: todo.id, 'data-done': 'false', 'data-due': todo.due || '' },
                    h('input', {
                      className: 'lrm-check',
                      type: 'checkbox',
                      checked: false,
                      'aria-label': todo.title,
                      onChange: () => { void send('toggleTodo', { id: todo.id, done: true }) },
                    }),
                    h('div', { className: 'lrm-body' },
                      h('span', { className: 'lrm-name' }, todo.title),
                      meta === null ? null : h('span', { className: 'lrm-meta', 'data-tone': meta.tone }, meta.label),
                    ),
                    h('button', {
                      type: 'button',
                      className: 'lrm-icon',
                      title: t('remove'),
                      'aria-label': t('remove'),
                      onClick: () => { void send('removeTodo', { id: todo.id }) },
                    }, '✕'),
                  )
                }),
              ),
              done.length === 0 ? null : h('div', { className: 'lrm-group' },
                h('span', { className: 'lrm-group-title' }, t('completed', { n: done.length })),
                h('button', {
                  type: 'button',
                  className: 'lrm-btn lrm-btn-ghost',
                  disabled: busy,
                  onClick: () => {
                    if (typeof window === 'object' && window.confirm(t('confirmClear'))) void send('clearDone')
                  },
                }, t('clearDone')),
              ),
              done.length === 0 ? null : h('div', { className: 'lrm-list' },
                ...done.map(todo => {
                  const meta = todoMeta(todo)
                  return h('div', { className: 'lrm-row', key: todo.id, 'data-done': 'true', 'data-due': todo.due || '' },
                    h('input', {
                      className: 'lrm-check',
                      type: 'checkbox',
                      checked: true,
                      'aria-label': todo.title,
                      onChange: () => { void send('toggleTodo', { id: todo.id, done: false }) },
                    }),
                    h('div', { className: 'lrm-body' },
                      h('span', { className: 'lrm-name' }, todo.title),
                      meta === null ? null : h('span', { className: 'lrm-meta' }, meta.label),
                    ),
                    h('button', {
                      type: 'button',
                      className: 'lrm-icon',
                      title: t('remove'),
                      'aria-label': t('remove'),
                      onClick: () => { void send('removeTodo', { id: todo.id }) },
                    }, '✕'),
                  )
                }),
              ),
            ),
          )
        }

        const birthdaysView = () => {
          const birthdays = state === null ? [] : [...state.birthdays].sort((a, b) => {
            const left = a.next === '' || a.next === undefined ? '9999-12-31' : a.next
            const right = b.next === '' || b.next === undefined ? '9999-12-31' : b.next
            return left.localeCompare(right)
          })
          const lunar = birthdayCalendar === 'lunar'
          const monthOptions = []
          for (let month = 1; month <= 12; month += 1) {
            const label = lunar
              ? LUNAR_MONTHS[month - 1]
              : (isChinese(lang) ? `${month} 月` : new Date(2024, month - 1, 1).toLocaleDateString('en-US', { month: 'short' }))
            monthOptions.push(h('option', { key: month, value: month }, label))
          }
          const maxDay = lunar ? 30 : 31
          return h('div', { className: 'lrm-card' },
            h('form', {
              className: 'lrm-add',
              onSubmit: async event => {
                event.preventDefault()
                const name = birthdayName.trim()
                if (name === '') { setActionError(t('errEmptyName')); return }
                const payload = {
                  name,
                  month: birthdayMonth,
                  day: Math.min(maxDay, birthdayDay),
                  year: birthdayYear,
                  calendar: birthdayCalendar,
                }
                if (await send('addBirthday', payload)) {
                  setBirthdayName('')
                  setBirthdayYear('')
                }
              },
            },
              h('select', {
                className: 'lrm-select',
                value: birthdayCalendar,
                'aria-label': t('calendar'),
                onChange: event => {
                  const value = event.target.value
                  setBirthdayCalendar(value)
                  if (value === 'lunar') setBirthdayDay(current => Math.min(30, current))
                },
              },
                h('option', { value: 'solar' }, t('solar')),
                h('option', { value: 'lunar' }, t('lunar')),
              ),
              h('input', {
                className: 'lrm-input lrm-grow',
                placeholder: t('birthdayName'),
                value: birthdayName,
                maxLength: 80,
                onChange: event => setBirthdayName(event.target.value),
                'aria-label': t('birthdayName'),
              }),
              h('select', {
                className: 'lrm-select',
                value: birthdayMonth,
                'aria-label': t('month'),
                title: t('birthdayHint'),
                onChange: event => setBirthdayMonth(Number(event.target.value)),
              }, ...monthOptions),
              h('input', {
                className: 'lrm-input',
                type: 'number',
                min: 1,
                max: maxDay,
                value: birthdayDay,
                placeholder: t('dayPlaceholder'),
                'aria-label': t('dayPlaceholder'),
                onChange: event => setBirthdayDay(Math.min(maxDay, Math.max(1, Number(event.target.value) || 1))),
              }),
              h('input', {
                className: 'lrm-input',
                type: 'number',
                placeholder: t('yearPlaceholder'),
                value: birthdayYear,
                min: 1900,
                max: 2100,
                'aria-label': t('yearPlaceholder'),
                onChange: event => setBirthdayYear(event.target.value),
              }),
              h('button', { className: 'lrm-btn', type: 'submit', disabled: busy }, t('addBirthday')),
            ),
            h('div', { className: 'lrm-list' },
              birthdays.length === 0 ? h('div', { className: 'lrm-empty' }, t('emptyBirthdays')) : null,
              ...birthdays.map(birthday => {
                const next = parseDateOnly(birthday.next)
                const days = next !== undefined && today !== undefined ? dayDelta(today, next) : undefined
                const parts = []
                if (days !== undefined) parts.push(days === 0 ? t('birthdayToday') : t('daysLeft', { n: days }))
                if (next !== undefined) parts.push(formatDate(next, lang))
                if (birthday.nextLunar !== undefined && birthday.nextLunar !== '') parts.push(t('lunarDate', { label: birthday.nextLunar }))
                if (birthday.nextAge > 0) parts.push(t('age', { n: birthday.nextAge }))
                const tag = birthday.calendar === 'lunar' ? t('lunar') : t('solar')
                return h('div', { className: 'lrm-row', key: birthday.id },
                  h('div', { className: 'lrm-body' },
                    h('span', { className: 'lrm-name' }, birthday.name),
                    h('span', { className: 'lrm-meta', 'data-tone': days === 0 ? 'soon' : '' },
                      parts.length === 0 ? tag : `${tag} · ${parts.join(' · ')}`),
                  ),
                  h('button', {
                    type: 'button',
                    className: 'lrm-icon',
                    title: t('remove'),
                    'aria-label': t('remove'),
                    onClick: () => { void send('removeBirthday', { id: birthday.id }) },
                  }, '✕'),
                )
              }),
            ),
            h('p', { className: 'lrm-note' }, t('birthdayHint')),
          )
        }

        const eventsView = () => {
          const events = state === null ? [] : state.events
          return h('div', { className: 'lrm-card' },
            h('form', {
              className: 'lrm-add',
              onSubmit: async event => {
                event.preventDefault()
                const title = eventTitle.trim()
                if (title === '') { setActionError(t('errEmptyTitle')); return }
                if (eventDate === '') { setActionError(t('errInvalidDate')); return }
                if (await send('addEvent', { title, date: eventDate, repeat: eventRepeat })) {
                  setEventTitle('')
                  setEventDate('')
                }
              },
            },
              h('input', {
                className: 'lrm-input lrm-grow',
                placeholder: t('eventTitle'),
                value: eventTitle,
                maxLength: 120,
                onChange: event => setEventTitle(event.target.value),
                'aria-label': t('eventTitle'),
              }),
              h('input', {
                className: 'lrm-input',
                type: 'date',
                value: eventDate,
                title: t('eventDate'),
                'aria-label': t('eventDate'),
                onChange: event => setEventDate(event.target.value),
              }),
              h('select', {
                className: 'lrm-select',
                value: eventRepeat,
                'aria-label': t('yearly'),
                onChange: event => setEventRepeat(event.target.value),
              },
                h('option', { value: 'none' }, t('eventCountOnly')),
                h('option', { value: 'yearly' }, t('yearly')),
              ),
              h('button', { className: 'lrm-btn', type: 'submit', disabled: busy }, t('add')),
            ),
            h('div', { className: 'lrm-list' },
              events.length === 0 ? h('div', { className: 'lrm-empty' }, t('emptyEvents')) : null,
              ...events.map(event => {
                const info = eventInfo(event)
                const detail = [event.date, info.sub].filter(part => part !== '').join(' · ')
                return h('div', { className: 'lrm-row', key: event.id },
                  h('div', { className: 'lrm-body' },
                    h('span', { className: 'lrm-name' }, event.title),
                    h('span', { className: 'lrm-meta', 'data-tone': info.tone }, detail),
                  ),
                  h('button', {
                    type: 'button',
                    className: 'lrm-icon',
                    title: t('remove'),
                    'aria-label': t('remove'),
                    onClick: () => { void send('removeEvent', { id: event.id }) },
                  }, '✕'),
                )
              }),
            ),
            h('p', { className: 'lrm-note' }, t('eventHint')),
          )
        }

        const settingsView = () => {
          const settings = state === null
            ? { notify: true, leadMinutes: 30, dailyAt: '09:00', birthdayLeadDays: 1, launchAtLogin: false }
            : state.settings
          const leadOptions = [0, 5, 10, 15, 30, 60].map(value => h('option', { key: value, value }, t('minutesBefore', { n: value })))
          const birthdayLeadOptions = [0, 1, 3, 7].map(value => h('option', { key: value, value }, t('daysBefore', { n: value })))
          const patch = (change) => { void send('updateSettings', { settings: change }).then(ok => { if (ok) setNotice(t('savedNotice')) }) }
          return h('div', { className: 'lrm-card' },
            h('div', { className: 'lrm-field' },
              h('div', { className: 'lrm-field-label' }, h('span', {}, t('notifyEnabled'))),
              h('div', { className: 'lrm-field-control' },
                h('input', {
                  className: 'lrm-switch',
                  type: 'checkbox',
                  checked: settings.notify === true,
                  disabled: frozen,
                  'aria-label': t('notifyEnabled'),
                  onChange: event => patch({ notify: event.target.checked }),
                }),
              ),
            ),
            h('div', { className: 'lrm-field' },
              h('div', { className: 'lrm-field-label' }, h('span', {}, t('lead'))),
              h('div', { className: 'lrm-field-control' },
                h('select', {
                  className: 'lrm-select',
                  value: settings.leadMinutes,
                  disabled: frozen,
                  'aria-label': t('lead'),
                  onChange: event => patch({ leadMinutes: Number(event.target.value) }),
                }, ...leadOptions),
              ),
            ),
            h('div', { className: 'lrm-field' },
              h('div', { className: 'lrm-field-label' }, h('span', {}, t('dailyAt'))),
              h('div', { className: 'lrm-field-control' },
                h('input', {
                  className: 'lrm-input',
                  type: 'time',
                  value: settings.dailyAt,
                  disabled: frozen,
                  'aria-label': t('dailyAt'),
                  onChange: event => { if (event.target.value !== '') patch({ dailyAt: event.target.value }) },
                }),
              ),
            ),
            h('div', { className: 'lrm-field' },
              h('div', { className: 'lrm-field-label' }, h('span', {}, t('birthdayLead'))),
              h('div', { className: 'lrm-field-control' },
                h('select', {
                  className: 'lrm-select',
                  value: settings.birthdayLeadDays,
                  disabled: frozen,
                  'aria-label': t('birthdayLead'),
                  onChange: event => patch({ birthdayLeadDays: Number(event.target.value) }),
                }, ...birthdayLeadOptions),
              ),
            ),
            h('div', { className: 'lrm-field' },
              h('div', { className: 'lrm-field-label' },
                h('span', {}, t('widgetBirthdayMode')),
                h('span', { className: 'lrm-field-hint' }, t('widgetBirthdayHint')),
              ),
              h('div', { className: 'lrm-field-control' },
                h('select', {
                  className: 'lrm-select',
                  value: settings.widgetBirthdayMode || 'countdown',
                  disabled: frozen,
                  'aria-label': t('widgetBirthdayMode'),
                  onChange: event => patch({ widgetBirthdayMode: event.target.value }),
                },
                  h('option', { value: 'countdown' }, t('widgetModeCountdown')),
                  h('option', { value: 'elapsed' }, t('widgetModeElapsed')),
                  h('option', { value: 'date' }, t('widgetModeDate')),
                  h('option', { value: 'all' }, t('widgetModeAll')),
                ),
              ),
            ),
            h('div', { className: 'lrm-field' },
              h('div', { className: 'lrm-field-label' }, h('span', {}, t('widgetTooltip'))),
              h('div', { className: 'lrm-field-control' },
                h('input', {
                  className: 'lrm-switch',
                  type: 'checkbox',
                  checked: settings.widgetTooltip !== false,
                  disabled: frozen,
                  'aria-label': t('widgetTooltip'),
                  onChange: event => patch({ widgetTooltip: event.target.checked }),
                }),
              ),
            ),
            h('div', { className: 'lrm-field' },
              h('div', { className: 'lrm-field-label' },
                h('span', {}, t('menuBarTitle')),
                h('span', { className: 'lrm-field-hint' }, t('menuBarHint')),
              ),
              h('div', { className: 'lrm-field-control' },
                h('button', {
                  type: 'button',
                  className: 'lrm-btn',
                  disabled: busy,
                  onClick: async () => {
                    if (await send('installMenuBarApp')) setNotice(t('menuBarInstalledNotice'))
                  },
                }, t('installMenuBar')),
                state !== null && state.caps && state.caps.menuBar && state.caps.menuBar.installed === true
                  ? h('button', {
                    type: 'button',
                    className: 'lrm-btn lrm-btn-ghost',
                    onClick: () => { void send('launchMenuBarApp') },
                  }, t('launchMenuBar'))
                  : null,
              ),
            ),
            state !== null && state.caps && state.caps.electron === true
              ? h('div', { className: 'lrm-field' },
                h('div', { className: 'lrm-field-label' },
                  h('span', {}, t('launchAtLogin')),
                  h('span', { className: 'lrm-field-hint' }, t('launchHint')),
                ),
                h('div', { className: 'lrm-field-control' },
                  h('input', {
                    className: 'lrm-switch',
                    type: 'checkbox',
                    checked: settings.launchAtLogin === true,
                    disabled: frozen,
                    'aria-label': t('launchAtLogin'),
                    onChange: event => patch({ launchAtLogin: event.target.checked }),
                  }),
                ),
              )
              : null,
            h('div', { className: 'lrm-field' },
              h('div', { className: 'lrm-field-label' },
                h('span', {}, t('widgetTitle')),
                h('span', { className: 'lrm-field-hint' }, t('widgetHint')),
              ),
              h('div', { className: 'lrm-field-control' },
                h('button', {
                  type: 'button',
                  className: 'lrm-btn',
                  disabled: frozen,
                  onClick: () => {
                    const opened = window.open(WIDGET_PATH, 'todo-birthday-widget', 'width=420,height=700,menubar=no,toolbar=no')
                    if (opened === null) window.open(WIDGET_PATH, '_blank')
                  },
                }, t('openWidget')),
                h('button', {
                  type: 'button',
                  className: 'lrm-btn lrm-btn-ghost',
                  onClick: () => { window.open(WIDGET_PATH, '_blank') },
                }, t('openInBrowser')),
              ),
            ),
            h('div', { className: 'lrm-field' },
              h('div', { className: 'lrm-field-label' },
                h('span', {}, t('dataPath')),
                h('span', { className: 'lrm-field-hint' }, state === null ? '' : String(state.dataFile ?? '')),
              ),
              h('div', { className: 'lrm-field-control' },
                h('button', {
                  type: 'button',
                  className: 'lrm-btn lrm-btn-ghost',
                  disabled: frozen,
                  onClick: async () => {
                    if (await send('testNotification')) setNotice(t('testSent'))
                  },
                }, t('sendTest')),
              ),
            ),
            h('p', { className: 'lrm-note' }, t('needsRunning')),
          )
        }

        return h('div', { className: 'lrm-panel' },
          h('style', { 'data-plugin': 'todo-birthday-reminders' }, STYLE),
          h('div', { className: 'lrm-head' },
            h('h2', { className: 'lrm-title' }, t('title')),
            h('p', { className: 'lrm-sub' }, t('subtitle')),
          ),
          shownError === ''
            ? null
            : h('div', { className: 'lrm-errorbox', role: 'alert' },
              h('span', {}, shownError),
              loadError === ''
                ? null
                : h('button', { type: 'button', className: 'lrm-btn lrm-btn-ghost', onClick: () => { void refresh() } }, t('retry')),
            ),
          state !== null && state.recovered === true
            ? h('div', { className: 'lrm-notice', 'data-tone': 'warn', role: 'status' }, t('recovered'))
            : null,
          notice === '' ? null : h('div', { className: 'lrm-notice', role: 'status' }, notice),
          h('div', { className: 'lrm-tabs' },
            tabButton('todos', t('tabTodos')),
            tabButton('birthdays', t('tabBirthdays')),
            tabButton('events', t('tabEvents')),
            tabButton('settings', t('tabSettings')),
          ),
          state === null
            ? (loadError === '' ? h('div', { className: 'lrm-empty' }, t('loading')) : null)
            : tab === 'birthdays' ? birthdaysView() : tab === 'events' ? eventsView() : tab === 'settings' ? settingsView() : todosView(),
        )
      }

      ctx.effect(() => ctx.slots.inject('settings.section', () => ctx.slots.register({
        name: 'settings.section',
        id: 'todo-birthday-reminders',
        order: 25,
        label: () => makeT()('title'),
      }, Panel)), 'todo-birthday-reminders: settings page')
    }

    return { inject: ['slots'], apply }
  },
})
