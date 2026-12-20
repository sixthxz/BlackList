local _, BL = ...

local KEEP_STEPS = { 30, 60, 90, 180 }

-- Two tabs: the BlackList itself and the Mythic+ part (stars, leagues, group finder filters).
local BLOCK_TOGGLES = {
  { key = 'quickBlock', label = 'Quick block', sub = 'Skip the duration prompt, use the default' },
  { key = 'guardInvites', label = 'Cancel my invites to blacklisted players', sub = 'With a warning on screen' },
  { key = 'sound', label = 'Sound when my invite is cancelled' },
  { key = 'markLFG', label = 'Mark blacklisted players in Premade Groups' },
  { key = 'announce', label = 'Announce to group', sub = 'When one joins, or applies while you are not the leader' },
  { key = 'ignoreGlobal', label = 'Ignore global channels', sub = 'Keep messages only from say, yell, whispers, group and guild' },
  { key = 'minimap', label = 'Minimap button' },
}

local KEYS_TOGGLES = {
  { key = 'keysLFG', label = 'Mythic+ stars in Premade Groups', sub = 'Stars, league and best keys of applicants and leaders' },
  { key = 'keysWorld', label = 'Mythic+ stars on player tooltips', sub = 'Off by default' },
  { key = 'keysTipFx', label = 'League effects on tooltips', sub = 'The league line glows as names do in the group finder' },
  { key = 'keysFull', label = 'Full details on tooltips', sub = 'Best key of every dungeon. Off: a short summary, hold Shift for all' },
  { header = 'Dungeon groups to show', sub = 'Mythic+ groups always show' },
  { key = 'lfgMythic', label = 'Mythic' },
  { key = 'lfgHeroic', label = 'Heroic' },
  { key = 'lfgNormal', label = 'Normal' },
  { header = 'Required item level', sub = 'Never above your own' },
  { key = 'keyIlvl', label = 'Ask for item level by key level', sub = 'Set when you list a key' },
  { tier = 1, label = '+2 to +4' },
  { tier = 2, label = '+5 to +9' },
  { tier = 3, label = '+10 to +14' },
  { tier = 4, label = '+15 to +19' },
  { tier = 5, label = '+20 and up' },
  { header = 'Premade Groups categories' },
  { key = 'keystoneBar', label = 'List My Key', sub = 'First in the categories: lists your keystone in one click' },
  { key = 'lfgCoreOnly', label = 'Keep only Dungeons and Legion raids', sub = 'Turns the others off; off again shows them all' },
  { key = 'catQuesting', label = 'Questing' },
  { key = 'catDungeons', label = 'Dungeons' },
  { key = 'catScenarios', label = 'Scenarios' },
  { key = 'catRaidsLegion', label = 'Raids - Legion' },
  { key = 'catRaidsLegacy', label = 'Raids - Legacy' },
  { key = 'catCustom', label = 'Custom' },
}

local TOP = 12 -- first row, from the top of the scrolling page
local VIEW_TOP = 100 -- the scrolling area starts under the title bar and the tabs
local FRAME_H = 470 -- both tabs keep this height; longer pages scroll

local CATEGORIES = { 'catQuesting', 'catDungeons', 'catScenarios', 'catRaidsLegion', 'catRaidsLegacy', 'catCustom' }
local CORE = { catDungeons = true, catRaidsLegion = true }

-- "Keep only Dungeons and Legion raids" sets the category switches themselves, so what you see in
-- the list is always what the group finder shows; it stays on only while the list matches it.
function BL:SyncCategories(key)
  local s = self.settings
  if key == 'lfgCoreOnly' then
    for _, k in ipairs(CATEGORIES) do s[k] = not s.lfgCoreOnly or CORE[k] or false end
  else
    local core = true
    for _, k in ipairs(CATEGORIES) do if (s[k] ~= false) ~= (CORE[k] or false) then core = false end end
    s.lfgCoreOnly = core
  end
end

local function updateThumb(sf)
  local page, thumb = sf:GetScrollChild(), sf.thumb
  local view, full = sf:GetHeight(), page:GetHeight()
  if full <= view + 1 then thumb:Hide(); return end
  local h = math.max(24, view * view / full)
  thumb:SetHeight(h)
  thumb:ClearAllPoints()
  thumb:SetPoint('TOPRIGHT', sf, 'TOPRIGHT', -4, -(view - h) * sf:GetVerticalScroll() / (full - view))
  thumb:Show()
end

local function scrollPage(f)
  local sf = CreateFrame('ScrollFrame', nil, f)
  sf:SetPoint('TOPLEFT', 0, -VIEW_TOP); sf:SetPoint('BOTTOMRIGHT', 0, 12)
  local page = CreateFrame('Frame', nil, sf); page:SetSize(f:GetWidth(), 10)
  sf:SetScrollChild(page)
  sf.thumb = sf:CreateTexture(nil, 'OVERLAY'); sf.thumb:SetWidth(3); sf.thumb:SetColorTexture(1, 1, 1, 0.25)
  sf:EnableMouseWheel(true)
  sf:SetScript('OnMouseWheel', function(self, delta)
    local max = math.max(0, page:GetHeight() - self:GetHeight())
    self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * 40)))
    updateThumb(self)
  end)
  sf:SetScript('OnShow', updateThumb)
  page.scroll = sf
  return page
end

local function switch(parent)
  local s = CreateFrame('Button', nil, parent)
  s:SetSize(36, 20)
  s.track = BL.Round(s, 10, 'BACKGROUND', 0)
  s.knob = s:CreateTexture(nil, 'ARTWORK'); s.knob:SetSize(16, 16)
  s.knob:SetTexture(BL.CircleFor(8)); s.knob:SetVertexColor(1, 1, 1, 1)
  function s:SetOn(on)
    local C = BL.COLORS
    if on then s.track:SetColor(C.accent[1], C.accent[2], C.accent[3], 1) else s.track:SetColor(0.32, 0.33, 0.40, 1) end
    s.knob:ClearAllPoints(); s.knob:SetPoint(on and 'RIGHT' or 'LEFT', on and -2 or 2, 0)
  end
  return s
end

-- Rows of switches (and section headers) from y down; returns the y under the last one.
local function addToggles(f, page, list, y)
  local C = BL.COLORS
  for _, t in ipairs(list) do
    if t.header then
      local h = BL.Text(page, 12, C.sub); h:SetPoint('TOPLEFT', 16, y - 6); h:SetText(t.header)
      if t.sub then
        local sub = BL.Text(page, 12, C.sub); sub:SetPoint('TOPRIGHT', -16, y - 6); sub:SetText(t.sub)
      end
      y = y - 30
    elseif t.tier then
      local label = BL.Text(page, 14); label:SetPoint('TOPLEFT', 32, y); label:SetText(t.label)
      local box = CreateFrame('EditBox', nil, page)
      box:SetSize(64, 24); box:SetPoint('TOPRIGHT', -16, y + 4)
      box.bg = BL.Round(box, 6, 'BACKGROUND', 0); box.bg:SetColor(unpack(C.input))
      box:SetFont(STANDARD_TEXT_FONT, 13, ''); box:SetTextColor(unpack(C.text))
      box:SetJustifyH('CENTER'); box:SetNumeric(true); box:SetMaxLetters(4); box:SetAutoFocus(false)
      box.tier = t.tier
      local function save(self)
        local v = tonumber(self:GetText())
        if v then BL.settings.ilvlTiers[self.tier] = v end
        self:ClearFocus(); BL:RefreshSettings()
      end
      box:SetScript('OnEnterPressed', save)
      box:SetScript('OnEditFocusLost', save)
      box:SetScript('OnEscapePressed', function(self) self:ClearFocus(); BL:RefreshSettings() end)
      f.tiers = f.tiers or {}
      f.tiers[#f.tiers + 1] = box
      y = y - 32
    else
      local label = BL.Text(page, 14); label:SetPoint('TOPLEFT', 16, y)
      label:SetText(t.label)
      if t.sub then
        local sub = BL.Text(page, 12, C.sub); sub:SetPoint('TOPLEFT', label, 'BOTTOMLEFT', 0, -3); sub:SetText(t.sub)
      end
      local s = switch(page); s:SetPoint('TOPRIGHT', -16, y + 1); s.key = t.key
      s:SetScript('OnClick', function(btn)
        BL.settings[btn.key] = not BL.settings[btn.key]
        if btn.key == 'lfgCoreOnly' or btn.key:find('^cat') then BL:SyncCategories(btn.key) end
        if btn.key == 'minimap' and BL.minimapButton then BL.minimapButton:SetShown(BL.settings.minimap) end
        BL:RefreshSettings(); BL:Refresh()
        if btn.key:find('^lfg') and BL.RefilterLFG then BL:RefilterLFG() end
        if (btn.key:find('^cat') or btn.key == 'lfgCoreOnly' or btn.key == 'keystoneBar') and BL.RefreshCategories then BL:RefreshCategories() end
      end)
      f.switches[#f.switches + 1] = s
      y = y - (t.sub and 42 or 34)
    end
  end
  return y
end

function BL:BuildSettings()
  local C = self.COLORS
  local f = CreateFrame('Frame', 'VettedSettings', UIParent)
  f:SetSize(440, FRAME_H)
  f:SetPoint('CENTER', 260, 40); f:SetFrameStrata('DIALOG'); f:SetToplevel(true)
  self.Panel(f, 14)
  f:Hide()
  tinsert(UISpecialFrames, 'VettedSettings')
  f:SetMovable(true); f:SetClampedToScreen(true); f:EnableMouse(true); f:RegisterForDrag('LeftButton')
  f:SetScript('OnDragStart', f.StartMoving); f:SetScript('OnDragStop', f.StopMovingOrSizing)

  local head = self.Bar(f, 48, 14)
  local title = self.Text(head, 15); title:SetPoint('LEFT', 16, 0); title:SetText('Settings')
  local close = self.CloseButton(head, function() f:Hide() end); close:SetPoint('RIGHT', -10, 0)

  local tabs = self.Segmented(f, { 'Mythic+', 'BlackList' }, 120, 26, 4); tabs:SetPoint('TOPLEFT', 14, -58)
  f.tabs = tabs.buttons
  f.switches = {}

  -- BlackList tab.
  local p1 = scrollPage(f)
  local dl = self.Text(p1, 12, C.sub); dl:SetPoint('TOPLEFT', 16, -TOP); dl:SetText('Default block duration')
  local labels = {}
  for i, days in ipairs(self.LADDER) do labels[i] = self:DurationText(days) end
  local seg = self.Segmented(p1, labels, 88, 28, 4); seg:SetPoint('TOPLEFT', 14, -TOP - 18)
  f.segs = seg.buttons
  for i, b in ipairs(f.segs) do
    b.days = self.LADDER[i]
    b:SetScript('OnClick', function(btn) BL.settings.defaultDays = btn.days; BL:RefreshSettings() end)
  end
  local y = addToggles(f, p1, BLOCK_TOGGLES, -TOP - 72)
  local kl = self.Text(p1, 14); kl:SetPoint('TOPLEFT', 16, y - 10); kl:SetText('Delete from Expired after')
  f.keep = self.Button(p1, 96, 30, '', 'input'); f.keep:SetPoint('TOPRIGHT', -16, y - 2)
  f.keep:SetScript('OnClick', function()
    local cur, nextVal = BL.settings.expiredKeepDays, KEEP_STEPS[1]
    for i, v in ipairs(KEEP_STEPS) do if v == cur then nextVal = KEEP_STEPS[i % #KEEP_STEPS + 1] end end
    BL.settings.expiredKeepDays = nextVal
    BL:Expire(); BL:RefreshSettings(); BL:Refresh()
  end)
  p1:SetHeight(-(y - 52))

  -- Mythic+ tab.
  local p2 = scrollPage(f)
  p2:SetHeight(-(addToggles(f, p2, KEYS_TOGGLES, -TOP) - 14))

  f.pages = { p2, p1 } -- Mythic+ first
  for i, b in ipairs(f.tabs) do
    b:SetScript('OnClick', function() f.tab = i; BL:RefreshSettings() end)
  end
  f.tab = 1
  self.settingsFrame = f
end

function BL:RefreshSettings()
  local f = self.settingsFrame
  if not f then return end
  for i, page in ipairs(f.pages) do page.scroll:SetShown(i == f.tab) end
  for i, b in ipairs(f.tabs) do b:SetStyle(i == f.tab and 'accent' or 'seg') end
  for _, b in ipairs(f.segs) do
    b:SetStyle(b.days == self.settings.defaultDays and 'accent' or 'seg')
    if b.days == 0 and b.days ~= self.settings.defaultDays then b.label:SetTextColor(1, 0.6, 0.6) end
  end
  for _, s in ipairs(f.switches) do s:SetOn(self.settings[s.key]) end
  for _, box in ipairs(f.tiers or {}) do
    if not box:HasFocus() then box:SetText(tostring(self.settings.ilvlTiers[box.tier] or 0)) end
    box:SetAlpha(self.settings.keyIlvl and 1 or 0.4)
  end
  f.keep:SetLabel(self.settings.expiredKeepDays .. ' days')
end

-- tab: 'mythic' or 'blacklist'; the open one is kept when it is not given.
function BL:ToggleSettings(tab)
  local f = self.settingsFrame
  if not f then return end
  local want = tab == 'blacklist' and 2 or tab == 'mythic' and 1 or f.tab
  if f:IsShown() and want == f.tab then f:Hide(); return end
  f.tab = want
  self:RefreshSettings(); f:Show(); f:Raise()
end
