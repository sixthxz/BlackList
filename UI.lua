local ADDON, BL = ...
local L = BL.L

local WHITE = 'Interface\\Buttons\\WHITE8x8'
-- Our own antialiased circles (Media/circleN.tga): each corner uses the size closest to its radius,
-- so WoW barely scales it and the edge stays smooth.
local MEDIA = 'Interface\\AddOns\\' .. ADDON .. '\\Media\\'
local CIRCLE = MEDIA .. 'circle64'
local function circleFor(r) return MEDIA .. (r <= 5 and 'circle8' or r <= 20 and 'circle32' or 'circle64') end
BL.CIRCLE = CIRCLE
BL.CircleFor = circleFor
local GEAR = 'Interface\\WorldMap\\Gear_64Grey'
local C = {
  -- Vetted is red: crimson accent, near-black panels with a faint warm tint.
  bg = { 0.078, 0.063, 0.067, 1 }, chrome = { 0.10, 0.075, 0.08, 1 }, deep = { 0.06, 0.047, 0.05, 1 },
  card = { 0.11, 0.085, 0.09, 1 }, input = { 0.22, 0.155, 0.165, 1 }, well = { 0.07, 0.055, 0.058, 1 },
  accent = { 0.84, 0.20, 0.25 }, text = { 0.94, 0.92, 0.92 }, sub = { 0.68, 0.64, 0.65 },
  danger = { 0.72, 0.23, 0.23 }, warn = { 1, 0.72, 0.30 }, good = { 0.56, 0.86, 0.62 },
}
BL.COLORS = C
local ROWS, ROW_H = 6, 50
local HEAD_H, LIST_TOP = 54, 148

-- Rounded rectangle made of 4 quarter circles and 3 strips that never overlap,
-- so a translucent color stays even. corners = { tl, tr, bl, br } (default: all round).
local QUARTER = { { 0, 0.5, 0, 0.5 }, { 0.5, 1, 0, 0.5 }, { 0, 0.5, 0.5, 1 }, { 0.5, 1, 0.5, 1 } }
local function round(owner, r, layer, sub, inset, corners, anchor)
  anchor, inset = anchor or owner, inset or 0
  local o = { parts = {} }
  local function piece(isRound)
    local t = owner:CreateTexture(nil, layer or 'BACKGROUND', nil, sub or 0)
    t:SetTexture(isRound and circleFor(r) or WHITE)
    o.parts[#o.parts + 1] = t
    return t
  end
  local i = inset
  local at = { { 'TOPLEFT', i, -i }, { 'TOPRIGHT', -i, -i }, { 'BOTTOMLEFT', i, i }, { 'BOTTOMRIGHT', -i, i } }
  for k = 1, 4 do
    local isRound = not corners or corners[k]
    local t = piece(isRound)
    t:SetSize(r, r); t:SetPoint(at[k][1], anchor, at[k][1], at[k][2], at[k][3])
    if isRound then t:SetTexCoord(unpack(QUARTER[k])) end
  end
  local top = piece(); top:SetPoint('TOPLEFT', anchor, 'TOPLEFT', i + r, -i); top:SetPoint('BOTTOMRIGHT', anchor, 'TOPRIGHT', -i - r, -i - r)
  local bot = piece(); bot:SetPoint('TOPLEFT', anchor, 'BOTTOMLEFT', i + r, i + r); bot:SetPoint('BOTTOMRIGHT', anchor, 'BOTTOMRIGHT', -i - r, i)
  local mid = piece(); mid:SetPoint('TOPLEFT', anchor, 'TOPLEFT', i, -i - r); mid:SetPoint('BOTTOMRIGHT', anchor, 'BOTTOMRIGHT', -i, i + r)
  function o:SetColor(cr, cg, cb, ca) for _, t in ipairs(self.parts) do t:SetVertexColor(cr, cg, cb, ca or 1) end end
  function o:SetShown(v) for _, t in ipairs(self.parts) do t:SetShown(v) end end
  return o
end
BL.Round = round

-- Window body: 1px light edge and a filled rounded rect inside it.
local function panel(f, r, color, edge)
  f.edge = round(f, r, 'BACKGROUND', -8); f.edge:SetColor(unpack(edge or { 1, 1, 1, 0.10 }))
  f.fill = round(f, r - 1, 'BACKGROUND', -7, 1); f.fill:SetColor(unpack(color or C.bg))
end
BL.Panel = panel

-- Header or footer bar of a panel: only its outer corners are round, with a hairline on the inner side.
local function bar(f, h, r, where)
  local b = CreateFrame('Frame', nil, f)
  local top = where ~= 'bottom'
  b:SetPoint(top and 'TOPLEFT' or 'BOTTOMLEFT'); b:SetPoint(top and 'TOPRIGHT' or 'BOTTOMRIGHT'); b:SetHeight(h)
  b.fill = round(b, r - 1, 'BACKGROUND', 0, 1, top and { true, true, false, false } or { false, false, true, true })
  b.fill:SetColor(unpack(C.chrome))
  b.line = b:CreateTexture(nil, 'BORDER'); b.line:SetHeight(1); b.line:SetColorTexture(1, 1, 1, 0.08)
  b.line:SetPoint(top and 'BOTTOMLEFT' or 'TOPLEFT', 1, 0); b.line:SetPoint(top and 'BOTTOMRIGHT' or 'TOPRIGHT', -1, 0)
  return b
end
BL.Bar = bar

local function text(parent, size, color, justify)
  local fs = parent:CreateFontString(nil, 'OVERLAY')
  fs:SetFont(BL.font, size or 12, '')
  fs:SetTextColor(unpack(color or C.text))
  fs:SetJustifyH(justify or 'LEFT')
  fs:SetWordWrap(false)
  -- The game's Cyrillic font has no "·" and draws "?": a dash in its place.
  if BL.language == 'ruRU' then
    local set = fs.SetText
    fs.SetText = function(self, t)
      if type(t) == 'string' then t = t:gsub('·', '-') end
      set(self, t)
    end
  end
  return fs
end
BL.Text = text

local function classColor(token)
  local c = token and (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS)[token]
  if c then return c.r, c.g, c.b end
  return C.text[1], C.text[2], C.text[3]
end
BL.ClassColor = classColor

-- Fill color and label color per style; the second fill is the hover tint.
local STYLES = {
  accent = { { C.accent[1], C.accent[2], C.accent[3], 1 }, { 0.02, 0.07, 0.10 }, { 0.30, 0.78, 0.98, 1 } },
  danger = { { C.danger[1], C.danger[2], C.danger[3], 1 }, { 1, 1, 1 }, { 0.80, 0.30, 0.30, 1 } },
  good = { { 0.25, 0.68, 0.33, 0.18 }, C.good, { 0.25, 0.68, 0.33, 0.28 } },
  input = { C.input, C.text, { 0.21, 0.23, 0.31, 1 } },
  seg = { { 0, 0, 0, 0 }, C.sub, { 1, 1, 1, 0.05 } },
  ghost = { { 1, 1, 1, 0.06 }, C.text, { 1, 1, 1, 0.11 } },
  current = { { C.accent[1], C.accent[2], C.accent[3], 0.16 }, { 0.50, 0.85, 0.98 }, { C.accent[1], C.accent[2], C.accent[3], 0.22 } },
}

local function button(parent, w, h, label, style, radius)
  local b = CreateFrame('Button', nil, parent)
  b:SetSize(w, h)
  b.fill = round(b, radius or 10, 'BACKGROUND', 0)
  b.label = text(b, 13, C.text, 'CENTER')
  b.label:SetPoint('CENTER')
  -- Translations can be longer than the English: the text gets a little smaller, and then goes on
  -- to a second line where the button has the height for it.
  local function fit()
    local room = b:GetWidth() - (b.pad or 10)
    local tall = b:GetHeight() >= 30
    b.label:SetWidth(0)
    for size = 13, tall and 11 or 9, -1 do
      b.label:SetFont(b.font or BL.font, size, '')
      if b.label:GetStringWidth() <= room then return end
    end
    if tall then b.label:SetWidth(room); b.label:SetWordWrap(true) end
  end
  b.label:SetText(label or ''); fit()
  function b:SetStyle(s)
    self.style = STYLES[s] and s or 'ghost'
    local st = STYLES[self.style]
    self.fill:SetColor(unpack(st[1])); self.label:SetTextColor(unpack(st[2]))
  end
  b:SetStyle(style)
  b:SetScript('OnEnter', function(self) if self:IsEnabled() then self.fill:SetColor(unpack(STYLES[self.style][3])) end end)
  b:SetScript('OnLeave', function(self) self.fill:SetColor(unpack(STYLES[self.style][1])) end)
  function b:SetLabel(t) self.label:SetText(t); fit() end
  return b
end
BL.Button = button

-- Pill-shaped segmented control: a deep track with one pill per option.
local function segmented(parent, labels, w, h, pad)
  pad = pad or 3
  local seg = CreateFrame('Frame', nil, parent)
  seg:SetSize(#labels * w + (#labels - 1) * 2 + pad * 2, h + pad * 2)
  seg.fill = round(seg, (h + pad * 2) / 2, 'BACKGROUND', 0); seg.fill:SetColor(unpack(C.deep))
  seg.buttons = {}
  for i, l in ipairs(labels) do
    local b = button(seg, w, h, l, 'seg', h / 2)
    b:SetPoint('LEFT', pad + (i - 1) * (w + 2), 0)
    seg.buttons[i] = b
  end
  return seg
end
BL.Segmented = segmented

local function avatar(parent, size)
  local a = CreateFrame('Frame', nil, parent)
  a:SetSize(size, size)
  a.disc = a:CreateTexture(nil, 'ARTWORK')
  a.disc:SetAllPoints()

  a.disc:SetTexture(circleFor(size / 2))
  a.letter = text(a, math.floor(size * 0.41), C.text, 'CENTER')
  a.letter:SetPoint('CENTER', 0, 0)
  function a:SetPlayer(name, class)
    local r, g, b = classColor(class)
    self.disc:SetVertexColor(r, g, b, 0.22)
    self.letter:SetTextColor(r, g, b)
    self.letter:SetText(name and name:sub(1, 1):upper() or '?')
  end
  return a
end
BL.Avatar = avatar

-- Round 30px header buttons, like the storyboard's gear and close.
local function closeButton(parent, onClick)
  local b = button(parent, 30, 30, '', 'ghost', 15)
  b.icon = b:CreateTexture(nil, 'ARTWORK'); b.icon:SetSize(16, 16); b.icon:SetPoint('CENTER')
  b.icon:SetTexture(MEDIA .. 'close'); b.icon:SetVertexColor(unpack(C.sub))
  b:SetScript('OnClick', onClick)
  return b
end
BL.CloseButton = closeButton

local function gearButton(parent, onClick)
  local b = button(parent, 30, 30, '', 'ghost', 15)
  b.icon = b:CreateTexture(nil, 'ARTWORK'); b.icon:SetSize(18, 18); b.icon:SetPoint('CENTER')
  b.icon:SetTexture(GEAR); b.icon:SetDesaturated(true); b.icon:SetVertexColor(0.80, 0.80, 0.85)
  b:SetScript('OnClick', onClick)
  b:HookScript('OnEnter', function(self) GameTooltip:SetOwner(self, 'ANCHOR_BOTTOM'); GameTooltip:SetText(L['Settings']); GameTooltip:Show() end)
  b:HookScript('OnLeave', function() GameTooltip:Hide() end)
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
  box.fill = round(box, 10, 'BACKGROUND', 0); box.fill:SetColor(unpack(C.card))
  box.cells = {}
  local colW = math.floor((width - 20) / 2)

  function box:SetRows(rows)
    for i, r in ipairs(rows) do
      local fs = self.cells[i]
      if not fs then
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        fs = text(self, 12); fs:SetWidth(colW - 8)
        fs:SetPoint('TOPLEFT', 12 + col * colW, -10 - row * 22)
        self.cells[i] = fs
      end
      fs:SetText('|cffa3a3ad' .. r[1] .. '|r  ' .. (r[2] or '-')); fs:Show()
    end
    for i = #rows + 1, #self.cells do self.cells[i]:Hide() end
    self:SetHeight(math.ceil(#rows / 2) * 22 + 16)
  end
  return box
end

BL.view, BL.filter, BL.section = 'active', '', 'mythic'

local function buildMain()
  local W = 440
  local f = CreateFrame('Frame', 'VettedFrame', UIParent)
  f:SetSize(W, LIST_TOP + ROWS * ROW_H + 8)
  f:SetPoint('CENTER', -120, 40)
  f:SetFrameStrata('DIALOG'); f:SetToplevel(true) -- a click brings it in front of Settings and the guide
  panel(f, 14)
  f:Hide()
  tinsert(UISpecialFrames, 'VettedFrame')

  local head = bar(f, HEAD_H, 14)
  makeMovable(f, head)
  -- The VT mark before the name, as on the minimap button.
  local mark = head:CreateTexture(nil, 'ARTWORK')
  mark:SetTexture('Interface\\AddOns\\' .. ADDON .. '\\Media\\icon64'); mark:SetSize(22, 22); mark:SetPoint('LEFT', 12, 0)
  local title = text(head, 16, C.text); title:SetPoint('LEFT', mark, 'RIGHT', 8, 0); title:SetText('Vetted')

  -- Sections: the BlackList, your own Mythic+ record, and the guide.
  local sections = segmented(head, { L['Mythic+'], 'BlackList', L['Guide'] }, 80, 26)
  sections:SetPoint('LEFT', title, 'RIGHT', 12, 0)
  f.sections = sections.buttons
  for i, key in ipairs({ 'mythic', 'blacklist', 'guide' }) do
    f.sections[i].section = key
    f.sections[i]:SetScript('OnClick', function() BL.section = key; BL:Refresh() end)
  end

  -- The BlackList section.
  local blp = CreateFrame('Frame', nil, f); blp:SetAllPoints()
  f.pages = { blacklist = blp }
  local seg = segmented(blp, { L['Active'], L['Expired'] }, 92, 26)
  seg:SetPoint('TOPLEFT', 14, -(HEAD_H + 10))
  f.tabActive, f.tabExpired = seg.buttons[1], seg.buttons[2]
  f.tabActive:SetScript('OnClick', function() BL.view = 'active'; BL.offset = 0; BL:Refresh() end)
  f.tabExpired:SetScript('OnClick', function() BL.view = 'expired'; BL.offset = 0; BL:Refresh() end)

  local close = closeButton(head, function() f:Hide() end); close:SetPoint('RIGHT', -12, 0)
  local gear = gearButton(head, function() BL:ToggleSettings(BL.section == 'blacklist' and 'blacklist' or 'mythic') end); gear:SetPoint('RIGHT', close, 'LEFT', -6, 0)

  local search = CreateFrame('EditBox', nil, blp)
  search:SetHeight(32); search:SetPoint('TOPLEFT', 16, -(HEAD_H + 52)); search:SetPoint('RIGHT', -16, 0)
  search.fill = round(search, 10, 'BACKGROUND', 0); search.fill:SetColor(unpack(C.input))
  search:SetFont(BL.font, 13, ''); search:SetTextColor(unpack(C.text)); search:SetTextInsets(12, 12, 0, 0)
  search:SetAutoFocus(false)
  search.hint = text(search, 13, C.sub); search.hint:SetPoint('LEFT', 12, 0); search.hint:SetText(L['Search name or realm'])
  search:SetScript('OnTextChanged', function(self)
    self.hint:SetShown(self:GetText() == '')
    BL.filter = self:GetText(); BL.offset = 0; BL:Refresh()
  end)
  search:SetScript('OnEscapePressed', function(self) self:ClearFocus() end)
  search:SetScript('OnEnterPressed', function(self) self:ClearFocus() end)
  local byName = button(blp, 92, 32, L['+ By name'], 'ghost'); byName:SetPoint('TOPRIGHT', -16, -(HEAD_H + 8))
  byName:SetScript('OnClick', function() StaticPopup_Show('BLACKLIST_ADD_NAME') end)
  local byTarget = button(blp, 84, 32, L['+ Target'], 'accent'); byTarget:SetPoint('RIGHT', byName, 'LEFT', -8, 0)
  byTarget:SetScript('OnClick', function()
    local full = BL:UnitFullName('target')
    if not full then BL:Print(L['Target a player first.']); return end
    BL:RequestAdd(full, 'target', 'target')
  end)

  local scroll = CreateFrame('ScrollFrame', 'VettedScroll', blp, 'FauxScrollFrameTemplate')
  scroll:SetPoint('TOPLEFT', 8, -LIST_TOP); scroll:SetPoint('BOTTOMRIGHT', -20, 8)
  scroll:SetScript('OnVerticalScroll', function(self, offset)
    FauxScrollFrame_OnVerticalScroll(self, offset, ROW_H, function() BL:Refresh() end)
  end)
  -- Thin rounded scrollbar instead of Blizzard's arrows and gold thumb.
  local sb = _G.VettedScrollScrollBar
  for _, n in ipairs({ 'ScrollUpButton', 'ScrollDownButton' }) do
    local arrow = _G['VettedScrollScrollBar' .. n]
    if arrow then arrow:Hide(); arrow:SetScript('OnShow', arrow.Hide) end
  end
  sb:ClearAllPoints(); sb:SetPoint('TOPRIGHT', f, 'TOPRIGHT', -8, -LIST_TOP); sb:SetPoint('BOTTOMRIGHT', f, 'BOTTOMRIGHT', -8, 8)
  sb:SetWidth(6)
  sb.track = round(sb, 3, 'BACKGROUND', 0); sb.track:SetColor(1, 1, 1, 0.05)
  local thumb = sb:GetThumbTexture()
  thumb:SetTexture(WHITE); thumb:SetVertexColor(1, 1, 1, 0); thumb:SetWidth(6)
  sb.knob = round(sb, 3, 'ARTWORK', 0, 0, nil, thumb); sb.knob:SetColor(1, 1, 1, 0.28)
  f.thumb = thumb
  f.scroll = scroll
  f.rows = {}
  local rowW = W - 8 - 6 - 6 - 8
  for i = 1, ROWS do
    local r = CreateFrame('Button', nil, blp)
    r:SetSize(rowW, ROW_H)
    r:SetPoint('TOPLEFT', 8, -LIST_TOP - (i - 1) * ROW_H)
    r.bg = round(r, 10, 'BACKGROUND', 0); r.bg:SetColor(1, 1, 1, 0)
    r.hover = round(r, 10, 'BACKGROUND', 1); r.hover:SetColor(1, 1, 1, 0.05); r.hover:SetShown(false)
    r:SetScript('OnEnter', function(self) self.hover:SetShown(true) end)
    r:SetScript('OnLeave', function(self) self.hover:SetShown(false) end)
    r.avatar = avatar(r, 34); r.avatar:SetPoint('LEFT', 10, 0)
    r.name = text(r, 14); r.name:SetPoint('TOPLEFT', r.avatar, 'TOPRIGHT', 12, -1)
    r.sub = text(r, 12, C.sub); r.sub:SetPoint('BOTTOMLEFT', r.avatar, 'BOTTOMRIGHT', 12, 1); r.sub:SetWidth(rowW - 160)
    r.pill = CreateFrame('Frame', nil, r); r.pill:SetSize(80, 22); r.pill:SetPoint('RIGHT', -10, 0)
    r.pill.fill = round(r.pill, 11, 'BACKGROUND', 0); r.pill.fill:SetColor(1, 1, 1, 0.07)
    r.left = text(r.pill, 12, C.text, 'CENTER'); r.left:SetPoint('CENTER')
    r:SetFrameLevel(scroll:GetFrameLevel() + 2)
    r:SetScript('OnClick', function(self) if self.entry then BL:ShowDetails(self.entry) end end)
    f.rows[i] = r
  end
  f.empty = text(blp, 13, C.sub, 'CENTER'); f.empty:SetPoint('TOP', 0, -(LIST_TOP + 40))
  BL.frame = f
end

function BL:Refresh()
  local f = self.frame
  if f and f:IsShown() then
    local section = self.section or 'mythic'
    for _, b in ipairs(f.sections) do b:SetStyle(b.section == section and 'accent' or 'seg') end
    for key, page in pairs(f.pages) do page:SetShown(key == section) end
    if section ~= 'blacklist' and self.RefreshMenuPage then self:RefreshMenuPage(section) end
  end
  if f and f:IsShown() and self.section == 'blacklist' then
    f.tabActive:SetLabel(L['Active'] .. ' ' .. self:Count('active'))
    f.tabExpired:SetLabel(L['Expired'] .. ' ' .. self:Count('expired'))
    f.tabActive:SetStyle(self.view == 'active' and 'accent' or 'seg')
    f.tabExpired:SetStyle(self.view == 'expired' and 'accent' or 'seg')
    local list = self:Entries(self.view, self.filter)
    FauxScrollFrame_Update(f.scroll, #list, ROWS, ROW_H)
    f.thumb:SetHeight(math.max(24, ROWS * ROW_H * ROWS / math.max(#list, ROWS)))
    local offset = FauxScrollFrame_GetOffset(f.scroll)
    for i, r in ipairs(f.rows) do
      local e = list[offset + i]
      r.entry = e
      if e then
        r.avatar:SetPlayer(e.name, e.class)
        r.name:SetText(e.name); r.name:SetTextColor(classColor(e.class))
        if e.status == 'active' then
          -- The year only when it is another: the entry has the whole date.
          r.sub:SetText(self:DateText(e.addedAt, true, date('%Y', e.addedAt) == date('%Y')) .. ' · ' .. where(e))
          r.left:SetText(self:LeftText(e))
          if e.days == 0 then r.pill.fill:SetColor(0.86, 0.24, 0.24, 0.22); r.left:SetTextColor(1, 0.60, 0.60)
          else r.pill.fill:SetColor(1, 1, 1, 0.07); r.left:SetTextColor(unpack(C.text)) end
        else
          local how = e.endReason == 'released' and L['Released %s · had %s'] or L['Ended %s · had %s']
          r.sub:SetText(how:format(self:DateText(e.endedAt), self:DurationText(e.days)))
          local left = math.max(0, math.ceil(((e.endedAt or 0) + (self.settings.expiredKeepDays or 90) * self.DAY - time()) / self.DAY))
          r.left:SetText((L['deleted in %dd']):format(left)); r.left:SetTextColor(unpack(C.sub))
          r.pill.fill:SetColor(1, 1, 1, 0.04)
        end
        r.pill:SetWidth(math.ceil(r.left:GetStringWidth()) + 22)
        -- All the room up to the pill, and a little smaller for a long place.
        local room = r:GetWidth() - 56 - r.pill:GetWidth() - 18
        r.sub:SetWidth(0)
        for size = 12, 10, -1 do
          r.sub:SetFont(BL.font, size, '')
          if r.sub:GetStringWidth() <= room then break end
        end
        r.sub:SetWidth(room)
        r.bg:SetColor(C.accent[1], C.accent[2], C.accent[3], (self.selected == e) and 0.10 or 0)
        r:Show()
      else
        r:Hide()
      end
    end
    f.empty:SetText(#list == 0 and (self.filter ~= '' and L['Nobody matches.'] or (self.view == 'active' and L['Nobody on your BlackList.'] or L['No expired entries.'])) or '')
  end
  if self.details and self.details:IsShown() then self:ShowDetails(self.selected) end
  if self.settingsFrame and self.settingsFrame:IsShown() and self.RefreshSettings then self:RefreshSettings() end
end

-- A game tooltip used as part of a window (your record, the guide's examples). Tooltips draw in
-- their own layer, above every window, so it would show through Settings or the guide when they
-- open on top. It is kept in its window's layer instead, just above it; the game can put a tooltip
-- back in its layer when it shows, so this is done again every time.
function BL:EmbedTip(tip, host)
  local function sink(s)
    s:SetFrameStrata(host:GetFrameStrata())
    s:SetFrameLevel(host:GetFrameLevel() + 10)
  end
  sink(tip)
  tip:HookScript('OnShow', sink)
  hooksecurefunc(tip, 'SetOwner', sink) -- SetOwner can reset it too
end

-- section: 'mythic', 'blacklist' or 'guide' opens the window there (or closes it if it is already
-- open there); without one it opens or closes on the section last seen.
function BL:Toggle(section)
  local f = self.frame
  if not f then return end
  -- Opened while it is being drawn unseen after login: just show it.
  local warming = self.warming
  if warming then self.warming = nil; f:SetAlpha(1) end
  if f:IsShown() and not warming and (not section or section == self.section) then f:Hide(); return end
  if section then self.section = section end
  f:Show(); f:Raise(); self:Refresh()
end

local buildDurationMenu -- defined below, used by buildDetails

local function buildDetails()
  local d = CreateFrame('Frame', 'VettedDetails', BL.frame)
  d:SetSize(420, 500)
  d:SetPoint('TOPLEFT', BL.frame, 'TOPRIGHT', 6, 0)
  panel(d, 14)
  d:Hide()
  local head = bar(d, 64, 14)
  d.avatar = avatar(head, 40); d.avatar:SetPoint('LEFT', 16, 0)
  d.name = text(head, 16); d.name:SetPoint('TOPLEFT', d.avatar, 'TOPRIGHT', 12, -2)
  d.name:SetWidth(300)

  d.info = text(head, 12, C.sub); d.info:SetPoint('BOTTOMLEFT', d.avatar, 'BOTTOMRIGHT', 12, 2); d.info:SetWidth(300)
  local close = closeButton(head, function() d:Hide(); BL.selected = nil; BL:Refresh() end); close:SetPoint('RIGHT', -12, 0)
  d.foot = bar(d, 56, 14, 'bottom')

  d.blockedBy = text(d, 11, C.sub, 'RIGHT'); d.blockedBy:SetWidth(320)
  d.detHead = text(d, 11, C.sub); d.detHead:SetText(L['Details'])
  d.grid = detailGrid(d, 392)
  d.lines = {}
  d.msgHead = text(d, 11, C.sub)
  d.msgTime = text(d, 11, C.sub, 'RIGHT'); d.msgTime:SetText(L['server time'])
  d.msgs = CreateFrame('ScrollingMessageFrame', nil, d)
  d.msgs:SetSize(376, 120)
  d.msgs:SetFont(BL.font, 12, ''); d.msgs:SetJustifyH('LEFT'); d.msgs:SetFading(false)

  d.msgs:SetMaxLines(20); d.msgs:SetInsertMode('TOP')
  if d.msgs.SetSpacing then d.msgs:SetSpacing(4) end
  d.msgs:EnableMouseWheel(true)
  d.msgs:SetScript('OnMouseWheel', function(self, delta) if delta > 0 then self:ScrollUp() else self:ScrollDown() end end)
  d.msgBox = CreateFrame('Frame', nil, d)
  d.msgBox.fill = round(d.msgBox, 10, 'BACKGROUND', 0); d.msgBox.fill:SetColor(unpack(C.well))
  d.msgBox:SetPoint('TOPLEFT', d.msgs, 'TOPLEFT', -8, 8); d.msgBox:SetPoint('BOTTOMRIGHT', d.msgs, 'BOTTOMRIGHT', 8, -8)
  d.msgBox:SetFrameLevel(d:GetFrameLevel() + 1); d.msgs:SetFrameLevel(d:GetFrameLevel() + 2)

  d.btnA = button(d.foot, 136, 32, '', 'ghost'); d.btnA:SetPoint('RIGHT', -160, 0)
  d.btnB = button(d.foot, 136, 32, '', 'ghost'); d.btnB:SetPoint('RIGHT', -16, 0)
  buildDurationMenu(d)
  BL.details = d
end

local function line(d, i)
  local fs = d.lines[i]
  if not fs then fs = text(d, 12); fs:SetWidth(392); d.lines[i] = fs end
  fs:Show()
  return fs
end

-- Our own small menu for "Change duration", in the addon's style. It is a child of the
-- details panel, so it closes with it, and it closes whenever the details are redrawn.
function buildDurationMenu(d)
  local m = CreateFrame('Frame', nil, d)
  local ITEM_H, PAD = 30, 6
  m:SetSize(156, #BL.LADDER * ITEM_H + PAD * 2)
  m:SetFrameLevel(d:GetFrameLevel() + 20); m:EnableMouse(true)
  panel(m, 12, C.chrome)
  m.items = {}
  for i, days in ipairs(BL.LADDER) do
    local it = button(m, 156 - PAD * 2, ITEM_H, BL:DurationText(days), 'seg', 8)
    it:SetPoint('TOPLEFT', PAD, -PAD - (i - 1) * ITEM_H)
    it.label:ClearAllPoints(); it.label:SetPoint('LEFT', 10, 0)
    it.days = days
    m.items[i] = it
  end
  m:Hide()
  d.durationMenu = m
end

local function showDurationMenu(anchor, e)
  local m = BL.details.durationMenu
  if m:IsShown() then m:Hide(); return end
  for _, it in ipairs(m.items) do
    local current = (e.days == it.days)
    it:SetStyle(current and 'current' or 'seg')
    if not current then it.label:SetTextColor(unpack(it.days == 0 and { 1, 0.60, 0.60 } or C.text)) end
    it:SetScript('OnClick', function() m:Hide(); if not current then BL:SetDuration(e, it.days) end end)
  end
  m:ClearAllPoints(); m:SetPoint('BOTTOMLEFT', anchor, 'TOPLEFT', 0, 6)
  m:Show()
end

function BL:ShowDetails(e)
  local d = self.details
  if d then d.durationMenu:Hide() end
  if not d or not e or not self.db.entries[e.name:lower()] then if d then d:Hide() end; return end
  self.selected = e
  local ctx = e.ctx or {}
  -- A block that lacks their guild: your guild's roster may know them. The rest fills in when
  -- they are seen again (target, mouseover, group).
  if e.ctx and not ctx.guild then ctx.guild = self:GuildFromRoster(e.name) end
  d.avatar:SetPlayer(e.name, e.class)
  d.name:SetText(e.name); d.name:SetTextColor(classColor(e.class))
  if e.status == 'active' then
    d.info:SetText(e.days == 0 and L['Permanent'] or (self:DurationText(e.days) .. ' · ' .. (e.expiresAt and e.expiresAt <= time() and L['ending'] or (L['%s left']):format(self:LeftText(e)))))
  else
    d.info:SetText((e.endReason == 'released' and L['Released %s · had %s'] or L['Ended %s · had %s']):format(self:DateText(e.endedAt), self:DurationText(e.days)))
  end

  local y = -80
  d.detHead:ClearAllPoints(); d.detHead:SetPoint('TOPLEFT', 14, y)
  d.blockedBy:ClearAllPoints(); d.blockedBy:SetPoint('TOPRIGHT', -14, y)
  d.blockedBy:SetText(self:BlockedByText(ctx))
  y = y - 18
  d.grid:ClearAllPoints(); d.grid:SetPoint('TOPLEFT', 14, y)
  d.detHead:SetText((L['Block type: %s']):format('|cffebebf2' .. L[self:BlockType(ctx)] .. '|r'))
  d.grid:SetRows(self:DetailRows(ctx, e))
  y = y - d.grid:GetHeight() - 12

  for _, fs in ipairs(d.lines) do fs:Hide() end
  local n = 0
  local function add(str, color, size)
    n = n + 1
    local fs = line(d, n)
    fs:SetFont(BL.font, size or 12, ''); fs:SetTextColor(unpack(color or C.text)); fs:SetText(str)
    fs:ClearAllPoints(); fs:SetPoint('TOPLEFT', 14, y)
    y = y - (size or 12) - 6
  end
  local group = self:SharedGroup(ctx, e.name)
  if group and #group > 1 then
    add(L['Group at the time'] .. (ctx.youGone == 'disbanded' and ('  |cffff4040' .. L['disbanded'] .. '|r') or ''), C.sub, 11)
    for i, m in ipairs(group) do
      if i > 5 then add((L['and %d more']):format(#group - 5), C.sub); break end
      local r, g, b = classColor(m.class)
      local hex = ('|cff%02x%02x%02x'):format(r * 255, g * 255, b * 255)
      -- Name in its class color, then class and role; "left" in red on whoever had already left
      -- ("kicked" on you, if you were removed from the group),
      -- "offline" or "AFK" in gray on whoever was still in the group but not there.
      local class = m.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[m.class]
      local about = class and m.role and (class .. ' · ' .. L[m.role]) or class or m.role and L[m.role]
      local gone = m.you and ctx.youGone ~= 'disbanded' and ctx.youGone or (ctx.leftGroup and m.name:lower() == e.name:lower() and 'left')
      add(hex .. m.name .. '|r' .. (m.you and (' (' .. L['you'] .. ')') or '') .. (about and ('  |cffa3a3ad' .. about .. '|r') or '')
        .. (gone and ('  |cffff4040' .. L[gone] .. '|r') or (m.away and ('  |cff8a8a96' .. L[m.away] .. '|r')) or ''))
    end
    y = y - 6
  end
  if e.prev and #e.prev > 0 then
    add((L['Offense #%d. Before:']):format(e.offense or 1), C.warn, 11)
    for i, p in ipairs(e.prev) do
      if i > 2 then break end
      add(('%s · %s · %s'):format(self:DateText(p.addedAt), self:DurationText(p.days or 0), p.where or ''), C.sub)
    end
    y = y - 6
  end

  d.msgHead:ClearAllPoints(); d.msgHead:SetPoint('TOPLEFT', 14, y)
  d.msgHead:SetText((L['Last %d messages']):format(self.MESSAGES_KEPT))
  d.msgTime:ClearAllPoints(); d.msgTime:SetPoint('TOPRIGHT', -14, y)
  y = y - 18 - 6
  d.msgs:ClearAllPoints(); d.msgs:SetPoint('TOPLEFT', 22, y)
  d.msgs:Clear()
  if e.messages and #e.messages > 0 then
    for _, m in ipairs(e.messages) do

      d.msgs:AddMessage(('|cff8a8a96[%s]|r |cff7fd8fb[%s]|r %s'):format(m.st or date('%H:%M', m.t or 0), m.ch and L[m.ch] or '?', m.msg or ''), C.text[1], C.text[2], C.text[3])
    end
  else
    d.msgs:AddMessage(L['Nothing they wrote was seen before the block.'], C.sub[1], C.sub[2], C.sub[3])
  end
  y = y - d.msgs:GetHeight() - 6

  if e.status == 'active' then
    d.btnA:SetLabel(L['Change duration']); d.btnA:SetStyle('ghost')
    d.btnA:SetScript('OnClick', function(b) showDurationMenu(b, e) end)
    d.btnB:SetLabel(L['Release now']); d.btnB:SetStyle('good')
    d.btnB:SetScript('OnClick', function() BL:Release(e) end)
  else
    d.btnA:SetLabel(L['Block again']); d.btnA:SetStyle('ghost')
    d.btnA:SetScript('OnClick', function() BL:RequestAdd(e.name) end)
    d.btnB:SetLabel(L['Delete now']); d.btnB:SetStyle('danger')
    d.btnB:SetScript('OnClick', function() BL:Delete(e); d:Hide() end)
  end
  d:SetHeight(-y + 12 + 56)
  d:Show()
  if self.frame:IsShown() then

    for _, r in ipairs(self.frame.rows) do r.bg:SetColor(C.accent[1], C.accent[2], C.accent[3], (r.entry == e) and 0.10 or 0) end
  end
end

local function buildAdd()
  local a = CreateFrame('Frame', 'VettedAddDialog', UIParent)

  a:SetSize(440, 300); a:SetPoint('CENTER', 0, 80); a:SetFrameStrata('FULLSCREEN_DIALOG'); a:SetToplevel(true)
  panel(a, 14); a:Hide()
  tinsert(UISpecialFrames, 'VettedAddDialog')
  local head = bar(a, 64, 14)
  makeMovable(a, head)
  a.avatar = avatar(head, 40); a.avatar:SetPoint('LEFT', 16, 0)
  a.name = text(head, 16); a.name:SetPoint('TOPLEFT', a.avatar, 'TOPRIGHT', 12, -2)
  a.sub = text(head, 12, C.sub); a.sub:SetPoint('BOTTOMLEFT', a.avatar, 'BOTTOMRIGHT', 12, 2)

  local how = text(a, 12, C.sub); how:SetPoint('TOPLEFT', 16, -80); how:SetText(L['How long?'])
  local labels = {}
  for i, days in ipairs(BL.LADDER) do labels[i] = BL:DurationText(days) end
  local seg = segmented(a, labels, 88, 30, 4); seg:SetPoint('TOPLEFT', 14, -98)
  a.segs = seg.buttons
  for i, b in ipairs(a.segs) do
    b.days = BL.LADDER[i]
    b:SetScript('OnClick', function(self) a.days = self.days; BL:RefreshAddSegs() end)
  end

  a.det = text(a, 12, C.sub); a.det:SetPoint('TOPLEFT', 16, -150); a.det:SetText(L['Details'])
  a.grid = detailGrid(a, 408); a.grid:SetPoint('TOPLEFT', 16, -168)

  a.cancel = button(a, 90, 32, L['Cancel'], 'ghost'); a.cancel:SetPoint('BOTTOMRIGHT', -124, 16)
  a.cancel:SetScript('OnClick', function() a:Hide() end)
  a.block = button(a, 100, 32, L['Block'], 'danger'); a.block:SetPoint('BOTTOMRIGHT', -16, 16)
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
  a.block:SetWidth(a.repeatOffense and 130 or 100)
  a.block:SetLabel(a.repeatOffense and (L['Block'] .. ' ' .. self:DurationText(a.days)) or L['Block'])
end

function BL:RefreshAddDetails(ctx)
  local a = self.addFrame
  if not a or not a:IsShown() or a.ctx ~= ctx then return end
  if ctx.class then a.avatar:SetPlayer(a.full, ctx.class); a.name:SetTextColor(classColor(ctx.class)) end
  a.grid:SetRows(self:DetailRows(ctx))
  a:SetHeight(168 + a.grid:GetHeight() + 64)
end

function BL:RequestAdd(name, unit, source)
  local full = self:FullName(name)
  if not full then self:Print(L['Usage: /vt add Name-Realm (or target someone and use /vt add).']); return end
  if self:IsBlocked(full) then self:Print((L['%s is already on your BlackList.']):format(full)); return end
  unit = unit or self:FindUnit(full)
  if unit then full = self:UnitFullName(unit) or full end
  if full:lower() == (self:MyFullName() or ''):lower() then
    self:ShowToast(full, L["Can't add yourself"], L["You can't put your own character on it"])
    return
  end
  if self.settings.quickBlock then self:Add(full, unit, nil, source); return end
  local a = self.addFrame
  local days, offense, forced = self:ProposedDays(full)
  a.full, a.unit, a.days, a.repeatOffense, a.source = full, unit, days, forced, source
  local ctx = self:CaptureContext(full, unit, source)
  a.ctx = ctx

  -- Also for a target whose guild the game had not sent yet (out of range, just left the group).
  if not unit or not ctx.guild then self:LookupWho(full, ctx) end
  local old = self:Get(full)
  local class = ctx.class or (old and old.class)
  a.avatar:SetPlayer(full, class)
  a.name:SetText(full); a.name:SetTextColor(classColor(class))
  if a.repeatOffense then
    a.sub:SetText('|cffffb84d' .. (L['Repeat offender · offense #%d']):format(offense) .. '|r · ' .. (L['last time %s']):format(self:DurationText(old.days)))
  else
    a.sub:SetText(L['Add to BlackList'])
  end
  a.det:SetText((L['Block type: %s']):format('|cffebebf2' .. L[self:BlockType(ctx)] .. '|r'))
  a.grid:SetRows(self:DetailRows(ctx))
  a:SetHeight(168 + a.grid:GetHeight() + 64)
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
  OnShow = function(self)
    self.text:SetText(L['Add to BlackList\nName-Realm (the realm can be left out for your own realm):'])
    self.editBox:SetText(''); self.editBox:SetFocus()
  end,
}

local function buildToast()
  local t = CreateFrame('Frame', 'VettedToast', UIParent)
  t:SetSize(320, 60); t:SetPoint('TOP', 0, -150); t:SetFrameStrata('FULLSCREEN_DIALOG')
  panel(t, 12, C.chrome, { C.danger[1], C.danger[2], C.danger[3], 0.7 })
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
  local class = e and e.class or (full:lower() == (self:MyFullName() or ''):lower() and select(2, UnitClass('player')))
  t.avatar:SetPlayer(full, class or nil)
  t.title:SetText(title); t.body:SetText(body)
  t.token = (t.token or 0) + 1
  local token = t.token
  UIFrameFadeRemoveFrame(t); t:SetAlpha(1); t:Show()
  C_Timer.After(4, function()
    if t.token == token then UIFrameFadeOut(t, 0.6, 1, 0); C_Timer.After(0.65, function() if t.token == token then t:Hide() end end) end
  end)
end

local MENUS = {
  PLAYER = true, PARTY = true, RAID_PLAYER = true, RAID = true, FRIEND = true, FRIEND_OFFLINE = true,
  GUILD = true, GUILD_OFFLINE = true, CHAT_ROSTER = true, TARGET = true, FOCUS = true, ARENAENEMY = false,
}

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
      label = '|cffff5a5a' .. L['On your BlackList'] .. '|r'
      action = function() BL.warming = nil; BL.frame:SetAlpha(1); BL.frame:Show(); BL.frame:Raise(); BL:Refresh(); BL:ShowDetails(BL:Get(full)) end
    else
      label = L['Add to BlackList']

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
  local b = CreateFrame('Button', 'VettedMinimapButton', Minimap)
  b:SetSize(32, 32); b:SetFrameStrata('MEDIUM'); b:SetFrameLevel(Minimap:GetFrameLevel() + 8)
  -- Vetted's own icon: a white V on a crimson disc (tools/make_icon.py).
  local icon = b:CreateTexture(nil, 'BACKGROUND'); icon:SetTexture('Interface\\AddOns\\' .. ADDON .. '\\Media\\icon64')
  icon:SetSize(21, 21); icon:SetPoint('TOPLEFT', 6, -5)
  local border = b:CreateTexture(nil, 'OVERLAY'); border:SetTexture('Interface\\Minimap\\MiniMap-TrackingBorder')
  border:SetSize(54, 54); border:SetPoint('TOPLEFT')
  b:SetHighlightTexture('Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight', 'ADD')
  local function place()
    local angle = math.rad(BL.settings.minimapAngle or 200)
    local x, y = math.cos(angle), math.sin(angle)
    if GetMinimapShape and GetMinimapShape() == 'SQUARE' then local n = math.max(math.abs(x), math.abs(y)); x, y = x / n, y / n end
    b:ClearAllPoints(); b:SetPoint('CENTER', Minimap, 'CENTER', x * (Minimap:GetWidth() / 2 + 10), y * (Minimap:GetHeight() / 2 + 10))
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
    GameTooltip:SetOwner(self, 'ANCHOR_LEFT'); GameTooltip:SetText('Vetted')
    GameTooltip:AddLine(L['Left-click: open Vetted'], 1, 1, 1)
    GameTooltip:AddLine(L['Right-click: settings'], 1, 1, 1)
    GameTooltip:AddLine(L['Drag: move around the minimap'], 0.6, 0.8, 0.9)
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
  if self.BuildMenuPages then self:BuildMenuPages(self.frame) end
  -- The first time a window is drawn the game loads its textures and lays out its text, and on a
  -- slow PC that shows: the rounded corners first, the rest a moment later. Drawing it once,
  -- unseen, a few seconds after login leaves it ready for the first /vt.
  C_Timer.After(3, function() BL:Prewarm() end)
end

-- Draw the main window once, almost transparent, then hide it again. Opening it meanwhile
-- (Toggle) just keeps it.
-- Every texture of ours shown outside this window too (stars on the friends list and in Premade
-- Groups, class rings, league effects): drawn once, unseen, so they are already loaded when those
-- lists first open instead of popping in a moment after Blizzard's rows.
local WARM = { 'star64', 'glow64', 'shine32', 'softline128', 'spark8x32', 'fireflip256', 'circle64', 'diamond32' }
local function warmTextures()
  local w = CreateFrame('Frame', nil, UIParent)
  w:SetSize(1, 1); w:SetPoint('BOTTOMLEFT', UIParent, 'BOTTOMLEFT', 0, 0); w:SetAlpha(0.01)
  for _, name in ipairs(WARM) do
    local t = w:CreateTexture(nil, 'ARTWORK'); t:SetTexture(MEDIA .. name); t:SetAllPoints()
  end
  for _, path in ipairs({ 'Interface\\TargetingFrame\\UI-Classes-Circles', 'Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES' }) do
    local t = w:CreateTexture(nil, 'ARTWORK'); t:SetTexture(path); t:SetAllPoints()
  end
  -- The stars as the lists draw them: a texture inside text, at their sizes.
  if BL.StarsText then
    local fs = w:CreateFontString(nil, 'ARTWORK', 'GameFontHighlightSmall')
    fs:SetPoint('BOTTOMLEFT'); fs:SetText(BL:StarsText(3.5, 14) .. BL:StarsText(3.5, 15) .. BL:StarsText(3.5, 16))
  end
  C_Timer.After(0.5, function() w:Hide() end)
end

function BL:Prewarm()
  warmTextures()
  local f = self.frame
  if not f or f:IsShown() or InCombatLockdown() then return end
  self.warming = true
  f:SetAlpha(0.01); f:Show(); self:Refresh()
  C_Timer.After(0.3, function()
    if not self.warming then return end
    self.warming = nil
    f:Hide(); f:SetAlpha(1)
  end)
end
