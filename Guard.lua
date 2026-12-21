local _, BL = ...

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
  if self.ShowToast then self:ShowToast(full, 'Invite cancelled', full .. ' is on your BlackList') end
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
  tooltip:AddLine(RED .. 'On your BlackList|r', 1, 1, 1)
  tooltip:AddLine(('Since %s · %s'):format(self:DateText(e.addedAt), self:WhereText(e.ctx)), 0.85, 0.85, 0.9, true)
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

function BL:InstallGuard()
  for _, ev in ipairs(CHAT_EVENTS) do ChatFrame_AddMessageEventFilter(ev, chatFilter) end

  local f = CreateFrame('Frame')
  for ev in pairs(BL.CHANNEL_LABEL) do f:RegisterEvent(ev) end
  f:RegisterEvent('CHAT_MSG_SYSTEM')
  for _, ev in ipairs({ 'PARTY_INVITE_REQUEST', 'DUEL_REQUESTED', 'TRADE_SHOW', 'GUILD_INVITE_REQUEST',
    'PET_BATTLE_PVP_DUEL_REQUESTED', 'GROUP_ROSTER_UPDATE', 'WHO_LIST_UPDATE', 'PLAYER_TARGET_CHANGED', 'UPDATE_MOUSEOVER_UNIT',
    'LFG_LIST_APPLICANT_LIST_UPDATED', 'LFG_LIST_APPLICANT_UPDATED' }) do
    pcall(f.RegisterEvent, f, ev)
  end
  f:SetScript('OnEvent', function(_, event, ...)
    local a1, a2 = ...
    if event == 'CHAT_MSG_SYSTEM' then
      BL:RecordSystem(a1)
    elseif BL.CHANNEL_LABEL[event] then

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
