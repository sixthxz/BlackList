local ADDON, BL = ...
local L = BL.L

-- The Mythic+ and Guide sections of the main window. The BlackList section is built in UI.lua.

local HEAD_H = 54

local function wrapText(parent, size, color)
  local fs = BL.Text(parent, size, color)
  fs:SetWordWrap(true)
  fs:SetJustifyV('TOP')
  return fs
end

local function buildMythic(f)
  local C = BL.COLORS
  local page = CreateFrame('Frame', nil, f); page:SetAllPoints()
  local who = BL.Text(page, 14); who:SetPoint('TOPLEFT', 18, -(HEAD_H + 14))
  page.who = who

  -- Your record, drawn by the same code as the hover, in a tooltip without its border.
  local tip = CreateFrame('GameTooltip', 'VettedMyKeysTip', page, 'GameTooltipTemplate')
  if tip.SetBackdrop then tip:SetBackdrop(nil) end
  BL:EmbedTip(tip, page)
  page.tip = tip

  page.none = wrapText(page, 13, C.sub)
  page.none:SetPoint('TOPLEFT', 18, -(HEAD_H + 44)); page.none:SetWidth(f:GetWidth() - 36)

  -- The data's date and the server's average, alone at the foot (List My Key is in Premade
  -- Groups and /vt key; Settings is the gear in the title bar).
  page.updated = BL.Text(page, 12, C.sub, 'CENTER'); page.updated:SetPoint('BOTTOM', 0, 14)
  page.server = BL.Text(page, 12, C.sub, 'CENTER'); page.server:SetPoint('BOTTOM', page.updated, 'TOP', 0, 4)
  f.pages.mythic = page
end

-- The guide draws its examples live, with the player's own name: each league's color and
-- effect, the stars, a hover and group rows, the List My Key bar and the BlackList warnings.
local SAMPLE_REALM = 'Guide' -- no real realm: the example record can't be anyone's
local SAMPLE = '41:96:91:24:20:1450:0:14.2/13.3/15.1/16.2/12.3/14.2/15.2/13.1/11.3'

local function me() return UnitName('player') or L['You'] end

local function hexOf(color)
  local r, g, b = color:match('(%d+):(%d+):(%d+)')
  return ('%02x%02x%02x'):format(r, g, b)
end

local function leagueText(i)
  local lg = BL.LEAGUES[i]
  return '|cff' .. hexOf(lg.color) .. (lg.top and 'Top 200 #3' or lg.name) .. '|r'
end

local RANGES = { 'top 200 players', '1400 and up', '1200 - 1399', '1000 - 1199', '706 - 999', '0 - 705' }

local function sampleName()
  local d = VettedKeys
  if type(d) == 'table' and type(d.players) == 'table' then
    d.players[(me() .. '-' .. SAMPLE_REALM):lower()] = SAMPLE
  end
  return me() .. '-' .. SAMPLE_REALM
end

local function sampleDungeon()
  local d = VettedKeys
  local first = d and d.dungeons and d.dungeons[4]
  return first and BL:DungeonName(first[2], first[1]) or L['Halls of Valor']
end

-- A group finder row: name (with its league's effect) and stars on top; dungeon, key level and
-- league below.
-- members: { role, class } at the right end, as in Premade Groups: class icons (tanks, healers,
-- then damage), and the roles still missing faded in the empty slots.
local CLASS_CIRCLES = 'Interface\\TargetingFrame\\UI-Classes-Circles'
local ROLE_ICONS = 'Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES'
local ROLE_COORDS = {
  TANK = { 0, 19/64, 22/64, 41/64 }, HEALER = { 20/64, 39/64, 1/64, 20/64 }, DAMAGER = { 20/64, 39/64, 22/64, 41/64 },
}
local function slotsOf(members)
  local slots, count = {}, { TANK = 0, HEALER = 0, DAMAGER = 0 }
  for _, m in ipairs(members) do slots[#slots + 1] = { class = m[2] }; count[m[1]] = count[m[1]] + 1 end
  for _, role in ipairs({ 'TANK', 'HEALER', 'DAMAGER' }) do
    for _ = count[role] + 1, (role == 'DAMAGER' and 3 or 1) do slots[#slots + 1] = { need = role } end
  end
  return slots
end
local function groupRow(parent, y, league, stars, dungeon, level, members)
  local W = parent:GetWidth()
  local r = CreateFrame('Frame', nil, parent)
  r:SetSize(W - 60, 40); r:SetPoint('TOPLEFT', 30, y)
  local bg = r:CreateTexture(nil, 'BACKGROUND'); bg:SetAllPoints(); bg:SetColorTexture(1, 1, 1, 0.04)
  local right = -10
  if members and CLASS_ICON_TCOORDS then
    local slots = slotsOf(members)
    for i = 5, 1, -1 do
      local slot = slots[i] or {}
      local icon = r:CreateTexture(nil, 'ARTWORK'); icon:SetSize(18, 18)
      icon:SetPoint('RIGHT', right - (5 - i) * 20, 0)
      if slot.class and CLASS_ICON_TCOORDS[slot.class] then
        icon:SetTexture(CLASS_CIRCLES); icon:SetTexCoord(unpack(CLASS_ICON_TCOORDS[slot.class]))
      elseif slot.need then
        icon:SetTexture(ROLE_ICONS); icon:SetTexCoord(unpack(ROLE_COORDS[slot.need]))
        icon:SetDesaturated(true); icon:SetAlpha(0.55)
      elseif not (icon.SetAtlas and pcall(icon.SetAtlas, icon, 'groupfinder-icon-emptyslot')) then
        icon:Hide()
      end
    end
    right = right - 5 * 20 - 8
  end
  local name = r:CreateFontString(nil, 'OVERLAY', 'GameFontNormal'); name:SetPoint('TOPLEFT', 10, -5); name:SetText(me())
  local st = r:CreateFontString(nil, 'OVERLAY', 'GameFontHighlight'); st:SetPoint('TOPRIGHT', right, -5)
  st:SetText(BL:StarsText(stars, 14))
  local line = r:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall'); line:SetPoint('BOTTOMLEFT', 10, 5)
  line:SetText(('|cffd9d9d9%s|r  |cffffffff+%d|r'):format(dungeon, level))
  local lg = r:CreateFontString(nil, 'OVERLAY', 'GameFontHighlight'); lg:SetPoint('BOTTOMRIGHT', right, 4)
  lg:SetText(leagueText(league))
  r.name = name; r.league = league
  parent.rows = parent.rows or {}; parent.rows[#parent.rows + 1] = r
  return r
end

local DRAW = {}

DRAW.welcome = function(area)
  groupRow(area, -185, 3, 4.1, 'HoV', 15)
  local note = BL.Text(area, 12, BL.COLORS.sub, 'CENTER'); note:SetPoint('TOP', 0, -235)
  note:SetText(L['This is you, as others see you in the group finder.'])
end

DRAW.leagues = function(area)
  for i = #BL.LEAGUES, 1, -1 do
    local y = -180 - (#BL.LEAGUES - i) * 30
    local r = CreateFrame('Frame', nil, area); r:SetSize(area:GetWidth() - 60, 26); r:SetPoint('TOPLEFT', 30, y)
    local name = r:CreateFontString(nil, 'OVERLAY', 'GameFontNormal'); name:SetPoint('LEFT', 8, 0); name:SetText(me())
    local lg = BL.Text(r, 13); lg:SetPoint('LEFT', 150, 0); lg:SetText(leagueText(i))
    local range = BL.Text(r, 12, BL.COLORS.sub, 'RIGHT'); range:SetPoint('RIGHT', -8, 0); range:SetText(L[RANGES[i]])
    r.name = name; r.league = i
    area.rows = area.rows or {}; area.rows[#area.rows + 1] = r
  end
end

DRAW.stars = function(area)
  local rows = {
    { 5, 'Far more chests than usual' }, { 4, 'More chests than usual' }, { 3, 'The server average' },
    { 2, 'Fewer chests than usual' }, { 1, 'Far fewer chests' },
  }
  for i, row in ipairs(rows) do
    local y = -182 - (i - 1) * 32
    local st = area:CreateFontString(nil, 'OVERLAY', 'GameFontHighlight'); st:SetPoint('TOPLEFT', 40, y)
    st:SetText(BL:StarsText(row[1], 18))
    local t = BL.Text(area, 13, i == 3 and BL.COLORS.text or BL.COLORS.sub); t:SetPoint('LEFT', st, 'RIGHT', 16, 0); t:SetText(L[row[2]])
  end
end

local tips = 0
DRAW.hover = function(area)
  tips = tips + 1
  local tip = CreateFrame('GameTooltip', 'VettedGuideTip' .. tips, area, 'GameTooltipTemplate')
  BL:EmbedTip(tip, area)
  area.tip = tip
end

DRAW.groups = function(area)
  groupRow(area, -178, 1, 4.6, 'CoS', 18, { { 'TANK', 'PALADIN' }, { 'HEALER', 'PRIEST' }, { 'DAMAGER', 'WARLOCK' }, { 'DAMAGER', 'MAGE' } })
  groupRow(area, -222, 2, 4.0, 'HoV', 15, { { 'DAMAGER', 'DEMONHUNTER' }, { 'DAMAGER', 'ROGUE' }, { 'DAMAGER', 'HUNTER' } })
  groupRow(area, -266, 3, 3.4, 'NL', 12, { { 'TANK', 'DEATHKNIGHT' }, { 'DAMAGER', 'WARRIOR' } })
  groupRow(area, -310, 5, 2.8, 'MoS', 8, { { 'HEALER', 'DRUID' } })
end

DRAW.listkey = function(area)
  local bar = CreateFrame('Frame', nil, area); bar:SetSize(300, 34); bar:SetPoint('TOP', 0, -190)
  local bg = bar:CreateTexture(nil, 'BACKGROUND'); bg:SetAllPoints()
  if bg.SetAtlas and pcall(bg.SetAtlas, bg, 'groupfinder-button-dungeons') then else bg:SetColorTexture(0.25, 0.16, 0.08, 1) end
  local label = bar:CreateFontString(nil, 'OVERLAY', 'GameFontNormal'); label:SetPoint('LEFT', 14, 0); label:SetText(L['List My Key'])
  local icon = bar:CreateTexture(nil, 'OVERLAY'); icon:SetSize(22, 22); icon:SetPoint('RIGHT', -10, 0)
  icon:SetTexture('Interface\\Icons\\INV_Relics_Hourglass')
  local tip = area:CreateFontString(nil, 'OVERLAY', 'GameFontHighlight'); tip:SetPoint('TOP', bar, 'BOTTOM', 0, -10)
  tip:SetText((L['List My Key: %s']):format(sampleDungeon() .. ' (14)'))
  local title = area:CreateFontString(nil, 'OVERLAY', 'GameFontHighlight'); title:SetPoint('TOP', tip, 'BOTTOM', 0, -14)
  title:SetText((L['Listed as %s, item level %d']):format('|cffffd100+14 HoV|r', 870))
end

-- Pills like the duration buttons of the BlackList.
local function pill(parent, label, accent)
  local b = BL.Button(parent, 92, 28, label, accent and 'accent' or 'seg', 14)
  b:EnableMouse(false)
  return b
end

DRAW.blacklist = function(area)
  local how = BL.Text(area, 13, BL.COLORS.sub); how:SetPoint('TOPLEFT', 30, -188)
  how:SetText(L['Right-click a name, or use + Target and + By name. For how long:'])
  -- One line, above the durations: a little smaller in the narrow window when it does not fit.
  local room = area:GetWidth() - 48
  for size = 13, 10, -1 do
    how:SetFont(BL.font, size, '')
    if how:GetStringWidth() <= room then break end
  end
  local prev
  for i, days in ipairs(BL.LADDER) do
    local p = pill(area, BL:DurationText(days), days == BL.settings.defaultDays)
    if prev then p:SetPoint('LEFT', prev, 'RIGHT', 6, 0) else p:SetPoint('TOPLEFT', 30, -212) end
    prev = p
  end
  local lines = {
    (L['When the time is up they move to %s by themselves.']):format('|cffffffff' .. L['Expired'] .. '|r'),
    (L['%s takes them off early, from their entry.']):format('|cffffffff' .. L['Release now'] .. '|r'),
    (L['Expired entries are deleted after %s (Settings).']):format(BL.Amount(BL.settings.expiredKeepDays or 90, '%d day', '%d days')),
    L['Vetted keeps what they said in the last half hour, so you remember why.'],
  }
  local y = -256
  for _, l in ipairs(lines) do
    local t = wrapText(area, 13, BL.COLORS.text); t:SetPoint('TOPLEFT', 30, y); t:SetWidth(room); t:SetText(l)
    y = y - math.max(22, math.ceil(t:GetStringHeight()) + 8)
  end
end

DRAW.blacklist2 = function(area)
  local rows = {
    { '|cffd6333fVetted:|r ' .. (L['%s is on your BlackList']):format(me()), L['in your chat, when they join your group or apply'] },
    { '|cffff5a5a' .. L['On your BlackList'] .. '|r', L['on their tooltip, and marked in Premade Groups'] },
    { '|cffb0b0b8' .. L['Invite cancelled'] .. '|r', L['if you invite them by mistake'] },
    { '[Vetted] Blacklisted player detected in group: ' .. me(), L['to your group, if you turn it on'] },
  }
  local y = -188
  for _, r in ipairs(rows) do
    local a = BL.Text(area, 13); a:SetPoint('TOPLEFT', 30, y); a:SetText(r[1])
    local b = BL.Text(area, 12, BL.COLORS.sub); b:SetPoint('TOPLEFT', a, 'BOTTOMLEFT', 0, -4); b:SetText(r[2])
    y = y - 46
  end
end

local GUIDE = {
  { 'welcome', 'Welcome to Vetted',
    'Vetted shows every player\'s Mythic+ record: their league for the season, and stars for how they play now. It also keeps your BlackList.' },
  { 'leagues', 'Score and leagues',
    'Your score adds up your best key in each dungeon this season. It puts you in a league, and from Pumper up your name glows.' },
  { 'stars', 'Stars: Performance',
    'Stars rate your last 40 keys: your chests against what the server usually gets in the same dungeon at the same level.' },
  { 'hover', 'Hover a player',
    'Hover anyone in the group finder or on your friends list to see their stars, how often they time keys, their league and score, and their best key in that dungeon.' },
  { 'groups', 'The group list',
    'Each group shows its leader with their stars, the dungeon and key level from the title, the leader\'s league, the class of each member, and in gray the roles it still needs.' },
  { 'listkey', 'List My Key',
    'First in Premade Groups. Click it to list your keystone; in a group, pick anyone\'s key. It asks for the item level that fits the key.' },
  { 'blacklist', 'Your BlackList',
    'Block players you don\'t want to play with again, for a while or for good.' },
  { 'blacklist2', 'When they show up',
    'Vetted tells you whenever someone on your BlackList comes near your group.' },
}

-- The guide's pages, in any frame: the Guide section of the main window, or its own larger
-- window. done() runs on the last page's Done.
local refreshGuide
local function buildGuide(host, done)
  local C = BL.COLORS
  local page = CreateFrame('Frame', nil, host); page:SetAllPoints()
  page.areas = {}
  for i, g in ipairs(GUIDE) do
    local area = CreateFrame('Frame', nil, page); area:SetAllPoints(); area:Hide()
    local title = BL.Text(area, 18); title:SetPoint('TOPLEFT', 24, -(HEAD_H + 22)); title:SetText(L[g[2]])
    local body = wrapText(area, 14, C.text)
    body:SetPoint('TOPLEFT', title, 'BOTTOMLEFT', 0, -10); body:SetWidth(host:GetWidth() - 48); body:SetSpacing(3)
    body:SetText(L[g[3]])
    DRAW[g[1]](area)
    area.kind = g[1]
    page.areas[i] = area
  end
  page.back = BL.Button(page, 90, 32, L['Back'], 'ghost'); page.back:SetPoint('BOTTOMLEFT', 16, 16)
  page.next = BL.Button(page, 90, 32, L['Next'], 'accent'); page.next:SetPoint('BOTTOMRIGHT', -16, 16)
  page.count = BL.Text(page, 12, C.sub, 'CENTER'); page.count:SetPoint('BOTTOM', 0, 26)
  page.at = 1
  page.back:SetScript('OnClick', function() page.at = math.max(1, page.at - 1); refreshGuide(page) end)
  page.next:SetScript('OnClick', function()
    if page.at < #GUIDE then page.at = page.at + 1; refreshGuide(page) else done() end
  end)
  return page
end

-- The larger guide window: opens by itself the first time, and from "Launch guide".
local function buildGuideWindow()
  local w = CreateFrame('Frame', 'VettedGuide', UIParent)
  w:SetSize(620, 500); w:SetPoint('CENTER', 0, 40)
  w:SetFrameStrata('DIALOG'); w:SetToplevel(true)
  BL.Panel(w, 14)
  w:Hide()
  tinsert(UISpecialFrames, 'VettedGuide')
  w:SetMovable(true); w:SetClampedToScreen(true); w:EnableMouse(true); w:RegisterForDrag('LeftButton')
  w:SetScript('OnDragStart', w.StartMoving); w:SetScript('OnDragStop', w.StopMovingOrSizing)
  local head = BL.Bar(w, HEAD_H, 14)
  local mark = head:CreateTexture(nil, 'ARTWORK')
  mark:SetTexture('Interface\\AddOns\\' .. ADDON .. '\\Media\\icon64'); mark:SetSize(22, 22); mark:SetPoint('LEFT', 12, 0)
  local title = BL.Text(head, 16); title:SetPoint('LEFT', mark, 'RIGHT', 8, 0); title:SetText('Vetted · ' .. L['Guide'])
  local close = BL.CloseButton(head, function() w:Hide() end); close:SetPoint('RIGHT', -12, 0)
  w.page = buildGuide(w, function() w:Hide() end)
  BL.guideWindow = w
  return w
end

function BL:LaunchGuide()
  local w = self.guideWindow or buildGuideWindow()
  w.page.at = 1
  w:Show(); w:Raise()
  refreshGuide(w.page)
end

-- Effects and the live hover start when their page shows.
local function showArea(area)
  for _, r in ipairs(area.rows or {}) do BL:NameFx(r, r.name, r.league) end
  if area.kind == 'hover' then
    local tip = area.tip
    tip:SetOwner(area, 'ANCHOR_NONE')
    tip:ClearAllPoints(); tip:SetPoint('TOP', area, 'TOP', 0, -178)
    tip:ClearLines()
    tip:AddLine(me())
    BL:KeysTooltip(tip, sampleName(), sampleDungeon(), 'line')
    tip:Show()
  end
end

function BL:BuildMenuPages(f)
  if not f or not f.pages then return end
  buildMythic(f)
  local page = buildGuide(f, function() BL.section = 'mythic'; BL:Refresh() end)
  local launch = BL.Button(page, 116, 26, L['Launch guide'], 'ghost')
  launch:SetPoint('TOPRIGHT', -16, -(HEAD_H + 16))
  launch:SetScript('OnClick', function() BL:LaunchGuide() end)
  f.pages.guide = page
  -- The first time, the larger guide opens by itself.
  if not self.settings.seenGuide then
    self.settings.seenGuide = true
    C_Timer.After(4, function() BL:LaunchGuide() end)
  end
end

function BL:RefreshMenuPage(section)
  local f = self.frame
  if section == 'mythic' then
    local page = f.pages.mythic
    local me = self:MyFullName()
    page.who:SetText(me or '')
    local tip = page.tip
    tip:SetOwner(page, 'ANCHOR_NONE')
    tip:ClearAllPoints(); tip:SetPoint('TOPLEFT', page, 'TOPLEFT', 8, -(HEAD_H + 30))
    tip:SetMinimumWidth(f:GetWidth() - 28)
    tip:ClearLines()
    if me and self:Keys(me) then
      tip:AddLine(me:match('^[^-]+') or me)
      self:KeysTooltip(tip, me, nil, nil)
      tip:Show()
      page.none:Hide()
    else
      tip:Hide()
      page.none:SetText(L['You have no Mythic+ keys in the data yet. Your record shows up here after your first keys of the season and the next data update.'])
      page.none:Show()
    end
    local updated = VettedKeys and VettedKeys.updated
    local text = updated and (L['Data from %s']):format(BL:DateText(updated, true, true)) or ''
    -- The whole server this season (every key): average chests and % in time.
    local sc, st = VettedKeys and VettedKeys.serverChests, VettedKeys and VettedKeys.serverTimed
    -- Two short lines, so the foot keeps a margin on both sides.
    page.server:SetText(sc and st and (L['Server average: +%.1f chests  ·  %d%% timed']):format(sc / 10, st) or '')
    page.updated:SetText(text)
  elseif section == 'guide' then
    refreshGuide(f.pages.guide)
  end
end

refreshGuide = function(page)
  for i, area in ipairs(page.areas) do
    area:SetShown(i == page.at)
    if i == page.at then showArea(area) end
  end
  page.count:SetText(page.at .. ' / ' .. #page.areas)
  page.back:SetShown(page.at > 1)
  page.next:SetLabel(page.at < #page.areas and L['Next'] or L['Done'])
end
