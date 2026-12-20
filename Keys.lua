local ADDON, BL = ...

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
  { top = true, name = 'Top 200', color = '255:128:0', rgb = { 1, 0.5, 0 }, fx = 3 },
  { min = 1400, name = 'Pumper', color = '185:95:255', rgb = { 0.73, 0.37, 1 }, fx = 2 },
  { min = 1200, name = 'League 4', color = '64:156:255', rgb = { 0.25, 0.61, 1 }, fx = 1 },
  { min = 1000, name = 'League 3', color = '30:255:0' },
  { min = 706, name = 'League 2', color = '255:255:255' },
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

local function newText(r)
  return ('New · %d %s'):format(r.keys, r.keys == 1 and 'key' or 'keys')
end

-- The dungeon an activity is for (index in the data), by name: English from the data, or the
-- game's own name for that dungeon.
local byActivity = {}
function BL:KeysDungeon(activityID)
  local d = data()
  if not d or not activityID then return nil end
  local hit = byActivity[activityID]
  if hit == nil then
    hit = false
    local name = C_LFGList.GetActivityInfo and C_LFGList.GetActivityInfo(activityID)
    if type(name) == 'string' then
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
  return r.stars and self:StarsText(r.stars, size) or (DIM .. 'New|r')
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

-- Dungeon groups by difficulty, from the activity's name ("Maw of Souls (Heroic)"): 'keystone',
-- 'mythic', 'heroic' or 'normal', and the dungeon's name. Dungeons are the 5-player activities.
local MODES = { ['Mythic Keystone'] = 'keystone', Mythic = 'mythic', Heroic = 'heroic', Normal = 'normal' }
local MODE_TAG = { mythic = 'Mythic', heroic = 'HC', normal = 'Normal' }
local function dungeonMode(activityID)
  if not activityID then return nil end
  local name, _, _, _, _, _, _, maxPlayers = C_LFGList.GetActivityInfo(activityID)
  if type(name) ~= 'string' or maxPlayers ~= 5 then return nil end
  local dungeon, mode = name:match('^(.-)%s*%((.-)%)%s*$')
  return MODES[mode], dungeon
end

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

-- How much the tooltips of applicants and players show: the compact summary ('line') unless the
-- player chose full details or holds Shift.
function BL:KeysDetail()
  if self.settings.keysFull or IsShiftKeyDown() then return nil end
  return 'line'
end

-- Tooltip: stars, the listed dungeon, then (unless compact) the best key of every dungeon and a
-- one-line summary.
-- mode: nil, everything; 'join', when you look for a group (no list of every dungeon: what
-- matters is this dungeon and how they play now); 'line', the stars, league and score.
function BL:KeysTooltip(tooltip, name, dungeon, mode)
  local d, r = data(), self:Keys(name)
  if not r then return end
  tooltip:AddLine(' ')
  if not r.stars then
    tooltip:AddLine(newText(r), 0.82, 0.82, 0.86)
    tooltip:Show()
    return
  end
  -- Performance: their last keys, how they play now.
  tooltip:AddDoubleLine(self:StarsText(r.stars, 16), ('%s: %.1f'):format(self.KEYS_LABEL, r.stars), 1, 1, 1, 0.92, 0.92, 0.95)
  local k = rankOf(r)
  local cr, cg, cb = k.color:match('(%d+):(%d+):(%d+)')
  local league = r.number and ('%s · Rank #%d'):format(k.name, r.number) or k.name
  local function leagueLine()
    tooltip:AddDoubleLine(league, ('Score: %d'):format(r.score), cr / 255, cg / 255, cb / 255, cr / 255, cg / 255, cb / 255)
  end
  local function timedLine()
    tooltip:AddDoubleLine(('Last %d keys'):format(math.min(r.keys, WINDOW)), ('Timed: %d%%'):format(r.pct), 0.82, 0.82, 0.86, 0.92, 0.92, 0.95)
  end
  -- Compact (players in the world, applicants): the stars, the league and score, how many keys
  -- they time and, when there is a group's dungeon, their best key in it.
  if mode == 'line' then
    leagueLine(); timedLine()
    if dungeon and d.dungeons[dungeon] then
      tooltip:AddDoubleLine(d.dungeons[dungeon][2], self:BestText(self:KeysBest(r)[dungeon]), 0.5, 0.85, 0.98, 1, 1, 1)
    end
    tooltip:Show(); return
  end
  -- Chests rounded the way people say it ("+3 chest player"): the exact average depends on the
  -- groups they get, so the decimals would promise more than they know. Next to it, what the
  -- server gets in the same dungeons and levels: what the stars compare them with.
  local function chestsText(avg, fmt)
    local c = math.floor(avg + 0.5)
    return c == 0 and 'mostly out of time' or fmt:format(c)
  end
  timedLine()
  tooltip:AddDoubleLine(chestsText(r.chests, '+%d chest player'), chestsText(r.normal, 'Server: +%d'), 0.82, 0.82, 0.86, 0.92, 0.92, 0.95)

  -- The season: league and score (and place, in the top league), then their best keys.
  tooltip:AddLine(' ')
  leagueLine()
  -- The group's dungeon goes first, under its own label, and only there (not again in the list).
  if dungeon and d.dungeons[dungeon] then
    tooltip:AddLine(' ')
    -- The week's affix on the right, only when the key is +10 or more: below +10 there is none.
    local b = self:KeysBest(r)[dungeon]
    local week = b and b.level >= 10 and weekText(self:KeysWeek()) or ''
    tooltip:AddDoubleLine('Best for this dungeon:', week, 0.82, 0.82, 0.86, 0.92, 0.92, 0.95)
    tooltip:AddDoubleLine(d.dungeons[dungeon][2], self:BestText(self:KeysBest(r)[dungeon]), 0.5, 0.85, 0.98, 1, 1, 1)
  end
  if mode ~= 'join' then
    tooltip:AddLine(' ')
    local best = self:KeysBest(r)
    -- The week's affix only when one of the keys listed is +10 or more.
    local high = false
    for i in ipairs(d.dungeons) do
      if i ~= dungeon and best[i] and best[i].level >= 10 then high = true end
    end
    local week = high and self:KeysWeek()
    tooltip:AddDoubleLine(week and 'Best for:' or 'Best by dungeon', weekText(week), 0.82, 0.82, 0.86, 0.92, 0.92, 0.95)
    for i, dg in ipairs(d.dungeons) do
      if i ~= dungeon then
        tooltip:AddDoubleLine(dg[2], self:BestText(best[i]), 0.79, 0.79, 0.83, 1, 1, 1)
      end
    end
  end
  tooltip:Show()
end

-- The league in a row, small, in its color: "Pumper", "Top 200 #57". Empty without a league.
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

-- Effect on a row's name for leagues 4 and up (the stars only take the league's color). Built once
-- per row; every texture is additive light.
-- Each league keeps the one below and adds a layer:
--   1 (league 4): a soft glow behind the name that breathes.
--   2 (league 5): + a line of light under the name, and a shine that crosses it.
--   3 (league 6, the top 200): + embers that rise, shrink and go out, in red, orange and yellow; the glow
--                   flickers like a fire.
local EMBERS = 10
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
    local c = FIRE[i % 3 + 1]
    e:SetVertexColor(c[1], c[2], c[3])
    local g = e:CreateAnimationGroup()
    g:SetLooping('REPEAT')
    local delay, life = (i * 0.29) % 1.3, 0.8 + (i * 0.13) % 0.6
    local up = g:CreateAnimation('Translation')
    up:SetOffset(((i * 5) % 7) - 3, 12 + (i * 3) % 9); up:SetDuration(life); up:SetStartDelay(delay)
    local fade = g:CreateAnimation('Alpha')
    fade:SetFromAlpha(1); fade:SetToAlpha(0); fade:SetDuration(life); fade:SetStartDelay(delay)
    local shrink = g:CreateAnimation('Scale')
    shrink:SetScale(0.3, 0.3); shrink:SetOrigin('CENTER', 0, 0); shrink:SetDuration(life); shrink:SetStartDelay(delay)
    e.anim, e.x = g, ((i * 0.618) % 1)  -- spread along the name
    fx.embers[i] = e
  end
  row.blFx = fx
  return fx
end

local function stopFx(fx)
  if not fx then return end
  fx.glowAnim:Stop(); fx.lineAnim:Stop(); fx.shineAnim:Stop()
  for _, e in ipairs(fx.embers) do e.anim:Stop() end
  fx.level = nil
  fx:Hide()
end

-- Starts the league's effect on the row's name (a font string), or stops it.
local applyFx
local function setFx(row, nameText, name)
  local r = name and nameText and BL:Keys(name)
  local rank = r and r.stars and rankOf(r)
  if not BL.settings.keysLFG then stopFx(row.blFx); return end
  applyFx(row, nameText, rank)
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

  if fx.level ~= level then
    -- The fire flickers fast; the others breathe slowly.
    fx.glowAnim:Stop()
    fx.pulse:SetDuration(level == 3 and 0.25 or 1.4)
    fx.pulse:SetFromAlpha(level == 3 and 0.6 or 0.35)
    fx.level = level
  end
  local cr, cg, cb = unpack(rank.rgb)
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
    if not fx.shineAnim:IsPlaying() then fx.shineAnim:Play() end
  else
    fx.lineAnim:Stop(); fx.line:Hide()
    fx.shineAnim:Stop(); fx.shine:Hide()
  end

  for _, e in ipairs(fx.embers) do
    if level >= 3 then
      e:ClearAllPoints(); e:SetPoint('CENTER', fx, 'BOTTOMLEFT', w * e.x, 2)
      e:Show()
      if not e.anim:IsPlaying() then e.anim:Play() end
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
        BL:KeysTooltip(GameTooltip, s.blKeysName, activeDungeon(), BL:KeysDetail())
      end
    end)
  end
end

-- Groups in the search list: the leader's, at the right end of the title line, where there is
-- room (titles are usually short). The title gives up what the stars take.
-- While '/bl titles' is on, keystone group titles are saved (with their dungeon) to learn how
-- people write the key level. They stay in the saved variables until '/bl titles clear'.
local TITLES_MAX = 2000

-- Also counts the item level each key level asks for ("10:870" = 12 groups), once per group a
-- session, to learn what the server asks.
local askSeen = {}
local function recordTitle(activityID, title, ilvl, resultID)
  local t = VettedDB and VettedDB.titles
  if not t or not t.on or not title or title == '' then return end
  local full = activityID and C_LFGList.GetActivityInfo(activityID)
  if not full or not full:find('Mythic Keystone', 1, true) then return end
  local level = BL:TitleLevel(title)
  if level and ilvl and ilvl > 0 and resultID and not askSeen[resultID] then
    askSeen[resultID] = true
    t.asks = t.asks or {}
    local k = level .. ':' .. ilvl
    t.asks[k] = (t.asks[k] or 0) + 1
  end
  if t.list[title] or t.n >= TITLES_MAX then return end
  t.list[title] = (full:gsub('%s*%(Mythic Keystone%)', ''))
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

local function updateSearchEntry(entry)
  if not entry or not entry.resultID or not entry.Name or not entry.ActivityName then return end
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
  if not BL.settings.keysLFG or not data() or not leader or room <= 0 then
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

function BL:InstallKeys()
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
      if not BL.settings.keysLFG then return end
      local _, activityID, _, _, _, _, _, _, _, _, _, _, leader = C_LFGList.GetSearchResultInfo(resultID)
      if leader then BL:KeysTooltip(tooltip, leader, BL:KeysDungeon(activityID), 'join') end
    end)
  end
  -- Players in the world: off by default. Compact or full, as for applicants.
  GameTooltip:HookScript('OnTooltipSetUnit', function(tooltip)
    if not BL.settings.keysWorld then return end
    local _, unit = tooltip:GetUnit()
    if not unit or not UnitIsPlayer(unit) then return end
    local name = BL:UnitFullName(unit)
    if BL:Keys(name) then
      BL:KeysTooltip(tooltip, name, nil, BL:KeysDetail())
    elseif data() and UnitLevel(unit) == (GetMaxPlayerLevel and GetMaxPlayerLevel() or 110) then
      -- Not in the data: say so, or it looks as if the option did nothing.
      tooltip:AddLine('No Mythic+ keys this season', 0.82, 0.82, 0.86)
      tooltip:Show()
    end
  end)
end
