-- FreeLearn — 自由职业学习面板
-- 命令: /freelearn 开关面板
-- 学习/遗忘 = GM 命令 /.learn <id> /.unlearn <id> (账号 SecurityLevel 3 已含权限 417/429)
-- 目录数据: FreeLearnData.lua (职业 -> 等级 -> {法术ID}, 1441 条, 来自训练师数据)
-- 设计: 新面板, 不替换原版专精天赋界面; 按职业分页 + 按原版等级需求排列;
--       职业资源不匹配(战士怒气/法师无怒气)是已知 TODO, 不在此面板处理。
local ADDON = ...
local L = {}
do
  local g = getmetatable and getmetatable("") and getmetatable("").__index
  if _G.GetLocale and GetLocale() == "zhCN" then
    L.title = "自由学习"
    L.learning = "正在学习"
    L.unlearning = "正在遗忘"
    L.otherClass = "其它职业"
    L.icon = "图标"
    L.name = "名称"
    L.level = "等级"
    L.state = "状态"
    L.action = "操作"
    L.known = "已学会"
    L.tipLearn = "点击学习此技能"
    L.tipUnlearn = "点击遗忘此技能"
    L.hint = "点击行学习 / 点击右侧按钮遗忘; 再次输入 /efl 关闭"
    L.empty = "此页没有技能"
    L.noGM = "警告: 你的账号没有 .learn 权限, 学习将失败"
  else
    L.title = "Free Learn"
    L.learning = "Learning"
    L.unlearning = "Unlearning"
    L.otherClass = "Other class"
    L.icon = "Icon"
    L.name = "Name"
    L.level = "Lv"
    L.state = "State"
    L.action = "Action"
    L.known = "Known"
    L.tipLearn = "Click to learn"
    L.tipUnlearn = "Click to unlearn"
    L.hint = "Click a row to learn / button to unlearn; /efl closes"
    L.empty = "No spells on this page"
    L.noGM = "Warning: your account lacks .learn, learning will fail"
  end
end

local ROW_H, HEAD_H, TAB_H = 26, 22, 26
local PAGE = 16
local frame

--================ 基础工具 ================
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
  local ok, has = pcall(C_Spell and C_Spell.IsSpellKnown or IsSpellKnown, id)
  return ok and has or false
end

-- 发 GM 命令: 服务器在聊天处理里拦截 "." 开头消息并执行 (发送者有 GM 权限即可), 不会广播给旁人
local function SendGM(msg)
  local ok, err = pcall(SendChatMessage, msg, "SAY")
  if not ok and DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|cffff4444FreeLearn: 命令发送失败 " .. tostring(err))
  end
end

local function DoLearn(id)
  SendGM(".learn " .. id)
end
local function DoUnlearn(id)
  SendGM(".unlearn " .. id)
end

--================ 状态 ================
local state = { cls = nil, page = 1, total = 1, rows = {} }

local function ClassTag(cls)
  return (FreeLearnClassTag and FreeLearnClassTag[cls]) or (L.otherClass)
end

local function RebuildRows()
  local rows = {}
  local all = FreeLearnData and FreeLearnData[state.cls]
  if all then
    local lvs = {}
    for lv in pairs(all) do lvs[#lvs + 1] = lv end
    table.sort(lvs)
    for _, lv in ipairs(lvs) do
      local sp = all[lv]
      for i = 1, #sp do rows[#rows + 1] = { id = sp[i], lv = lv, cls = state.cls } end
    end
  end
  -- 其它职业技能(跨职业学习是本面板的核心自由): 追加到末尾, 标记原职业
  -- 注: 先只做本职业页, 跨职业页 = 「其它职业」tab, 见 SetupTabs
  state.rows = rows
  state.total = math.max(1, math.ceil(#rows / PAGE))
  if state.page > state.total then state.page = 1 end
end

--================ 行渲染 ================
local function GetRow(i)
  local r = state.rows[i]
  if not r then return end
  local offset = (state.page - 1) * PAGE
  return state.rows[offset + i]
end

local function RefreshRow(btn)
  local i = btn.index
  local r = GetRow(i)
  if not r then btn:Hide() return end
  btn:Show()
  btn.spell = r
  local known = IsKnown(r.id)
  btn.icon:SetTexture(SpellIcon(r.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
  btn.name:SetText(SpellName(r.id) .. (r.cls ~= state.cls and ("  |cff888888[" .. ClassTag(r.cls) .. "]|r") or ""))
  btn.lv:SetText(tostring(r.lv))
  if known then
    btn.state:SetText("|cff00ff00" .. L.known .. "|r")
    btn.act:SetText("遗忘")
    btn.act.enabled = true
  else
    btn.state:SetText("")
    btn.act:SetText("学习")
    btn.act.enabled = true
  end
  btn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    pcall(GameTooltip.SetSpellByID, GameTooltip, r.id)
    if not known then
      GameTooltip:AddLine(L.tipLearn, 0.6, 1, 0.6)
    else
      GameTooltip:AddLine(L.tipUnlearn, 1, 0.6, 0.6)
    end
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function UpdateList()
  if not frame or not frame.rows then return end
  for i = 1, PAGE do RefreshRow(frame.rows[i]) end
  if frame.pageText then frame.pageText:SetText(state.page .. "/" .. state.total) end
  if frame.hint then frame.hint:SetText(L.hint) end
end

local function GoPage(delta)
  local p = state.page + delta
  if p < 1 then p = state.total end
  if p > state.total then p = 1 end
  state.page = p
  UpdateList()
end

--================ 框体 ================
local function CreateRow(parent, i)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(ROW_H)
  b.index = i
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(20, 20)
  b.icon:SetPoint("LEFT", 4, 0)
  b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  b.name:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
  b.name:SetWidth(230)
  b.name:SetWordWrap(false)
  b.lv = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  b.lv:SetPoint("LEFT", b, "LEFT", 330, 0)
  b.state = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  b.state:SetPoint("LEFT", b, "LEFT", 385, 0)
  b.act = CreateFrame("Button", nil, b, "UIPanelButtonTemplate")
  b.act:SetSize(52, 20)
  b.act:SetPoint("RIGHT", -4, 0)
  b.act:SetScript("OnClick", function()
    local r = b.spell
    if not r then return end
    if IsKnown(r.id) then DoUnlearn(r.id) else DoLearn(r.id) end
    C_Timer.After(0.5, UpdateList)
  end)
  b:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight", "ADD")
  b:SetScript("OnClick", function()
    local r = b.spell
    if not r then return end
    if IsKnown(r.id) then DoUnlearn(r.id) else DoLearn(r.id) end
    C_Timer.After(0.5, UpdateList)
  end)
  -- 列分隔线
  b:EnableMouse(true)
  return b
end

local function SetupTabs(f)
  local tabs = {}
  local order = FreeLearnClassOrder or {}
  local n = #order + 1 -- +1 = 其它职业
  for i = 1, n do
    local t = CreateFrame("Button", nil, f)
    t:SetSize(54, TAB_H)
    t:SetPoint("TOPLEFT", f, "TOPLEFT", 10 + (i - 1) * 54, -HEAD_H - 4)
    t:SetNormalTexture("")
    t:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight", "ADD")
    t.fs = t:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t.fs:SetPoint("CENTER")
    if i <= #order then
      local tag = FreeLearnClassTag and FreeLearnClassTag[order[i]]
      local loc = LOCALIZED_CLASS_NAMES_MALE and tag and LOCALIZED_CLASS_NAMES_MALE[tag]
      t.fs:SetText(loc or tag or ("C" .. tostring(order[i])))
    else
      t.fs:SetText(L.otherClass)
    end
    t:SetScript("OnClick", function()
      if i <= #order then
        state.cls = order[i]
      else
        state.cls = "OTHER"
      end
      state.page = 1
      -- 其它职业 = 所有非本职业法术合并 (跨职业是自由学的核心)
      if state.cls == "OTHER" then
        local rows = {}
        local mine = state.mineCls
        for cls, byLv in pairs(FreeLearnData) do
          if cls ~= mine then
            for lv, sp in pairs(byLv) do
              for j = 1, #sp do rows[#rows + 1] = { id = sp[j], lv = lv, cls = cls } end
            end
          end
        end
        table.sort(rows, function(a, b) return a.lv < b.lv end)
        state.rows = rows
        state.total = math.max(1, math.ceil(#rows / PAGE))
      else
        RebuildRows()
      end
      UpdateList()
      for _, x in ipairs(tabs) do
        local on = x == t
        x.fs:SetTextColor(on and 1 or 0.7, on and 0.85 or 0.7, on and 0.2 or 0.7)
      end
    end)
    tabs[i] = t
  end
  f.tabs = tabs
  -- 默认选中: 玩家自己职业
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
  frame.defaultTab = tabs[def]
end

-- 显式初始化 (幂等): 不依赖 OnShow 时序 —— CreateFrame 默认可见, Show() 可能不触发 OnShow
local function InitPanel()
  if not frame or not frame.rows then return end
  RebuildRows()
  UpdateList()
  if frame.defaultTab then frame.defaultTab:Click() end
  if #state.rows == 0 and DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|cffff4444FreeLearn: 数据为空 (FreeLearnData=" .. tostring(FreeLearnData) .. ", cls=" .. tostring(state.cls) .. ")|r")
  end
end

local function BuildFrame()
  if frame then return frame, false end
  frame = CreateFrame("Frame", "FreeLearnFrame", UIParent)
  frame:Hide() -- 创建即隐藏, 否则 Show() 不触发 OnShow
  frame:SetSize(560, 560)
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
  title:SetPoint("TOP", 0, -14)
  title:SetText(L.title)

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -4, -4)

  SetupTabs(frame)

  -- 表头
  local head = CreateFrame("Frame", nil, frame, "BackdropTemplate") -- 必须带模板, 否则 SetBackdrop 为 nil
  head:SetPoint("TOPLEFT", 10, -HEAD_H - 4 - TAB_H - 4)
  head:SetPoint("TOPRIGHT", -10, -HEAD_H - 4 - TAB_H - 4)
  head:SetHeight(HEAD_H)
  head:SetBackdrop({ bgFile = "Interface\\Buttons\\UI-Listbox-Background" })
  local h1 = head:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); h1:SetPoint("LEFT", 4, 0); h1:SetText(L.icon)
  local h2 = head:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); h2:SetPoint("LEFT", 30, 0); h2:SetText(L.name)
  local h3 = head:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); h3:SetPoint("LEFT", 330, 0); h3:SetText(L.level)
  local h4 = head:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); h4:SetPoint("LEFT", 385, 0); h4:SetText(L.state)
  local h5 = head:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); h5:SetPoint("RIGHT", -34, 0); h5:SetText(L.action)

  -- 列表行
  local list = CreateFrame("Frame", nil, frame)
  list:SetPoint("TOPLEFT", 10, -HEAD_H - 4 - TAB_H - 4 - HEAD_H - 2)
  list:SetSize(540, PAGE * ROW_H)
  frame.rows = {}
  for i = 1, PAGE do
    local b = CreateRow(list, i)
    b:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    b:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW_H)
    frame.rows[i] = b
  end

  -- 翻页
  local prev = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  prev:SetSize(80, 22); prev:SetText("上一页")
  prev:SetPoint("BOTTOMLEFT", 14, 12)
  prev:SetScript("OnClick", function() GoPage(-1) end)
  local nextb = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  nextb:SetSize(80, 22); nextb:SetText("下一页")
  nextb:SetPoint("BOTTOMRIGHT", -14, 12)
  nextb:SetScript("OnClick", function() GoPage(1) end)
  frame.pageText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  frame.pageText:SetPoint("BOTTOM", 0, 16)
  frame.hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  frame.hint:SetPoint("BOTTOM", 0, 34)
  frame.hint:SetTextColor(0.7, 0.7, 0.7)

  frame:SetScript("OnShow", InitPanel)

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
      InitPanel() -- 显式再跑一次, 双保险
    else
      f:Hide()
    end
  end)
  if not ok and DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|cffff4444FreeLearn错误: |r" .. tostring(err))
  end
end

-- 数据就绪后预热一次 (检测权限提示)
local function OnReady()
  if not FreeLearnData or not FreeLearnClassOrder then
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffff4444FreeLearn: 数据文件未加载") end
  end
end
local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(self, ev, name)
  if name ~= ADDON then return end
  self:UnregisterEvent("ADDON_LOADED")
  OnReady()
end)
