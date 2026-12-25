local ADDON, BL = ...
_G.Vetted = BL
local L = BL.L

local DAY = 86400
BL.DAY = DAY

BL.LADDER = { 7, 30, 90, 0 }
BL.MESSAGES_KEPT = 10

local DEFAULTS = {
  defaultDays = 30,
  quickBlock = false,
  guardInvites = true,
  sound = true,
  markLFG = true,
  announce = true,
  minimap = true,
  minimapAngle = 200,
  language = 'auto', -- the client's, or one of Locale.lua's
  expiredKeepDays = 90,
  keysLFG = true,
  keysWorld = true,
  keysFriends = true,
  keysTipFx = true, -- league effects on the league line of tooltips
  keysNameFx = true, -- league effects on names in Premade Groups
  whisperKeys = true, -- keys whispered to you are offered in List My Key
  staleWarn = true, -- warn at login when the Mythic+ data is old
  keysFull = false, -- tooltips: compact summary (Shift for everything) or every detail
  lfgClassIcons = true, -- Premade Groups: the members' class icons in place of their role icons
  -- Dungeon groups shown in Premade Groups, by difficulty. Mythic+ always; heroic
  -- and normal start hidden.
  lfgMythic = true,
  lfgHeroic = false,
  lfgNormal = false,
  keystoneBar = true,
  lfgCoreOnly = true, -- new installs: only Dungeons and Legion raids in Premade Groups
  keyIlvl = true,
  catQuesting = false, catDungeons = true, catScenarios = false,
  catRaidsLegion = true, catRaidsLegacy = false, catCustom = false,
}

function BL:Print(msg) print('|cffd6333fVetted:|r ' .. tostring(msg)) end

local function myRealm()
  local r = GetNormalizedRealmName and GetNormalizedRealmName()
  if not r or r == '' then r = (GetRealmName() or ''):gsub('[%s%-]', '') end
  return r
end
BL.MyRealm = myRealm

function BL:FullName(name, realm)
  if type(name) ~= 'string' then return nil end
  name = name:gsub('^%s+', ''):gsub('%s+$', '')
  if name == '' then return nil end

  local n, r = name:match('^([^%-]+)%-(.+)$')
  if n then name, realm = n, r end
  if not realm or realm == '' then realm = myRealm() end
  realm = realm:gsub('[%s%-]', '')

  name = name:gsub('^%l', string.upper)
  realm = realm:gsub('^%l', string.upper)
  return name .. '-' .. realm
end

function BL:Key(name, realm)
  local full = self:FullName(name, realm)
  return full and full:lower()
end

function BL:UnitFullName(unit)
  if not unit or not UnitExists(unit) or not UnitIsPlayer(unit) then return nil end
  local n, r = UnitName(unit)
  return self:FullName(n, r)
end

function BL:MyFullName()
  return self:FullName(UnitName('player'), myRealm())
end

function BL:GroupUnits()
  local units = { 'player' }
  if IsInRaid() then
    for i = 1, GetNumGroupMembers() do units[#units + 1] = 'raid' .. i end
  elseif IsInGroup() then
    for i = 1, GetNumSubgroupMembers() do units[#units + 1] = 'party' .. i end
  end
  return units
end

function BL:FindUnit(full)
  local key = full and full:lower()
  if not key then return nil end
  for _, u in ipairs({ 'target', 'mouseover', 'focus' }) do
    local n = self:UnitFullName(u)
    if n and n:lower() == key then return u end
  end
  for _, u in ipairs(self:GroupUnits()) do
    local n = self:UnitFullName(u)
    if n and n:lower() == key then return u end
  end
end

function BL:InitDB()
  -- The addon was called BlackList: its saved data moves to the new name once.
  if not VettedDB and BlackListDB then VettedDB = BlackListDB end
  BlackListDB = nil
  VettedDB = VettedDB or {}
  local db = VettedDB
  db.version = 1
  db.entries = db.entries or {}
  db.settings = db.settings or {}
  for k, v in pairs(DEFAULTS) do
    if db.settings[k] == nil then db.settings[k] = v end
  end
  -- Item level to ask for by key level: +2, +5, +10, +15, +20.
  -- Patch 7.0: the item level cap is 895. Tiers left at the first, too high defaults are replaced.
  local t = db.settings.ilvlTiers
  if type(t) ~= 'table' or (t[1] == 880 and t[2] == 900 and t[3] == 915 and t[4] == 930 and t[5] == 940)
      or (t[1] == 840 and t[2] == 850 and t[3] == 860 and t[4] == 870 and t[5] == 880) then
    db.settings.ilvlTiers = { 840, 860, 870, 875, 880 }
  end
  self.db, self.settings = db, db.settings
  self:SetLanguage(db.settings.language)

  -- Older versions kept the recent messages here, which wrote them to disk.
  db.recent = nil

  for _, e in pairs(db.entries) do e.name = self:FullName(e.name) or e.name end
end

function BL:Get(name)
  local key = self:Key(name)
  return key and self.db and self.db.entries[key]
end

function BL:IsBlocked(name)
  if not self.db or type(name) ~= 'string' or name == '' then return false end
  local e = self.db.entries[self:Key(name)]
  return e ~= nil and e.status == 'active'
end

function BL:NextTier(days)
  if days == 0 then return 0 end
  for i, d in ipairs(self.LADDER) do
    if d == days then return self.LADDER[math.min(i + 1, #self.LADDER)] end
  end

  for _, d in ipairs(self.LADDER) do
    if d == 0 or d > (days or 0) then return d end
  end
  return 0
end

function BL:ProposedDays(full)
  local e = self:Get(full)
  if e and e.status == 'expired' then
    if e.endReason == 'expired' then return self:NextTier(e.days), (e.offense or 1) + 1, true end
    return e.days, e.offense or 1, false
  end
  return self.settings.defaultDays, 1, false
end

local function roleName(role)
  if role == 'TANK' then return 'Tank' elseif role == 'HEALER' then return 'Healer'
  elseif role == 'DAMAGER' then return 'DPS' end
end
BL.RoleName = roleName

-- Your guild, when they are on your guild's roster (the game may give no guild for a unit that
-- is far away or just left the group).
-- The roster's names are read once and kept for 5 minutes, so asking often costs one lookup.
local guildNames = { at = 0, count = -1, set = {} }
function BL:GuildFromRoster(full)
  if not full or not IsInGuild() or not GetGuildRosterInfo then return nil end
  local count = GetNumGuildMembers() or 0
  if count ~= guildNames.count or time() - guildNames.at > 300 then
    wipe(guildNames.set)
    for i = 1, count do
      local n = GetGuildRosterInfo(i)
      local key = n and self:FullName(n)
      if key then guildNames.set[key:lower()] = true end
    end
    guildNames.at, guildNames.count = time(), count
  end
  if guildNames.set[full:lower()] then return (GetGuildInfo('player')) end
end

-- The group as it is now: { name, class, role, you }.
function BL:GroupSnapshot()
  local group = {}
  for _, u in ipairs(self:GroupUnits()) do
    local n = self:UnitFullName(u)
    if n then
      local _, c = UnitClass(u)
      local away = (not UnitIsConnected(u) and 'offline') or (UnitIsAFK(u) and 'AFK') or nil
      group[#group + 1] = { name = n, class = c, role = roleName(UnitGroupRolesAssigned(u)), you = (u == 'player') or nil, away = away }
    end
  end
  return group
end

-- Recent groupmates, for half an hour after they leave: blocking someone who just left the group
-- still keeps the group and their role. Names and roles only, forgotten like messages.
BL.mates = {}
local MATES_TTL = 30 * 60
function BL:RememberGroup()
  if not IsInGroup() then return end
  -- The roster may still list the group right after you were out of it: keep what is known.
  if self.goneAt and GetTime() - self.goneAt < 3 then return end
  local group, now = self:GroupSnapshot(), time()
  self.lastGroup = group
  for _, m in ipairs(group) do
    if not m.you then self.mates[m.name:lower()] = { t = now, role = m.role, class = m.class, group = group } end
  end
end

-- They did not leave you: you were 'kicked', you 'left', or the group was 'disbanded'. The game's
-- lines for a kick or a disband name nobody, so they are kept for everyone who was in the group.
function BL:YouGone(how, msg)
  self.goneAt = GetTime()
  for _, m in ipairs(self.lastGroup or {}) do
    local mate = self.mates[m.name:lower()]
    if mate and mate.group == self.lastGroup and (not mate.youGone or (how == 'kicked' and mate.youGone ~= how)) then
      mate.youGone = how
      if how ~= 'left' then self:RecordMessage('CHAT_MSG_SYSTEM', msg, m.name) end
    end
  end
end

function BL:CaptureContext(full, unit, source)
  local ctx = { time = time() }
  ctx.zone = GetRealZoneText and GetRealZoneText() or GetZoneText()
  ctx.subzone = GetSubZoneText()
  local iname, itype, _, diffName = GetInstanceInfo()
  if itype and itype ~= 'none' then
    ctx.instance, ctx.instanceType, ctx.difficulty = iname, itype, diffName
  end
  if C_ChallengeMode and C_ChallengeMode.GetActiveKeystoneInfo then
    local ok, level, affixes = pcall(C_ChallengeMode.GetActiveKeystoneInfo)
    if ok and type(level) == 'number' and level > 0 then
      ctx.keyLevel = level
      ctx.affixes = {}
      for _, id in ipairs(affixes or {}) do
        local n = C_ChallengeMode.GetAffixInfo and C_ChallengeMode.GetAffixInfo(id)
        if n then ctx.affixes[#ctx.affixes + 1] = n end
      end
    end
  end
  ctx.method = source or (unit and 'target' or 'name')

  ctx.inPerson = unit and true or false
  local said = full and self.recent[full:lower()]
  ctx.chatChannel = said and said[#said] and said[#said].ch
  ctx.character = UnitName('player')
  ctx.characterClass = select(2, UnitClass('player'))
  local spec = GetSpecialization and GetSpecialization()
  if spec then
    local _, specName, _, _, role = GetSpecializationInfo(spec)
    ctx.mySpec = specName and (specName .. ' ' .. (UnitClass('player') or '')) or nil
    ctx.myRole = roleName(role)
  end
  if unit then
    local className, classToken = UnitClass(unit)
    ctx.className, ctx.class = className, classToken
    ctx.race = UnitRace(unit)
    local level = UnitLevel(unit)
    ctx.level = level and level > 0 and level or nil
    ctx.guild = GetGuildInfo(unit)
    ctx.role = roleName(UnitGroupRolesAssigned(unit))
  end
  if not unit and full then
    local l = self.recent[full:lower()]
    local guid = l and l.guid
    if guid and GetPlayerInfoByGUID then
      local className, classToken, race = GetPlayerInfoByGUID(guid)
      if classToken and classToken ~= '' then ctx.className, ctx.class, ctx.race = className, classToken, race end
    end
  end
  ctx.guild = ctx.guild or self:GuildFromRoster(full)
  -- The group is kept only when the blocked player is in it: other groupmates had nothing to do with it.
  if IsInGroup() and full then
    local group, key = self:GroupSnapshot(), full:lower()
    for _, m in ipairs(group) do
      if m.name:lower() == key then ctx.group = group; break end
    end
  end
  -- They (or you) just left the group: the group as it was with them, and their role in it.
  local mate = full and self.mates[full:lower()]
  if mate and time() - mate.t < MATES_TTL then
    if not ctx.group then
      ctx.group, ctx.youGone = mate.group, mate.youGone
      ctx.leftGroup = not mate.youGone or nil
    end
    ctx.role = ctx.role or mate.role
    if not ctx.class and mate.class then
      ctx.class = mate.class
      ctx.className = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[mate.class] or ctx.className
    end
  end
  return ctx
end

-- The saved group, only if the blocked player was in it (older blocks kept the group either way).
function BL:SharedGroup(ctx, full)
  if not ctx or not ctx.group then return nil end
  if not full then return ctx.group end
  local key = full:lower()
  for _, m in ipairs(ctx.group) do
    if m.name and m.name:lower() == key then return ctx.group end
  end
end

function BL:WhereText(ctx)
  if not ctx then return '' end
  local kind = self:BlockType(ctx)
  if kind ~= 'Target' then
    return ctx.chatChannel and (L[kind] .. ' · ' .. L[ctx.chatChannel]) or L[kind]
  end
  if ctx.keyLevel and ctx.instance then return ctx.instance .. ' +' .. ctx.keyLevel end
  if ctx.instance then
    return ctx.difficulty and ctx.difficulty ~= '' and (ctx.instance .. ' (' .. ctx.difficulty .. ')') or ctx.instance
  end
  return ctx.zone or ''
end

function BL:BlockType(ctx)
  ctx = ctx or {}
  local inPerson = ctx.inPerson
  if inPerson == nil then inPerson = ctx.method == 'target' or ctx.method == 'menu' end
  if inPerson then return 'Target' end
  return ctx.method == 'name' and 'Name' or 'Chat'
end

function BL:DetailRows(ctx, e)
  ctx = ctx or {}
  local className = ctx.className
  if not className and e and e.class then className = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[e.class] end
  local date_ = self:DateText(ctx.time or (e and e.addedAt), true)
  local level = ctx.level and ctx.level > 0 and tostring(ctx.level) or '-'
  if self:BlockType(ctx) ~= 'Target' then
    -- Blocked by name or from chat: what is missing fills in the first time you see them.
    local unseen = (ctx.inPerson or ctx.seen) and '-' or '|cff8a8a96' .. L['not seen yet'] .. '|r'
    return {
      { L['Date'], date_ }, { L['Channel'], ctx.chatChannel and L[ctx.chatChannel] or '-' },
      { L['Class'], className or unseen }, { L['Race'], ctx.race or unseen },
      { L['Level'], ctx.level and ctx.level > 0 and level or unseen }, { L['Guild'], ctx.guild or unseen },
    }
  end
  return {
    { L['Date'], date_ }, { L['Zone'], ctx.instance or ctx.zone or '-' },
    { L['Instance'], ctx.keyLevel and (L['Mythic+ level %d']):format(ctx.keyLevel) or (ctx.instance and ctx.difficulty) or L['Open world'] },
    { L['Affixes'], ctx.affixes and #ctx.affixes > 0 and table.concat(ctx.affixes, ', ') or '-' },
    { L['Class'], className and (className .. (ctx.role and (' · ' .. L[ctx.role]) or '')) or '-' },
    { L['Race / level'], ctx.race and (ctx.race .. ' · ' .. level) or '-' },
    { L['Guild'], ctx.guild or '-' },
  }
end

function BL:BlockedByText(ctx)
  ctx = ctx or {}
  local hex = 'ebebf2'
  local c = ctx.characterClass and (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS)[ctx.characterClass]
  if c then hex = ('%02x%02x%02x'):format(c.r * 255, c.g * 255, c.b * 255) end
  return (L['Blocked by %s']):format('|cff' .. hex .. (ctx.character or '?') .. '|r')
end

function BL:DateText(t, withTime, noYear)
  if not t then return '' end
  -- "Dec 24 2026" in English, "24 dic 2026" in the rest.
  local month, day = L[date('%b', t)], tonumber(date('%d', t))
  local s = self.language == 'enUS' and (month .. ' ' .. day) or (day .. ' ' .. month)
  if not noYear then s = s .. date(' %Y', t) end
  if withTime then s = s .. date(', %H:%M', t) end
  return s
end

BL.recent, BL.recentCount = {}, 0
-- Privacy: what people write is only kept as proof if you block them soon after. It lives in memory
-- only (never in the saved data, unless it is copied into a block) and is forgotten after this
-- long or at any loading screen, whichever comes first.
local RECENT_TTL = 30 * 60
local function forgetOld()
  local cutoff = time() - RECENT_TTL
  for k, l in pairs(BL.recent) do
    while l[1] and l[1].t < cutoff do table.remove(l, 1) end
    if not l[1] then BL.recent[k] = nil; BL.recentCount = BL.recentCount - 1 end
  end
  for k, m in pairs(BL.mates) do
    if m.t < cutoff then BL.mates[k] = nil end
  end
end
-- At every loading screen: login, /reload, entering or leaving an instance, changing continent.
function BL:ForgetMessages()
  wipe(self.recent)
  self.recentCount = 0
end
local CHANNEL_LABEL = {
  CHAT_MSG_WHISPER = 'Whisper', CHAT_MSG_SAY = 'Say', CHAT_MSG_YELL = 'Yell',
  CHAT_MSG_PARTY = 'Party', CHAT_MSG_PARTY_LEADER = 'Party', CHAT_MSG_RAID = 'Raid',
  CHAT_MSG_RAID_LEADER = 'Raid', CHAT_MSG_RAID_WARNING = 'Raid Warning',
  CHAT_MSG_INSTANCE_CHAT = 'Instance', CHAT_MSG_INSTANCE_CHAT_LEADER = 'Instance',
  CHAT_MSG_GUILD = 'Guild', CHAT_MSG_OFFICER = 'Officer', CHAT_MSG_EMOTE = 'Emote',
  CHAT_MSG_CHANNEL = 'Channel',
}
BL.CHANNEL_LABEL = CHANNEL_LABEL
-- What is kept as their last messages: what they say to you or to the group, and the system lines
-- about them (left the group, joined, new leader). Guild, officer, yell, emotes and global
-- channels only tell who they are (class, race): guild chat filled the log with other people's talk.
local KEPT = { Whisper = true, Say = true, Party = true, Raid = true, ['Raid Warning'] = true, Instance = true, System = true }

-- System lines that name a player: the game's own strings, turned into patterns.
local SYSTEM_STRINGS = {
  'ERR_LEFT_GROUP_S', 'ERR_RAID_MEMBER_REMOVED_S', 'ERR_JOINED_GROUP_S', 'ERR_RAID_MEMBER_ADDED_S',
  'ERR_INSTANCE_GROUP_ADDED_S', 'ERR_INSTANCE_GROUP_REMOVED_S', 'ERR_NEW_LEADER_S', 'ERR_DECLINE_GROUP_S',
  'ERR_INVITED_TO_GROUP_SS', 'ERR_INVITED_ALREADY_IN_GROUP_SS', 'ERR_INVITED_TO_GUILD_SSS',
  'ERR_PARTY_LFG_BOOT_VOTE_SUCCEEDED', 'ERR_PARTY_LFG_BOOT_VOTE_FAILED',
}
local systemPatterns
local function patternOf(s)
  s = s:gsub('([%(%)%.%[%]%*%+%-%?%^%$])', '%%%1')
  s = s:gsub('%%%d%%%$s', '(.+)'):gsub('%%s', '(.+)')
  return '^' .. s .. '$'
end
function BL:RecordSystem(msg)
  if type(msg) ~= 'string' then return end
  if msg == ERR_UNINVITE_YOU then return self:YouGone('kicked', msg) end
  if msg == ERR_GROUP_DISBANDED then return self:YouGone('disbanded', msg) end
  if msg == ERR_LEFT_GROUP_YOU or msg == ERR_RAID_YOU_LEFT then return self:YouGone('left', msg) end
  if not systemPatterns then
    systemPatterns = {}
    for _, g in ipairs(SYSTEM_STRINGS) do
      local s = _G[g]
      if type(s) == 'string' and s:find('%%%d*%$?s') then systemPatterns[#systemPatterns + 1] = patternOf(s) end
    end
  end
  for _, p in ipairs(systemPatterns) do
    local who = msg:match(p)
    if who then
      -- A player link says who it is in any language, whatever the order of the words.
      who = msg:match('|Hplayer:([^:|]+)') or who
      who = who:gsub('|H.-|h%[?(.-)%]?|h', '%1'):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
      self:RecordMessage('CHAT_MSG_SYSTEM', msg, who)
      return
    end
  end
end

function BL:RecordMessage(event, msg, sender, channelBase, guid)
  if not self.db then return end
  local key = self:Key(sender)
  if self.debug then
    self:Print(('debug: %s from "%s" -> key "%s" (%s)'):format(event, tostring(sender), tostring(key), tostring(channelBase)))
  end
  if not key or self:IsBlocked(sender) or key == (self:MyFullName() or ''):lower() then return end
  local label = event == 'CHAT_MSG_SYSTEM' and 'System' or CHANNEL_LABEL[event]
  local keep = KEPT[label]
  -- Say only counts in a dungeon or raid, or from someone in your group: idle in a city, everyone
  -- talking around you would be kept.
  if keep and label == 'Say' and not IsInInstance() and not (UnitInParty(sender) or UnitInRaid(sender)) then keep = false end
  local list = self.recent[key]
  if not keep then
    -- Not kept: only who they are (class, race), for someone already being followed.
    if list and type(guid) == 'string' and guid ~= '' then list.guid = guid end
    return
  end
  if not list then

    if not self.forgetTicker then self.forgetTicker = C_Timer.NewTicker(60, forgetOld) end
    list = {}; self.recent[key] = list; self.recentCount = self.recentCount + 1
  end
  -- Who they are (class, race), for the block's details.
  if type(guid) == 'string' and guid ~= '' then list.guid = guid end
  local h, m = GetGameTime()
  list[#list + 1] = { t = time(), st = ('%02d:%02d'):format(h, m), ch = label, msg = msg }
  if #list > self.MESSAGES_KEPT then table.remove(list, 1) end
  list.last = time()
end

function BL:Add(full, unit, days, source, ctx)
  full = self:FullName(full)
  if not full then return end
  if full:lower() == (self:MyFullName() or ''):lower() then self:Print(L["You can't blacklist yourself."]); return end
  local key, now = full:lower(), time()
  local old = self.db.entries[key]
  if old and old.status == 'active' then self:Print((L['%s is already on your BlackList.']):format(full)); return end

  if unit and (self:UnitFullName(unit) or ''):lower() ~= key then unit = nil end
  unit = unit or self:FindUnit(full)
  if unit then full = self:UnitFullName(unit) or full end
  local proposed, offense, forced = self:ProposedDays(full)

  if forced or days == nil then days = proposed end
  ctx = ctx or self:CaptureContext(full, unit, source)
  local e = {
    name = full, status = 'active', addedAt = now, days = days,
    expiresAt = days > 0 and (now + days * DAY) or nil,
    offense = offense, ctx = ctx, class = ctx.class,
  }
  if old then
    e.class = e.class or old.class
    e.prev = old.prev or {}
    table.insert(e.prev, 1, { addedAt = old.addedAt, days = old.days, where = self:WhereText(old.ctx), endedAt = old.endedAt, endReason = old.endReason })
  end
  local msgs = self.recent[key]
  if msgs and #msgs > 0 then
    e.messages = {}
    for i, m in ipairs(msgs) do e.messages[i] = { t = m.t, st = m.st, ch = m.ch, msg = m.msg } end
  end
  self.recent[key] = nil
  self.db.entries[key] = e
  if self.whoPending and self.whoPending.ctx == ctx then
    self.whoPending.e = e
  elseif not ctx.level or not ctx.guild then
    self:LookupWho(full, ctx, e)
  end
  self:Print((L['%s blocked (%s).']):format(full, self:DurationText(days)))
  self:Changed()
  return e
end

function BL:SetDuration(e, days)
  if not e then return end
  e.days = days
  e.expiresAt = days > 0 and (e.addedAt + days * DAY) or nil
  self:Expire()
  self:Changed()
end

function BL:Release(e)
  if not e or e.status ~= 'active' then return end
  e.status, e.endedAt, e.endReason = 'expired', time(), 'released'
  self:Changed()
end

function BL:Delete(e)
  if not e then return end
  self.db.entries[e.name:lower()] = nil
  self:Changed()
end

function BL:Expire()
  if not self.db then return end
  local now, changed = time(), false
  local keep = (self.settings.expiredKeepDays or 90) * DAY
  for key, e in pairs(self.db.entries) do
    if e.status == 'active' and e.expiresAt and e.expiresAt <= now then
      e.status, e.endedAt, e.endReason = 'expired', e.expiresAt, 'expired'
      changed = true
    end
    if e.status == 'expired' and (e.endedAt or 0) + keep <= now then
      self.db.entries[key] = nil
      changed = true
    end
  end
  if changed then self:Changed() end
end

function BL:DurationText(days)
  if days == 0 then return L['Permanent'] end
  return self.Amount(days, '%d day', '%d days')
end

function BL:LeftText(e)
  if not e.expiresAt then return L['Permanent'] end
  local left = e.expiresAt - time()
  if left <= 0 then return L['ending'] end
  if left < DAY then return (L['%d h']):format(math.ceil(left / 3600)) end
  return self.Amount(math.ceil(left / DAY), '%d day', '%d days')
end

function BL:Entries(status, filter)
  local out = {}
  filter = filter and filter ~= '' and filter:lower() or nil
  for key, e in pairs(self.db.entries) do
    if e.status == status and (not filter or key:find(filter, 1, true)) then out[#out + 1] = e end
  end
  if status == 'active' then
    table.sort(out, function(a, b) return (a.addedAt or 0) > (b.addedAt or 0) end)
  else
    table.sort(out, function(a, b) return (a.endedAt or 0) > (b.endedAt or 0) end)
  end
  return out
end

function BL:Count(status)
  local n = 0
  for _, e in pairs(self.db.entries) do if e.status == status then n = n + 1 end end
  return n
end

function BL:FillFromUnit(unit)
  local full = self:UnitFullName(unit)
  local e = full and self:Get(full)
  if not e then return end
  local ctx = e.ctx or {}
  e.ctx = ctx
  -- Only what is still missing, so seeing them again (target, mouseover, group) completes a block
  -- made with little information without touching anything else.
  if ctx.seen and ctx.class and ctx.race and ctx.level and ctx.guild then return end
  local className, classToken = UnitClass(unit)
  local level = UnitLevel(unit)
  local before = (ctx.class or '') .. (ctx.race or '') .. tostring(ctx.level) .. (ctx.guild or '')
  e.class = e.class or classToken
  ctx.className = ctx.className or className
  ctx.class = ctx.class or classToken
  ctx.race = ctx.race or UnitRace(unit)
  ctx.level = ctx.level or (level and level > 0 and level or nil)
  ctx.guild = ctx.guild or GetGuildInfo(unit) or self:GuildFromRoster(full)
  ctx.seen = true
  if before ~= (ctx.class or '') .. (ctx.race or '') .. tostring(ctx.level) .. (ctx.guild or '') then
    self:Changed()
    if self.selected == e and self.details and self.details:IsShown() then self:ShowDetails(e) end
  end
end

function BL:LookupWho(full, ctx, e)
  if not SendWho or not GetWhoInfo or not SetWhoToUI or self.whoPending then return end
  local short = full and full:match('^[^%-]+')
  if not short then return end
  self.whoPending = { ctx = ctx, e = e, short = short:lower() }

  if FriendsFrame then FriendsFrame:UnregisterEvent('WHO_LIST_UPDATE') end
  SetWhoToUI(1)
  SendWho('n-"' .. short .. '"')
  C_Timer.After(6, function() BL:FinishWho() end)
end

function BL:FinishWho()
  if not self.whoPending then return end
  self.whoPending = nil
  SetWhoToUI(0)
  if FriendsFrame then FriendsFrame:RegisterEvent('WHO_LIST_UPDATE') end
end

function BL:OnWho()
  local p = self.whoPending
  if not p then return end
  for i = 1, (GetNumWhoResults and GetNumWhoResults() or 0) do
    local name, guild, level, race, className, _, classToken = GetWhoInfo(i)
    if name and (name:match('^[^%-]+') or ''):lower() == p.short then
      local ctx = p.ctx
      if level and level > 0 then ctx.level = level end
      if guild and guild ~= '' then ctx.guild = guild end
      ctx.seen = true
      ctx.race = ctx.race or race
      ctx.className = ctx.className or className
      if classToken and classToken ~= '' then ctx.class = ctx.class or classToken end
      if p.e then p.e.class = p.e.class or ctx.class end
      self:Changed()
      if self.RefreshAddDetails then self:RefreshAddDetails(ctx) end
      if p.e and self.selected == p.e and self.details and self.details:IsShown() then self:ShowDetails(p.e) end
      break
    end
  end
  self:FinishWho()
end

function BL:Changed()
  if self.Refresh then self:Refresh() end
end

local boot = CreateFrame('Frame')
boot:RegisterEvent('ADDON_LOADED')
boot:RegisterEvent('PLAYER_LOGIN')
boot:SetScript('OnEvent', function(self, event, arg1)
  if event == 'ADDON_LOADED' and arg1 == ADDON then
    BL:InitDB()
  elseif event == 'PLAYER_LOGIN' then
    BL:Expire()
    C_Timer.NewTicker(60, function() BL:Expire() end)
    if BL.InstallGuard then BL:InstallGuard() end
    if BL.InstallKeys then BL:InstallKeys() end
    if BL.InstallKeystone then BL:InstallKeystone() end
    if BL.InstallUI then BL:InstallUI() end
  end
end)

local HELP = {
  { '/vt', 'open or close Vetted' },
  { '/vt bl', 'open your BlackList' },
  { '/vt add [name]', 'add someone to your BlackList (your target without a name)' },
  { '/vt remove <name>', 'take someone off your BlackList' },
  { '/vt key', 'list your keystone in the group finder' },
  { '/vt guide', 'open the guide' },
  { '/vt config', 'open the settings' },
}

local function help()
  BL:Print(L['commands:'])
  for _, h in ipairs(HELP) do print(('   |cffffd100%s|r  %s'):format(h[1], L[h[2]])) end
end

-- Every command goes under /vt (or /vetted): other addons may use /bl or /blacklist.
-- (debug, seen and titles are tools for development, left out of the help.)
local function command(input)
  input = (input or ''):gsub('^%s+', ''):gsub('%s+$', '')
  local cmd, rest = input:match('^(%S+)%s*(.*)$')
  cmd = cmd and cmd:lower()
  if cmd == 'help' or cmd == '?' then
    help()
  elseif cmd == 'bl' or cmd == 'blacklist' then
    BL:Toggle('blacklist')
  elseif cmd == 'add' then
    if rest ~= '' then BL:RequestAdd(rest) else BL:RequestAdd(BL:UnitFullName('target'), 'target') end
  elseif cmd == 'remove' then
    if rest == '' then BL:Print(L['Usage: /vt remove <name>']); return end
    local e = BL:Get(rest)
    if e then BL:Release(e); BL:Print((L['%s released.']):format(e.name)) else BL:Print((L['Not on your BlackList: %s']):format(rest)) end
  elseif cmd == 'debug' then
    BL.debug = not BL.debug
    BL:Print('Debug ' .. (BL.debug and 'on: every chat line Vetted records is printed.' or 'off.'))
  elseif cmd == 'seen' then

    if rest == '' then BL:Print(('Remembering messages from %d players.'):format(BL.recentCount)); return end
    local full = BL:FullName(rest)
    local l = full and BL.recent[full:lower()]
    if not l or #l == 0 then BL:Print('No messages remembered from ' .. (full or rest) .. '.'); return end
    BL:Print(('%d messages remembered from %s:'):format(#l, full))
    for _, m in ipairs(l) do print(('   %s %s  %s'):format(m.ch or '', date('%H:%M', m.t or 0), m.msg or '')) end
  elseif cmd == 'key' and BL.ListKeystone then
    BL:ListKeystone()
  elseif cmd == 'titles' and BL.TitlesCommand then
    BL:TitlesCommand(rest:lower())
  elseif cmd == 'guide' and BL.LaunchGuide then
    BL:LaunchGuide()
  elseif cmd == 'config' or cmd == 'settings' then
    BL:ToggleSettings()
  elseif cmd then
    BL:Print((L['Unknown command: %s']):format(cmd))
    help()
  else
    BL:Toggle()
  end
end

SLASH_VETTED1, SLASH_VETTED2 = '/vt', '/vetted'
SlashCmdList.VETTED = command
