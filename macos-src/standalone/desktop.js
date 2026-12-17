window.createMacUI = function (api) {
  'use strict'
  const { byId, call } = api
  const icons = {
    search: '<circle cx="10.5" cy="10.5" r="6.5"/><path d="m16 16 5 5"/>',
    settings: '<path d="M3 7h4m4 0h10M3 17h10m4 0h4"/><circle cx="9" cy="7" r="2.5"/><circle cx="15" cy="17" r="2.5"/>',
    card: '<rect x="3" y="4" width="18" height="16" rx="4"/><path d="M11 4v16m4-10h2m-2 4h2"/>',
    add: '<path d="M5 12h14M12 5v14"/>',
    back: '<path d="m15 18-6-6 6-6M9 12h11"/>',
    close: '<path d="m6 6 12 12M6 18 18 6"/>',
    todo: '<circle cx="12" cy="12" r="9"/><path d="m8 12 3 3 5-6"/>',
    birthday: '<path d="M4 20v-8a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2v8H4Zm0-6q2 4 5 0 3 4 6 0 3 4 5 0M8 10V6m4 4V4m4 6V6"/>',
    event: '<rect x="3" y="5" width="18" height="16" rx="4"/><path d="M8 3v4m8-4v4M3 10h18m-12 5h6"/>',
    edit: '<path d="M4 20l4-1L20 7l-3-3L5 16zM14 7l3 3"/>',
    remove: '<path d="M4 6h16M9 6V3h6v3M6 6l1 15h10l1-15M10 10v7m4-7v7"/>',
    more: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>'
  }
  function icon(name) {
    return `<svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">${icons[name]}</svg>`
  }
  function labelButton(button, name, label) {
    button.innerHTML = icon(name)
    button.title = label
    button.setAttribute('aria-label', label)
  }
  const gear = byId('gear')
  const search = byId('search-toggle')
  labelButton(search, 'search', '搜索  ⌘F')
  labelButton(gear, 'settings', '设置')
  gear.insertAdjacentHTML('beforebegin', '<button class="icon" id="card-shortcut"></button>')
  const shortcut = byId('card-shortcut')
  labelButton(shortcut, 'card', '桌面组件')
  shortcut.onclick = () => {
    byId('tab-card').click()
    if (byId('settings').hidden) gear.click()
    window.scrollTo(0, 0)
    byId('workspace-title').focus({ preventScroll: true })
  }
  function updateSettingsButton() {
    const opened = !byId('settings').hidden
    labelButton(gear, opened ? 'close' : 'settings', opened ? '完成' : '设置')
  }
  gear.addEventListener('click', () => {
    updateSettingsButton()
    window.scrollTo(0, 0)
    if (!byId('settings').hidden) byId('settings-tabs').querySelector('[aria-selected=true]')?.focus({ preventScroll: true })
    else gear.focus({ preventScroll: true })
  })
  let hasQuery = false
  let tipTimer
  const kinds = { todo: '待办', birthday: '生日', event: '纪念日' }
  const fields = { todo: 'todo-title', birthday: 'birthday-name', event: 'event-title' }
  byId('todo-title').placeholder = '明天 9 点开会'
  byId('event-title').placeholder = '纪念日名称'
  byId('birthday-year').placeholder = '选填'
  byId('birthday-year').setAttribute('aria-label', '出生年（选填）')
  byId('event-date').setAttribute('aria-label', '纪念日日期')
  byId('event-milestones').insertAdjacentHTML('afterbegin', '<span class="milestone-label">里程碑</span>')
  for (const [kind, name] of Object.entries(kinds)) {
    const section = byId(kind + '-section')
    const heading = section.querySelector('h2')
    heading.innerHTML = `${icon(kind)}<span id="${kind}-heading">${name}</span><span class="count" id="${kind}-count"></span><button class="new-item" aria-controls="${kind}-form" id="new-${kind}"></button>`
    const button = byId('new-' + kind)
    button.onclick = () => {
      if (!byId(kind + '-form').hidden) {
        if (api.editing().kind === kind) api.resetForm(kind)
        else close(kind)
      } else open(kind)
    }
    close(kind)
  }
  function close(kind) {
    byId(kind + '-form').hidden = true
    if (kind === 'event') byId('event-milestones').hidden = true
    const button = byId('new-' + kind)
    labelButton(button, 'add', '添加' + kinds[kind])
    button.setAttribute('aria-expanded', 'false')
  }
  function open(kind, editing = false) {
    const form = byId(kind + '-form')
    if (kind === 'todo' && !editing && form.hidden && !byId('todo-title').value && !byId('todo-time').value) {
      byId('todo-date').value = api.selectedDay()
      api.previewTodo()
    }
    form.hidden = false
    if (kind === 'event') byId('event-milestones').hidden = false
    const button = byId('new-' + kind)
    labelButton(button, 'close', editing ? '取消编辑' : '收起')
    button.setAttribute('aria-expanded', 'true')
    byId(fields[kind]).focus()
    form.scrollIntoView({ block: 'nearest' })
  }
  window.__focusInput = () => {
    if (!byId('settings').hidden) gear.click()
    if (!byId('searchrow').hidden) search.click()
    open('todo', api.editing().kind === 'todo')
  }
  document.addEventListener('keydown', event => {
    if (event.isComposing || event.repeat || !event.metaKey || event.ctrlKey || event.altKey) return
    if (event.code === 'Comma' && !event.shiftKey) {
      event.preventDefault()
      if (byId('settings').hidden) gear.click()
      return
    }
    if (event.key.toLowerCase() !== 'n' || event.shiftKey) return
    event.preventDefault()
    if (!byId('settings').hidden) gear.click()
    if (!byId('todo-section').hidden) window.__focusInput()
  })
  function updateSearchButton() {
    labelButton(search, byId('searchrow').hidden ? 'search' : 'close', byId('searchrow').hidden ? '搜索  ⌘F' : '关闭搜索')
  }
  byId('searchrow').insertAdjacentHTML('afterend', '<p id="search-results" role="status" hidden></p>')
  search.addEventListener('click', () => {
    updateSearchButton()
    if (byId('searchrow').hidden) search.focus({ preventScroll: true })
  })
  byId('week').addEventListener('keydown', event => {
    const source = event.target.closest('button[data-date]')
    if (!source || event.metaKey || event.altKey || event.ctrlKey || event.shiftKey) return
    const offsets = { ArrowLeft: -1, ArrowRight: 1, ArrowUp: -7, ArrowDown: 7 }
    if (!Object.hasOwn(offsets, event.key)) return
    event.preventDefault()
    api.focusCalendarDate(source.dataset.date, offsets[event.key])
  })
  const workspace = createCardWorkspace(api, icon)
  for (const id of ['ongoing-toggle', 'todo-remind', 'overdue-chips', 'event-lead-chips', 'event-after-chips', 'open-log']) {
    byId(id).closest('.field').hidden = true
  }
  byId('birthday-chips').closest('.field').querySelector('.label').textContent = '生日与周年'
  byId('birthday-chips').hidden = true
  byId('birthday-chips').insertAdjacentHTML('afterend', '<select id="mac-lead" aria-label="生日与周年提前提醒"><option value="0">仅当天</option><option value="1">提前 1 天及当天</option><option value="3">提前 3 天及当天</option><option value="7">提前 7 天及当天</option></select>')
  byId('mac-lead').onchange = event => call('updateSettings', { birthdayLeadDays: Number(event.target.value) })
  byId('daily-at').hidden = true
  byId('daily-at').insertAdjacentHTML('afterend', '<input type="time" id="mac-clock" aria-label="每日提醒时间">')
  byId('mac-clock').onchange = event => {
    if (event.target.value) call('updateSettings', { dailyAt: event.target.value })
    else event.target.value = event.target.defaultValue
  }
  byId('notify-toggle').closest('label').querySelector('.hint').hidden = true
  byId('overdue-daily').closest('label').querySelector('.label').textContent = '每日汇总逾期待办'
  byId('overdue-daily').closest('label').querySelector('.hint').hidden = true
  byId('birthday-mode').closest('label').querySelector('.hint').hidden = true
  byId('tooltip-toggle').closest('label').querySelector('.hint').hidden = true
  let currentState
  window.updateCardControls = function (card) {
    if (currentState) currentState.desktopCard = card
    const versionEl = byId('app-version')
    if (versionEl && card && card.version) versionEl.textContent = 'v' + card.version
    shortcut.setAttribute('aria-pressed', String(!!card.visible))
    workspace.update(card, currentState?.settings, [currentState?.rev, currentState?.today].join('|'), currentState)
  }
  function update(state, query) {
    currentState = state
    hasQuery = !!query
    window.updateCardControls(state.desktopCard || {})
    const clock = byId('mac-clock')
    clock.defaultValue = state.settings?.dailyAt || '09:00'
    if (document.activeElement !== clock) clock.value = clock.defaultValue
    const lead = state.settings?.birthdayLeadDays ?? 1
    const select = byId('mac-lead')
    if (![...select.options].some(option => option.value === String(lead))) select.add(new Option(`提前 ${lead} 天及当天`, lead))
    select.value = String(lead)
    if (state.highlight && !byId('settings').hidden) gear.click()
  }
  function finish(total, today, late) {
    const digest = byId('digest')
    digest.hidden = byId('todo-section').hidden || !byId('searchrow').hidden
    digest.textContent = total ? `今天 ${today} 项 · 共 ${total} 项待办` : '今天没有待办'
    if (late) digest.insertAdjacentHTML('beforeend', `　<strong>${late} 项逾期</strong>`)
    if (!hasQuery && !api.selectedDay()) {
      const focus = document.createElement('button')
      focus.className = 'link'
      focus.textContent = '只看今天'
      focus.onclick = () => {
        const now = new Date()
        const [year, month, day] = [now.getFullYear(), now.getMonth() + 1, now.getDate()]
        window.__openCardDate(`${year}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`, true)
        byId('week').querySelector('[aria-current=date]')?.focus({ preventScroll: true })
      }
      digest.append(focus)
    }
    const empty = { todo: api.selectedDay() ? '当天没有待办' : '暂无待办', birthday: '暂无生日', event: '暂无纪念日' }
    for (const kind of Object.keys(kinds)) {
      const section = byId(kind + '-section')
      const placeholder = section.querySelector('.empty')
      if (placeholder) placeholder.textContent = hasQuery ? '无匹配结果' : empty[kind]
      if (kind !== 'todo') byId(kind + '-count').textContent = section.querySelectorAll('[data-tip]').length || ''
    }
    const results = byId('search-results')
    results.hidden = !hasQuery || byId('searchrow').hidden
    if (!results.hidden) {
      const count = [...document.querySelectorAll('section:not([hidden]) li[data-tip]')].length
      const message = count ? `找到 ${count} 条结果` : '没有匹配项，试试其他关键词'
      if (results.textContent !== message) results.textContent = message
    }
    for (const button of document.querySelectorAll('li .ghost')) {
      if (button.hasAttribute('data-more')) labelButton(button, 'more', '延后')
      else if (button.hasAttribute('data-edit')) labelButton(button, 'edit', '编辑')
      else if (button.hasAttribute('data-remove')) labelButton(button, 'remove', '删除')
      else labelButton(button, 'close', '取消编辑')
    }
    byId('tip').hidden = true
  }
  return {
    open, close, update, finish, refreshWorkspace: workspace.preview, handleShortcut: workspace.handleShortcut, updateSettingsButton, updateSearchButton,
    delayTip(row, show) {
      clearTimeout(tipTimer)
      if (row) tipTimer = setTimeout(() => { if (row.isConnected && row.matches(':hover')) show() }, 550)
    },
    escape() {
      const active = document.activeElement.closest('form') || document.querySelector('form:not([hidden])')
      if (active) {
        const kind = active.id.split('-')[0]
        close(kind)
        byId('new-' + kind).focus({ preventScroll: true })
      }
      else return false
      return true
    }
  }
}

function suggestTemplateIndices(state, now = new Date()) {
  const todos = (state?.todos || []).filter(todo => !todo.done)
  const birthdays = state?.birthdays || []
  const events = state?.events || []
  const today = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}`
  const hasOverdue = todos.some(todo => {
    if (!todo.due) return false
    if (todo.due.length > 10) return new Date(todo.due).getTime() < now.getTime()
    return todo.due.slice(0, 10) < today
  })
  const suggested = new Set()
  if (!todos.length && !birthdays.length && !events.length) return new Set([0, 6])
  if (todos.length) suggested.add(1)
  if (hasOverdue) suggested.add(2)
  if (birthdays.length) suggested.add(3)
  if (events.length) suggested.add(4)
  if (birthdays.length && events.length) suggested.add(10)
  if (todos.length && birthdays.length && events.length) {
    suggested.add(9)
    suggested.add(6)
  }
  if (birthdays.length && !events.length && !todos.length) suggested.add(7)
  if (events.length && !birthdays.length && !todos.length) suggested.add(11)
  return suggested
}

function createCardWorkspace({ byId, call, notify }, icon) {
  const kinds = { todo: '待办', birthday: '生日', event: '纪念日' }
  const layouts = { small: '小卡', wide: '宽卡', big: '大数字', month: '月历' }
  const options = values => Object.entries(values).map(([key, label]) => `<option value="${key}">${label}</option>`).join('')
  const templates = [
    ['随身日程', '一眼看完最近安排', 'small', ['todo', 'birthday', 'event'], 'ocean', 'card'],
    ['任务清单', '宽屏勾选，专注执行', 'wide', ['todo'], 'system', 'todo'],
    ['逾期清单', '只显示已逾期的待办', 'wide', ['todo'], 'dusk', 'more', 'overdue'],
    ['生日提醒', '公历与农历生日倒数', 'small', ['birthday'], 'sage', 'birthday'],
    ['纪念日', '周年和里程碑计时', 'small', ['event'], 'dusk', 'event'],
    ['重要日子', '生日与纪念日同屏', 'wide', ['birthday', 'event'], 'ocean', 'event'],
    ['农历月览', '整月日程与农历', 'month', ['todo', 'birthday', 'event'], 'system', 'event'],
    ['生日月历', '只在月历中标记生日', 'month', ['birthday'], 'day', 'birthday'],
    ['宽屏待办', '宽卡查看待办与截止日期', 'wide', ['todo'], 'sage', 'todo'],
    ['家庭总览', '待办、生日与纪念日合并查看', 'wide', ['todo', 'birthday', 'event'], 'day', 'card'],
    ['生日与纪念日', '只看亲友生日和重要周年', 'wide', ['birthday', 'event'], 'sage', 'event'],
    ['重要日历', '月历标记生日与纪念日', 'month', ['birthday', 'event'], 'dusk', 'event'],
    ['大数字倒计时', '只放大最近一个生日或纪念日', 'big', ['birthday', 'event'], 'ocean', 'event'],
    ['生日大数字', '把最近一位亲友的生日放到最大', 'big', ['birthday'], 'sage', 'birthday']
  ]
  function templateTile([name, desc, size, content], index) {
    const labels = content.map(key => kinds[key]).join(' ')
    return `<article class="ws-template-tile" data-template="${index}" data-search="${name} ${desc} ${layouts[size]} ${labels}" data-size="${size}" data-kinds="${content.join(' ')}">
      <div class="ws-template-art"><img hidden alt="${name} · 桌面实景预览" draggable="false"><span>正在生成预览…</span></div>
      <span class="ws-template-info"><strong>${name}</strong><span>${layouts[size]}</span><em data-template-recommended hidden>推荐</em><small>${desc}</small></span>
      <button type="button" class="ws-template-add" data-template-add="${index}" aria-label="添加到桌面：${name}">添加到桌面</button>
    </article>`
  }
  const root = document.createElement('div')
  root.id = 'card-workspace'
  root.innerHTML = `
    <div class="ws-hero"><div><p class="ws-kicker">CAIYU / DESKTOP</p><h3 id="workspace-title" tabindex="-1">组件工作台</h3><p>管理桌面上的每一张卡，或从模板开始。桌面卡片单击先看轻预览，双击打开对应内容。</p></div><button type="button" class="ws-primary" id="ws-gallery-toggle" aria-expanded="false">${icon('add')}<span>探索模板</span></button></div>
    <section class="ws-gallery" id="ws-gallery" hidden aria-label="模板库">
      <div class="ws-gallery-tools"><label class="ws-search">${icon('search')}<input id="ws-template-search" type="search" placeholder="搜索用途，如：生日、月历" aria-label="搜索模板或用途"><kbd>⌘ F</kbd></label><div class="ws-categories" role="group" aria-label="按推荐、内容或布局筛选">${[['all','全部'],['recommended','为你推荐'],['todo','待办'],['birthday','生日'],['event','纪念日'],['small','小卡'],['wide','宽卡'],['big','大数字'],['month','月历']].map(([key,label],index) => `<button type="button" data-template-filter="${key}" aria-pressed="${index===0}">${label}</button>`).join('')}</div></div>
      <div class="ws-results"><span id="ws-gallery-count" aria-live="polite"></span><span id="ws-gallery-feedback" role="status"></span><button type="button" id="ws-reset" hidden>清除筛选</button></div>
      <div class="ws-templates" id="ws-templates">${templates.map(templateTile).join('')}</div>
      <p class="ws-no-templates" id="ws-no-templates" role="status" hidden>没有找到匹配的模板，试试其他关键词或分类。</p>
    </section>
    <div class="ws-grid">
      <aside class="ws-panel ws-library"><div class="ws-library-head"><h4>我的组件 <span id="ws-count"></span></h4><small id="ws-library-summary" aria-live="polite"></small></div><label class="ws-list-search"><span aria-hidden="true">⌕</span><input id="ws-card-search" type="search" placeholder="搜索名称或布局" aria-label="搜索我的组件"></label><div class="ws-card-filters" role="group" aria-label="按显示状态筛选">${[['all','全部'],['visible','桌面上'],['hidden','已隐藏']].map(([key,label],index) => `<button type="button" data-card-filter="${key}" aria-pressed="${index===0}">${label}</button>`).join('')}</div><div id="ws-list" role="group" aria-label="选择组件"></div><p id="ws-card-empty" role="status" hidden></p></aside>
      <section class="ws-panel ws-editor" aria-labelledby="ws-title">
        <div class="ws-editor-head"><div><h4 id="ws-title">编辑组件</h4><p id="ws-mode"></p></div><div class="ws-heading-actions"><button type="button" id="ws-visibility"></button><button type="submit" form="ws-form" class="ws-primary" id="ws-save">保存更改</button></div></div>
        <div class="ws-stage" id="ws-stage"><img id="ws-image" alt="所选组件的原生预览" hidden><span id="ws-preview-status" role="status"></span></div>
        <form id="ws-form">
          <div class="ws-fields">
            <label>名称<input id="ws-name" type="text" maxlength="32" required></label>
            <label>布局<select id="ws-size">${options(layouts)}</select></label>
            <label>主题<select id="ws-theme">${options({ ocean:'深海', day:'晴海', system:'跟随系统', light:'晴昼', dark:'夜幕', sage:'松绿', dusk:'暮紫' })}</select></label>
            <label>材质<select id="ws-material">${options({ solid:'纯色', glass:'通透', frost:'磨砂' })}</select></label>
            <label id="ws-rows-label">宽卡行数<select id="ws-rows">${[3,4,5,6,7,8,9].map(n => `<option value="${n}">${n} 行</option>`).join('')}</select></label>
            <label>范围<select id="ws-filter">${options({ all:'所有选中类型', overdue:'仅逾期待办' })}</select></label>
          </div>
          <fieldset class="ws-kinds"><legend>显示内容</legend>${Object.entries(kinds).map(([key, label]) => `<label><input type="checkbox" data-kind="${key}">${label}</label>`).join('')}</fieldset>
          <details class="ws-placement"><summary>摆放与层级</summary><div class="ws-fields"><label>窗口层级<select id="ws-layer">${options({ desktop:'贴在桌面', top:'始终置顶' })}</select></label><label>快速摆放<select id="ws-corner">${options({ '':'保留当前位置', topLeft:'左上', topRight:'右上', bottomLeft:'左下', bottomRight:'右下' })}</select></label><label class="ws-check"><input type="checkbox" id="ws-locked">锁定位置</label></div></details>
          <div class="ws-actions"><button type="button" id="ws-remove">移除</button><button type="button" id="ws-copy">复制</button><span></span><button type="button" id="ws-revert">取消修改</button></div>
          <p id="ws-feedback" role="status"></p>
        </form>
      </section>
    </div>
    <details class="ws-panel ws-policy"><summary>所有组件的显示设置</summary><div>${Object.entries({ cardPrivacy:'隐私模式（隐藏姓名、标题和标记）', cardLunar:'显示农历', cardTodos:'允许显示待办', cardBirthdays:'允许显示生日', cardEvents:'允许显示纪念日' }).map(([key, label]) => `<label class="ws-check"><input type="checkbox" data-policy="${key}">${label}</label>`).join('')}</div></details>`
  byId('card-studio').before(root)
  const get = key => byId('ws-' + key)
  const controls = [...root.querySelectorAll('[data-kind]')]
  const policy = [...root.querySelectorAll('[data-policy]')]
  const form = get('form')
  let cards = [], selected = 'primary', baseline = null, draft = null, busy = false
  let request = 0, previewKey = '', previewTimer, watchdog, inventoryKey = '', settings = {}, dataRevision = ''
  let recommendedTemplateIndices = new Set([0, 6])
  let cardSearch = ''
  let cardVisibility = 'all'
  const keys = ['name', 'size', 'rows', 'theme', 'material', 'filter', 'kinds', 'top', 'locked']
  const fields = card => Object.fromEntries(keys.map(key => [key, card[key]]))
  const dirty = () => !!draft && (selected === null || draft.corner || JSON.stringify(fields(draft)) !== JSON.stringify(fields(baseline)))
  const open = () => !byId('settings').hidden && !byId('pane-card').hidden
  const say = message => {
    get('feedback').textContent = message
    get('gallery-feedback').textContent = message
  }

  let policyPending = false
  function preview(force) {
    refreshGallery()
    if (!open() || !draft) { previewKey = ''; request++; clearTimeout(previewTimer); clearTimeout(watchdog); get('image').hidden = true; get('image').removeAttribute('src'); return }
    const { size, rows, theme, material, kinds, filter } = draft
    const model = { size, rows, theme, material, kinds, filter }
    const key = JSON.stringify([selected, model, baseline?.revision, dataRevision, policy.map(input => input.checked)])
    if (!force && key === previewKey) return
    previewKey = key
    const id = ++request
    get('image').hidden = true
    get('image').removeAttribute('src')
    get('preview-status').textContent = '正在生成预览…'
    get('preview-status').hidden = false
    clearTimeout(previewTimer)
    clearTimeout(watchdog)
    previewTimer = setTimeout(() => {
      notify('workspacePreview', { requestId: id, id: selected, fields: model })
      watchdog = setTimeout(() => window.__workspacePreview(id, ''), 5000)
    }, 120)
  }
  window.__workspacePreview = (id, source) => {
    if (id < 0) return receiveTile(id, source)
    if (id !== request || !open()) return
    clearTimeout(watchdog)
    const status = get('preview-status')
    if (!source.startsWith('data:image/png;base64,')) {
      previewKey = ''
      const retry = document.createElement('button')
      retry.type = 'button'; retry.textContent = '重试预览'; retry.onclick = () => preview(true)
      status.replaceChildren(retry)
      return
    }
    const image = get('image')
    image.onload = () => { if (id === request && open()) { image.hidden = false; status.hidden = true } }
    image.onerror = () => window.__workspacePreview(id, '')
    image.src = source
  }

  function renderList() {
    const signature = JSON.stringify([selected, cardSearch, cardVisibility, cards.map(({id, name, size, visible}) => [id, name, size, visible])])
    if (signature === inventoryKey) return
    inventoryKey = signature
    get('count').textContent = String(cards.length)
    const visibleCount = cards.filter(card => card.visible).length
    const query = cardSearch.toLocaleLowerCase()
    const filtered = cards.filter(card => {
      const matchesQuery = !query || `${card.name} ${layouts[card.size] || ''}`.toLocaleLowerCase().includes(query)
      const matchesVisibility = cardVisibility === 'all' || (cardVisibility === 'visible' ? card.visible : !card.visible)
      return matchesQuery && matchesVisibility
    })
    get('list').replaceChildren(...filtered.map(card => {
      const button = document.createElement('button')
      button.type = 'button'; button.dataset.card = card.id
      button.setAttribute('aria-pressed', String(card.id === selected))
      button.innerHTML = `${icon(card.size === 'month' ? 'event' : 'card')}<span><strong></strong><small></small></span>`
      button.querySelector('strong').textContent = card.name
      button.querySelector('small').textContent = `${layouts[card.size]} · ${card.visible ? '显示中' : '已隐藏'}`
      return button
    }))
    const empty = get('card-empty')
    empty.hidden = filtered.length > 0
    const selectedCard = cards.find(card => card.id === selected)
    const selectedIsFilteredOut = selectedCard && !filtered.some(card => card.id === selected)
    get('library-summary').textContent = `${visibleCount} 显示 · ${cards.length - visibleCount} 隐藏${selectedIsFilteredOut ? ' · 当前项不在结果中' : ''}`
    empty.textContent = selectedIsFilteredOut
      ? `当前正在编辑「${selectedCard.name}」，但它不符合此筛选。清除筛选可重新找到。`
      : cards.length ? '没有匹配的组件，试试其他名称或显示状态。' : '还没有独立组件，可从模板库快速添加。'
  }
  function renderActions() {
    if (!draft) return
    get('rows-label').hidden = draft.size !== 'wide'
    get('corner').disabled = !!draft.locked || selected === null
    get('visibility').hidden = selected === null
    get('visibility').textContent = baseline?.visible ? '隐藏' : '显示'
    get('copy').hidden = selected === null
    get('remove').hidden = selected === null || selected === 'primary'
    get('save').textContent = selected === null ? '添加到桌面' : '保存更改'
    get('save').disabled = busy || !dirty()
    get('revert').hidden = !dirty()
    for (const input of controls) input.disabled = draft.filter === 'overdue' || (draft.kinds.length === 1 && input.checked)
  }
  function load(card) {
    baseline = card.id ? { ...card } : null
    draft = { ...fields(card), corner: '' }
    for (const key of ['name', 'size', 'rows', 'theme', 'material', 'filter', 'corner']) get(key).value = draft[key]
    get('layer').value = draft.top ? 'top' : 'desktop'
    get('locked').checked = draft.locked
    for (const input of controls) input.checked = draft.kinds.includes(input.dataset.kind)
    get('title').textContent = card.id ? card.name : '新组件'
    get('mode').textContent = card.id ? '预览后保存，只影响这一张。' : '选择样式后添加，不改动现有组件。'
    renderActions(); renderList(); preview(false)
  }
  function choose(id) {
    const card = cards.find(item => item.id === id)
    if (!card) return
    selected = id; load(card)
  }
  function maySwitch() { return !busy && (!dirty() || window.confirm('放弃当前未保存的修改？')) }
  get('list').onclick = event => {
    const id = event.target.closest('[data-card]')?.dataset.card
    if (id && id !== selected && maySwitch()) { choose(id); get('list').querySelector('[aria-pressed=true]')?.focus(); say('') }
  }
  get('card-search').oninput = event => { cardSearch = event.target.value.trim(); inventoryKey = ''; renderList() }
  root.querySelector('.ws-card-filters').onclick = event => {
    const button = event.target.closest('[data-card-filter]')
    if (!button) return
    cardVisibility = button.dataset.cardFilter
    root.querySelectorAll('[data-card-filter]').forEach(item => item.setAttribute('aria-pressed', String(item === button)))
    inventoryKey = ''; renderList()
  }
  get('gallery-toggle').setAttribute('aria-expanded', 'false')
  get('gallery-toggle').setAttribute('aria-controls', 'ws-gallery')
  const tiles = [...get('templates').children]
  let galleryKey = '', serial = 0, pending = null
  function refreshGallery() {
    const active = open() && !get('gallery').hidden && !policyPending
    const key = active ? JSON.stringify([dataRevision, policy.map(input => input.checked), settings.appTheme]) : ''
    if (key !== galleryKey) {
      galleryKey = key
      clearTimeout(pending?.timer)
      pending = null
      for (const tile of tiles) {
        const image = tile.querySelector('img')
        image.hidden = true
        image.removeAttribute('src')
        tile.querySelector('.ws-template-art span').textContent = '正在生成预览…'
        delete tile.dataset.loaded
      }
    }
    if (!active || pending) return
    const tile = tiles.find(item => !item.hidden && !item.dataset.loaded)
    if (!tile) return
    const id = --serial
    pending = { id, tile, timer:setTimeout(() => receiveTile(id, ''), 5000) }
    notify('workspacePreview', { requestId:id, fields:templateConfig(tile.dataset.template) })
  }
  function receiveTile(id, source) {
    if (pending?.id !== id) return
    const { tile, timer } = pending
    clearTimeout(timer)
    pending = null
    if (!open() || get('gallery').hidden) return refreshGallery()
    const image = tile.querySelector('img')
    const status = tile.querySelector('.ws-template-art span')
    tile.dataset.loaded = String(id)
    const fail = () => {
      if (tile.dataset.loaded !== String(id)) return
      image.hidden = true
      const retry = document.createElement('button')
      retry.type = 'button'; retry.textContent = '重新生成预览'
      retry.onclick = () => { delete tile.dataset.loaded; status.textContent = '正在生成预览…'; refreshGallery() }
      status.replaceChildren(retry)
    }
    if (source.startsWith('data:image/png;base64,')) {
      status.textContent = ''
      image.onerror = fail
      image.src = source
      image.hidden = false
    } else fail()
    requestAnimationFrame(refreshGallery)
  }
  function gallery(show) {
    get('gallery').hidden = !show
    root.classList.toggle('is-gallery', show)
    get('gallery-toggle').setAttribute('aria-expanded', String(show))
    get('gallery-toggle').textContent = show ? '收起模板' : '探索模板'
    refreshGallery()
    if (show) get('template-search').focus({ preventScroll:true })
  }
  get('gallery-toggle').onclick = () => gallery(get('gallery').hidden)
  let activeTemplateFilter = 'all'
  function filterTemplates() {
    const query = get('template-search').value.trim().toLocaleLowerCase()
    let visible = 0
    root.querySelectorAll('.ws-template-tile').forEach(tile => {
      const matches = (!query || tile.dataset.search.toLocaleLowerCase().includes(query)) &&
        (activeTemplateFilter === 'all' || (activeTemplateFilter === 'recommended' ? recommendedTemplateIndices.has(Number(tile.dataset.template)) : tile.dataset.kinds.split(' ').includes(activeTemplateFilter) || tile.dataset.size === activeTemplateFilter))
      tile.hidden = !matches
      tile.querySelector('[data-template-recommended]').hidden = !recommendedTemplateIndices.has(Number(tile.dataset.template))
      if (matches) visible++
    })
    get('gallery-count').textContent = `${visible} / ${templates.length} 个方案`
    get('reset').hidden = !query && activeTemplateFilter === 'all'
    if (activeTemplateFilter === 'recommended' && visible === 0) get('no-templates').textContent = '暂时没有匹配的建议；切换到「全部」浏览完整模板库。'
    else get('no-templates').textContent = '没有找到匹配的模板，试试其他关键词或分类。'
    get('no-templates').hidden = visible > 0
    refreshGallery()
  }
  get('template-search').oninput = filterTemplates
  get('reset').onclick = () => {
    get('template-search').value = ''
    root.querySelector('[data-template-filter="all"]').click()
    get('template-search').focus()
  }
  root.querySelector('.ws-categories').onclick = event => {
    const button = event.target.closest('[data-template-filter]')
    if (!button) return
    activeTemplateFilter = button.dataset.templateFilter
    root.querySelectorAll('[data-template-filter]').forEach(item => item.setAttribute('aria-pressed', String(item === button)))
    filterTemplates()
  }
  filterTemplates()
  function start(config) {
    selected = null; load(config); gallery(false); say(''); get('name').focus()
  }
  function templateConfig(index) {
    const [name, , size, content, theme, , filter = 'all'] = templates[index]
    return { name, size, kinds: content, theme, filter, material:'solid', rows:5, top:false, locked:false }
  }
  get('gallery').onclick = async event => {
    const button = event.target.closest('[data-template-add]')
    if (!button || busy) return
    const config = templateConfig(button.dataset.templateAdd)
    busy = true; renderActions(); button.disabled = true
    button.textContent = '正在添加…'
    try {
      const result = await call('desktopCard', { operation:'add', fields:config })
      if (!result?.ok) throw new Error()
      cards = result.state.desktopCard.cards
      renderList()
      say(`「${config.name}」已添加到桌面`)
      button.textContent = '✓ 已添加'
    } catch {
      say('未能添加，请重试。')
      button.textContent = '重试添加'
    } finally {
      busy = false; renderActions()
      setTimeout(() => { button.disabled = false; button.textContent = '添加到桌面' }, 1400)
    }
  }
  get('copy').onclick = () => {
    if (!busy && draft) start({ ...draft, name: `${draft.name.slice(0, 27)} 副本`, locked: false })
  }
  get('revert').onclick = () => { if (!busy) { choose(selected ?? 'primary'); say('已取消修改') } }
  function read() {
    for (const key of ['name', 'size', 'theme', 'material', 'filter', 'corner']) draft[key] = get(key).value
    if (draft.filter === 'overdue') {
      if (draft.size === 'month') draft.size = get('size').value = 'wide'
      for (const input of controls) input.checked = input.dataset.kind === 'todo'
    }
    draft.rows = Number(get('rows').value); draft.top = get('layer').value === 'top'; draft.locked = get('locked').checked
    draft.kinds = controls.filter(input => input.checked).map(input => input.dataset.kind).sort()
    if (draft.locked) draft.corner = get('corner').value = ''
    renderActions(); preview(false)
  }
  form.oninput = read
  form.onchange = read
  async function mutate(operation, payload, message) {
    if (busy) return
    busy = true; renderActions()
    try {
      const result = await call('desktopCard', { operation, id: selected, fields: payload })
      if (!result?.ok) { say('未能保存，请重试。'); return }
      const next = result.state.desktopCard.cards
      const added = next.find(card => !previousIds.has(card.id))
      const target = operation === 'add' ? added?.id : operation === 'remove' ? 'primary' : selected
      cards = next; choose(target ?? 'primary'); say(message)
    } finally { busy = false; renderActions() }
  }
  let previousIds = new Set()
  form.onsubmit = event => {
    event.preventDefault()
    if (!draft || !dirty() || busy) return
    if (!draft.name.trim()) { get('name').focus(); say('请输入组件名称。'); return }
    previousIds = new Set(cards.map(card => card.id))
    mutate(selected === null ? 'add' : 'update', draft, selected === null ? '已添加到桌面' : '已保存更改')
  }
  get('visibility').onclick = async () => {
    if (!baseline || busy) return
    busy = true
    try {
      const result = await call('desktopCard', { operation:'update', id:selected, fields:{ visible:!baseline.visible } })
      if (!result?.ok) return
      const fresh = result.state.desktopCard.cards.find(card => card.id === selected)
      if (fresh) { baseline = { ...baseline, visible:fresh.visible }; say(fresh.visible ? '已显示' : '已隐藏') }
    } finally { busy = false; renderActions() }
  }
  get('remove').onclick = () => {
    if (!busy && baseline && window.confirm(`移除「${baseline.name}」？日程数据不会被删除。`)) mutate('remove', {}, '已移除组件')
  }
  for (const input of policy) input.onchange = async () => {
    if (busy) { input.checked = settings[input.dataset.policy] ?? input.dataset.policy !== 'cardPrivacy'; return }
    policyPending = true; refreshGallery()
    busy = true; renderActions(); request++; get('image').hidden = true; get('image').removeAttribute('src'); clearTimeout(previewTimer)
    try { await call('updateSettings', { [input.dataset.policy]:input.checked }) }
    finally { policyPending = false; busy = false; renderActions(); preview(true) }
  }
  return {
    preview,
    handleShortcut(event) {
      if (event.isComposing) return false
      if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === 'f' && open()) {
        event.preventDefault()
        event.stopImmediatePropagation()
        if (get('gallery').hidden) gallery(true)
        get('template-search').focus({ preventScroll:true })
        return true
      }
      if (event.key !== 'Escape' || get('gallery').hidden) return false
      event.preventDefault()
      event.stopImmediatePropagation()
      if (!get('reset').hidden) get('reset').click()
      else { gallery(false); get('gallery-toggle').focus() }
      return true
    },
    update(inventory, config, revision, state) {
      settings = config || settings
      dataRevision = revision
      recommendedTemplateIndices = suggestTemplateIndices(state)
      for (const input of policy) input.checked = settings[input.dataset.policy] ?? input.dataset.policy !== 'cardPrivacy'
      filterTemplates()
      cards = inventory.cards || []
      if (!cards.length) return
      const current = cards.find(card => card.id === selected)
      if (!draft || (selected !== null && !current)) choose('primary')
      else if (current && !busy && !dirty() && JSON.stringify(current) !== JSON.stringify(baseline)) load(current)
      else { renderList(); preview(false) }
    }
  }
}
