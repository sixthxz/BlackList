local _, BL = ...

local FONT = STANDARD_TEXT_FONT
local WHITE = 'Interface\\Buttons\\WHITE8x8'
local C = {
  bg = { 0.071, 0.071, 0.098, 0.97 }, chrome = { 0.09, 0.09, 0.125, 1 }, deep = { 0.055, 0.055, 0.078, 1 },
  card = { 0.10, 0.10, 0.14, 1 }, input = { 0.17, 0.19, 0.26, 1 },
  accent = { 0.12, 0.72, 0.96 }, text = { 0.92, 0.92, 0.95 }, sub = { 0.64, 0.64, 0.68 },
  danger = { 0.72, 0.23, 0.23 }, warn = { 1, 0.72, 0.30 },
}
BL.COLORS = C
local ROWS, ROW_H = 6, 46

local function backdrop(f, color, edgeAlpha)
  f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  f:SetBackdropColor(unpack(color))
  f:SetBackdropBorderColor(1, 1, 1, edgeAlpha or 0.10)
end

local function text(parent, size, color, justify)
  local fs = parent:CreateFontString(nil, 'OVERLAY')
  fs:SetFont(FONT, size or 12, '')
  fs:SetTextColor(unpack(color or C.text))
  fs:SetJustifyH(justify or 'LEFT')
  fs:SetWordWrap(false)
  return fs
end
BL.Text = text

local function classColor(token)
  local c = token and (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS)[token]
  if c then return c.r, c.g, c.b end
  return C.text[1], C.text[2], C.text[3]
end
BL.ClassColor = classColor

local function button(parent, w, h, label, style)
  local b = CreateFrame('Button', nil, parent)
  b:SetSize(w, h)
  b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  b.label = text(b, 12, C.text, 'CENTER')
  b.label:SetPoint('CENTER')
  b.label:SetText(label or '')
  function b:SetStyle(s)
    self.style = s
    if s == 'accent' then self:SetBackdropColor(C.accent[1], C.accent[2], C.accent[3], 1); self.label:SetTextColor(0.02, 0.07, 0.10)
    elseif s == 'danger' then self:SetBackdropColor(C.danger[1], C.danger[2], C.danger[3], 1); self.label:SetTextColor(1, 1, 1)
    elseif s == 'seg' then self:SetBackdropColor(0, 0, 0, 0); self.label:SetTextColor(unpack(C.sub))
    else self:SetBackdropColor(1, 1, 1, 0.06); self.label:SetTextColor(unpack(C.text)) end
    self:SetBackdropBorderColor(0, 0, 0, 0)
  end
  b:SetStyle(style)
  b:SetScript('OnEnter', function(self) if self:IsEnabled() and self.style ~= 'accent' and self.style ~= 'danger' then self:SetBackdropBorderColor(1, 1, 1, 0.18) end end)
  b:SetScript('OnLeave', function(self) self:SetBackdropBorderColor(0, 0, 0, 0) end)
  function b:SetLabel(t) self.label:SetText(t) end
  return b
end
BL.Button = button

local CIRCLE = 'Interface\\CharacterFrame\\TempPortraitAlphaMask'
local function avatar(parent, size)
  local a = CreateFrame('Frame', nil, parent)
  a:SetSize(size, size)
  a.disc = a:CreateTexture(nil, 'ARTWORK')
  a.disc:SetAllPoints()

  a.disc:SetTexture(CIRCLE)
  a.letter = text(a, math.floor(size * 0.42), C.text, 'CENTER')
  a.letter:SetPoint('CENTER', 0, 0)
  function a:SetPlayer(name, class)
    local r, g, b = classColor(class)
    self.disc:SetVertexColor(r, g, b, 0.24)
    self.letter:SetTextColor(r, g, b)
    self.letter:SetText(name and name:sub(1, 1):upper() or '?')
  end
  return a
end
BL.Avatar = avatar

local function closeButton(parent, onClick)
  local b = button(parent, 26, 26, 'x', 'ghost')
  b.label:SetFont(FONT, 13, '')
  b:SetScript('OnClick', onClick)
  return b
end

local function makeMovable(frame, handle)
  frame:SetMovable(true); frame:SetClampedToScreen(true)
  handle:EnableMouse(true); handle:RegisterForDrag('LeftButton')
  handle:SetScript('OnDragStart', function() frame:StartMoving() end)
  handle:SetScript('OnDragStop', function() frame:StopMovingOrSizing() end)
end

local function where(e)
  return BL:WhereText(e.ctx)
end

local function detailGrid(parent, width)
  local box = CreateFrame('Frame', nil, parent)
  box:SetSize(width, 4 * 22 + 16)
  backdrop(box, C.card, 0)
  box.cells = {}
  local colW = math.floor((width - 20) / 2)

  function box:SetRows(rows)
    for i, r in ipairs(rows) do
      local fs = self.cells[i]
      if not fs then
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        fs = text(self, 12); fs:SetWidth(colW - 8)
        fs:SetPoint('TOPLEFT', 10 + col * colW, -10 - row * 22)
        self.cells[i] = fs
      end
      fs:SetText('|cffa3a3ad' .. r[1] .. '|r  ' .. (r[2] or '-')); fs:Show()
    end
    for i = #rows + 1, #self.cells do self.cells[i]:Hide() end
    self:SetHeight(math.ceil(#rows / 2) * 22 + 16)
  end
  return box
end

BL.view, BL.filter = 'active', ''

local function buildMain()
  local f = CreateFrame('Frame', 'BlackListFrame', UIParent)
  f:SetSize(440, 92 + ROWS * ROW_H + 12)
  f:SetPoint('CENTER', -120, 40)
  f:SetFrameStrata('DIALOG')
  backdrop(f, C.bg)
  f:Hide()
  tinsert(UISpecialFrames, 'BlackListFrame')

  local head = CreateFrame('Frame', nil, f)
  head:SetPoint('TOPLEFT', 1, -1); head:SetPoint('TOPRIGHT', -1, -1); head:SetHeight(44)
  head.bg = head:CreateTexture(nil, 'BACKGROUND'); head.bg:SetAllPoints(); head.bg:SetColorTexture(unpack(C.chrome))
  makeMovable(f, head)
  local title = text(head, 15, C.text); title:SetPoint('LEFT', 14, 0); title:SetText('BlackList')

  local seg = CreateFrame('Frame', nil, head)
  seg:SetSize(186, 28); seg:SetPoint('LEFT', title, 'RIGHT', 12, 0); backdrop(seg, C.deep, 0)
  f.tabActive = button(seg, 90, 22, 'Active', 'accent'); f.tabActive:SetPoint('LEFT', 3, 0)
  f.tabExpired = button(seg, 90, 22, 'Expired', 'seg'); f.tabExpired:SetPoint('LEFT', f.tabActive, 'RIGHT', 0, 0)
  f.tabActive:SetScript('OnClick', function() BL.view = 'active'; BL.offset = 0; BL:Refresh() end)
  f.tabExpired:SetScript('OnClick', function() BL.view = 'expired'; BL.offset = 0; BL:Refresh() end)

  local close = closeButton(head, function() f:Hide() end); close:SetPoint('RIGHT', -10, 0)
  local gear = button(head, 64, 26, 'Settings', 'ghost'); gear:SetPoint('RIGHT', close, 'LEFT', -6, 0)
  gear:SetScript('OnClick', function() BL:ToggleSettings() end)

  local search = CreateFrame('EditBox', nil, f)
  search:SetSize(220, 28); search:SetPoint('TOPLEFT', 14, -54)
  backdrop(search, C.input, 0)
  search:SetFont(FONT, 12, ''); search:SetTextColor(unpack(C.text)); search:SetTextInsets(10, 10, 0, 0)
  search:SetAutoFocus(false)
  search.hint = text(search, 12, C.sub); search.hint:SetPoint('LEFT', 10, 0); search.hint:SetText('Search name or realm')
  search:SetScript('OnTextChanged', function(self)
    self.hint:SetShown(self:GetText() == '')
    BL.filter = self:GetText(); BL.offset = 0; BL:Refresh()
  end)
  search:SetScript('OnEscapePressed', function(self) self:ClearFocus() end)
  search:SetScript('OnEnterPressed', function(self) self:ClearFocus() end)
  local byName = button(f, 84, 28, '+ By name', 'ghost'); byName:SetPoint('TOPRIGHT', -14, -54)
  byName:SetScript('OnClick', function() StaticPopup_Show('BLACKLIST_ADD_NAME') end)
  local byTarget = button(f, 76, 28, '+ Target', 'accent'); byTarget:SetPoint('RIGHT', byName, 'LEFT', -6, 0)
  byTarget:SetScript('OnClick', function()
    local full = BL:UnitFullName('target')
    if not full then BL:Print('Target a player first.'); return end
    BL:RequestAdd(full, 'target', 'target')
  end)

  local scroll = CreateFrame('ScrollFrame', 'BlackListScroll', f, 'FauxScrollFrameTemplate')
  scroll:SetPoint('TOPLEFT', 6, -92); scroll:SetPoint('BOTTOMRIGHT', -28, 10)
  scroll:SetScript('OnVerticalScroll', function(self, offset)
    FauxScrollFrame_OnVerticalScroll(self, offset, ROW_H, function() BL:Refresh() end)
  end)
  f.scroll = scroll
  f.rows = {}
  for i = 1, ROWS do
    local r = CreateFrame('Button', nil, f)
    r:SetSize(402, ROW_H - 4)
    r:SetPoint('TOPLEFT', 8, -92 - (i - 1) * ROW_H)
    r.bg = r:CreateTexture(nil, 'BACKGROUND'); r.bg:SetAllPoints(); r.bg:SetColorTexture(1, 1, 1, 0)
    r:SetHighlightTexture(WHITE); r:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.05)
    r.avatar = avatar(r, 32); r.avatar:SetPoint('LEFT', 8, 0)
    r.name = text(r, 13); r.name:SetPoint('TOPLEFT', r.avatar, 'TOPRIGHT', 10, -1)
    r.sub = text(r, 11, C.sub); r.sub:SetPoint('BOTTOMLEFT', r.avatar, 'BOTTOMRIGHT', 10, 1); r.sub:SetWidth(250)
    r.pill = CreateFrame('Frame', nil, r); r.pill:SetSize(80, 22); r.pill:SetPoint('RIGHT', -8, 0)
    backdrop(r.pill, { 1, 1, 1, 0.07 }, 0)
    r.left = text(r.pill, 11, C.text, 'CENTER'); r.left:SetPoint('CENTER')
    r:SetFrameLevel(scroll:GetFrameLevel() + 2)
    r:SetScript('OnClick', function(self) if self.entry then BL:ShowDetails(self.entry) end end)
    f.rows[i] = r
  end
  f.empty = text(f, 12, C.sub, 'CENTER'); f.empty:SetPoint('TOP', 0, -140)
  BL.frame = f
end

function BL:Refresh()
  local f = self.frame
  if f and f:IsShown() then
    f.tabActive:SetLabel('Active ' .. self:Count('active'))
    f.tabExpired:SetLabel('Expired ' .. self:Count('expired'))
    f.tabActive:SetStyle(self.view == 'active' and 'accent' or 'seg')
    f.tabExpired:SetStyle(self.view == 'expired' and 'accent' or 'seg')
    local list = self:Entries(self.view, self.filter)
    FauxScrollFrame_Update(f.scroll, #list, ROWS, ROW_H)
    local offset = FauxScrollFrame_GetOffset(f.scroll)
    for i, r in ipairs(f.rows) do
      local e = list[offset + i]
      r.entry = e
      if e then
        r.avatar:SetPlayer(e.name, e.class)
        r.name:SetText(e.name); r.name:SetTextColor(classColor(e.class))
        if e.status == 'active' then
          r.sub:SetText(self:DateText(e.addedAt, true) .. ' · ' .. where(e))
          r.left:SetText(self:LeftText(e))
          if e.days == 0 then r.pill:SetBackdropColor(C.danger[1], C.danger[2], C.danger[3], 0.30); r.left:SetTextColor(1, 0.62, 0.62)
          else r.pill:SetBackdropColor(1, 1, 1, 0.07); r.left:SetTextColor(unpack(C.text)) end
        else
          local how = e.endReason == 'released' and 'Released ' or 'Ended '
          r.sub:SetText(how .. self:DateText(e.endedAt) .. ' · had ' .. self:DurationText(e.days))
          local left = math.max(0, math.ceil(((e.endedAt or 0) + (self.settings.expiredKeepDays or 90) * self.DAY - time()) / self.DAY))
          r.left:SetText('deleted in ' .. left .. 'd'); r.left:SetTextColor(unpack(C.sub))
          r.pill:SetBackdropColor(1, 1, 1, 0.04)
        end
        r.bg:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], (self.selected == e) and 0.10 or 0)
        r:Show()
      else
        r:Hide()
      end
    end
    f.empty:SetText(#list == 0 and (self.filter ~= '' and 'Nobody matches.' or (self.view == 'active' and 'Nobody on your BlackList.' or 'No expired entries.')) or '')
  end
  if self.details and self.details:IsShown() then self:ShowDetails(self.selected) end
  if self.settingsFrame and self.settingsFrame:IsShown() and self.RefreshSettings then self:RefreshSettings() end
end

function BL:Toggle()
  if not self.frame then return end
  if self.frame:IsShown() then self.frame:Hide() else self.frame:Show(); self:Refresh() end
end

local function buildDetails()
  local d = CreateFrame('Frame', 'BlackListDetails', BL.frame)
  d:SetSize(420, 500)
  d:SetPoint('TOPLEFT', BL.frame, 'TOPRIGHT', 6, 0)
  backdrop(d, C.bg)
  d:Hide()
  local head = CreateFrame('Frame', nil, d)
  head:SetPoint('TOPLEFT', 1, -1); head:SetPoint('TOPRIGHT', -1, -1); head:SetHeight(58)
  head.bg = head:CreateTexture(nil, 'BACKGROUND'); head.bg:SetAllPoints(); head.bg:SetColorTexture(unpack(C.chrome))
  d.avatar = avatar(head, 38); d.avatar:SetPoint('LEFT', 12, 0)
  d.name = text(head, 15); d.name:SetPoint('TOPLEFT', d.avatar, 'TOPRIGHT', 10, -2)
  d.name:SetWidth(320)

  d.info = text(head, 11, C.sub); d.info:SetPoint('BOTTOMLEFT', d.avatar, 'BOTTOMRIGHT', 10, 2); d.info:SetWidth(320)
  local close = closeButton(head, function() d:Hide(); BL.selected = nil; BL:Refresh() end); close:SetPoint('TOPRIGHT', -8, -8)

  d.blockedBy = text(d, 11, C.sub, 'RIGHT'); d.blockedBy:SetWidth(320)
  d.detHead = text(d, 11, C.sub); d.detHead:SetText('Details')
  d.grid = detailGrid(d, 392)
  d.lines = {}
  d.msgHead = text(d, 11, C.sub)
  d.msgTime = text(d, 11, C.sub, 'RIGHT'); d.msgTime:SetText('server time')
  d.msgs = CreateFrame('ScrollingMessageFrame', nil, d)
  d.msgs:SetSize(376, 120)
  d.msgs:SetFont(FONT, 12, ''); d.msgs:SetJustifyH('LEFT'); d.msgs:SetFading(false)

  d.msgs:SetMaxLines(20); d.msgs:SetInsertMode('TOP')
  if d.msgs.SetSpacing then d.msgs:SetSpacing(4) end
  d.msgs:EnableMouseWheel(true)
  d.msgs:SetScript('OnMouseWheel', function(self, delta) if delta > 0 then self:ScrollUp() else self:ScrollDown() end end)
  d.msgBox = CreateFrame('Frame', nil, d); backdrop(d.msgBox, C.deep, 0.06)
  d.msgBox:SetPoint('TOPLEFT', d.msgs, 'TOPLEFT', -8, 6); d.msgBox:SetPoint('BOTTOMRIGHT', d.msgs, 'BOTTOMRIGHT', 8, -6)
  d.msgBox:SetFrameLevel(d:GetFrameLevel() + 1); d.msgs:SetFrameLevel(d:GetFrameLevel() + 2)

  d.btnA = button(d, 130, 28, '', 'ghost'); d.btnA:SetPoint('BOTTOMRIGHT', -150, 12)
  d.btnB = button(d, 130, 28, '', 'ghost'); d.btnB:SetPoint('BOTTOMRIGHT', -12, 12)
  BL.details = d
end

local function line(d, i)
  local fs = d.lines[i]
  if not fs then fs = text(d, 12); fs:SetWidth(392); d.lines[i] = fs end
  fs:Show()
  return fs
end

local durationMenu
local function showDurationMenu(anchor, e)
  durationMenu = durationMenu or CreateFrame('Frame', 'BlackListDurationMenu', UIParent, 'UIDropDownMenuTemplate')
  local items = {}
  for _, days in ipairs(BL.LADDER) do
    items[#items + 1] = { text = BL:DurationText(days), checked = (e.days == days), func = function() BL:SetDuration(e, days) end }
  end
  EasyMenu(items, durationMenu, anchor, 0, 0, 'MENU')
end

function BL:ShowDetails(e)
  local d = self.details
  if not d or not e or not self.db.entries[e.name:lower()] then if d then d:Hide() end; return end
  self.selected = e
  local ctx = e.ctx or {}
  d.avatar:SetPlayer(e.name, e.class)
  d.name:SetText(e.name); d.name:SetTextColor(classColor(e.class))
  if e.status == 'active' then
    d.info:SetText(e.days == 0 and 'Permanent' or (self:DurationText(e.days) .. ' · ' .. self:LeftText(e) .. ' left'))
  else
    d.info:SetText((e.endReason == 'released' and 'Released ' or 'Expired ') .. self:DateText(e.endedAt) .. ' · had ' .. self:DurationText(e.days))
  end

  local y = -72
  d.detHead:ClearAllPoints(); d.detHead:SetPoint('TOPLEFT', 14, y)
  d.blockedBy:ClearAllPoints(); d.blockedBy:SetPoint('TOPRIGHT', -14, y)
  d.blockedBy:SetText(self:BlockedByText(ctx))
  y = y - 18
  d.grid:ClearAllPoints(); d.grid:SetPoint('TOPLEFT', 14, y)
  d.detHead:SetText('Block type: |cffebebf2' .. self:BlockType(ctx) .. '|r')
  d.grid:SetRows(self:DetailRows(ctx, e))
  y = y - d.grid:GetHeight() - 12

  for _, fs in ipairs(d.lines) do fs:Hide() end
  local n = 0
  local function add(str, color, size)
    n = n + 1
    local fs = line(d, n)
    fs:SetFont(FONT, size or 12, ''); fs:SetTextColor(unpack(color or C.text)); fs:SetText(str)
    fs:ClearAllPoints(); fs:SetPoint('TOPLEFT', 14, y)
    y = y - (size or 12) - 6
  end
  if ctx.group and #ctx.group > 1 then
    add('Group at the time', C.sub, 11)
    for i, m in ipairs(ctx.group) do
      if i > 5 then add('and ' .. (#ctx.group - 5) .. ' more', C.sub); break end
      local r, g, b = classColor(m.class)
      local hex = ('|cff%02x%02x%02x'):format(r * 255, g * 255, b * 255)
      add(hex .. m.name .. '|r' .. (m.you and ' (you)' or '') .. (m.role and ('  |cffa3a3ad' .. m.role .. '|r') or ''))
    end
    y = y - 6
  end
  if e.prev and #e.prev > 0 then
    add(('Offense #%d. Before:'):format(e.offense or 1), C.warn, 11)
    for i, p in ipairs(e.prev) do
      if i > 2 then break end
      add(('%s · %s · %s'):format(self:DateText(p.addedAt), self:DurationText(p.days or 0), p.where or ''), C.sub)
    end
    y = y - 6
  end

  d.msgHead:ClearAllPoints(); d.msgHead:SetPoint('TOPLEFT', 14, y)
  d.msgHead:SetText(('Last %d messages'):format(self.MESSAGES_KEPT))
  d.msgTime:ClearAllPoints(); d.msgTime:SetPoint('TOPRIGHT', -14, y)
  y = y - 18 - 6
  d.msgs:ClearAllPoints(); d.msgs:SetPoint('TOPLEFT', 22, y)
  d.msgs:Clear()
  if e.messages and #e.messages > 0 then
    for _, m in ipairs(e.messages) do

      d.msgs:AddMessage(('|cff8a8a96[%s]|r |cff7fd8fb[%s]|r %s'):format(m.st or date('%H:%M', m.t or 0), m.ch or '?', m.msg or ''), C.text[1], C.text[2], C.text[3])
    end
  else
    d.msgs:AddMessage('Nothing they wrote was seen before the block.', C.sub[1], C.sub[2], C.sub[3])
  end
  y = y - d.msgs:GetHeight() - 6

  if e.status == 'active' then
    d.btnA:SetLabel('Change duration'); d.btnA:SetStyle('ghost')
    d.btnA:SetScript('OnClick', function(b) showDurationMenu(b, e) end)
    d.btnB:SetLabel('Release now'); d.btnB:SetStyle('ghost'); d.btnB.label:SetTextColor(0.56, 0.86, 0.62)
    d.btnB:SetScript('OnClick', function() BL:Release(e) end)
  else
    d.btnA:SetLabel('Block again'); d.btnA:SetStyle('danger')
    d.btnA:SetScript('OnClick', function() BL:RequestAdd(e.name) end)
    d.btnB:SetLabel('Delete now'); d.btnB:SetStyle('ghost')
    d.btnB:SetScript('OnClick', function() BL:Delete(e); d:Hide() end)
  end
  d:SetHeight(-y + 52)
  d:Show()
  if self.frame:IsShown() then

    for _, r in ipairs(self.frame.rows) do r.bg:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], (r.entry == e) and 0.10 or 0) end
  end
end

local function buildAdd()
  local a = CreateFrame('Frame', 'BlackListAddDialog', UIParent)

  a:SetSize(440, 300); a:SetPoint('CENTER', 0, 80); a:SetFrameStrata('FULLSCREEN_DIALOG'); a:SetToplevel(true)
  backdrop(a, C.bg); a:Hide()
  tinsert(UISpecialFrames, 'BlackListAddDialog')
  local head = CreateFrame('Frame', nil, a)
  head:SetPoint('TOPLEFT', 1, -1); head:SetPoint('TOPRIGHT', -1, -1); head:SetHeight(58)
  head.bg = head:CreateTexture(nil, 'BACKGROUND'); head.bg:SetAllPoints(); head.bg:SetColorTexture(unpack(C.chrome))
  makeMovable(a, head)
  a.avatar = avatar(head, 38); a.avatar:SetPoint('LEFT', 12, 0)
  a.name = text(head, 15); a.name:SetPoint('TOPLEFT', a.avatar, 'TOPRIGHT', 10, -2)
  a.sub = text(head, 11, C.sub); a.sub:SetPoint('BOTTOMLEFT', a.avatar, 'BOTTOMRIGHT', 10, 2)

  local how = text(a, 11, C.sub); how:SetPoint('TOPLEFT', 16, -72); how:SetText('How long?')
  local seg = CreateFrame('Frame', nil, a); seg:SetSize(4 * 88 + 6, 30); seg:SetPoint('TOPLEFT', 14, -90); backdrop(seg, C.deep, 0)
  a.segs = {}
  for i, days in ipairs(BL.LADDER) do
    local b = button(seg, 88, 24, BL:DurationText(days), 'seg')
    b:SetPoint('LEFT', 3 + (i - 1) * 88, 0)
    b.days = days
    b:SetScript('OnClick', function(self) a.days = self.days; BL:RefreshAddSegs() end)
    a.segs[i] = b
  end

  a.det = text(a, 11, C.sub); a.det:SetPoint('TOPLEFT', 16, -132); a.det:SetText('Details')
  a.grid = detailGrid(a, 410); a.grid:SetPoint('TOPLEFT', 14, -150)

  a.cancel = button(a, 90, 28, 'Cancel', 'ghost'); a.cancel:SetPoint('BOTTOMRIGHT', -120, 12)
  a.cancel:SetScript('OnClick', function() a:Hide() end)
  a.block = button(a, 100, 28, 'Block', 'danger'); a.block:SetPoint('BOTTOMRIGHT', -14, 12)
  a.block:SetScript('OnClick', function()
    BL:Add(a.full, a.unit, a.days, a.source, a.ctx)
    a:Hide()
  end)
  BL.addFrame = a
end

function BL:RefreshAddSegs()
  local a = self.addFrame
  for _, b in ipairs(a.segs) do
    b:SetStyle(b.days == a.days and 'accent' or 'seg')
    if b.days == 0 and b.days ~= a.days then b.label:SetTextColor(1, 0.6, 0.6) end
    if a.repeatOffense and b.days ~= a.days then b.label:SetTextColor(0.35, 0.35, 0.4) end
    b:SetEnabled(not a.repeatOffense)
  end
  a.block:SetLabel(a.repeatOffense and ('Block ' .. self:DurationText(a.days)) or 'Block')
  a.block:SetWidth(a.repeatOffense and 130 or 100)
end

function BL:RefreshAddDetails(ctx)
  local a = self.addFrame
  if not a or not a:IsShown() or a.ctx ~= ctx then return end
  if ctx.class then a.avatar:SetPlayer(a.full, ctx.class); a.name:SetTextColor(classColor(ctx.class)) end
  a.grid:SetRows(self:DetailRows(ctx))
  a:SetHeight(150 + a.grid:GetHeight() + 56)
end

function BL:RequestAdd(name, unit, source)
  local full = self:FullName(name)
  if not full then self:Print('Usage: /bl add Name-Realm (or target someone and use /bl add).'); return end
  if self:IsBlocked(full) then self:Print(full .. ' is already on your BlackList.'); return end
  unit = unit or self:FindUnit(full)
  if unit then full = self:UnitFullName(unit) or full end
  if self.settings.quickBlock then self:Add(full, unit, nil, source); return end
  local a = self.addFrame
  local days, offense, forced = self:ProposedDays(full)
  a.full, a.unit, a.days, a.repeatOffense, a.source = full, unit, days, forced, source
  local ctx = self:CaptureContext(full, unit, source)
  a.ctx = ctx

  if not unit then self:LookupWho(full, ctx) end
  local old = self:Get(full)
  local class = ctx.class or (old and old.class)
  a.avatar:SetPlayer(full, class)
  a.name:SetText(full); a.name:SetTextColor(classColor(class))
  if a.repeatOffense then
    a.sub:SetText(('|cffffb84dRepeat offender · offense #%d|r · last time %s'):format(offense, self:DurationText(old.days)))
  else
    a.sub:SetText('Add to BlackList')
  end
  a.det:SetText('Block type: |cffebebf2' .. self:BlockType(ctx) .. '|r')
  a.grid:SetRows(self:DetailRows(ctx))
  a:SetHeight(150 + a.grid:GetHeight() + 56)
  self:RefreshAddSegs()
  a:Show(); a:Raise()
end

StaticPopupDialogs.BLACKLIST_ADD_NAME = {
  text = 'Add to BlackList\nName-Realm (the realm can be left out for your own realm):',
  button1 = ACCEPT, button2 = CANCEL, hasEditBox = true, maxLetters = 64,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
  OnAccept = function(self) BL:RequestAdd(self.editBox:GetText()) end,
  EditBoxOnEnterPressed = function(self) BL:RequestAdd(self:GetText()); self:GetParent():Hide() end,
  EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
  OnShow = function(self) self.editBox:SetText(''); self.editBox:SetFocus() end,
}

local function buildToast()
  local t = CreateFrame('Frame', 'BlackListToast', UIParent)
  t:SetSize(320, 60); t:SetPoint('TOP', 0, -150); t:SetFrameStrata('FULLSCREEN_DIALOG')
  t:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
  t:SetBackdropColor(unpack(C.chrome)); t:SetBackdropBorderColor(C.danger[1], C.danger[2], C.danger[3], 0.7)
  t:Hide()
  t.avatar = avatar(t, 36); t.avatar:SetPoint('LEFT', 12, 0)
  t.title = text(t, 13, { 1, 0.6, 0.6 }); t.title:SetPoint('TOPLEFT', t.avatar, 'TOPRIGHT', 10, 0)
  t.body = text(t, 12); t.body:SetPoint('BOTTOMLEFT', t.avatar, 'BOTTOMRIGHT', 10, 0); t.body:SetWidth(250)
  BL.toast = t
end

function BL:ShowToast(full, title, body)
  local t = self.toast
  if not t then return end
  local e = self:Get(full)
  t.avatar:SetPlayer(full, e and e.class)
  t.title:SetText(title); t.body:SetText(body)
  t.token = (t.token or 0) + 1
  local token = t.token
  UIFrameFadeRemoveFrame(t); t:SetAlpha(1); t:Show()
  C_Timer.After(4, function()
    if t.token == token then UIFrameFadeOut(t, 0.6, 1, 0); C_Timer.After(0.65, function() if t.token == token then t:Hide() end end) end
  end)
end

local MENUS = { PLAYER = true, PARTY = true, RAID_PLAYER = true, RAID = true, FRIEND = true, CHAT_ROSTER = true, TARGET = true, FOCUS = true, ARENAENEMY = false }

local function installMenu()
  if type(UnitPopup_ShowMenu) ~= 'function' then return end
  hooksecurefunc('UnitPopup_ShowMenu', function(dropdownMenu, which, unit, name)
    if UIDROPDOWNMENU_MENU_LEVEL ~= 1 or not MENUS[which] then return end
    local full
    if unit and UnitIsPlayer(unit) then full = BL:UnitFullName(unit)
    elseif name then full = BL:FullName(name, dropdownMenu and dropdownMenu.server) end
    if not full or full:lower() == (BL:MyFullName() or ''):lower() then return end
    local label, action
    if BL:IsBlocked(full) then
      label = '|cffff5a5aOn your BlackList|r'
      action = function() BL.frame:Show(); BL:Refresh(); BL:ShowDetails(BL:Get(full)) end
    else
      label = 'Add to BlackList'

      local source = (dropdownMenu and (dropdownMenu.lineID or dropdownMenu.chatType)) and 'chat' or (unit and 'target' or 'menu')
      action = function() BL:RequestAdd(full, unit, source) end
    end
    local list = DropDownList1
    local n = list and list.numButtons or 0

    for i = 1, n do
      local b = _G['DropDownList1Button' .. i]
      if b and b.value == 'IGNORE' then
        b:SetText(label); b.value = 'BLACKLIST'
        b.func = function() action(); CloseDropDownMenus() end
        return
      end
    end

    local info = UIDropDownMenu_CreateInfo()
    info.notCheckable = true
    info.text, info.func = label, action
    UIDropDownMenu_AddButton(info, 1)
    n = list.numButtons
    local after = 1
    for i = 1, n - 1 do
      local b = _G['DropDownList1Button' .. i]
      if b and b.value == 'OTHER_SUBSECTION_TITLE' then after = i; break end
    end
    local slot = after + 1
    if slot >= n then return end
    local step = UIDROPDOWNMENU_BUTTON_HEIGHT or 16
    local ours = _G['DropDownList1Button' .. n]
    local p, rel, rp, x, y = _G['DropDownList1Button' .. slot]:GetPoint(1)
    for i = n - 1, slot, -1 do
      local b = _G['DropDownList1Button' .. i]
      local bp, brel, brp, bx, by = b:GetPoint(1)
      if bp then b:ClearAllPoints(); b:SetPoint(bp, brel, brp, bx, by - step) end
    end
    if p then ours:ClearAllPoints(); ours:SetPoint(p, rel, rp, x, y) end
  end)
end

local function buildMinimap()
  if not Minimap then return end
  local b = CreateFrame('Button', 'BlackListMinimapButton', Minimap)
  b:SetSize(32, 32); b:SetFrameStrata('MEDIUM'); b:SetFrameLevel(Minimap:GetFrameLevel() + 8)
  local icon = b:CreateTexture(nil, 'BACKGROUND'); icon:SetTexture('Interface\\Icons\\Spell_Holy_Silence')
  icon:SetSize(20, 20); icon:SetPoint('TOPLEFT', 7, -6); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local border = b:CreateTexture(nil, 'OVERLAY'); border:SetTexture('Interface\\Minimap\\MiniMap-TrackingBorder')
  border:SetSize(54, 54); border:SetPoint('TOPLEFT')
  b:SetHighlightTexture('Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight', 'ADD')
  local function place()
    local angle = math.rad(BL.settings.minimapAngle or 200)
    local x, y = math.cos(angle), math.sin(angle)
    if GetMinimapShape and GetMinimapShape() == 'SQUARE' then local n = math.max(math.abs(x), math.abs(y)); x, y = x / n, y / n end
    b:ClearAllPoints(); b:SetPoint('CENTER', Minimap, 'CENTER', x * (Minimap:GetWidth() / 2 + 4), y * (Minimap:GetHeight() / 2 + 4))
  end
  b:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
  b:RegisterForDrag('LeftButton')
  b:SetScript('OnClick', function(_, which) if which == 'RightButton' then BL:ToggleSettings() else BL:Toggle() end end)
  b:SetScript('OnDragStart', function(self)
    self:SetScript('OnUpdate', function()
      local mx, my = Minimap:GetCenter(); local cx, cy = GetCursorPosition(); local s = Minimap:GetEffectiveScale()
      BL.settings.minimapAngle = math.deg(math.atan2(cy / s - my, cx / s - mx)); place()
    end)
  end)
  b:SetScript('OnDragStop', function(self) self:SetScript('OnUpdate', nil) end)
  b:SetScript('OnEnter', function(self)
    GameTooltip:SetOwner(self, 'ANCHOR_LEFT'); GameTooltip:SetText('BlackList')
    GameTooltip:AddLine('Left-click: open the list', 1, 1, 1)
    GameTooltip:AddLine('Right-click: settings', 1, 1, 1)
    GameTooltip:AddLine('Drag: move around the minimap', 0.6, 0.8, 0.9)
    GameTooltip:Show()
  end)
  b:SetScript('OnLeave', function() GameTooltip:Hide() end)
  place()
  BL.minimapButton = b
  b:SetShown(BL.settings.minimap)
end

function BL:InstallUI()
  buildMain(); buildDetails(); buildAdd(); buildToast(); installMenu(); buildMinimap()
  if self.BuildSettings then self:BuildSettings() end
end
