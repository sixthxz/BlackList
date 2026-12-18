local _, BL = ...

local KEEP_STEPS = { 30, 60, 90, 180 }

local TOGGLES = {
  { key = 'quickBlock', label = 'Quick block', sub = 'Skip the duration prompt, use the default' },
  { key = 'guardInvites', label = 'Cancel my invites to blacklisted players', sub = 'With a warning on screen' },
  { key = 'sound', label = 'Sound when my invite is cancelled' },
  { key = 'markLFG', label = 'Mark blacklisted players in Premade Groups' },
  { key = 'announce', label = 'Announce to group', sub = 'When one joins, or applies while you are not the leader' },
  { key = 'ignoreGlobal', label = 'Ignore global channels', sub = 'Keep messages only from say, yell, whispers, group and guild' },
  { key = 'minimap', label = 'Minimap button' },
}

local function switch(parent)
  local s = CreateFrame('Button', nil, parent)
  s:SetSize(36, 20)
  s.track = s:CreateTexture(nil, 'BACKGROUND'); s.track:SetAllPoints()
  s.knob = s:CreateTexture(nil, 'ARTWORK'); s.knob:SetSize(16, 16); s.knob:SetColorTexture(1, 1, 1, 1)
  function s:SetOn(on)
    local C = BL.COLORS
    if on then s.track:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 1) else s.track:SetColorTexture(0.32, 0.33, 0.40, 0.95) end
    s.knob:ClearAllPoints(); s.knob:SetPoint(on and 'RIGHT' or 'LEFT', on and -2 or 2, 0)
  end
  return s
end

function BL:BuildSettings()
  local C = self.COLORS
  local f = CreateFrame('Frame', 'BlackListSettings', UIParent)
  f:SetSize(420, 140 + #TOGGLES * 40 + 40)
  f:SetPoint('CENTER', 260, 40); f:SetFrameStrata('DIALOG'); f:SetToplevel(true)
  f:SetBackdrop({ bgFile = 'Interface\\Buttons\\WHITE8x8', edgeFile = 'Interface\\Buttons\\WHITE8x8', edgeSize = 1 })
  f:SetBackdropColor(unpack(C.bg)); f:SetBackdropBorderColor(1, 1, 1, 0.10)
  f:Hide()
  tinsert(UISpecialFrames, 'BlackListSettings')
  f:SetMovable(true); f:SetClampedToScreen(true); f:EnableMouse(true); f:RegisterForDrag('LeftButton')
  f:SetScript('OnDragStart', f.StartMoving); f:SetScript('OnDragStop', f.StopMovingOrSizing)

  local head = f:CreateTexture(nil, 'BACKGROUND', nil, 1)
  head:SetPoint('TOPLEFT', 1, -1); head:SetPoint('TOPRIGHT', -1, -1); head:SetHeight(44); head:SetColorTexture(unpack(C.chrome))
  local title = self.Text(f, 15); title:SetPoint('TOPLEFT', 14, -15); title:SetText('BlackList · Settings')
  local close = self.Button(f, 26, 26, 'x', 'ghost'); close:SetPoint('TOPRIGHT', -10, -9)
  close:SetScript('OnClick', function() f:Hide() end)

  local dl = self.Text(f, 11, C.sub); dl:SetPoint('TOPLEFT', 16, -58); dl:SetText('Default block duration')
  local seg = CreateFrame('Frame', nil, f); seg:SetSize(4 * 88 + 6, 30); seg:SetPoint('TOPLEFT', 14, -76)
  seg:SetBackdrop({ bgFile = 'Interface\\Buttons\\WHITE8x8' }); seg:SetBackdropColor(unpack(C.deep))
  f.segs = {}
  for i, days in ipairs(self.LADDER) do
    local b = self.Button(seg, 88, 24, self:DurationText(days), 'seg')
    b:SetPoint('LEFT', 3 + (i - 1) * 88, 0); b.days = days
    b:SetScript('OnClick', function(btn) BL.settings.defaultDays = btn.days; BL:RefreshSettings() end)
    f.segs[i] = b
  end

  f.switches = {}
  local y = -122
  for _, t in ipairs(TOGGLES) do
    local label = self.Text(f, 13); label:SetPoint('TOPLEFT', 16, y)
    label:SetText(t.label)
    if t.sub then
      local sub = self.Text(f, 11, C.sub); sub:SetPoint('TOPLEFT', label, 'BOTTOMLEFT', 0, -3); sub:SetText(t.sub)
    end
    local s = switch(f); s:SetPoint('TOPRIGHT', -16, y + 1); s.key = t.key
    s:SetScript('OnClick', function(btn)
      BL.settings[btn.key] = not BL.settings[btn.key]
      if btn.key == 'minimap' and BL.minimapButton then BL.minimapButton:SetShown(BL.settings.minimap) end
      BL:RefreshSettings(); BL:Refresh()
    end)
    f.switches[#f.switches + 1] = s
    y = y - 40
  end

  local kl = self.Text(f, 13); kl:SetPoint('TOPLEFT', 16, y - 8); kl:SetText('Delete from Expired after')
  f.keep = self.Button(f, 90, 26, '', 'ghost'); f.keep:SetPoint('TOPRIGHT', -16, y - 2)
  f.keep:SetScript('OnClick', function()
    local cur, nextVal = BL.settings.expiredKeepDays, KEEP_STEPS[1]
    for i, v in ipairs(KEEP_STEPS) do if v == cur then nextVal = KEEP_STEPS[i % #KEEP_STEPS + 1] end end
    BL.settings.expiredKeepDays = nextVal
    BL:Expire(); BL:RefreshSettings(); BL:Refresh()
  end)
  self.settingsFrame = f
end

function BL:RefreshSettings()
  local f = self.settingsFrame
  if not f then return end
  for _, b in ipairs(f.segs) do
    b:SetStyle(b.days == self.settings.defaultDays and 'accent' or 'seg')
    if b.days == 0 and b.days ~= self.settings.defaultDays then b.label:SetTextColor(1, 0.6, 0.6) end
  end
  for _, s in ipairs(f.switches) do s:SetOn(self.settings[s.key]) end
  f.keep:SetLabel(self.settings.expiredKeepDays .. ' days')
end

function BL:ToggleSettings()
  local f = self.settingsFrame
  if not f then return end
  if f:IsShown() then f:Hide() else self:RefreshSettings(); f:Show(); f:Raise() end
end
