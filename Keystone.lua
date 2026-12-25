local _, BL = ...
local L = BL.L

-- List your Mythic Keystone in one step: drop it on the Mythic Keystone bar in Premade Groups, or click it
-- to use the one in your bags. The group gets the right dungeon and a title every Vetted reads
-- ("+14 NL"), then is listed as Blizzard's own "List Group" would.

local KEYSTONE = 138019 -- Legion's Mythic Keystone item
local ICON = 'Interface\\Icons\\INV_Relics_Hourglass'

local function bagKeystone()
  for bag = 0, NUM_BAG_SLOTS or 4 do
    for slot = 1, GetContainerNumSlots(bag) do
      if GetContainerItemID(bag, slot) == KEYSTONE then return GetContainerItemLink(bag, slot) end
    end
  end
end

-- Each keystone dungeon by its map id: the group finder's activity, its English name there, and
-- the keystone's own English name when it is another. A dungeon is kept and sent to the group by the
-- keystone's English name, whatever the language of the client.
local DUNGEONS = {
  [197] = { 459, 'Eye of Azshara' }, [198] = { 460, 'Darkheart Thicket' }, [199] = { 463, 'Black Rook Hold' },
  [200] = { 461, 'Halls of Valor' }, [206] = { 462, "Neltharion's Lair" }, [207] = { 464, 'Vault of the Wardens' },
  [208] = { 465, 'Maw of Souls' }, [209] = { 467, 'The Arcway' }, [210] = { 466, 'Court of Stars' },
  [227] = { 471, 'Lower Karazhan', 'Return to Karazhan: Lower' }, [234] = { 473, 'Upper Karazhan', 'Return to Karazhan: Upper' },
  [233] = { 476, 'Cathedral of Eternal Night' }, [239] = { 486, 'Seat of the Triumvirate' },
}
local function mapName(map)
  local ok, name = pcall(C_ChallengeMode.GetMapInfo, map)
  return ok and type(name) == 'string' and name ~= '' and name or nil
end
-- The map of the dungeon a text names, in English or in the client's language.
local function mapOf(text)
  if not text then return nil end
  for map, d in pairs(DUNGEONS) do
    local here = mapName(map)
    if text:find(d[3] or d[2], 1, true) or text:find(d[2], 1, true) or (here and text:find(here, 1, true)) then return map end
  end
end
local function dungeonText(dungeon)
  local map = mapOf(dungeon)
  return map and BL:DungeonName(DUNGEONS[map][3] or DUNGEONS[map][2], map) or dungeon
end

-- The keystone's dungeon (English name) and level. A keystone is a "keystone:mapID:level:..." link,
-- "keystone:itemID:mapID:level:..." in later clients; its text changes with the language.
local function readKeystone(link)
  if not link then return nil end
  local map, level
  local data = link:match('|Hkeystone:([%d:]+)')
  if data then
    local f = {}
    for n in data:gmatch('%d+') do f[#f + 1] = tonumber(n) end
    if f[1] and f[1] > 100000 then table.remove(f, 1) end
    map, level = f[1], f[2]
  end
  local text = link:match('|h%[(.-)%]|h') or ''
  if not DUNGEONS[map] then map = mapOf(text) end
  if not map then return nil end
  if not level or level < 1 or level > 99 then level = tonumber(text:match('%((%d+)%)%s*$')) end
  return DUNGEONS[map][3] or DUNGEONS[map][2], level
end

-- The Mythic Keystone activity of a dungeon, when the group finder offers it to you.
local function keystoneActivity(dungeon)
  local d = DUNGEONS[mapOf(dungeon)]
  if not d then return nil end
  for _, id in ipairs(C_LFGList.GetAvailableActivities() or {}) do
    if id == d[1] then return id, d[2] end
  end
end

-- The item level to ask for: the tier of the key's level, never above your own equipped item
-- level, or the group finder refuses the listing.
local TIER_FROM = { 2, 5, 10, 15, 20 }
local function requiredIlvl(level)
  if not BL.settings.keyIlvl or not level then return 0 end
  local want = 0
  for i, from in ipairs(TIER_FROM) do
    if level >= from then want = BL.settings.ilvlTiers[i] or want end
  end
  local _, equipped = GetAverageItemLevel()
  return math.max(0, math.min(want, math.floor(equipped or 0)))
end
BL.RequiredIlvl = requiredIlvl

local function listKey(dungeon, level)
  if IsInGroup() and not UnitIsGroupLeader('player') then BL:Print(L['Only the group leader can list the group.']); return end
  if C_LFGList.GetActiveEntryInfo() then BL:Print(L['You already have a group listed.']); return end
  local activityID, name = keystoneActivity(dungeon)
  if not activityID then BL:Print((L['Could not find the group finder entry for %s.']):format(dungeonText(dungeon))); return end
  local abbr = BL.DUNGEON_ABBR and BL.DUNGEON_ABBR[name] or name
  local title = level and ('+%d %s'):format(level, abbr) or abbr
  -- activity, title, item level, honor level, voice chat, description, auto accept, private
  local ilvl = requiredIlvl(level)
  C_LFGList.CreateListing(activityID, title, ilvl, 0, '', '', false, false)
  BL:Print(ilvl > 0 and (L['Listed %s, item level %d.']):format(title, ilvl) or (L['Listed %s.']):format(title))
end

function BL:ListKeystone(link)
  link = link or bagKeystone()
  if not link then self:Print(L['No Mythic Keystone in your bags.']); return end
  local dungeon, level = readKeystone(link)
  if not dungeon then self:Print(L['Could not read that keystone.']); return end
  listKey(dungeon, level)
end

-- The keys of the rest of the group. Members with Vetted tell each other theirs; a keystone
-- linked in party chat is kept too, for members without it.
local PREFIX = 'Vetted'
local party = {} -- full name -> { dungeon, level, linked }
-- Keystones linked to you in a whisper, kept half an hour, in or out of a group: someone asking
-- you to list theirs.
local whispered = {} -- full name -> { dungeon, level, t }
local WHISPER_KEEP = 30 * 60
if RegisterAddonMessagePrefix then RegisterAddonMessagePrefix(PREFIX) end

local function sendMine(force)
  if not IsInGroup(LE_PARTY_CATEGORY_HOME) then return end
  local dungeon, level = readKeystone(bagKeystone())
  local msg = dungeon and ('K;%d;%s'):format(level or 0, dungeon) or 'K;0;'
  if msg ~= BL.sentKey or force then
    BL.sentKey = msg
    SendAddonMessage(PREFIX, msg, 'PARTY')
  end
end

local function members()
  local list = {}
  for i = 1, GetNumSubgroupMembers() do
    local name = BL:UnitFullName('party' .. i)
    if name then list[#list + 1] = name end
  end
  return list
end

-- Your key first, then the group's, in party order.
function BL:GroupKeys()
  local keys = {}
  local dungeon, level = readKeystone(bagKeystone())
  if dungeon then keys[1] = { dungeon = dungeon, level = level } end
  if IsInGroup() then
    for _, name in ipairs(members()) do
      local k = party[name]
      if k and k.dungeon then keys[#keys + 1] = { dungeon = k.dungeon, level = k.level, owner = name, linked = k.linked } end
    end
  end
  -- Keys whispered to you, newest first, unless their owner's key is already in the list.
  local shown, recent = {}, {}
  for _, k in ipairs(keys) do if k.owner then shown[k.owner] = true end end
  local now = GetTime()
  for name, w in pairs(whispered) do
    if not BL.settings.whisperKeys then break end
    if now - w.t > WHISPER_KEEP then whispered[name] = nil
    elseif not shown[name] then recent[#recent + 1] = { dungeon = w.dungeon, level = w.level, owner = name, whisper = true, t = w.t } end
  end
  table.sort(recent, function(a, b) return a.t > b.t end)
  for _, k in ipairs(recent) do keys[#keys + 1] = k end
  return keys
end

-- A keystone link in a chat message: the bag item (item:138019) or, as the client sends it, a
-- "keystone:" link. Returns the dungeon and level.
local function linkedKey(msg)
  local link = msg and (msg:match('(|c%x+|Hkeystone:.-|h.-|h|r)') or msg:match('(|c%x+|Hitem:138019:.-|h.-|h|r)'))
  if link then return readKeystone(link) end
end

local GROUP_CHAT = { CHAT_MSG_PARTY = true, CHAT_MSG_PARTY_LEADER = true, CHAT_MSG_INSTANCE_CHAT = true, CHAT_MSG_INSTANCE_CHAT_LEADER = true }

local events = CreateFrame('Frame')
events:RegisterEvent('CHAT_MSG_ADDON')
for e in pairs(GROUP_CHAT) do events:RegisterEvent(e) end
events:RegisterEvent('CHAT_MSG_WHISPER')
events:RegisterEvent('GROUP_ROSTER_UPDATE')
events:RegisterEvent('BAG_UPDATE_DELAYED')
events:SetScript('OnEvent', function(_, event, a1, a2, a3, a4)
  if event == 'CHAT_MSG_ADDON' then
    if a1 ~= PREFIX then return end
    local sender = BL:FullName(a4)
    if not sender or sender == BL:MyFullName() then return end
    if a2 == 'Q' then
      sendMine(true)
    else
      local level, dungeon = a2:match('^K;(%d+);(.*)$')
      if level then
        party[sender] = dungeon ~= '' and { dungeon = dungeon, level = tonumber(level) > 0 and tonumber(level) or nil } or nil
      end
    end
  elseif GROUP_CHAT[event] or event == 'CHAT_MSG_WHISPER' then
    if BL.debug and a1 and a1:find('|H', 1, true) then BL:Print('Chat link: ' .. a1:gsub('|', '||')) end
    local sender = BL:FullName(a2)
    if not sender or sender == BL:MyFullName() then return end
    local dungeon, level = linkedKey(a1)
    if not dungeon then return end
    if event == 'CHAT_MSG_WHISPER' then
      whispered[sender] = { dungeon = dungeon, level = level, t = GetTime() }
    else
      local known = party[sender]
      if not (known and not known.linked) then party[sender] = { dungeon = dungeon, level = level, linked = true } end
    end
  elseif event == 'GROUP_ROSTER_UPDATE' then
    if not IsInGroup() then wipe(party); BL.sentKey = nil; BL.askedKeys = nil; return end
    local here = {}
    for _, name in ipairs(members()) do here[name] = true end
    for name in pairs(party) do if not here[name] then party[name] = nil end end
    if not BL.askedKeys and IsInGroup(LE_PARTY_CATEGORY_HOME) then
      BL.askedKeys = true
      SendAddonMessage(PREFIX, 'Q', 'PARTY')
    end
    sendMine(true)
  elseif event == 'BAG_UPDATE_DELAYED' then
    sendMine()
  end
end)

-- A "Mythic Keystone" bar under the Premade Groups categories, made like Blizzard's own
-- (Questing, Dungeons...): drop the keystone on it, or click it to list the one in your bags.
-- Which setting shows or hides a Blizzard category button. Raids come twice (Legion, Legacy):
-- the filter tells them apart (2 is Legacy).
local CATEGORIES = { [1] = 'catQuesting', [2] = 'catDungeons', [3] = 'catRaidsLegion', [5] = 'catScenarios', [6] = 'catCustom' }
local function categoryKey(b)
  if b.categoryID == 3 and b.filters == (LE_LFG_LIST_FILTER_NOT_RECOMMENDED or 2) then return 'catRaidsLegacy' end
  return CATEGORIES[b.categoryID]
end

local function categoryShown(key)
  return BL.settings[key] ~= false
end

-- Put the keystone bar first, hide the categories the player turned off, close the gaps, and
-- make the buttons a little shorter when more than Blizzard's six have to fit. Runs after every
-- Blizzard update of the category page.
local ROOM = 6 -- buttons the page has room for at their normal height
local base, gap, height
local function layout()
  local parent = LFGListFrame.CategorySelection
  local buttons = parent.CategoryButtons or {}
  if not buttons[1] then return end
  if not base then
    base = { buttons[1]:GetPoint(1) }
    gap = buttons[2] and select(5, buttons[2]:GetPoint(1)) or -3
    height = buttons[1]:GetHeight()
  end
  local bar = BL.keystoneBar
  local visible = {}
  if bar then
    bar:SetShown(BL.settings.keystoneBar ~= false)
    if bar:IsShown() then visible[1] = bar end
  end
  for _, b in ipairs(buttons) do
    if b:IsShown() then
      local key = categoryKey(b)
      if key and not categoryShown(key) then b:Hide() else visible[#visible + 1] = b end
    end
  end
  local h = height
  if #visible > ROOM then h = math.floor((ROOM * height + (ROOM - #visible) * math.abs(gap)) / #visible) end
  for i, b in ipairs(visible) do
    b:SetSize(buttons[1]:GetWidth(), h)
    b:ClearAllPoints()
    if i == 1 then b:SetPoint(unpack(base)) else b:SetPoint('TOP', visible[i - 1], 'BOTTOM', 0, gap) end
  end
  -- A hidden category can't stay selected.
  local sel = parent.selectedCategory
  if sel and type(LFGListCategorySelection_SelectCategory) == 'function' then
    local still, first
    for _, b in ipairs(visible) do
      if b ~= bar then
        first = first or b
        if b.categoryID == sel and b.filters == parent.selectedFilters then still = true end
      end
    end
    if first and not still then LFGListCategorySelection_SelectCategory(parent, first.categoryID, first.filters) end
  end
end

function BL:RefreshCategories()
  local parent = LFGListFrame and LFGListFrame.CategorySelection
  if not parent or not BL.keystoneBar then return end
  if parent:IsShown() and type(LFGListCategorySelection_UpdateCategoryButtons) == 'function' then
    LFGListCategorySelection_UpdateCategoryButtons(parent)
  else
    layout()
  end
end

local function build()
  local parent = LFGListFrame and LFGListFrame.CategorySelection
  if not parent or BL.keystoneBar then return end
  local ok, b = pcall(CreateFrame, 'Button', 'VettedKeystoneBar', parent, 'LFGListCategoryTemplate')
  if not ok then b = CreateFrame('Button', 'VettedKeystoneBar', parent) end
  if b.Icon and b.Icon.SetAtlas then b.Icon:SetAtlas('groupfinder-button-dungeons') end
  if not b.Label then
    b.Label = b:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
    b.Label:SetPoint('LEFT', 14, 0)
  end
  b.Label:SetText(L['List My Key'])
  b.key = b:CreateTexture(nil, 'OVERLAY'); b.key:SetSize(22, 22); b.key:SetPoint('RIGHT', -10, 0); b.key:SetTexture(ICON)
  if b.SelectedTexture then b.SelectedTexture:Hide() end
  b:RegisterForClicks('LeftButtonUp')
  local function drop()
    local kind, itemID, link = GetCursorInfo()
    if kind == 'item' and itemID == KEYSTONE then
      ClearCursor()
      BL:ListKeystone(link)
      return true
    end
  end
  b:SetScript('OnReceiveDrag', drop)
  b:SetScript('OnClick', function(self) if not drop() then BL:ListMyKey(self) end end)
  b:SetScript('OnEnter', function(self)
    GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
    local dungeon, level = readKeystone(bagKeystone())
    if dungeon then
      GameTooltip:SetText(level and (L['List My Key: %s']):format(dungeonText(dungeon) .. ' (' .. level .. ')') or (L['List My Key: %s']):format(dungeonText(dungeon)))
    else
      GameTooltip:SetText(L['List My Key: no keystone in your bags'])
    end
    GameTooltip:Show()
  end)
  b:SetScript('OnLeave', function() GameTooltip:Hide() end)
  BL.keystoneBar = b
  -- Blizzard can rebuild the buttons through a reference it took at load, which the global hook
  -- never sees: then they showed for a moment before going. Laying out again whenever the page or
  -- one of its buttons is shown runs before the frame is drawn, so a hidden category never shows.
  local busy, hooked = false, {}
  local function relayout()
    if busy then return end
    busy = true
    local ok, err = pcall(layout)
    for _, cb in ipairs(parent.CategoryButtons or {}) do
      if not hooked[cb] then hooked[cb] = true; cb:HookScript('OnShow', relayout) end
    end
    busy = false
    if not ok then geterrorhandler()(err) end
  end
  parent:HookScript('OnShow', relayout)
  relayout()
  if type(LFGListCategorySelection_UpdateCategoryButtons) == 'function' then
    hooksecurefunc('LFGListCategorySelection_UpdateCategoryButtons', relayout)
  end
end

-- List your key, or pick one of the group's from a menu under anchor.
function BL:ListMyKey(anchor)
  local keys = self:GroupKeys()
  if #keys == 0 then self:Print(L['Nobody in your group has a Mythic Keystone you can see.']); return end
  -- Only your own key is listed in one click; someone else's is always picked from the menu.
  if #keys == 1 and not keys[1].owner then listKey(keys[1].dungeon, keys[1].level); return end
  self:KeyMenu(anchor, keys)
end

-- The keys to choose from, under the bar.
function BL:KeyMenu(anchor, keys)
  local m = self.keyMenu
  if not m then
    m = CreateFrame('Frame', nil, UIParent)
    m:SetFrameStrata('DIALOG'); m:EnableMouse(true)
    BL.Panel(m, 8)
    m.rows = {}
    self.keyMenu = m
  elseif m:IsShown() then
    m:Hide(); return
  end
  local h = 26
  for i, k in ipairs(keys) do
    local r = m.rows[i]
    if not r then
      r = CreateFrame('Button', nil, m); r:SetHeight(h)
      r:SetPoint('TOPLEFT', 6, -6 - (i - 1) * h); r:SetPoint('TOPRIGHT', -6, -6 - (i - 1) * h)
      r.hl = r:CreateTexture(nil, 'HIGHLIGHT'); r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 1, 1, 0.08)
      r.key = BL.Text(r, 13); r.key:SetPoint('LEFT', 8, 0)
      r.who = BL.Text(r, 12, BL.COLORS.sub, 'RIGHT'); r.who:SetPoint('RIGHT', -8, 0)
      m.rows[i] = r
    end
    r.key:SetText(k.level and ('%s (%d)'):format(dungeonText(k.dungeon), k.level) or dungeonText(k.dungeon))
    r.who:SetText(k.owner and (Ambiguate(k.owner, 'short') .. (k.whisper and (' (' .. L['whisper'] .. ')') or k.linked and (' (' .. L['linked'] .. ')') or '')) or L['You'])
    r:SetScript('OnClick', function() m:Hide(); listKey(k.dungeon, k.level) end)
    r:Show()
  end
  for i = #keys + 1, #m.rows do m.rows[i]:Hide() end
  m:SetParent(anchor:GetParent()); m:SetFrameStrata('DIALOG'); m:SetFrameLevel(anchor:GetFrameLevel() + 10)
  m:ClearAllPoints()
  m:SetPoint('TOPLEFT', anchor, 'BOTTOMLEFT', 0, -2)
  m:SetSize(math.max(anchor:GetWidth(), 260), 12 + #keys * h)
  m:Show()
end

function BL:InstallKeystone()
  if LFGListFrame then build() end
end
