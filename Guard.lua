local _, BL = ...
local L = BL.L

local CHAT_EVENTS = {
  'CHAT_MSG_WHISPER', 'CHAT_MSG_SAY', 'CHAT_MSG_YELL', 'CHAT_MSG_PARTY', 'CHAT_MSG_PARTY_LEADER',
  'CHAT_MSG_RAID', 'CHAT_MSG_RAID_LEADER', 'CHAT_MSG_RAID_WARNING', 'CHAT_MSG_INSTANCE_CHAT',
  'CHAT_MSG_INSTANCE_CHAT_LEADER', 'CHAT_MSG_GUILD', 'CHAT_MSG_OFFICER', 'CHAT_MSG_CHANNEL',
  'CHAT_MSG_EMOTE', 'CHAT_MSG_TEXT_EMOTE', 'CHAT_MSG_AFK', 'CHAT_MSG_DND', 'CHAT_MSG_ACHIEVEMENT',
  'CHAT_MSG_GUILD_ACHIEVEMENT', 'CHAT_MSG_CHANNEL_JOIN', 'CHAT_MSG_CHANNEL_LEAVE',
}

local function chatFilter(_, _, _, sender)
  if BL:IsBlocked(sender) then return true end
end

-- Chat filters only reach the chat windows: the game draws the speech bubbles itself. A bubble does
-- not say whose it is, so it is found by its text, for a moment after a blacklisted player speaks.
-- Inside dungeons and raids the game does not let addons touch bubbles: those stay.
local BUBBLE_EVENTS = { CHAT_MSG_SAY = true, CHAT_MSG_YELL = true, CHAT_MSG_PARTY = true, CHAT_MSG_PARTY_LEADER = true }
local BUBBLE_WAIT = 1 -- seconds for the bubble to show up
local bubbleTexts, hiddenBubbles = {}, {}
local bubbleWatch = CreateFrame('Frame')
bubbleWatch:Hide()

-- Links and raid icons are written differently in the message and in the bubble.
local function plainText(s)
  s = s:gsub('|H.-|h(.-)|h', '%1'):gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
  return (s:gsub('|T.-|t', ''):gsub('{.-}', ''):gsub('%s+', ' '):gsub('^ ', ''):gsub(' $', ''))
end

local function bubbleText(bubble)
  for _, r in ipairs({ bubble:GetRegions() }) do
    if r:GetObjectType() == 'FontString' then return plainText(r:GetText() or '') end
  end
end

-- Its parts go transparent, not the bubble: the game fades and reuses the bubble itself.
local function hideBubble(bubble, text)
  local parts = {}
  for _, list in ipairs({ { bubble:GetRegions() }, { bubble:GetChildren() } }) do
    for _, part in ipairs(list) do
      if not (part.IsForbidden and part:IsForbidden()) then
        parts[part] = part:GetAlpha()
        part:SetAlpha(0)
      end
    end
  end
  hiddenBubbles[bubble] = { text = text, parts = parts }
end

bubbleWatch:SetScript('OnUpdate', function(self)
  -- The game reuses bubbles: one that closed or says something else gets its look back.
  for bubble, h in pairs(hiddenBubbles) do
    if not bubble:IsShown() or bubbleText(bubble) ~= h.text then
      for part, alpha in pairs(h.parts) do part:SetAlpha(alpha) end
      hiddenBubbles[bubble] = nil
    end
  end
  local now = GetTime()
  for text, untilTime in pairs(bubbleTexts) do
    if now > untilTime then bubbleTexts[text] = nil end
  end
  if next(bubbleTexts) then
    for _, bubble in ipairs(C_ChatBubbles.GetAllChatBubbles()) do
      if not bubble:IsForbidden() and bubble:IsShown() and not hiddenBubbles[bubble] then
        local text = bubbleText(bubble)
        if text and bubbleTexts[text] then hideBubble(bubble, text) end
      end
    end
  elseif not next(hiddenBubbles) then
    self:Hide()
  end
end)

local function blockBubble(event, msg, sender)
  if not BUBBLE_EVENTS[event] or type(msg) ~= 'string' or not C_ChatBubbles or not BL:IsBlocked(sender) then return end
  bubbleTexts[plainText(msg)] = GetTime() + BUBBLE_WAIT
  bubbleWatch:Show()
end

local function hidePopups(...)
  local names = { ... }
  local function hide() for _, n in ipairs(names) do StaticPopup_Hide(n) end end
  hide()

  C_Timer.After(0, hide)
end

local function groupChannel()
  if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return 'INSTANCE_CHAT' end
  if IsInRaid() then return 'RAID' end
  if IsInGroup() then return 'PARTY' end
end

-- In English in every client: the group may not share your language.
function BL:Announce(text)
  if not self.settings.announce then return end
  local channel = groupChannel()
  if channel then SendChatMessage('[Vetted] ' .. text, channel) end
end

local roster, announced, inGroup = {}, {}, false

local function rosterUpdate()
  if not IsInGroup() then
    wipe(roster); wipe(announced); inGroup = false
    return
  end
  local first = not inGroup
  inGroup = true
  BL:RememberGroup()
  for _, u in ipairs(BL:GroupUnits()) do
    local full = BL:UnitFullName(u)
    if full then
      local key = full:lower()
      BL:FillFromUnit(u)
      if not roster[key] then
        roster[key] = true
        if not first and BL:IsBlocked(full) and not announced[key] then
          announced[key] = true
          BL:Announce('Blacklisted player detected in group: ' .. full)
        end
      end
    end
  end
end

local function applicantsUpdate()
  if not IsInGroup() or UnitIsGroupLeader('player') then return end
  if not C_LFGList.GetApplicants or not C_LFGList.GetActiveEntryInfo() then return end
  for _, appID in ipairs(C_LFGList.GetApplicants() or {}) do
    local _, status, _, numMembers = C_LFGList.GetApplicantInfo(appID)
    if status == 'applied' or status == 'invited' then
      for i = 1, numMembers or 0 do
        local name = C_LFGList.GetApplicantMemberInfo(appID, i)
        local key = name and BL:Key(name)
        if key and BL:IsBlocked(name) and not announced['app:' .. key] then
          announced['app:' .. key] = true
          BL:Announce('Blacklisted player applied to this group: ' .. BL:FullName(name))
        end
      end
    end
  end
end

local function blockedTarget(nameOrUnit)
  if type(nameOrUnit) ~= 'string' or nameOrUnit == '' then return nil end
  local full = UnitExists(nameOrUnit) and BL:UnitFullName(nameOrUnit) or nameOrUnit
  if BL:IsBlocked(full) then return BL:FullName(full) end
end

local function wrap(tbl, key, check)
  local orig = tbl and tbl[key]
  if type(orig) ~= 'function' then return end
  tbl[key] = function(...)
    if BL.settings.guardInvites then
      local blocked = check(...)
      if blocked then BL:InviteCancelled(blocked); return end
    end
    return orig(...)
  end
end

function BL:InviteCancelled(full)
  if self.ShowToast then self:ShowToast(full, L['Invite cancelled'], (L['%s is on your BlackList']):format(full)) end
  if self.settings.sound and SOUNDKIT and SOUNDKIT.RAID_WARNING then PlaySound(SOUNDKIT.RAID_WARNING) end
end

local RED = '|cffff5a5a'

local function tint(frame, on)
  if not frame then return end
  if on and not frame.blTint then
    local t = frame:CreateTexture(nil, 'BACKGROUND', nil, 7)
    t:SetAllPoints(); t:SetColorTexture(0.86, 0.24, 0.24, 0.22)
    frame.blTint = t
  end
  if frame.blTint then frame.blTint:SetShown(on and true or false) end
end

function BL:TooltipLine(tooltip, name)
  local e = name and self:Get(name)
  if not e or e.status ~= 'active' then return end
  tooltip:AddLine(' ')
  tooltip:AddLine(RED .. L['On your BlackList'] .. '|r', 1, 1, 1)
  tooltip:AddLine((L['Since %s · %s']):format(self:DateText(e.addedAt), self:WhereText(e.ctx)), 0.85, 0.85, 0.9, true)
  tooltip:Show()
end

local function markApplicant(member, appID, memberIdx)
  local name = C_LFGList.GetApplicantMemberInfo(appID, memberIdx)
  member.blName = name
  local on = BL.settings.markLFG and BL:IsBlocked(name)

  tint(member, on)
  if not member.blHover then
    member.blHover = true
    member:HookScript('OnEnter', function(s)
      if BL.settings.markLFG and GameTooltip:IsOwned(s) then BL:TooltipLine(GameTooltip, s.blName) end
    end)
  end
end

local function markSearchEntry(entry)
  if not entry or not entry.resultID then return end
  local leader = select(13, C_LFGList.GetSearchResultInfo(entry.resultID))
  tint(entry, BL.settings.markLFG and BL:IsBlocked(leader))
end

-- You can whisper someone on your BlackList, but their answer stays hidden: say so once per player
-- a session. Only you see it; they are never told that they are blocked.
local whisperWarned = {}
local function whisperSent(name)
  local key = BL:IsBlocked(name) and BL:Key(name)
  if not key or whisperWarned[key] then return end
  whisperWarned[key] = true
  BL:Print((L["%s is on your BlackList: you won't see their replies. To talk, release them first."]):format(BL:FullName(name)))
end

function BL:InstallGuard()
  for _, ev in ipairs(CHAT_EVENTS) do ChatFrame_AddMessageEventFilter(ev, chatFilter) end

  local f = CreateFrame('Frame')
  for ev in pairs(BL.CHANNEL_LABEL) do f:RegisterEvent(ev) end
  f:RegisterEvent('CHAT_MSG_SYSTEM')
  f:RegisterEvent('CHAT_MSG_WHISPER_INFORM')
  f:RegisterEvent('PLAYER_ENTERING_WORLD')
  for _, ev in ipairs({ 'PARTY_INVITE_REQUEST', 'DUEL_REQUESTED', 'TRADE_SHOW', 'GUILD_INVITE_REQUEST',
    'PET_BATTLE_PVP_DUEL_REQUESTED', 'GROUP_ROSTER_UPDATE', 'WHO_LIST_UPDATE', 'PLAYER_TARGET_CHANGED', 'UPDATE_MOUSEOVER_UNIT',
    'LFG_LIST_APPLICANT_LIST_UPDATED', 'LFG_LIST_APPLICANT_UPDATED', 'GROUP_JOINED' }) do
    pcall(f.RegisterEvent, f, ev)
  end
  f:SetScript('OnEvent', function(_, event, ...)
    local a1, a2 = ...
    if event == 'CHAT_MSG_SYSTEM' then
      BL:RecordSystem(a1)
    elseif event == 'CHAT_MSG_WHISPER_INFORM' then
      whisperSent(a2)
    elseif event == 'PLAYER_ENTERING_WORLD' then
      BL:ForgetMessages()
    elseif BL.CHANNEL_LABEL[event] then
      blockBubble(event, a1, a2)
      BL:RecordMessage(event, a1, a2, (select(9, ...)), (select(12, ...)))
    elseif event == 'PARTY_INVITE_REQUEST' then
      if BL:IsBlocked(a1) then DeclineGroup(); hidePopups('PARTY_INVITE', 'PARTY_INVITE_XREALM') end
    elseif event == 'DUEL_REQUESTED' then
      if BL:IsBlocked(a1) then CancelDuel(); hidePopups('DUEL_REQUESTED') end
    elseif event == 'PET_BATTLE_PVP_DUEL_REQUESTED' then
      if BL:IsBlocked(a1) and C_PetBattles and C_PetBattles.CancelPVPDuel then
        C_PetBattles.CancelPVPDuel(); hidePopups('PET_BATTLE_PVP_DUEL_REQUESTED')
      end
    elseif event == 'GUILD_INVITE_REQUEST' then
      if BL:IsBlocked(a1) then DeclineGuild(); hidePopups('GUILD_INVITE') end
    elseif event == 'TRADE_SHOW' then
      local trader = BL:UnitFullName('NPC')
      if trader and BL:IsBlocked(trader) then CloseTrade() end
    elseif event == 'WHO_LIST_UPDATE' then
      BL:OnWho()
    elseif event == 'GROUP_JOINED' then
      BL.goneAt = nil -- a new group, maybe right after the last one
    elseif event == 'GROUP_ROSTER_UPDATE' then
      rosterUpdate()
    elseif event == 'PLAYER_TARGET_CHANGED' then
      BL:FillFromUnit('target')
    elseif event == 'UPDATE_MOUSEOVER_UNIT' then
      BL:FillFromUnit('mouseover')
    elseif event == 'LFG_LIST_APPLICANT_LIST_UPDATED' or event == 'LFG_LIST_APPLICANT_UPDATED' then
      applicantsUpdate()
    end
  end)
  rosterUpdate()

  wrap(_G, 'InviteUnit', blockedTarget)
  wrap(_G, 'InviteToGroup', blockedTarget)
  wrap(C_LFGList, 'InviteApplicant', function(appID)
    local _, _, _, numMembers = C_LFGList.GetApplicantInfo(appID)
    for i = 1, numMembers or 0 do
      local name = C_LFGList.GetApplicantMemberInfo(appID, i)
      if BL:IsBlocked(name) then return BL:FullName(name) end
    end
  end)

  if type(LFGListApplicationViewer_UpdateApplicantMember) == 'function' then
    hooksecurefunc('LFGListApplicationViewer_UpdateApplicantMember', markApplicant)
  end
  if type(LFGListSearchEntry_Update) == 'function' then
    hooksecurefunc('LFGListSearchEntry_Update', markSearchEntry)
  end
  if type(LFGListUtil_SetSearchEntryTooltip) == 'function' then
    hooksecurefunc('LFGListUtil_SetSearchEntryTooltip', function(tooltip, resultID)
      if BL.settings.markLFG then BL:TooltipLine(tooltip, select(13, C_LFGList.GetSearchResultInfo(resultID))) end
    end)
  end
  GameTooltip:HookScript('OnTooltipSetUnit', function(tooltip)
    local _, unit = tooltip:GetUnit()
    if unit and UnitIsPlayer(unit) then BL:TooltipLine(tooltip, BL:UnitFullName(unit)) end
  end)
end
