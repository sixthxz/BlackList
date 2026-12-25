local ADDON, BL = ...
local L = BL.L

-- Mythic+ stars: how many chests a player gets compared with what is normal for the level, from
-- Data/Keys.lua (built by tools/build_keys.py from the Tauri API). Shown in the group finder, on
-- its tooltips and, if turned on, on player tooltips in the world.

BL.KEYS_LABEL = 'Performance' -- the stars: how they play now (last keys)

local MEDIA = 'Interface\\AddOns\\' .. ADDON .. '\\Media\\'
local STAR, DIAMOND = MEDIA .. 'star64', MEDIA .. 'diamond32'
local WINDOW = 40  -- last keys the stars, in time and chests come from (tools/build_keys.py)
local GLOW, SHINE = MEDIA .. 'glow64', MEDIA .. 'shine32'
local GOLD, EMPTY = '255:201:77', '100:100:116'
local DIM = '|cff8a8a96'
local ROW_STAR = 15 -- star size in group finder rows (the leader's line)
local APP_STAR = 11 -- star size in applicant rows
-- Applicant rows: role icons shrink from 18 to 14px and move this much right (Blizzard puts the
-- first one at x=104); the stars sit at the end of the name column, just before them.
local ROLE_X, ROLE_TRIM = 104, 18
local nameLeft

-- Two systems, as in League of Legends. The league is the season, like the ranked ladder: it
-- comes from the season score (tools/build_keys.py), and the top 200 by score are the top league,
-- numbered. Its color (like item quality) is on the league line of the tooltip and, in the group
-- finder rows, on an effect around the name from league 4 up (fx level, see setFx). The stars are
-- their last keys, like op.gg: how they play now, always gold. Leagues 1 and 2 share white.
-- Names of leagues 2-4 are placeholders until they are chosen.
local LEAGUES = {
  -- Effects on the name (fx, see newFx): 1 a soft glow; 3 a flickering glow, underline, shine and
  -- rising embers (embers: their colors, fire when not given); 4 the legendary forge.
  { top = true, name = 'Top 200', color = '255:128:0', rgb = { 1, 0.5, 0 }, fx = 4 },
  { min = 1400, name = 'Pusher', color = '185:95:255', rgb = { 0.73, 0.37, 1 }, fx = 3,
    embers = { { 0.55, 0.2, 1 }, { 0.75, 0.42, 1 }, { 0.93, 0.78, 1 } } },
  { min = 1200, name = 'Pumper', color = '64:156:255', rgb = { 0.25, 0.61, 1 }, fx = 1 },
  { min = 1000, name = 'Pugger', color = '30:255:0' },
  { min = 706, name = 'Casual', color = '255:255:255' },
  { min = 0, name = 'Fresh', color = '255:255:255' },
}
local function rankOf(r)
  if r and r.number then return LEAGUES[1] end
  for i = 2, #LEAGUES do
    if (r and r.score or 0) >= LEAGUES[i].min then return LEAGUES[i] end
  end
end

local function data()
  local d = VettedKeys
  return type(d) == 'table' and type(d.players) == 'table' and d or nil
end

-- Parsed records, kept while in use.
local cache = setmetatable({}, { __mode = 'v' })

-- { stars = 1..5 or nil (new), keys, pct, chests (average), normal (server's average in the same
-- dungeons and levels), score (season), number (top 200 or
-- nil), tyr, fort }: tyr and
-- fort are the best key per dungeon ({ level, chests } by dungeon index) on Tyrannical and on
-- Fortified weeks.

local function parseBest(list)
  local out, i = {}, 0
  for part in (list .. '/'):gmatch('([^/]*)/') do
    i = i + 1
    local l, c = part:match('^(%d+)%.(%d)$')
    if l then out[i] = { level = tonumber(l), chests = tonumber(c) } end
  end
  return out
end
-- Data keys are "name-realm" with only A-Z lowered (tools/build_keys.py): the game's own lower()
-- may also lower other letters, and then "Жажа" would never be found.
local function asciiLower(s)
  return (s:gsub('[A-Z]', function(c) return string.char(c:byte() + 32) end))
end

function BL:Keys(name)
  local d = data()
  local full = d and self:FullName(name)
  local key = full and asciiLower(full)
  if not key then return nil end
  local rec = cache[key]
  if rec then return rec end
  local s = d.players[key]
  if not s then return nil end
  local stars, n, pct, c10, n10, score, number, best = s:match('^(%d+):(%d+):(%d+):(%d+):(%d+):(%d+):(%d+):(.*)$')
  if not stars then return nil end
  rec = { stars = tonumber(stars) / 10, keys = tonumber(n), pct = tonumber(pct), chests = tonumber(c10) / 10,
    normal = tonumber(n10) / 10, score = tonumber(score) }
  if number ~= '0' then rec.number = tonumber(number) end
  if rec.stars == 0 then rec.stars = nil end
  local tyr, fort = best:match('^([^;]*);(.*)$')
  rec.tyr = parseBest(tyr or best)
  rec.fort = fort and parseBest(fort) or rec.tyr
  cache[key] = rec
  return rec
end

-- Texture escape cut from a 64-texel square: w x h pixels, texels l..r.
local function tex(path, w, h, l, r, color)
  return ('|T%s:%d:%d:0:0:64:64:%d:%d:0:64:%s|t'):format(path, h, w, l, r, color)
end

-- Five stars that fill continuously: 3.6 is three full and the fourth at 60%. color: "r:g:b".
function BL:StarsText(stars, size, color)
  size = size or 12
  local GOLD = color or GOLD
  local out = {}
  for i = 1, 5 do
    local w = math.floor(size * math.max(0, math.min(1, stars - (i - 1))) + 0.5)
    if w >= size then
      out[i] = tex(STAR, size, size, 0, 64, GOLD)
    elseif w <= 0 then
      out[i] = tex(STAR, size, size, 0, 64, EMPTY)
    else
      local cut = math.floor(64 * w / size + 0.5)
      out[i] = tex(STAR, w, size, 0, cut, GOLD) .. tex(STAR, size - w, size, cut, 64, EMPTY)
    end
  end
  return table.concat(out)
end

-- One diamond per chest, the missing ones dim.
local function chests(n, size)
  size = size or 9
  local d = '|T' .. DIAMOND .. (':%d:%d:0:0:32:32:0:32:0:32:'):format(size, size)
  return (d .. GOLD .. '|t'):rep(n) .. (d .. EMPTY .. '|t'):rep(3 - n)
end

-- This week's Tyrannical (9) or Fortified (10): the game's current affixes, else the newest
-- keys in the data. Those two only come at +10 and up.
local TYRANNICAL, FORTIFIED = 9, 10
function BL:KeysWeek()
  local api = C_ChallengeMode and C_ChallengeMode.GetCurrentAffixes
  if api then
    local ok, affixes = pcall(api)
    if ok and type(affixes) == 'table' then
      for _, a in ipairs(affixes) do
        local id = type(a) == 'table' and (a.id or a[1]) or a
        if id == TYRANNICAL or id == FORTIFIED then return id end
      end
    end
  end
  local d = data()
  if d and (d.week == TYRANNICAL or d.week == FORTIFIED) then return d.week end
end

-- The best keys that count this week: +10 keys of this week's affix and any key below +10.
function BL:KeysBest(r)
  return self:KeysWeek() == FORTIFIED and r.fort or r.tyr
end

-- "Tyrannical" with its icon, for the tooltip header.
local function weekText(week)
  if not week then return '' end
  local name, _, icon
  if C_ChallengeMode and C_ChallengeMode.GetAffixInfo then name, _, icon = C_ChallengeMode.GetAffixInfo(week) end
  name = name or (week == TYRANNICAL and 'Tyrannical' or 'Fortified')
  return (icon and ('|T' .. icon .. ':14:14|t ') or '') .. name
end

-- "+15 / ◆◆◇": the level and its chests. Over time keys are grey; none at all is a dash.
function BL:BestText(b)
  local sep = DIM .. ' / |r'
  if not b then return DIM .. '-|r' .. sep .. chests(0) end
  if b.chests == 0 then return DIM .. '+' .. b.level .. '|r' .. sep .. chests(0) end
  return '+' .. b.level .. sep .. chests(b.chests)
end

-- A dungeon of the data: { map, English name }.
local function dungeonName(dg) return BL:DungeonName(dg[2], dg[1]) end

local function newText(r)
  return L['New'] .. ' · ' .. BL.Amount(r.keys, '%d key', '%d keys')
end

-- The dungeon an activity is for (index in the data): by its activity group, else by name (English
-- from the data, or the game's own name for that dungeon).
local byActivity = {}
function BL:KeysDungeon(activityID)
  local d = data()
  if not d or not activityID then return nil end
  local hit = byActivity[activityID]
  if hit == nil then
    hit = false
    local name, _, _, group
    if C_LFGList.GetActivityInfo then name, _, _, group = C_LFGList.GetActivityInfo(activityID) end
    local map = BL.MapOfGroup(group)
    if map then
      for i, dg in ipairs(d.dungeons) do if dg[1] == map then hit = i; break end end
    elseif type(name) == 'string' then
      name = name:lower()
      for i, dg in ipairs(d.dungeons) do
        local loc = C_ChallengeMode and C_ChallengeMode.GetMapInfo and C_ChallengeMode.GetMapInfo(dg[1])
        if name:find(dg[2]:lower(), 1, true) or (type(loc) == 'string' and loc ~= '' and name:find(loc:lower(), 1, true)) then
          hit = i
          break
        end
      end
    end
    byActivity[activityID] = hit
  end
  return hit or nil
end

-- Row text: the stars alone, "New" (under 5 keys), or nothing (not in the data). size: one star.
function BL:KeysRowText(name, size)
  local r = self:Keys(name)
  if not r then return '' end
  return r.stars and self:StarsText(r.stars, size) or (DIM .. L['New'] .. '|r')
end

-- The key level in a group title, the ways people write it: "+15", "M14", "m 8", "HoV+7",
-- "votw10", "+9+10", "M9 or 10", "10-12", "EOA 8 EZ 3". A number before "chest" ("3chest",
-- "+3 chest") is chests, not a level. Returns low, high (a range) or nil. Patterns go from the
-- surest to the loosest; the first level from 2 to 30 wins.
local LEVEL_PATTERNS = { '%+%s*()(%d+)()', '%f[%w]m%s*()(%d+)()', '%a()(%d+)()', '%f[%d]()(%d+)()' }
function BL:TitleLevel(title)
  if type(title) ~= 'string' then return nil end
  local t = ' ' .. title:lower():gsub('%d+%s*chests?', ' ') .. ' '
  for _, pat in ipairs(LEVEL_PATTERNS) do
    for _, num, after in t:gmatch(pat) do
      local low = tonumber(num)
      if low >= 2 and low <= 30 then
        local rest = t:sub(after)
        local high = tonumber(rest:match('^%s*[%+%-/]%s*(%d+)') or rest:match('^%s*or%s+m?%+?(%d+)') or '')
        if high and (high <= low or high > low + 5) then high = nil end
        return low, high
      end
    end
  end
end

-- Short dungeon names, as players write them.
local ABBR = {
  ['Eye of Azshara'] = 'EoA', ['Darkheart Thicket'] = 'DHT', ['Black Rook Hold'] = 'BRH',
  ['Halls of Valor'] = 'HoV', ["Neltharion's Lair"] = 'NL', ['Vault of the Wardens'] = 'VotW',
  ['Maw of Souls'] = 'MoS', ['The Arcway'] = 'Arcway', ['Court of Stars'] = 'CoS',
  ['Lower Karazhan'] = 'Lower Kara', ['Upper Karazhan'] = 'Upper Kara',
  ['Cathedral of Eternal Night'] = 'Cathedral', ['Seat of the Triumvirate'] = 'Seat',
}
BL.DUNGEON_ABBR = ABBR

-- Dungeon groups by difficulty: 'keystone', 'mythic', 'heroic' or 'normal', and the dungeon's name.
-- By the activity's id: its name ("Maw of Souls (Heroic)") changes with the client's language.
local MODE_IDS = {
  normal = '18 21-28 50-83 99 101-116 133-139 155-160 363 395 417 425-434',
  heroic = '29-36 84-98 100 117-132 140-144 146-154 163-171 364 396 418 435-444 470 472 474 484',
  mythic = '401-408 445-455 475 485',
  keystone = '459-467 471 473 476 486',
}
local modeByID = {}
for mode, ids in pairs(MODE_IDS) do
  for from, to in ids:gmatch('(%d+)%-?(%d*)') do
    for id = tonumber(from), tonumber(to) or tonumber(from) do modeByID[id] = mode end
  end
end
-- Legion's dungeons by activity group: the keystone map and the English name (as in ABBR).
local GROUPS = {
  [112] = { 197, 'Eye of Azshara' }, [113] = { 198, 'Darkheart Thicket' }, [114] = { 200, 'Halls of Valor' },
  [115] = { 206, "Neltharion's Lair" }, [117] = { 207, 'Vault of the Wardens' }, [118] = { 199, 'Black Rook Hold' },
  [119] = { 208, 'Maw of Souls' }, [120] = { 210, 'Court of Stars' }, [121] = { 209, 'The Arcway' },
  [127] = { 227, 'Lower Karazhan' }, [128] = { 234, 'Upper Karazhan' },
  [129] = { 233, 'Cathedral of Eternal Night' }, [133] = { 239, 'Seat of the Triumvirate' },
}
local MODE_TAG = { mythic = 'Mythic', heroic = 'HC', normal = 'Normal' }
local function dungeonMode(activityID)
  local mode = activityID and modeByID[activityID]
  if not mode then return nil end
  local name, _, _, group = C_LFGList.GetActivityInfo(activityID)
  if type(name) ~= 'string' then return nil end
  if GROUPS[group] then return mode, GROUPS[group][2] end
  return mode, name:match('^(.-)%s*%b()%s*$') or (group and C_LFGList.GetActivityGroupInfo and C_LFGList.GetActivityGroupInfo(group)) or name
end
BL.DungeonMode = dungeonMode
function BL.MapOfGroup(group) return GROUPS[group] and GROUPS[group][1] end

-- "CoS +15" (or "+9/10" for a range): the dungeon and the level read from the title, or the
-- dungeon alone when the title has no level.
-- The item level the group asks for, after the level: "CoS  +15  870".
local function ilvlText(ilvl)
  return (ilvl and ilvl > 0) and ('  |cffb8b8c0%d|r'):format(ilvl) or ''
end

function BL:KeyLine(dungeonName, title, ilvl)
  local abbr = ABBR[dungeonName] or dungeonName
  local low, high = self:TitleLevel(title)
  if not low then return abbr .. ilvlText(ilvl) end
  return ('%s  |cffffffff+%d%s|r%s'):format(abbr, low, high and ('/' .. high) or '', ilvlText(ilvl))
end

-- How much the tooltips of leaders, applicants and players show: the compact summary ('line') unless the
-- player chose full details or holds Shift.
function BL:KeysDetail()
  if self.settings.keysFull or IsShiftKeyDown() then return nil end
  return 'line'
end

-- A hovered player's tooltip (leader, applicant, player in the world). The summary ends with a hint
-- to hold Shift, and pressing or letting go of Shift while the tooltip is open redraws it: the
-- lines above ours (the game's) are copied, the tooltip cleared, and ours added again.
local hover -- { tooltip, owner, name, dungeon, start = lines before ours }
function BL:KeysHover(tooltip, name, dungeon)
  local start = tooltip:NumLines()
  local mode = self:KeysDetail()
  if not self:KeysTooltip(tooltip, name, dungeon, mode) then hover = nil; return end
  hover = { tooltip = tooltip, owner = tooltip:GetOwner(), name = name, dungeon = dungeon, start = start }
  if mode == 'line' then
    tooltip:AddLine(L['Hold Shift for more'], 0.55, 0.55, 0.6)
    tooltip:Show()
  end
end

local function redraw()
  local h = hover
  if not h or BL.settings.keysFull then return end
  local tip = h.tooltip
  if not tip:IsShown() or tip:GetOwner() ~= h.owner then hover = nil; return end
  local name, lines = tip:GetName(), {}
  for i = 1, h.start do
    local l, r = _G[name .. 'TextLeft' .. i], _G[name .. 'TextRight' .. i]
    local rt = r and r:IsShown() and r:GetText()
    lines[i] = { l and l:GetText() or ' ', { l:GetTextColor() }, rt, rt and { r:GetTextColor() } }
  end
  tip:ClearLines()
  for _, ln in ipairs(lines) do
    local lc = ln[2]
    if ln[3] then
      local rc = ln[4]
      tip:AddDoubleLine(ln[1], ln[3], lc[1], lc[2], lc[3], rc[1], rc[2], rc[3])
    else
      tip:AddLine(ln[1], lc[1], lc[2], lc[3], true)
    end
  end
  BL:KeysHover(tip, h.name, h.dungeon)
end

local shift = CreateFrame('Frame')
shift:RegisterEvent('MODIFIER_STATE_CHANGED')
shift:SetScript('OnEvent', function(_, _, key)
  if key == 'LSHIFT' or key == 'RSHIFT' then redraw() end
end)

-- Tooltip. The summary always shows the same lines; full details (mode nil) only add, below it,
-- the best key of every other dungeon.
-- mode: nil, everything; 'line', the summary alone (see KeysDetail).
function BL:KeysTooltip(tooltip, name, dungeon, mode)
  local d, r = data(), self:Keys(name)
  if not r then return end
  tooltip:AddLine(' ')
  if not r.stars then
    tooltip:AddLine(newText(r), 0.82, 0.82, 0.86)
    tooltip:Show()
    return
  end
  local full = mode ~= 'line'
  -- Chests rounded the way people say it ("+3 chest player"): the exact average depends on the
  -- groups they get, so the decimals would promise more than they know.
  -- Colored like item quality: out of time red, +1 white, +2 green, +3 gold (the stars' gold).
  local CHEST_COLOR = { [0] = 'ff6b6b', 'ffffff', '1eff00', 'ffc94d' }
  local function chestsText(avg, fmt)
    local c = math.max(0, math.min(3, math.floor(avg + 0.5)))
    return ('|cff%s%s|r'):format(CHEST_COLOR[c], c == 0 and L['mostly out of time'] or fmt:format(c))
  end

  -- The summary. Performance: the stars, how they play now.
  tooltip:AddDoubleLine(self:StarsText(r.stars, 16), ('%s: %.1f'):format(L[self.KEYS_LABEL], r.stars), 1, 1, 1, 0.92, 0.92, 0.95)
  -- The season: league and score (and place, in the top league).
  local k = rankOf(r)
  local cr, cg, cb = k.color:match('(%d+):(%d+):(%d+)')
  local league = r.number and (L['%s · Rank #%d']):format(k.name, r.number) or k.name
  tooltip:AddDoubleLine(league, (L['Score: %d']):format(r.score), cr / 255, cg / 255, cb / 255, cr / 255, cg / 255, cb / 255)
  local leagueLine = tooltip:NumLines()
  -- Their last keys: how many they time and their chests. (What the server gets in the same keys,
  -- r.normal, only feeds the stars: rounded it is +2 for nearly everyone.)
  tooltip:AddLine((L['Last %d keys']):format(math.min(r.keys, WINDOW)), 0.82, 0.82, 0.86)
  tooltip:AddDoubleLine((L['Timed: %d%%']):format(r.pct), chestsText(r.chests, L['+%d chest player']), 0.92, 0.92, 0.95, 0.92, 0.92, 0.95)
  -- The group's dungeon (looking for a group, accepting applicants): their best key in it, under
  -- its own label with the week's affix, which only exists from +10.
  local best = self:KeysBest(r)
  if dungeon and d.dungeons[dungeon] then
    tooltip:AddLine(' ')
    local b = best[dungeon]
    tooltip:AddDoubleLine(L['Best for this dungeon:'], b and b.level >= 10 and weekText(self:KeysWeek()) or '', 0.82, 0.82, 0.86, 0.92, 0.92, 0.95)
    tooltip:AddDoubleLine(dungeonName(d.dungeons[dungeon]), self:BestText(b), 0.5, 0.85, 0.98, 1, 1, 1)
  end
  if not full then tooltip:Show(); self:TipFx(tooltip, leagueLine, k); return true end

  -- Full details: every other dungeon. The week's affix only when a key shown is +10 or more.
  tooltip:AddLine(' ')
  local high = false
  for i in ipairs(d.dungeons) do
    if i ~= dungeon and best[i] and best[i].level >= 10 then high = true end
  end
  local week = high and self:KeysWeek()
  tooltip:AddDoubleLine(week and L['Best for:'] or L['Best by dungeon'], weekText(week), 0.82, 0.82, 0.86, 0.92, 0.92, 0.95)
  for i, dg in ipairs(d.dungeons) do
    if i ~= dungeon then
      tooltip:AddDoubleLine(dungeonName(dg), self:BestText(best[i]), 0.79, 0.79, 0.83, 1, 1, 1)
    end
  end
  tooltip:Show()
  self:TipFx(tooltip, leagueLine, k)
  return true
end

-- The league in a row, small, in its color: "Pusher", "Top 200 #57". Empty without a league.
function BL:LeagueText(name)
  local r = self:Keys(name)
  if not r or not r.stars then return '' end
  local k = rankOf(r)
  local cr, cg, cb = k.color:match('(%d+):(%d+):(%d+)')
  local text = r.number and ('%s #%d'):format(k.name, r.number) or k.name
  return ('|cff%02x%02x%02x%s|r'):format(cr, cg, cb, text)
end

local function rowLabel(row)
  if not row.blKeys then
    row.blKeys = row:CreateFontString(nil, 'ARTWORK', 'GameFontHighlightSmall')
    row.blKeys:SetJustifyH('LEFT')
  end
  return row.blKeys
end

-- Effect on a row's name, by the league's fx (the stars only take the league's color). Built once
-- per row; every texture is additive light.
--   1 (Pumper): a soft glow behind the name that breathes.
--   2 (unused now): + a line of light under the name, and a shine that crosses it.
--   3 (Pusher): + embers that rise, shrink and go out (the league's colors, else fire); the glow
--      flickers like a fire.
--   4 (Top 200): the legendary forge. Fire only in the underline (a 16-cell flipbook in three
--      strips, out of step), a molten line, forge sparks that fall back with gravity and a double
--      shine every 4 s, like a legendary item. Driven by an OnUpdate while shown.
local EMBERS = 10
local SOFTLINE, SPARK, FIREFLIP = MEDIA .. 'softline128', MEDIA .. 'spark8x32', MEDIA .. 'fireflip256'
local FORGE_SPARKS = 12
local FORGE_FIRE = { { at = 0.2, offset = 0 }, { at = 0.5, offset = 5, mirror = true }, { at = 0.8, offset = 11 } }
local SPARK_COLORS = { { 0, 1, 1, 1 }, { 0.25, 1, 0.88, 0.5 }, { 0.7, 1, 0.54, 0.13 }, { 1, 0.69, 0.19, 0 } }
local FIRE = { { 1, 0.25, 0.05 }, { 1, 0.5, 0.05 }, { 1, 0.78, 0.2 } }

local function newFx(row)
  local fx = CreateFrame('Frame', nil, row)
  fx:SetFrameLevel(row:GetFrameLevel() + 2)
  local glow = fx:CreateTexture(nil, 'BACKGROUND')
  glow:SetTexture(GLOW); glow:SetBlendMode('ADD')
  glow:SetPoint('TOPLEFT', -14, 9); glow:SetPoint('BOTTOMRIGHT', 14, -9)
  fx.glow, fx.glowAnim = glow, glow:CreateAnimationGroup()
  fx.glowAnim:SetLooping('BOUNCE')
  fx.pulse = fx.glowAnim:CreateAnimation('Alpha')
  fx.pulse:SetFromAlpha(0.35); fx.pulse:SetToAlpha(1); fx.pulse:SetSmoothing('IN_OUT')

  -- The underline: the soft glow squeezed into a thin line, so its ends fade out. It breathes
  -- slowly, on its own beat.
  local line = fx:CreateTexture(nil, 'ARTWORK')
  line:SetTexture(GLOW); line:SetBlendMode('ADD')
  line:SetPoint('TOPLEFT', fx, 'BOTTOMLEFT', -4, 1); line:SetPoint('BOTTOMRIGHT', fx, 'BOTTOMRIGHT', 4, -3)
  fx.line, fx.lineAnim = line, line:CreateAnimationGroup()
  fx.lineAnim:SetLooping('BOUNCE')
  local breathe = fx.lineAnim:CreateAnimation('Alpha')
  breathe:SetFromAlpha(0.55); breathe:SetToAlpha(1); breathe:SetDuration(1.4); breathe:SetSmoothing('IN_OUT')

  -- A bright bar crosses the name, then waits hidden.
  local shine = fx:CreateTexture(nil, 'OVERLAY')
  shine:SetTexture(SHINE); shine:SetBlendMode('ADD')
  fx.shine, fx.shineAnim = shine, shine:CreateAnimationGroup()
  fx.shineAnim:SetLooping('REPEAT')
  fx.shineMove = fx.shineAnim:CreateAnimation('Translation')
  fx.shineMove:SetDuration(1.1); fx.shineMove:SetOrder(1); fx.shineMove:SetSmoothing('IN_OUT')
  local wait = fx.shineAnim:CreateAnimation('Alpha')
  wait:SetFromAlpha(0); wait:SetToAlpha(0); wait:SetDuration(2.6); wait:SetOrder(2)

  -- Embers, each on its own beat so they never rise together.
  fx.embers = {}
  for i = 1, EMBERS do
    local e = fx:CreateTexture(nil, 'OVERLAY')
    e:SetTexture(GLOW); e:SetBlendMode('ADD'); e:SetAlpha(0)
    local size = 4 + (i * 7) % 5
    e:SetSize(size, size)
    local g = e:CreateAnimationGroup()
    g:SetLooping('REPEAT')
    local delay, life = (i * 0.29) % 1.3, 0.8 + (i * 0.13) % 0.6
    local up = g:CreateAnimation('Translation')
    up:SetOffset(((i * 5) % 7) - 3, 12 + (i * 3) % 9); up:SetDuration(life); up:SetStartDelay(delay)
    local fade = g:CreateAnimation('Alpha')
    fade:SetFromAlpha(1); fade:SetToAlpha(0); fade:SetDuration(life); fade:SetStartDelay(delay)
    local shrink = g:CreateAnimation('Scale')
    shrink:SetScale(0.3, 0.3); shrink:SetOrigin('CENTER', 0, 0); shrink:SetDuration(life); shrink:SetStartDelay(delay)
    e.anim, e.x, e.period = g, ((i * 0.618) % 1), delay + life  -- spread along the name
    fx.embers[i] = e
  end
  fx.token = 0
  row.blFx = fx
  return fx
end

-- Animations in step with the clock. An animation group can't start halfway, so a hovered tooltip
-- would always show the shine from its start. Instead each one waits, hidden, until the clock
-- reaches the start of its cycle (shifted by the name's own seed, so rows differ), then plays: it
-- looks as if it had been running all along. fx.token changes when the effect stops, which
-- cancels a wait still pending.
local function nameSeed(text)
  local n = 0
  for i = 1, #(text or '') do n = (n * 31 + text:byte(i)) % 100003 end
  return n / 100003 * 60
end

local function phasePlay(fx, tex, group, period, seed, alphaOn)
  if group:IsPlaying() or tex.blWait == fx.token then return end
  local token = fx.token
  tex.blWait = token
  tex:SetAlpha(0)
  C_Timer.After(period - (GetTime() + seed) % period, function()
    if tex.blWait ~= token then return end
    tex.blWait = nil
    if fx.token ~= token then return end
    tex:SetAlpha(alphaOn)
    group:Play()
  end)
end

-- Flicker: two sines at unrelated rates, between lo and hi (no table, no noise texture).
local function flicker(t, hz, seed, lo, hi)
  local n = 0.65 * math.sin(t * hz * 6.283 + seed) + 0.35 * math.sin(t * hz * 17.1 + seed * 3.7)
  return lo + (hi - lo) * (0.5 + 0.5 * n)
end

local function sparkColor(a)
  for i = 2, #SPARK_COLORS do
    local p, q = SPARK_COLORS[i - 1], SPARK_COLORS[i]
    if a <= q[1] then
      local f = (a - p[1]) / (q[1] - p[1])
      return p[2] + (q[2] - p[2]) * f, p[3] + (q[3] - p[3]) * f, p[4] + (q[4] - p[4]) * f
    end
  end
  local c = SPARK_COLORS[#SPARK_COLORS]
  return c[2], c[3], c[4]
end

local function forgeTick(fx, dt)
  local f = fx.forge
  local t = GetTime() + f.seed
  local w = fx:GetWidth()
  -- Fire: each strip shows its own cell of the 4x4 atlas, 14 cells a second.
  for _, s in ipairs(f.fire) do
    local cell = math.floor(t * 14 + s.offset) % 16
    local l, r = (cell % 4) / 4, (cell % 4 + 1) / 4
    local top, bottom = math.floor(cell / 4) / 4, (math.floor(cell / 4) + 1) / 4
    if s.mirror then l, r = r, l end
    s.tex:SetTexCoord(l, r, top, bottom)
  end
  fx.glow:SetAlpha(flicker(t, 0.5, 1.3, 0.6, 1))
  f.molten:SetAlpha(flicker(t, 0.7, 4.1, 0.75, 1))
  -- Sparks: 4 a second and a burst of 8 every 4 s, from the underline, up then down.
  f.acc = f.acc + 4 * dt
  local burst = math.floor((t - 0.4) / 4)
  local born = math.floor(f.acc)
  f.acc = f.acc - born
  if burst > f.burst then f.burst = burst; born = born + 8 end
  for _, p in ipairs(f.sparks) do
    if born > 0 and not p.alive then
      born = born - 1
      p.alive, p.age = true, 0
      p.life = 0.35 + math.random() * 0.35
      p.size = 1.5 + math.random()
      p.u, p.v = math.random() * w, -2 + math.random() * 2
      p.vx, p.vy = -14 + math.random() * 28, 20 + math.random() * 16
    end
    if p.alive then
      p.age = p.age + dt
      if p.age >= p.life then
        p.alive = false; p.tex:Hide()
      else
        local damp = math.exp(-0.4 * dt)
        p.vy = (p.vy - 45 * dt) * damp; p.vx = p.vx * damp
        p.u, p.v = p.u + p.vx * dt, p.v + p.vy * dt
        local a = p.age / p.life
        local speed = math.sqrt(p.vx * p.vx + p.vy * p.vy)
        p.tex:SetSize(p.size, p.size * 4 * (1 + speed * 0.015))
        p.tex:SetRotation(math.atan2(p.vy, p.vx) - math.pi / 2)
        p.tex:SetVertexColor(sparkColor(a))
        p.tex:SetAlpha(a < 0.7 and (1 - a * 0.14) or 0.9 * (1 - a) / 0.3)
        p.tex:ClearAllPoints(); p.tex:SetPoint('CENTER', fx, 'BOTTOMLEFT', p.u, p.v)
        p.tex:Show()
      end
    end
  end
end

-- The forge's own pieces, made the first time a row shows a top 200 name.
local function forgeParts(fx)
  if fx.forge then return fx.forge end
  local f = { seed = 0, acc = 0, burst = 0, fire = {}, sparks = {}, shines = {} }
  for i, s in ipairs(FORGE_FIRE) do
    local tex = fx:CreateTexture(nil, 'BORDER')
    tex:SetTexture(FIREFLIP); tex:SetBlendMode('ADD'); tex:SetVertexColor(1, 0.48, 0.09, 0.9)
    f.fire[i] = { tex = tex, at = s.at, offset = s.offset, mirror = s.mirror }
  end
  f.molten = fx:CreateTexture(nil, 'ARTWORK')
  f.molten:SetTexture(SOFTLINE); f.molten:SetBlendMode('ADD'); f.molten:SetVertexColor(1, 0.82, 0.48)
  -- Double shine: a soft bar and a fainter one 0.25 s behind, every 4 s.
  for i, spec in ipairs({ { 10, 0.5, 0 }, { 6, 0.35, 0.25 } }) do
    local tex = fx:CreateTexture(nil, 'OVERLAY')
    tex:SetTexture(SHINE); tex:SetBlendMode('ADD'); tex:SetVertexColor(1, 0.94, 0.78, spec[2])
    tex:SetRotation(math.rad(15))
    local g = tex:CreateAnimationGroup()
    g:SetLooping('REPEAT')
    local move = g:CreateAnimation('Translation')
    move:SetDuration(0.8); move:SetSmoothing('IN_OUT'); move:SetStartDelay(spec[3]); move:SetEndDelay(4 - 0.8 - spec[3])
    local inA = g:CreateAnimation('Alpha')
    inA:SetFromAlpha(0); inA:SetToAlpha(1); inA:SetDuration(0.15); inA:SetStartDelay(spec[3])
    local outA = g:CreateAnimation('Alpha')
    outA:SetFromAlpha(1); outA:SetToAlpha(0); outA:SetDuration(0.2); outA:SetStartDelay(spec[3] + 0.6)
    f.shines[i] = { tex = tex, anim = g, move = move, width = spec[1] }
  end
  for i = 1, FORGE_SPARKS do
    local tex = fx:CreateTexture(nil, 'OVERLAY')
    tex:SetTexture(SPARK); tex:SetBlendMode('ADD'); tex:Hide()
    f.sparks[i] = { tex = tex, alive = false }
  end
  fx.forge = f
  return f
end

local function stopForge(fx)
  local f = fx.forge
  if not f then return end
  fx.token = fx.token + 1
  fx:SetScript('OnUpdate', nil)
  for _, s in ipairs(f.fire) do s.tex:Hide() end
  f.molten:Hide()
  for _, s in ipairs(f.shines) do s.anim:Stop(); s.tex:Hide() end
  for _, p in ipairs(f.sparks) do p.alive = false; p.tex:Hide() end
end

local function startForge(fx, w, h, seed)
  local f = forgeParts(fx)
  if f.seed ~= seed or fx:GetScript('OnUpdate') == nil then
    f.seed = seed
    f.burst = math.floor((GetTime() + seed - 0.4) / 4) -- no burst just for showing up
  end
  for _, s in ipairs(f.fire) do
    s.tex:ClearAllPoints(); s.tex:SetPoint('BOTTOM', fx, 'BOTTOMLEFT', w * s.at, -3)
    s.tex:SetSize(w * 0.46, 10); s.tex:Show()
  end
  f.molten:ClearAllPoints()
  f.molten:SetPoint('LEFT', fx, 'BOTTOMLEFT', -5, -2); f.molten:SetPoint('RIGHT', fx, 'BOTTOMRIGHT', 5, -2)
  f.molten:SetHeight(2); f.molten:Show()
  for _, s in ipairs(f.shines) do
    s.tex:SetSize(s.width, h + 8)
    s.tex:ClearAllPoints(); s.tex:SetPoint('CENTER', fx, 'LEFT', 2, 1)
    s.move:SetOffset(w - 4, 0)
    s.tex:Show()
    phasePlay(fx, s.tex, s.anim, 4, seed, 0) -- its Alpha animations show it
  end
  fx:SetScript('OnUpdate', forgeTick)
end

local function stopFx(fx)
  if not fx then return end
  fx.token = fx.token + 1
  fx.glowAnim:Stop(); fx.lineAnim:Stop(); fx.shineAnim:Stop()
  for _, e in ipairs(fx.embers) do e.anim:Stop() end
  stopForge(fx)
  fx.level = nil
  fx:Hide()
end

-- Starts the league's effect on the row's name (a font string), or stops it.
local applyFx
local function setFx(row, nameText, name)
  local r = name and nameText and BL:Keys(name)
  local rank = r and r.stars and rankOf(r)
  if not BL.settings.keysLFG or not BL.settings.keysNameFx then stopFx(row.blFx); return end
  applyFx(row, nameText, rank)
end

-- The league's effect on the league line of a tooltip, to tell players apart at a glance. It goes
-- when the tooltip is cleared or hidden (Shift redraws it, and puts it back).
function BL:TipFx(tooltip, line, rank)
  if not self.settings.keysTipFx or not (rank and rank.fx) then return end
  local text = tooltip.GetName and tooltip:GetName() and _G[tooltip:GetName() .. 'TextLeft' .. line]
  if not text then return end
  if not tooltip.blFxHooked then
    tooltip.blFxHooked = true
    local function off() stopFx(tooltip.blFx) end
    tooltip:HookScript('OnHide', off)
    if tooltip:HasScript('OnTooltipCleared') then tooltip:HookScript('OnTooltipCleared', off) end
  end
  applyFx(tooltip, text, rank)
end

-- A league's effect on any name, also outside the group finder (the guide shows each one).
-- league: 1 is the Top 200, 6 is Fresh.
BL.LEAGUES = LEAGUES
function BL:NameFx(row, nameText, league)
  applyFx(row, nameText, LEAGUES[league])
end

applyFx = function(row, nameText, rank)
  local level = rank and rank.fx or 0
  if level == 0 then stopFx(row.blFx); return end
  local fx = row.blFx or newFx(row)
  -- The text as drawn: its own width, or the room it has when it is cut with "...".
  local w = nameText:GetStringWidth() or 0
  local room = nameText:GetWidth() or 0
  if room > 0 and room < w then w = room end
  w = math.max(w, 20)
  local h = math.max(nameText:GetStringHeight() or 12, 10)
  fx:ClearAllPoints(); fx:SetPoint('LEFT', nameText, 'LEFT', 0, 0); fx:SetSize(w, h)
  local seed = nameSeed(nameText:GetText())

  if fx.level ~= level then
    -- The glow only breathes, slowly, at every level: it marks the name, it says nothing by its
    -- speed. The fire's glow breathes a little faster and deeper; the forge's from its OnUpdate.
    fx.glowAnim:Stop()
    fx.glow:SetAlpha(1)
    if fx.level == 4 then stopForge(fx) end
    fx.token = fx.token + 1
    fx.shineAnim:Stop()
    for _, e in ipairs(fx.embers) do e.anim:Stop() end
    fx.pulse:SetDuration(level == 3 and 1 or 1.4)
    fx.pulse:SetFromAlpha(level == 3 and 0.6 or 0.35)
    fx.level = level
  end
  local cr, cg, cb = unpack(rank.rgb)
  if level == 4 then
    fx.glow:SetVertexColor(cr, cg, cb, 0.55)
    fx.lineAnim:Stop(); fx.line:Hide()
    fx.shineAnim:Stop(); fx.shine:Hide()
    for _, e in ipairs(fx.embers) do e.anim:Stop(); e:Hide() end
    startForge(fx, w, h, seed)
    fx:Show()
    return
  end
  fx.glow:SetVertexColor(cr, cg, cb, level == 1 and 0.3 or level == 2 and 0.45 or 0.6)
  if not fx.glowAnim:IsPlaying() then fx.glowAnim:Play() end

  if level >= 2 then
    fx.line:SetVertexColor(cr, cg, cb, 1)
    fx.line:Show()
    if not fx.lineAnim:IsPlaying() then fx.lineAnim:Play() end
    fx.shine:SetVertexColor(1, 1, 1, level == 3 and 0.9 or 0.7)
    fx.shine:SetSize(10, h + 8)
    fx.shine:ClearAllPoints(); fx.shine:SetPoint('LEFT', fx, 'LEFT', -5, 0)
    fx.shineMove:SetOffset(w, 0)
    fx.shine:Show()
    phasePlay(fx, fx.shine, fx.shineAnim, 3.7, seed, 1)
  else
    fx.lineAnim:Stop(); fx.line:Hide()
    fx.shineAnim:Stop(); fx.shine:Hide()
  end

  local palette = rank.embers or FIRE
  for i, e in ipairs(fx.embers) do
    if level >= 3 then
      local c = palette[i % 3 + 1]
      e:SetVertexColor(c[1], c[2], c[3])
      e:ClearAllPoints(); e:SetPoint('CENTER', fx, 'BOTTOMLEFT', w * e.x, 2)
      e:Show()
      phasePlay(fx, e, e.anim, e.period, seed, 0)
    else
      e.anim:Stop(); e:Hide()
    end
  end
  fx:Show()
end

local function activeDungeon()
  local _, activityID = C_LFGList.GetActiveEntryInfo()
  return BL:KeysDungeon(activityID)
end

-- The Name and Role headers follow the narrower role column.
local function layoutHeaders(on)
  local v = LFGListFrame and LFGListFrame.ApplicationViewer
  local name, role = v and v.NameColumnHeader, v and v.RoleColumnHeader
  if not name or not role then return end
  if not v.blNameW then
    if not on then return end
    v.blNameW, v.blRoleW = name:GetWidth(), role:GetWidth()
  end
  name:SetWidth(v.blNameW + (on and ROLE_TRIM or 0))
  role:SetWidth(v.blRoleW - (on and ROLE_TRIM or 0))
  -- A gold star heads the column of stars, at the right end of the Name header.
  if not v.blStarHead then
    v.blStarHead = name:CreateTexture(nil, 'OVERLAY')
    v.blStarHead:SetSize(12, 12)
    v.blStarHead:SetTexture(STAR)
    v.blStarHead:SetVertexColor(1, 0.79, 0.30)
    v.blStarHead:SetPoint('RIGHT', name, 'RIGHT', -10, 0)
  end
  v.blStarHead:SetShown(on)
end

local function layoutRoles(member, on)
  for i = 1, 3 do
    local icon = member['RoleIcon' .. i]
    if icon then icon:SetSize(on and 14 or 18, on and 14 or 18) end
  end
  if member.RoleIcon1 then
    member.RoleIcon1:ClearAllPoints()
    member.RoleIcon1:SetPoint('LEFT', ROLE_X + (on and ROLE_TRIM or 0), 0)
  end
end

-- Where the name starts in the row (its x from the row's left edge), when it is placed that way.
nameLeft = function(member)
  local point, rel, relPoint, x = member.Name:GetPoint(1)
  if (rel == member or rel == nil) and relPoint and relPoint:find('LEFT') then return x or 0 end
end

-- Applicants to your group: stars at the end of the name column; the rest is in the hover.
local function updateApplicant(member, appID, memberIdx)
  local fs = rowLabel(member)
  local name = C_LFGList.GetApplicantMemberInfo(appID, memberIdx)
  member.blKeysName = name
  local on = BL.settings.keysLFG and data() and name and true or false
  layoutHeaders(on)
  if on ~= member.blKeysOn then layoutRoles(member, on); member.blKeysOn = on end
  if not on then
    fs:Hide(); stopFx(member.blFx)
    if member.Name then member.Name:SetWidth(nameLeft(member) and (ROLE_X - 4 - nameLeft(member)) or 0) end
    return
  end
  fs:ClearAllPoints()
  fs:SetPoint('RIGHT', member, 'LEFT', ROLE_X + ROLE_TRIM - 4, 0)
  fs:SetText(BL:KeysRowText(name, APP_STAR))
  fs:Show()
  -- The name keeps what is left before the stars.
  local left = member.Name and nameLeft(member)
  if left then
    local used = fs:GetText() ~= '' and ((fs:GetStringWidth() or 0) + 4) or 0
    member.Name:SetWidth(math.max(30, ROLE_X + ROLE_TRIM - 4 - used - left))
  end
  setFx(member, member.Name, name)
  if not member.blKeysHover then
    member.blKeysHover = true
    member:HookScript('OnEnter', function(s)
      if BL.settings.keysLFG and GameTooltip:IsOwned(s) and s.blKeysName then
        BL:KeysHover(GameTooltip, s.blKeysName, activeDungeon())
      end
    end)
  end
end

-- Groups in the search list: the leader's, at the right end of the title line, where there is
-- room (titles are usually short). The title gives up what the stars take.
-- While '/vt titles' is on, keystone group titles are saved (with their dungeon) to learn how
-- people write the key level. They stay in the saved variables until '/vt titles clear'.
local TITLES_MAX = 2000

-- Also counts the item level each key level asks for ("10:870" = 12 groups), once per group a
-- session, to learn what the server asks.
local askSeen = {}
local function recordTitle(activityID, title, ilvl, resultID)
  local t = VettedDB and VettedDB.titles
  if not t or not t.on or not title or title == '' then return end
  local mode, dungeon = dungeonMode(activityID)
  if mode ~= 'keystone' then return end
  local level = BL:TitleLevel(title)
  if level and ilvl and ilvl > 0 and resultID and not askSeen[resultID] then
    askSeen[resultID] = true
    t.asks = t.asks or {}
    local k = level .. ':' .. ilvl
    t.asks[k] = (t.asks[k] or 0) + 1
  end
  if t.list[title] or t.n >= TITLES_MAX then return end
  t.list[title] = dungeon
  t.n = t.n + 1
end

function BL:TitlesCommand(rest)
  VettedDB.titles = VettedDB.titles or { on = false, n = 0, list = {} }
  local t = VettedDB.titles
  if rest == 'clear' then
    t.n, t.list = 0, {}
    self:Print('Saved group titles cleared.')
    return
  end
  t.on = not t.on
  self:Print(('Saving keystone group titles: %s (%d saved). They are written to disk on logout or /reload.')
    :format(t.on and 'on' or 'off', t.n))
end

-- Premade Groups: each member's class icon (round, as on portraits) in place of their role icon.
-- Blizzard fills the icons from the right end of the list (Icons[n]) down, tanks first, then
-- healers, then damage; the members are sorted the same way here. Blizzard sets its role icons
-- again on every update, so turning this off needs nothing more.
local CLASS_CIRCLES = 'Interface\\TargetingFrame\\UI-Classes-Circles'
local ROLE_ORDER = { 'TANK', 'HEALER', 'DAMAGER' }
local NEEDED = { TANK = 1, HEALER = 1, DAMAGER = 3 }
local ROLE_ICONS = 'Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES'
local ROLE_COORDS = {
  TANK = { 0, 19/64, 22/64, 41/64 }, HEALER = { 20/64, 39/64, 1/64, 20/64 }, DAMAGER = { 20/64, 39/64, 22/64, 41/64 },
}
local function classIcons(entry)
  if not BL.settings.lfgClassIcons or not C_LFGList.GetSearchResultMemberInfo or not CLASS_ICON_TCOORDS then return end
  local enum = entry.DataDisplay and entry.DataDisplay.Enumerate
  local icons = enum and enum.Icons
  if type(icons) ~= 'table' or not icons[1] then return end
  local numMembers = select(14, C_LFGList.GetSearchResultInfo(entry.resultID)) or 0
  local byRole = { TANK = {}, HEALER = {}, DAMAGER = {} }
  for m = 1, numMembers do
    local role, class = C_LFGList.GetSearchResultMemberInfo(entry.resultID, m)
    if byRole[role] then table.insert(byRole[role], class) end
  end
  local members = {}
  for _, role in ipairs(ROLE_ORDER) do
    for _, class in ipairs(byRole[role]) do members[#members + 1] = class end
  end
  local shown = 0
  for _, icon in ipairs(icons) do if icon:IsShown() then shown = shown + 1 end end
  -- What the group still needs (1 tank, 1 healer, 3 damage), for its empty slots: with class
  -- icons the roles of the members no longer show, so the missing ones do, faded.
  local missing = {}
  if shown == 5 then
    for _, role in ipairs(ROLE_ORDER) do
      for _ = #byRole[role] + 1, NEEDED[role] do missing[#missing + 1] = role end
    end
  end
  for i, icon in ipairs(icons) do
    -- Filled slots run from Icons[shown] down: member k is Icons[shown - k + 1]; the empty ones
    -- follow, so empty slot j is Icons[shown - #members - j + 1].
    local k = shown - i + 1
    local class = icon:IsShown() and members[k]
    local coords = class and CLASS_ICON_TCOORDS[class]
    local need = icon:IsShown() and not members[k] and missing[k - #members]
    if coords then
      icon:SetTexture(CLASS_CIRCLES)
      icon:SetTexCoord(unpack(coords))
    elseif need then
      icon:SetTexture(ROLE_ICONS)
      icon:SetTexCoord(unpack(ROLE_COORDS[need]))
      icon:SetDesaturated(true)
      icon:SetAlpha(icon:GetAlpha() * 0.55)
    end
  end
end

-- The group's tooltip: each member's class, in its color, and role, in the order of the icons.
-- Skipped when the game's tooltip already names their classes.
-- The role as its icon, the one Premade Groups uses (pixels in its 64 x 64 texture).
local ROLE_PIXELS = { TANK = '0:19:22:41', HEALER = '20:39:1:20', DAMAGER = '20:39:22:41' }
local function roleIcon(role)
  return ('|T%s:16:16:0:0:64:64:%s|t'):format(ROLE_ICONS, ROLE_PIXELS[role])
end
local function memberLines(tooltip, resultID)
  if not BL.settings.lfgClassIcons or not C_LFGList.GetSearchResultMemberInfo then return end
  local numMembers = select(14, C_LFGList.GetSearchResultInfo(resultID)) or 0
  local byRole = { TANK = {}, HEALER = {}, DAMAGER = {} }
  local names = {}
  for m = 1, numMembers do
    local role, class, className = C_LFGList.GetSearchResultMemberInfo(resultID, m)
    if byRole[role] and class then
      table.insert(byRole[role], { class = class, name = className or class })
      if className then names[className] = true end
    end
  end
  local tipName = tooltip:GetName()
  for i = 1, tooltip:NumLines() do
    local line = tipName and _G[tipName .. 'TextLeft' .. i]
    local text = line and line:GetText()
    if text then
      for n in pairs(names) do if text:find(n, 1, true) then return end end
    end
  end
  local first = true
  for _, role in ipairs(ROLE_ORDER) do
    for _, m in ipairs(byRole[role]) do
      if first then tooltip:AddLine(' '); first = false end
      local c = (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS)[m.class]
      tooltip:AddDoubleLine(m.name, roleIcon(role), c and c.r or 1, c and c.g or 1, c and c.b or 1, 1, 1, 1)
    end
  end
end

-- The dungeon line, lighter than Blizzard's dark gray (delisted groups keep their own color).
local function lightenActivity(entry)
  local r, g, b = entry.ActivityName:GetTextColor()
  if r and math.abs(r - g) < 0.02 and math.abs(g - b) < 0.02 and r > 0.3 and r < 0.65 then
    entry.ActivityName:SetTextColor(0.85, 0.85, 0.85)
  end
end

local function updateSearchEntry(entry)
  if not entry or not entry.resultID or not entry.Name or not entry.ActivityName then return end
  classIcons(entry)
  lightenActivity(entry)
  local fs = rowLabel(entry)
  local _, activityID, title, _, _, ilvl, _, _, _, _, _, _, leader = C_LFGList.GetSearchResultInfo(entry.resultID)
  recordTitle(activityID, title, ilvl, entry.resultID)
  if not entry.blLeague then
    entry.blLeague = entry:CreateFontString(nil, 'ARTWORK', 'GameFontHighlight')
    entry.blLeague:SetJustifyH('RIGHT')
  end
  entry.blLeague:Hide()
  local mode, dungeonName = dungeonMode(activityID)
  -- Mythic, heroic and normal dungeon groups keep their row; only the dungeon line gets short.
  if BL.settings.keysLFG and MODE_TAG[mode] then
    entry.ActivityName:SetText(('%s  %s'):format(ABBR[dungeonName] or dungeonName, MODE_TAG[mode]))
  end
  -- Blizzard gives the dungeon line the room the row has for text; the title line gets the same.
  local room = entry.ActivityName:GetWidth() or 0
  local ours = BL.settings.keysLFG and data() and leader
  -- The first time the list is drawn its rows have no width yet: the texts are set now and the
  -- row is done again on the next frame, instead of showing Blizzard's row until its next update.
  if ours and room <= 0 then
    if mode == 'keystone' then
      entry.Name:SetText(leader:match('^[^-]+') or leader)
      entry.ActivityName:SetText(BL:KeyLine(dungeonName, title))
    end
    fs:Hide(); stopFx(entry.blFx)
    local id = entry.resultID
    if not entry.blRetry then
      entry.blRetry = true
      C_Timer.After(0, function()
        entry.blRetry = nil
        if entry.resultID == id and entry:IsVisible() then updateSearchEntry(entry) end
      end)
    end
    return
  end
  if not ours then
    fs:Hide(); stopFx(entry.blFx)
    if room > 0 then entry.Name:SetWidth(room) end
    return
  end
  fs:ClearAllPoints()
  fs:SetPoint('RIGHT', entry.Name, 'LEFT', room, 0)
  fs:SetText(BL:KeysRowText(leader, ROW_STAR))
  fs:Show()
  if entry.Name.SetWordWrap then entry.Name:SetWordWrap(false) end
  entry.Name:SetWidth(math.max(30, room - (fs:GetStringWidth() or 0) - 6))
  -- Keystone groups: the leader's name on top, where their league's effect goes, and below the
  -- dungeon, short, and the level read from the title ("CoS +15"). The title itself stays in the
  -- tooltip, where Blizzard puts it.
  if mode == 'keystone' then
    entry.Name:SetText(leader:match('^[^-]+') or leader)
    entry.ActivityName:SetText(BL:KeyLine(dungeonName, title))
    -- The leader's league at the right end of the dungeon line, under the stars.
    entry.blLeague:ClearAllPoints()
    entry.blLeague:SetPoint('RIGHT', entry.ActivityName, 'LEFT', room, 0)
    entry.blLeague:SetText(BL:LeagueText(leader))
    entry.blLeague:Show()
  end
  setFx(entry, entry.Name, leader)
end

-- Premade Groups: hide the dungeon difficulties turned off in Settings (Mythic+ always shows).
-- Blizzard fills the panel's results, then draws them: the hidden ones are taken out in between.
local function filterResults(panel)
  local s = BL.settings
  if s.lfgMythic and s.lfgHeroic and s.lfgNormal then return end
  local results = panel and panel.results
  if type(results) ~= 'table' then return end
  local show = { mythic = s.lfgMythic, heroic = s.lfgHeroic, normal = s.lfgNormal }
  for i = #results, 1, -1 do
    local _, activityID = C_LFGList.GetSearchResultInfo(results[i])
    local mode = dungeonMode(activityID)
    if show[mode] == false then table.remove(results, i) end
  end
  panel.totalResults = #results
end

-- After a filter switch: the list shown again, filtered.
function BL:RefilterLFG()
  local panel = LFGListFrame and LFGListFrame.SearchPanel
  if panel and panel:IsVisible() and LFGListSearchPanel_UpdateResultList then
    LFGListSearchPanel_UpdateResultList(panel)
    LFGListSearchPanel_UpdateResults(panel)
  end
end

-- Draws the group list and the applicants again (after a setting that changes their rows).
function BL:RefreshLFGRows()
  self:RefilterLFG()
  local viewer = LFGListFrame and LFGListFrame.ApplicationViewer
  if viewer and viewer:IsVisible() and LFGListApplicationViewer_UpdateResults then
    LFGListApplicationViewer_UpdateResults(viewer)
  end
end

-- At login: the data is updated every hour; two days without it means the updater stopped.
local STALE = 2 * 86400
local function staleWarning()
  local d = data()
  if not BL.settings.staleWarn or not d or not d.updated then return end
  local age = time() - d.updated
  if age > STALE then
    BL:Print((L['the Mythic+ data is %d days old. Run "Vetted Updater" in the addon folder to update it.']):format(math.floor(age / 86400)))
  end
end

function BL:InstallKeys()
  C_Timer.After(8, staleWarning)
  if type(LFGListSearchPanel_UpdateResultList) == 'function' then
    hooksecurefunc('LFGListSearchPanel_UpdateResultList', filterResults)
  end
  if type(LFGListApplicationViewer_UpdateApplicantMember) == 'function' then
    hooksecurefunc('LFGListApplicationViewer_UpdateApplicantMember', updateApplicant)
  end
  if type(LFGListSearchEntry_Update) == 'function' then
    hooksecurefunc('LFGListSearchEntry_Update', updateSearchEntry)
  end
  if type(LFGListUtil_SetSearchEntryTooltip) == 'function' then
    hooksecurefunc('LFGListUtil_SetSearchEntryTooltip', function(tooltip, resultID)
      memberLines(tooltip, resultID)
      if not BL.settings.keysLFG then tooltip:Show(); return end
      local _, activityID, _, _, _, _, _, _, _, _, _, _, leader = C_LFGList.GetSearchResultInfo(resultID)
      if leader then BL:KeysHover(tooltip, leader, BL:KeysDungeon(activityID)) end
    end)
  end
  -- Friends list (in-game friends; Battle.net friends are skipped): stars at the right of each
  -- row with the league under them, and on hover the summary in one tooltip with what the game's says.
  local function friendName(row)
    if row.buttonType == FRIENDS_BUTTON_TYPE_WOW and row.id then return (GetFriendInfo(row.id)) end
  end
  -- What the game's friend tooltip says (level and class, zone, note), top to bottom.
  local function friendLines(name)
    local lines = {}
    for _, r in ipairs({ FriendsTooltip:GetRegions() }) do
      local t = r:GetObjectType() == 'FontString' and r:IsShown() and r:GetText()
      if t and t ~= '' and t ~= name then lines[#lines + 1] = { text = t, top = r:GetTop() or 0, color = { r:GetTextColor() } } end
    end
    table.sort(lines, function(a, b) return a.top > b.top end)
    return lines
  end
  local function friendEnter(row)
    if FriendsTooltip then FriendsTooltip:SetAlpha(1) end
    if not BL.settings.keysFriends then return end
    local name = friendName(row)
    if not name or not BL:Keys(name) then return end
    local beside = FriendsTooltip and FriendsTooltip:IsShown() and FriendsTooltip
    if beside then
      GameTooltip:SetOwner(beside, 'ANCHOR_NONE')
      GameTooltip:SetPoint('TOPLEFT', beside, 'TOPLEFT')
      beside:SetAlpha(0) -- ours takes its place, with its lines
    else
      GameTooltip:SetOwner(row, 'ANCHOR_RIGHT')
    end
    GameTooltip:SetText(name)
    for _, l in ipairs(beside and friendLines(name) or {}) do GameTooltip:AddLine(l.text, l.color[1], l.color[2], l.color[3], true) end
    BL:KeysHover(GameTooltip, name, nil)
  end
  local function friendLeave(row)
    if FriendsTooltip then FriendsTooltip:SetAlpha(1) end
    if GameTooltip:IsOwned(row) or (FriendsTooltip and GameTooltip:IsOwned(FriendsTooltip)) then GameTooltip:Hide() end
  end
  if FriendsFrame_UpdateFriendButton then
    hooksecurefunc('FriendsFrame_UpdateFriendButton', function(row)
      local name = BL.settings.keysFriends and friendName(row)
      local rec = name and BL:Keys(name)
      if rec and rec.stars then
        if not row.blStars then
          row.blStars = row:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
          row.blStars:SetPoint('TOPRIGHT', row, 'TOPRIGHT', -8, -4)
          row.blLeague = row:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
          row.blLeague:SetPoint('TOPRIGHT', row.blStars, 'BOTTOMRIGHT', 0, 0)
          -- The season score before the league, in its color, then a dim dot between them (its
          -- own text: the league's glow stays on the league word).
          row.blScore = row:CreateFontString(nil, 'OVERLAY', 'GameFontHighlightSmall')
          row.blScore:SetPoint('RIGHT', row.blLeague, 'LEFT', -4, 0)
        end
        row.blStars:SetText(BL:StarsText(rec.stars, 16)); row.blStars:Show()
        row.blLeague:SetText(BL:LeagueText(name)); row.blLeague:Show()
        local k = rankOf(rec)
        if k and rec.score and rec.score > 0 then
          row.blScore:SetText(('|cff%02x%02x%02x%d|r  |cff6b6b75·|r'):format(tonumber(k.color:match('^(%d+)')), tonumber(k.color:match('^%d+:(%d+)')), tonumber(k.color:match('(%d+)$')), rec.score))
          row.blScore:Show()
        else
          row.blScore:Hide()
        end
        -- The league's effect on the league word (the friend's name is the game's, left alone).
        if BL.settings.keysNameFx then applyFx(row, row.blLeague, rankOf(rec)) else stopFx(row.blFx) end
        -- Keep the name and zone clear of them.
        local room = math.max(60, row:GetWidth() - 100)
        if row.name then row.name:SetWidth(room) end
        if row.info then row.info:SetWidth(room) end
      elseif row.blStars then
        row.blStars:Hide(); row.blLeague:Hide(); row.blScore:Hide(); stopFx(row.blFx)
      end
      if not row.blHover then
        row.blHover = true
        row:HookScript('OnEnter', friendEnter)
        row:HookScript('OnLeave', friendLeave)
      end
    end)
  end

  -- Players in the world: off by default. Compact or full, as for applicants.
  GameTooltip:HookScript('OnTooltipSetUnit', function(tooltip)
    if not BL.settings.keysWorld then return end
    local _, unit = tooltip:GetUnit()
    if not unit or not UnitIsPlayer(unit) then return end
    local name = BL:UnitFullName(unit)
    if BL:Keys(name) then
      BL:KeysHover(tooltip, name, nil)
    elseif data() and UnitLevel(unit) == (GetMaxPlayerLevel and GetMaxPlayerLevel() or 110) then
      -- Not in the data: say so, or it looks as if the option did nothing.
      tooltip:AddLine(L['No Mythic+ keys this season'], 0.82, 0.82, 0.86)
      tooltip:Show()
    end
  end)
end
