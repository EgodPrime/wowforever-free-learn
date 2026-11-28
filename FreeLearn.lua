-- FreeLearn v2 — 自由职业学习面板 (egod's Free Learn)
-- 命令: /efl (/freelearn /fl) 开关
-- 布局: 顶部职业页签 -> 左栏 技能(初始+训练师) | 右栏 专精(天赋树授予法术)
-- 交互: 左键=学习(.learn), 右键=遗忘(.unlearn), 未学会图标灰色, 点击后0.5s刷新
-- 数据: FreeLearnData.lua (左: lv->spell; 右: {spell, specIdx, lv}) 名字图标运行时取
-- TODO: 职业资源转换(怒气->法力) —— 单独议题
local ADDON = ...

local L = {}
if _G.GetLocale and GetLocale() == "zhCN" then
  L = {
    title = "自由学习", left = "技能", right = "专精", known = "已学会",
    hint = "左键学习 · 右键遗忘 · 滚轮翻看 · /efl 关闭",
    other = "其它职业", empty = "此页没有技能", starter = "初始",
  }
else
  L = {
    title = "Free Learn", left = "Spells", right = "Specs", known = "Known",
    hint = "Left-click learn · Right-click unlearn · Scroll · /efl closes",
    other = "Other class", empty = "No spells", starter = "Starter",
  }
end

local ROW_H, TAB_H, HEAD_H = 26, 26, 22
local VISIBLE = 16
local COL_W = 342
local frame

--================ 工具 ================
local function SpellName(id)
  if GetSpellInfo then
    local n = GetSpellInfo(id)
    if n and n ~= "" then return n end
  end
  if C_Spell and C_Spell.GetSpellName then
    local ok, n = pcall(C_Spell.GetSpellName, id)
    if ok and type(n) == "string" and n ~= "" then return n end
  end
  return "?? " .. tostring(id)
end
local function SpellIcon(id)
  if GetSpellInfo then
    local _, _, icon = GetSpellInfo(id)
    if icon then return icon end
  end
  if C_Spell and C_Spell.GetSpellTexture then
    local ok, icon = pcall(C_Spell.GetSpellTexture, id)
    if ok and icon then return icon end
  end
end
local function IsKnown(id)
  if C_Spell and C_Spell.IsSpellKnown then
    local ok, has = pcall(C_Spell.IsSpellKnown, id)
    if ok then return has end
  end
  if IsSpellKnown then
    local ok, has = pcall(IsSpellKnown, id)
    if ok then return has end
  end
  return false
end
local function SendGM(msg)
  local ok, err = pcall(SendChatMessage, msg, "SAY")
  if not ok and DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|cffff4444FreeLearn: 命令发送失败 " .. tostring(err))
  end
end

--================ 状态 ================
local state = { cls = nil, lrows = {}, rrows = {}, loff = 0, roff = 0 }

local function BuildRows()
  local cls = state.cls
  -- 左栏: 职业技能 (level -> spells)
  local lrows = {}
  local d = FreeLearnData and FreeLearnData[cls]
  if d then
    local lvs = {}
    for lv in pairs(d) do lvs[#lvs + 1] = lv end
    table.sort(lvs)
    for _, lv in ipairs(lvs) do
      local sp = d[lv]
      for i = 1, #sp do lrows[#lrows + 1] = { spell = sp[i], lv = lv } end
    end
  end
  -- 右栏: 专精章节 + 天赋授予法术
  local rrows = {}
  local s = FreeLearnSpecs and FreeLearnSpecs[cls]
  if s then
    for si = 1, #s.names do
      rrows[#rrows + 1] = { header = s.names[si] }
      local sec = {}
      for _, n in ipairs(s.nodes) do
        if n[2] == si then sec[#sec + 1] = n end
      end
      table.sort(sec, function(a, b) return a[3] < b[3] or (a[3] == b[3] and a[1] < b[1]) end)
      for _, n in ipairs(sec) do rrows[#rrows + 1] = { spell = n[1], lv = n[3] } end
    end
  end
  state.lrows, state.rrows = lrows, rrows
  state.loff, state.roff = 0, 0
end

--================ 行部件 ================
local function MakeRow(parent, index, col)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(ROW_H)
  b.index, b.col = index, col
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(22, 22)
  b.icon:SetPoint("LEFT", 2, 0)
  b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  b.name:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
  b.name:SetWordWrap(false)
  b.lv = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  b.lv:SetPoint("RIGHT", -6, 0)
  b.header = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  b.header:SetPoint("LEFT", 6, 0)
  b.header:SetTextColor(1, 0.82, 0)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp") -- 默认只注册左键, 右键必须显式
  b:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight", "ADD")
  b:EnableMouseWheel(true)
  b:SetScript("OnMouseWheel", function(_, delta)
    local key = (col == "L") and "loff" or "roff"
    local rows = (col == "L") and state.lrows or state.rrows
    local maxOff = math.max(0, #rows - VISIBLE)
    state[key] = math.min(maxOff, math.max(0, state[key] - delta))
    frame.Update()
  end)
  b:SetScript("OnEnter", function(self)
    local r = self.row
    if not r or not r.spell then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    pcall(GameTooltip.SetSpellByID, GameTooltip, r.spell)
    GameTooltip:AddLine(L.hint, 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- 统一点击: 左键=学习, 右键=遗忘 (OnClick 只挂一处, 避免右键双发)
  b:SetScript("OnClick", function(self, mouseBtn)
    local r = self.row
    if not r or not r.spell then return end
    if mouseBtn == "RightButton" then
      SendGM(".unlearn " .. r.spell)
    else
      SendGM(".learn " .. r.spell)
    end
    C_Timer.After(0.5, frame.Update)
  end)
  return b
end

local function RefreshRow(w, r)
  w.row = r
  if not r then w:Hide() return end
  w:Show()
  if r.header then
    w.icon:Hide()
    w.name:Hide()
    w.lv:Hide()
    w.header:SetText("— " .. r.header .. " —")
    w.header:Show()
    w:SetScript("OnClick", nil)
    w:SetScript("OnEnter", nil)
    w:SetScript("OnLeave", nil)
  else
    w.header:Hide()
    local known = IsKnown(r.spell)
    w.icon:Show()
    w.icon:SetTexture(SpellIcon(r.spell) or "Interface\\Icons\\INV_Misc_QuestionMark")
    w.icon:SetDesaturated(not known)
    w.name:Show()
    w.name:SetText(SpellName(r.spell))
    w.name:SetTextColor(known and 1 or 0.62, known and 1 or 0.62, known and 1 or 0.62)
    w.lv:Show()
    w.lv:SetText((known and "|cff00ff00" or "") .. tostring(r.lv) .. (known and "|r" or ""))
    -- 恢复 click 脚本 (header 分支会移除)
    w:SetScript("OnClick", w.__onclick)
    w:SetScript("OnEnter", w.__onenter)
    w:SetScript("OnLeave", w.__onleave)
  end
end

--================ 列渲染 ================
local function UpdateColumn(key, offKey, pool, rows)
  local off = state[offKey]
  for i = 1, VISIBLE do
    RefreshRow(pool[i], rows[off + i])
  end
end

local function Update()
  if not frame then return end
  UpdateColumn("L", "loff", frame.lp, state.lrows)
  UpdateColumn("R", "roff", frame.rp, state.rrows)
  frame.pageText:SetText((state.loff + 1) .. "-" .. math.min(#state.lrows, state.loff + VISIBLE)
    .. " / " .. #state.lrows .. "     " .. (state.roff + 1) .. "-" .. math.min(#state.rrows, state.roff + VISIBLE) .. " / " .. #state.rrows)
  frame.hint:SetText(L.hint)
end

--================ 框体 ================
local function SetupTabs(f)
  local tabs = {}
  local order = FreeLearnClassOrder or {}
  local n = #order + 1
  for i = 1, n do
    local t = CreateFrame("Button", nil, f)
    t:SetSize(66, TAB_H)
    t:SetPoint("TOPLEFT", f, "TOPLEFT", 8 + (i - 1) * 70, -10)
    t:SetNormalTexture("")
    t:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight", "ADD")
    t.fs = t:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t.fs:SetPoint("CENTER")
    if i <= #order then
      local tag = FreeLearnClassTag and FreeLearnClassTag[order[i]]
      local loc = LOCALIZED_CLASS_NAMES_MALE and tag and LOCALIZED_CLASS_NAMES_MALE[tag]
      t.fs:SetText(loc or tag or ("C" .. order[i]))
    else
      t.fs:SetText(L.other)
    end
    t:SetScript("OnClick", function()
      if i <= #order then state.cls = order[i] else state.cls = "OTHER" end
      if state.cls == "OTHER" then
        local mine = state.mineCls
        local lrows, rrows = {}, {}
        for cls, byLv in pairs(FreeLearnData) do
          if cls ~= mine then
            for lv, sp in pairs(byLv) do
              for j = 1, #sp do lrows[#lrows + 1] = { spell = sp[j], lv = lv, cls = cls } end
            end
          end
        end
        for cls, s in pairs(FreeLearnSpecs) do
          if cls ~= mine then
            local tag = FreeLearnClassTag[cls] or "?"
            local loc = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[tag]
            rrows[#rrows + 1] = { header = loc or tag }
            local sec = {}
            for _, nn in ipairs(s.nodes) do sec[#sec + 1] = nn end
            table.sort(sec, function(a, b) return a[3] < b[3] or (a[3] == b[3] and a[1] < b[1]) end)
            for _, nn in ipairs(sec) do rrows[#rrows + 1] = { spell = nn[1], lv = nn[3] } end
          end
        end
        state.lrows, state.rrows = lrows, rrows
        state.loff, state.roff = 0, 0
      else
        BuildRows()
      end
      Update()
      for _, x in ipairs(tabs) do
        local on = x == t
        x.fs:SetTextColor(on and 1 or 0.7, on and 0.85 or 0.7, on and 0.2 or 0.7)
      end
    end)
    tabs[i] = t
  end
  f.tabs = tabs
  -- 默认选自己的职业
  local myClass = nil
  if UnitClass then
    local _, token = UnitClass("player")
    local map = LOCALIZED_CLASS_NAMES_MALE and {}
    if map then
      for id, en in pairs(FreeLearnClassTag or {}) do
        if LOCALIZED_CLASS_NAMES_MALE[en] then map[en] = id end
      end
    end
    myClass = map and map[token]
  end
  state.mineCls = myClass
  local def = 1
  for i, c in ipairs(order) do if c == myClass then def = i end end
  state.cls = order[def] or order[1]
  f.defaultTab = tabs[def]
end

local function BuildFrame()
  if frame then return frame, false end
  frame = CreateFrame("Frame", "FreeLearnFrame", UIParent)
  frame:Hide()
  frame:SetSize(732, 540)
  frame:SetPoint("CENTER")
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:SetFrameStrata("DIALOG")
  frame:SetToplevel(true)

  local bg = CreateFrame("Frame", nil, frame, "BackdropTemplate")
  bg:SetPoint("TOPLEFT", -8, 8)
  bg:SetPoint("BOTTOMRIGHT", 8, -8)
  bg:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 32, insets = { left = 8, right = 8, top = 8, bottom = 8 } })

  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOP", 0, -12)
  title:SetText(L.title)

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -4, -4)

  SetupTabs(frame)

  -- 双栏表头
  local yTop = -(10 + TAB_H + 6)
  local function mkHead(x, text)
    local h = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    h:SetPoint("TOPLEFT", x, yTop)
    h:SetSize(COL_W, HEAD_H)
    h:SetBackdrop({ bgFile = "Interface\\Buttons\\UI-Listbox-Background" })
    local fs = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("LEFT", 8, 0)
    fs:SetText(text)
    return h
  end
  mkHead(8, L.left)
  mkHead(8 + COL_W + 24, L.right)

  -- 双栏列表
  local listTop = yTop - HEAD_H - 2
  local function mkList(x, key)
    local holder = CreateFrame("Frame", nil, frame)
    holder:SetPoint("TOPLEFT", x, listTop)
    holder:SetSize(COL_W, VISIBLE * ROW_H)
    holder:EnableMouseWheel(true)
    holder:SetScript("OnMouseWheel", function(_, delta)
      local offKey = (key == "L") and "loff" or "roff"
      local rows = (key == "L") and state.lrows or state.rrows
      local maxOff = math.max(0, #rows - VISIBLE)
      state[offKey] = math.min(maxOff, math.max(0, state[offKey] - delta))
      Update()
    end)
    local pool = {}
    for i = 1, VISIBLE do
      local b = MakeRow(holder, i, key)
      b:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
      b:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW_H)
      -- 保存脚本引用供 RefreshRow 恢复 (header 分支移除后)
      b.__onclick = b:GetScript("OnClick")
      b.__onenter = b:GetScript("OnEnter")
      b.__onleave = b:GetScript("OnLeave")
      pool[i] = b
    end
    return pool
  end
  frame.lp = mkList(8, "L")
  frame.rp = mkList(8 + COL_W + 24, "R")
  frame.Update = Update

  -- 底部: 状态行 + 提示
  frame.pageText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  frame.pageText:SetPoint("BOTTOM", 0, 30)
  frame.pageText:SetTextColor(0.7, 0.7, 0.7)
  frame.hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  frame.hint:SetPoint("BOTTOM", 0, 14)
  frame.hint:SetTextColor(0.6, 0.9, 0.6)

  frame:SetScript("OnShow", function()
    BuildRows()
    Update()
    if frame.defaultTab then frame.defaultTab:Click() end
  end)

  return frame, true
end

--================ 斜杠命令 ================
SLASH_FREELEARN1 = "/efl"
SLASH_FREELEARN2 = "/freelearn"
SLASH_FREELEARN3 = "/fl"
SlashCmdList["FREELEARN"] = function()
  local ok, err = pcall(function()
    local f, justBuilt = BuildFrame()
    if justBuilt or not f:IsShown() then
      f:Show()
      BuildRows()
      if f.defaultTab then f.defaultTab:Click() end
      Update()
    else
      f:Hide()
    end
  end)
  if not ok and DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|cffff4444FreeLearn错误: |r" .. tostring(err))
  end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(self, ev, name)
  if name ~= ADDON then return end
  self:UnregisterEvent("ADDON_LOADED")
  if not FreeLearnData or not FreeLearnSpecs then
    if DEFAULT_CHAT_FRAME then
      DEFAULT_CHAT_FRAME:AddMessage("|cffff4444FreeLearn: 数据文件未加载 (Data=" .. tostring(FreeLearnData) .. " Specs=" .. tostring(FreeLearnSpecs) .. ")")
    end
  end
end)
