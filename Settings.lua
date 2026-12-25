local ADDON, BL = ...
local L = BL.L

local KEEP_STEPS = { 30, 60, 90, 180 }

-- Two tabs: Mythic+ (in three sections, it has the most) and the BlackList. The minimap button
-- belongs to the whole addon: it sits in the title bar, out of the tabs.
local BLOCK_TOGGLES = {
  { key = 'quickBlock', label = 'Quick block', sub = 'Skip the duration prompt, use the default' },
  { key = 'guardInvites', label = 'Cancel my invites to blacklisted players', sub = 'With a warning on screen' },
  { key = 'sound', label = 'Sound when my invite is cancelled' },
  { key = 'markLFG', label = 'Mark blacklisted players in Premade Groups' },
  { key = 'announce', label = 'Announce to group', sub = 'When one joins, or applies while you are not the leader' },
}

local MYTHIC_SECTIONS = { 'Players', 'Group finder', 'Item level' }
local MYTHIC_TOGGLES = {
  { -- Players: what you see on them.
    { key = 'keysLFG', label = 'Mythic+ stars in Premade Groups', sub = 'Stars, league and best keys of applicants and leaders' },
    { key = 'keysWorld', label = 'Mythic+ stars on player tooltips', sub = 'On anyone you hover in the world' },
    { key = 'keysFriends', label = 'Mythic+ on the friends list', sub = 'Stars and league on each friend, the summary on hover' },
    { key = 'keysFull', label = 'Full details on tooltips', sub = 'Best key of every dungeon. Off: a short summary, hold Shift for all' },
    { header = 'League effects' },
    { key = 'keysNameFx', label = 'On names in Premade Groups', sub = 'Glow, fire and forge, also in the friends list. Off: colors only' },
    { key = 'keysTipFx', label = 'On tooltips', sub = 'The league line glows as names do' },
    { header = 'Data' },
    { key = 'staleWarn', label = 'Warn when the data is old', sub = 'At login, when it is more than 2 days old' },
  },
  { -- Group finder: what it shows, and listing your key.
    { header = 'Group rows' },
    { key = 'lfgClassIcons', label = 'Class icons on group members', sub = 'In place of the role icons; empty slots show the roles missing' },
    { header = 'Dungeon groups to show', sub = 'Mythic+ groups always show' },
    { key = 'lfgMythic', label = 'Mythic' },
    { key = 'lfgHeroic', label = 'Heroic' },
    { key = 'lfgNormal', label = 'Normal' },
    { header = 'List My Key' },
    { key = 'keystoneBar', label = 'List My Key', sub = 'First in the categories: lists your keystone in one click' },
    { key = 'whisperKeys', label = 'Keys whispered to you', sub = 'Offer them to list for half an hour' },
    { header = 'Premade Groups categories' },
    { key = 'lfgCoreOnly', label = 'Keep only Dungeons and Legion raids', sub = 'Turns the others off; off again shows them all' },
    { key = 'catQuesting', label = 'Questing' },
    { key = 'catDungeons', label = 'Dungeons' },
    { key = 'catScenarios', label = 'Scenarios' },
    { key = 'catRaidsLegion', label = 'Raids - Legion' },
    { key = 'catRaidsLegacy', label = 'Raids - Legacy' },
    { key = 'catCustom', label = 'Custom' },
  },
  { -- Item level asked when you list a key.
    { header = 'Required item level', sub = 'Never above your own' },
    { key = 'keyIlvl', label = 'Ask for item level by key level', sub = 'Set when you list a key' },
    { tier = 1, label = '+2 to +4' },
    { tier = 2, label = '+5 to +9' },
    { tier = 3, label = '+10 to +14' },
    { tier = 4, label = '+15 to +19' },
    { tier = 5, label = '+20 and up' },
  },
}

local TOP = 12 -- first row, from the top of the scrolling page
local VIEW_TOP = 100 -- the scrolling area starts under the title bar and the tabs
local SUB_TOP = 130 -- and under the section buttons, in the Mythic+ tab
local FRAME_H = 470 -- both tabs keep this height; longer pages scroll
local FOOT = 30 -- room under the pages for the signature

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

local function scrollPage(f, top)
  local sf = CreateFrame('ScrollFrame', nil, f)
  sf:SetPoint('TOPLEFT', 0, -(top or VIEW_TOP)); sf:SetPoint('BOTTOMRIGHT', 0, FOOT)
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
  for i, t in ipairs(list) do
    if t.header then
      -- A category: a dividing line above it (not at the top of a page), some room, and its title
      -- in white, so it does not read as the description of the switch above. The line is 2 px: at
      -- 1 px it vanishes when scrolling puts it between two screen pixels.
      if i > 1 then
        y = y - 8
        local line = page:CreateTexture(nil, 'ARTWORK')
        line:SetColorTexture(1, 1, 1, 0.08); line:SetHeight(2)
        line:SetPoint('TOPLEFT', 16, y); line:SetPoint('TOPRIGHT', -16, y)
        y = y - 12
      end
      local h = BL.Text(page, 13, { 1, 1, 1 }); h:SetPoint('TOPLEFT', 16, y - 2); h:SetText(L[t.header])
      if t.sub then
        local sub = BL.Text(page, 12, C.sub); sub:SetPoint('TOPRIGHT', -16, y - 2); sub:SetText(L[t.sub])
      end
      y = y - 26
    elseif t.tier then
      local label = BL.Text(page, 14); label:SetPoint('TOPLEFT', 32, y); label:SetText(L[t.label])
      local box = CreateFrame('EditBox', nil, page)
      box:SetSize(64, 24); box:SetPoint('TOPRIGHT', -16, y + 4)
      box.bg = BL.Round(box, 6, 'BACKGROUND', 0); box.bg:SetColor(unpack(C.input))
      box:SetFont(BL.font, 13, ''); box:SetTextColor(unpack(C.text))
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
      -- Label and description stop short of the switch: a long description goes on to a second
      -- line instead of running under it.
      local room = page:GetWidth() - 16 - 16 - 36 - 14
      local label = BL.Text(page, 14); label:SetPoint('TOPLEFT', 16, y); label:SetWidth(room)
      label:SetWordWrap(true); label:SetText(L[t.label])
      -- A long label can take two lines too.
      local extra = math.max(0, math.ceil(label:GetStringHeight() or 0) - 17)
      if t.sub then
        local sub = BL.Text(page, 12, C.sub); sub:SetPoint('TOPLEFT', label, 'BOTTOMLEFT', 0, -3)
        sub:SetWidth(room); sub:SetWordWrap(true); sub:SetText(L[t.sub])
        extra = extra + math.max(0, math.ceil(sub:GetStringHeight() or 0) - 14)
      end
      local s = switch(page); s:SetPoint('TOPRIGHT', -16, y + 1); s.key = t.key
      s:SetScript('OnClick', function(btn)
        BL.settings[btn.key] = not BL.settings[btn.key]
        if btn.key == 'lfgCoreOnly' or btn.key:find('^cat') then BL:SyncCategories(btn.key) end
        BL:RefreshSettings(); BL:Refresh()
        if btn.key == 'keysNameFx' and BL.RefreshLFGRows then BL:RefreshLFGRows() end
        if (btn.key == 'keysFriends' or btn.key == 'keysNameFx') and FriendsList_Update and FriendsFrame and FriendsFrame:IsShown() then FriendsList_Update() end
        if btn.key:find('^lfg') and BL.RefilterLFG then BL:RefilterLFG() end
        if (btn.key:find('^cat') or btn.key == 'lfgCoreOnly' or btn.key == 'keystoneBar') and BL.RefreshCategories then BL:RefreshCategories() end
      end)
      f.switches[#f.switches + 1] = s
      y = y - (t.sub and 42 or 34) - extra
    end
  end
  return y
end

StaticPopupDialogs.VETTED_LANGUAGE = {
  text = '', button1 = ACCEPT, button2 = CANCEL, timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
  OnShow = function(self) self.text:SetText(L['The new language shows after reloading. Reload now?']) end,
  OnAccept = function() ReloadUI() end,
}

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
  local title = self.Text(head, 15); title:SetPoint('LEFT', 16, 0); title:SetText(L['Settings'])
  local close = self.CloseButton(head, function() f:Hide() end); close:SetPoint('RIGHT', -10, 0)
  f.switches = {}
  -- The minimap button, for the whole addon: in the title bar.
  local mm = switch(head); mm:SetPoint('RIGHT', close, 'LEFT', -12, 0); mm.key = 'minimap'
  mm:SetScript('OnClick', function()
    BL.settings.minimap = not BL.settings.minimap
    if BL.minimapButton then BL.minimapButton:SetShown(BL.settings.minimap) end
    BL:RefreshSettings()
  end)
  f.switches[1] = mm
  local ml = self.Text(head, 12, C.sub); ml:SetPoint('RIGHT', mm, 'LEFT', -8, 0); ml:SetText(L['Minimap button'])

  -- The signature, with the version (the one bug reports ask for), read from the toc.
  local version = GetAddOnMetadata and GetAddOnMetadata(ADDON, 'Version')
  local sign = self.Text(f, 11, C.sub, 'RIGHT'); sign:SetPoint('BOTTOMRIGHT', -16, 11); sign:SetAlpha(0.8)
  sign:SetText(version and ('Vetted ' .. version .. ' · by sixthxz') or 'Vetted · by sixthxz')

  -- The language, at the foot: a list to choose from. The windows are already drawn, so another
  -- one shows after a reload.
  local ll = self.Text(f, 12, C.sub); ll:SetPoint('BOTTOMLEFT', 16, 11); ll:SetText(L['Language'])
  local pick = self.Button(f, 170, 22, '', 'input', 8); pick:SetPoint('LEFT', ll, 'RIGHT', 8, 0)
  local arrow = pick:CreateTexture(nil, 'OVERLAY'); arrow:SetSize(12, 12); arrow:SetPoint('RIGHT', -6, -2)
  arrow:SetTexture('Interface\\Buttons\\Arrow-Down-Up')
  pick.pad = 34 -- room for the arrow on both sides, so the name stays centered
  f.language = pick
  local menu = CreateFrame('Frame', nil, f)
  menu:SetFrameStrata('FULLSCREEN_DIALOG'); menu:EnableMouse(true); menu:Hide()
  self.Panel(menu, 10)
  menu:SetSize(178, #self.LANGUAGES * 26 + 8); menu:SetPoint('BOTTOMLEFT', pick, 'TOPLEFT', -4, 4)
  menu.items = {}
  for i, code in ipairs(self.LANGUAGES) do
    local it = self.Button(menu, 170, 24, '', 'seg', 8); it:SetPoint('TOPLEFT', 4, -4 - (i - 1) * 26)
    it.font = self:LanguageFont(code); it:SetLabel(self:LanguageName(code))
    it:SetScript('OnClick', function()
      menu:Hide()
      if code == BL.settings.language then return end
      BL.settings.language = code
      BL:RefreshSettings()
      StaticPopup_Show('VETTED_LANGUAGE')
    end)
    menu.items[i] = it
  end
  -- A click anywhere else closes the list.
  local away = CreateFrame('Button', nil, menu)
  away:SetFrameStrata('DIALOG'); away:SetFrameLevel(f:GetFrameLevel() + 50); away:SetAllPoints(UIParent)
  away:SetScript('OnClick', function() menu:Hide() end)
  pick:SetScript('OnClick', function()
    for i, it in ipairs(menu.items) do it:SetStyle(BL.LANGUAGES[i] == BL.settings.language and 'current' or 'seg') end
    menu:SetShown(not menu:IsShown())
  end)
  f:HookScript('OnHide', function() menu:Hide() end)
  f.languageMenu = menu

  local tabs = self.Segmented(f, { L['Mythic+'], 'BlackList' }, 120, 26, 4); tabs:SetPoint('TOPLEFT', 14, -58)
  f.tabs = tabs.buttons

  -- BlackList tab.
  local p1 = scrollPage(f)
  local dl = self.Text(p1, 12, C.sub); dl:SetPoint('TOPLEFT', 16, -TOP); dl:SetText(L['Default block duration'])
  local labels = {}
  for i, days in ipairs(self.LADDER) do labels[i] = self:DurationText(days) end
  local seg = self.Segmented(p1, labels, 88, 28, 4); seg:SetPoint('TOPLEFT', 14, -TOP - 18)
  f.segs = seg.buttons
  for i, b in ipairs(f.segs) do
    b.days = self.LADDER[i]
    b:SetScript('OnClick', function(btn) BL.settings.defaultDays = btn.days; BL:RefreshSettings() end)
  end
  local y = addToggles(f, p1, BLOCK_TOGGLES, -TOP - 72)
  local kl = self.Text(p1, 14); kl:SetPoint('TOPLEFT', 16, y - 10); kl:SetText(L['Delete from Expired after'])
  f.keep = self.Button(p1, 96, 30, '', 'input'); f.keep:SetPoint('TOPRIGHT', -16, y - 2)
  f.keep:SetScript('OnClick', function()
    local cur, nextVal = BL.settings.expiredKeepDays, KEEP_STEPS[1]
    for i, v in ipairs(KEEP_STEPS) do if v == cur then nextVal = KEEP_STEPS[i % #KEEP_STEPS + 1] end end
    BL.settings.expiredKeepDays = nextVal
    BL:Expire(); BL:RefreshSettings(); BL:Refresh()
  end)
  p1:SetHeight(-(y - 52))

  -- Mythic+ tab: its sections, each a page of its own.
  local names = {}
  for i, name in ipairs(MYTHIC_SECTIONS) do names[i] = L[name] end
  local secs = self.Segmented(f, names, 132, 24, 4); secs:SetPoint('TOPLEFT', 14, -96)
  f.secBar, f.secs = secs, secs.buttons
  f.mythic = {}
  for i, list in ipairs(MYTHIC_TOGGLES) do
    local p = scrollPage(f, SUB_TOP)
    p:SetHeight(-(addToggles(f, p, list, -TOP) - 14))
    f.mythic[i] = p
    f.secs[i]:SetScript('OnClick', function() f.sec = i; BL:RefreshSettings() end)
  end

  f.blacklist = p1
  for i, b in ipairs(f.tabs) do
    b:SetScript('OnClick', function() f.tab = i; BL:RefreshSettings() end)
  end
  f.tab, f.sec = 1, 1 -- Mythic+ first
  self.settingsFrame = f
end

function BL:RefreshSettings()
  local f = self.settingsFrame
  if not f then return end
  for i, page in ipairs(f.mythic) do page.scroll:SetShown(f.tab == 1 and i == f.sec) end
  f.blacklist.scroll:SetShown(f.tab == 2)
  for i, b in ipairs(f.tabs) do b:SetStyle(i == f.tab and 'accent' or 'seg') end
  f.secBar:SetShown(f.tab == 1) -- the whole bar, its background too
  for i, b in ipairs(f.secs) do b:SetStyle(i == f.sec and 'accent' or 'seg') end
  for _, b in ipairs(f.segs) do
    b:SetStyle(b.days == self.settings.defaultDays and 'accent' or 'seg')
    if b.days == 0 and b.days ~= self.settings.defaultDays then b.label:SetTextColor(1, 0.6, 0.6) end
  end
  for _, s in ipairs(f.switches) do s:SetOn(self.settings[s.key]) end
  for _, box in ipairs(f.tiers or {}) do
    if not box:HasFocus() then box:SetText(tostring(self.settings.ilvlTiers[box.tier] or 0)) end
    box:SetAlpha(self.settings.keyIlvl and 1 or 0.4)
  end
  f.keep:SetLabel(self.Amount(self.settings.expiredKeepDays, '%d day', '%d days'))
  f.language.font = self:LanguageFont(self.settings.language)
  f.language:SetLabel(self:LanguageName(self.settings.language))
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
