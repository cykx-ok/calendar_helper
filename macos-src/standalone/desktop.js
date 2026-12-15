window.createMacUI = function (api) {
  'use strict'
  const { byId, call } = api
  const icons = {
    search: '<circle cx="10.5" cy="10.5" r="6.5"/><path d="m16 16 5 5"/>',
    settings: '<path d="M3 7h4m4 0h10M3 17h10m4 0h4"/><circle cx="9" cy="7" r="2.5"/><circle cx="15" cy="17" r="2.5"/>',
    card: '<rect x="3" y="4" width="18" height="16" rx="4"/><path d="M11 4v16m4-10h2m-2 4h2"/>',
    add: '<path d="M5 12h14M12 5v14"/>',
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
    byId('card-visible').focus({ preventScroll: true })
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
  byId('card-preview-actions').insertAdjacentHTML('beforeend', `
    <button type="button" id="apply-card-size">用于主组件</button>
    <button type="button" id="add-card">添加独立组件</button>`)
  byId('card-preview-actions').insertAdjacentHTML('afterend', `
    <label class="field" id="card-rows-row" hidden><span>主宽卡行数<span class="hint">先预览，调整时同步更新主宽卡</span></span>
    <select id="card-rows" aria-label="主宽卡行数">${[3, 4, 5, 6, 7, 8, 9].map(count => `<option value="${count}">${count} 行</option>`).join('')}</select></label>`)
  byId('card-rows').onchange = event => call('desktopCard', { rows: Number(event.target.value) })
  byId('card-studio').insertAdjacentHTML('afterend', `
    <label class="field"><span>显示主组件</span><input id="card-visible" type="checkbox" class="switch"></label>
    <div class="field"><span>独立组件<span class="hint" id="extra-count"></span></span><div class="segments" id="clear-cards-wrap" hidden><button id="clear-cards" type="button">移除全部</button></div></div>
    <div id="card-options">
      <div class="field"><span>层级</span><div class="segments"><button data-layer="desktop">桌面</button><button data-layer="top">置顶</button></div></div>
      <div class="field"><span>快速摆放</span><div class="segments" id="corners"><button data-corner="topLeft">左上</button><button data-corner="topRight">右上</button><button data-corner="bottomLeft">左下</button><button data-corner="bottomRight">右下</button></div></div>
      <label class="field"><span>锁定位置<span class="hint">拖动组件调整位置，按住 ⌥ 松开可跳过吸附</span></span><input id="card-locked" type="checkbox" class="switch"></label>
    </div>`)
  const options = byId('card-options')
  const visibility = byId('card-visible').closest('label')
  byId('card-studio').before(visibility, options)
  visibility.querySelector('span').insertAdjacentHTML('beforeend', '<span class="hint" id="placement-note"></span>')
  function updatePreviewActions(size, primary, label) {
    const apply = byId('apply-card-size')
    const add = byId('add-card')
    const visible = !!currentState?.desktopCard?.visible
    apply.disabled = visible && size === primary
    apply.setAttribute('aria-disabled', String(apply.disabled))
    apply.textContent = !visible ? `显示${label}` : apply.disabled ? '主组件正在使用' : `切换为${label}`
    apply.setAttribute('aria-label', apply.textContent)
    add.setAttribute('aria-label', `添加${label}独立组件`)
    byId('card-rows-row').hidden = size !== 'wide'
    apply.onclick = () => call('desktopCard', { size, visible: true })
    add.onclick = () => call('desktopCard', { add: size })
  }
  byId('clear-cards').onclick = () => {
    if (window.confirm('移除所有独立组件？主组件和日程不受影响。')) call('desktopCard', { removeExtras: true })
  }
  byId('card-visible').onchange = event => call('desktopCard', { visible: event.target.checked })
  byId('card-locked').onchange = event => call('desktopCard', { locked: event.target.checked })
  options.onclick = event => {
    const button = event.target.closest('button')
    if (!button) return
    const { layer, corner } = button.dataset
    call('desktopCard', layer ? { top: layer === 'top' } : { corner })
  }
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
    api.syncCardPreview(false)
    shortcut.setAttribute('aria-pressed', String(!!card.visible))
    byId('card-visible').checked = !!card.visible
    byId('card-locked').checked = !!card.locked
    byId('card-rows').value = String(card.rows || 5)
    options.hidden = !card.visible
    byId('placement-note').textContent = !card.visible ? '选好尺寸后，可直接从预览开启' : card.top ? '显示在其他窗口上方' : '贴在桌面，其他窗口可能遮住它'
    byId('extra-count').textContent = card.extraCount ? `已添加 ${card.extraCount} 个 · 右键可换色` : '可单独摆放和换色'
    byId('clear-cards-wrap').hidden = !card.extraCount
    for (const button of options.querySelectorAll('button')) {
      const { layer } = button.dataset
      if (layer) button.setAttribute('aria-pressed', String(card.top === (layer === 'top')))
      else button.disabled = !!card.locked
    }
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
    open, close, update, finish, updatePreviewActions, updateSettingsButton, updateSearchButton,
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
