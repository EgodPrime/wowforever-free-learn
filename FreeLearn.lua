-- FreeLearn v3 — 自由职业学习面板 (egod's Free Learn)
-- 命令: /efl (/freelearn /fl) 开关
-- 顶部页签: 9职业 + 种族技能
--   职业页: 左=该职业技能(训练师+初始, 种族技已剔除) | 右=专精分节页签(3个)切换天赋授予法术
--   种族技能页: 左=按种族分节的种族/通用技能(攻击/投掷/影遁…), 右栏隐藏
-- 交互: 左键=学习(.learn), 右键=遗忘(.unlearn), 未学会图标灰色, 0.5s 后刷新
-- 数据: FreeLearnData.lua (全部经控制台 .lookup 验证服务器存在)
local ADDON = ...

local L = {}
if _G.GetLocale and GetLocale() == "zhCN" then
  L = {
    title = "自由学习", left = "技能", right = "专精", known = "已学会",
    hint = "左键学习 · 右键遗忘 · 滚轮翻看 · /efl 关闭",
    racial = "种族技能", empty = "此页没有技能",
    allSpecs = "专精",
  }
else
  L = {
    title = "Free Learn", left = "Spells", right = "Specs", known = "Known",
    hint = "Left-click learn · Right-click unlearn · Scroll · /efl closes",
    racial = "Racial", empty = "No spells",
    allSpecs = "Spec",
  }
end

local ROW_H, TAB_H, HEAD_H = 26, 26, 24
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
-- 已学会判定: 本客户端只有 C_SpellBook.IsSpellKnown 是真 API
-- (exe 文档: Usage: local isKnown = C_SpellBook.IsSpellKnown(spellID); IsPlayerSpell 不存在)
local KNOWN_API = nil
local function FindKnownAPI()
  if KNOWN_API ~= nil then return KNOWN_API end
  for _, cand in ipairs({
    { "C_SpellBook", "IsSpellKnown" },
    { nil, "IsSpellKnown" },
    { "C_Spell", "IsSpellKnown" },
    { nil, "IsPlayerSpell" },
    { nil, "IsSpellKnownOrOverridesKnown" },
  }) do
    local parent, key = cand[1], cand[2]
    local fn = (parent and _G[parent] and _G[parent][key]) or (not parent and _G[key] and _G[key])
    if type(fn) == "function" then KNOWN_API = { parent, key, fn }; return KNOWN_API end
  end
  KNOWN_API = false
  return KNOWN_API
end
local function IsKnown(id)
  local api = FindKnownAPI()
  if not api then return false end
  local ok, has = pcall(api[3], id)
  if ok and type(has) == "boolean" then return has end
  return false
end
local function CanCheckKnown()
  return FindKnownAPI() ~= false
end

--================ 状态 ================
-- mode: "class" | "racial"
-- 状态
-- mode: "class" | "racial"
local state = { cls = nil, mode = "class", spec = 1, lrows = {}, rrows = {}, loff = 0, roff = 0 }

-- ================= 专精 = 全部 .learn 学被动 =================
-- v0.4.2: 天赋点机制下线。原因: 服务器 character_trait_config 每角色只有
-- 本职业 1 个 config (绑 chrSpecializationId, 登录校验不符即 reset), 客户端
-- 拿不到异职业树 -> PurchaseRank 对异职业报 "无法加点 false";
-- 且单点退点曾把整树清空 (TryRefundToNode 事故)。统一改为 .learn 学被动:
-- 左键学习 / 右键遗忘, 等级列 (10,15,...,45) 仅模拟加点过程 (等级闸)

local function Chat(msg, color)
  if DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage((color or "") .. msg .. "|r")
  end
end

-- 等级门槛: 服务器 .learn 是 GM 命令不检查等级, 拦截必须在客户端做
local function PlayerLevel()
  if not UnitLevel then return nil end
  local lv = UnitLevel("player")
  if not lv or lv < 1 then return nil end -- -1/0 = 未知, 不拦
  return lv
end
local function LevelBlocked(need)
  need = tonumber(need)
  if not need then return false end -- 跨页种族技 lv="-", 无等级需求
  local pl = PlayerLevel()
  return pl ~= nil and pl < need
end

local function SendGM(msg)
  local ok, err = pcall(SendChatMessage, msg, "SAY")
  if not ok and DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("|cffff4444FreeLearn: 命令发送失败 " .. tostring(err))
  end
  return ok
end

-- 学习/遗忘后持续刷新: .learn 回包与客户端 spellbook 同步有延迟,
-- 单次 0.5s 定时不够 -> 连刷 2s / 最多 8 次, 变化即亮/灭
local refreshTick = 0
local function ScheduleRefresh()
  refreshTick = refreshTick + 1
  local tick = refreshTick
  local left = 8
  local function step()
    if tick ~= refreshTick or not frame then return end -- 被新请求接管或面板已销毁
    if frame.Update then frame.Update() end
    left = left - 1
    if left > 0 then C_Timer.After(0.3, step) end
  end
  C_Timer.After(0.3, step)
end

-- (无重置专精: 天赋点已下线, .learn 学的被动用右键 .unlearn 即可)

-- 链状态: 返回 已学数, 最后已学法术, 总级数, 下一个未学法术, 其等级
local function ChainState(ch)
  local n = #ch / 2
  local k, last, nxt, nxtLv = 0, nil, nil, nil
  for i = 1, n do
    local sp, lv = ch[i * 2 - 1], ch[i * 2]
    if IsKnown(sp) then
      k = k + 1
      last = sp
    elseif not nxt then
      nxt, nxtLv = sp, lv
    end
  end
  return k, last, n, nxt, nxtLv
end

local function BuildLeftRows()
  local lrows = {}
  if state.mode == "racial" then
    -- 去重拉通, 无分节 (自由学习精神, 避免种族重复)
    local sp = {}
    for i, id in ipairs(FreeLearnRacial or {}) do sp[i] = id end
    table.sort(sp)
    for _, id in ipairs(sp) do lrows[#lrows + 1] = { spell = id, lv = "-" } end
  else
    local d = FreeLearnData and FreeLearnData[state.cls]
    local chains = FreeLearnChains and FreeLearnChains[state.cls]
    local inChain = {}
    local rows = {}
    if chains then
      for _, ch in ipairs(chains) do
        rows[#rows + 1] = { lv = ch[2], spell = ch[1], chain = ch }
        for i = 1, #ch, 2 do inChain[ch[i]] = true end
      end
    end
    if d then
      local lvs = {}
      for lv in pairs(d) do lvs[#lvs + 1] = lv end
      table.sort(lvs)
      for _, lv in ipairs(lvs) do
        for i = 1, #d[lv] do
          if not inChain[d[lv][i]] then
            rows[#rows + 1] = { lv = lv, spell = d[lv][i] }
          end
        end
      end
    end
    -- 链行(取首rank的lv)与普通行合并按等级排序
    table.sort(rows, function(a, b)
      if a.lv ~= b.lv then return a.lv < b.lv end
      return a.spell < b.spell
    end)
    for i = 1, #rows do lrows[#lrows + 1] = rows[i] end
  end
  state.lrows = lrows
  state.loff = 0
end

local function BuildRightRows()
  local rrows = {}
  if state.mode == "racial" then
    state.rrows = rrows
    state.roff = 0
    return
  end
  local si = state.spec
  local spec = FreeLearnSpecs and FreeLearnSpecs[state.cls]
  if spec then
    local sec = {}
    for _, n in ipairs(spec.nodes) do
      if n[2] == si then sec[#sec + 1] = n end
    end
    table.sort(sec, function(a, b) return a[3] < b[3] or (a[3] == b[3] and a[1] < b[1]) end)
    for _, n in ipairs(sec) do
      -- 专精点位 = 单级模拟加点: {spell,specIdx,lv}; a/b = 已学/总(1/1), 等级解锁 10+5*(row-1)
      rrows[#rrows + 1] = { spell = n[1], lv = n[3], specNode = true }
    end
  end
  state.rrows = rrows
  state.roff = 0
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
    local offKey = (col == "L") and "loff" or "roff"
    local rows = (col == "L") and state.lrows or state.rrows
    local maxOff = math.max(0, #rows - VISIBLE)
    state[offKey] = math.min(maxOff, math.max(0, state[offKey] - delta))
    frame.Update()
  end)
  b:SetScript("OnEnter", function(self)
    local r = self.row
    if not r or not r.spell then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if r.specNode then
      pcall(GameTooltip.SetSpellByID, GameTooltip, r.spell)
      GameTooltip:AddLine("专精点位 · 左键学习 · 右键遗忘" ..
        (LevelBlocked(r.lv) and (" · 需要等级 " .. tostring(r.lv) .. " (当前 " .. tostring(PlayerLevel() or "?") .. ")") or ""),
        0.85, 0.85, 0.85)
      GameTooltip:AddLine("|cffaaaaaa(1/1 已学 · 0/1 可学 · 0/0 等级不够, 模拟加点不耗天赋点)|r", 0.7, 0.7, 0.7)
    elseif r.chain then
      local k, last, n, nxt, nxtLv = ChainState(r.chain)
      pcall(GameTooltip.SetSpellByID, GameTooltip, last or r.spell)
      if k < n then
        GameTooltip:AddLine("rank " .. k .. " / " .. n .. " · 下一级需要等级 " .. tostring(nxtLv) .. " (当前 " .. tostring(PlayerLevel() or "?") .. ")",
          LevelBlocked(nxtLv) and 1 or 0.7, LevelBlocked(nxtLv) and 0.3 or 0.8, LevelBlocked(nxtLv) and 0.3 or 0.7)
      else
        GameTooltip:AddLine("rank " .. k .. " / " .. n .. " · 已满级", 0.3, 1, 0.3)
      end
    else
      pcall(GameTooltip.SetSpellByID, GameTooltip, r.spell)
      if LevelBlocked(r.lv) then
        GameTooltip:AddLine("需要等级 " .. tostring(r.lv) .. " (当前 " .. tostring(PlayerLevel()) .. ")", 1, 0.3, 0.3)
      end
    end
    GameTooltip:AddLine(L.hint, 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- 统一点击: 左键=学习(+1 rank), 右键=遗忘(-1 rank) (OnClick 只挂一处, 避免右键双发)
  b:SetScript("OnClick", function(self, mouseBtn)
    local r = self.row
    if not r or not r.spell then return end
    if r.chain then
      local k, last, n, nxt, nxtLv = ChainState(r.chain)
      if mouseBtn == "RightButton" then
        if last then SendGM(".unlearn " .. last) end -- 遗忘最高已学 rank (永远允许)
      elseif not nxt then
        if DEFAULT_CHAT_FRAME then
          DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00自由学习: " .. SpellName(last or r.spell) .. " 已满级 (" .. n .. "/" .. n .. ")|r")
        end
      elseif LevelBlocked(nxtLv) then
        if DEFAULT_CHAT_FRAME then
          DEFAULT_CHAT_FRAME:AddMessage("|cffff4444自由学习: 需要等级 " .. tostring(nxtLv) .. " 才能学习 " .. SpellName(nxt) .. " (当前 " .. tostring(PlayerLevel()) .. ")|r")
        end
      else
        SendGM(".learn " .. nxt)
      end
    elseif mouseBtn == "RightButton" then
      SendGM(".unlearn " .. r.spell) -- 遗忘永远允许 (已学会的就不受等级限制)
    elseif LevelBlocked(r.lv) then
      if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cffff4444自由学习: 需要等级 " .. tostring(r.lv) .. " 才能学习 " .. SpellName(r.spell) .. " (当前 " .. tostring(PlayerLevel()) .. ")|r")
      end
    else
      SendGM(".learn " .. r.spell)
    end
    ScheduleRefresh()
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
    local disp, known = r.spell, false
    local lvText, lvColor = tostring(r.lv), nil
    if r.specNode then
      -- 单级模拟加点: a/b = 已学(0|1) / 总(1) — rank2+ Spell ID 服务器不存在,
      -- 多级仅存于原生 trait 系统; 本职业/跨职业统一 .learn
      known = IsKnown(r.spell)
      local open = LevelBlocked(r.lv) and 0 or 1
      lvText = (known and 1 or 0) .. "/" .. open
      if known then lvColor = "|cff00ff00"            -- 1/1 已学: 绿
      elseif open == 0 then lvColor = "|cffff4444"    -- 0/0 等级不够: 红
      else lvColor = "|cffffff00" end                 -- 0/1 可学: 黄
    elseif r.chain then
      local k, last, n, nxt, nxtLv = ChainState(r.chain)
      known = (k > 0)
      disp = last or r.spell
      if k > 0 then
        lvText, lvColor = k .. "/" .. n, "|cff00ff00"   -- 已学会: 显示 rank 进度(绿)
      elseif LevelBlocked(r.lv) then
        lvColor = "|cffff4444"                              -- 未学+超等级: 需求等级红
      end
    else
      known = IsKnown(r.spell)
      if known and lvText ~= "-" then lvColor = "|cff00ff00"
      elseif LevelBlocked(r.lv) then lvColor = "|cffff4444" end
    end
    w.icon:Show()
    w.icon:SetTexture(SpellIcon(disp) or "Interface\\Icons\\INV_Misc_QuestionMark")
    w.icon:SetDesaturated(not known) -- 未学会 = 灰色, 已学会 = 彩色
    w.name:Show()
    w.name:SetText(SpellName(disp))
    w.name:SetTextColor(known and 1 or 0.62, known and 1 or 0.62, known and 1 or 0.62)
    w.lv:Show()
    w.lv:SetText(lvColor and (lvColor .. lvText .. "|r") or lvText)
    w:SetScript("OnClick", w.__onclick)
    w:SetScript("OnEnter", w.__onenter)
    w:SetScript("OnLeave", w.__onleave)
  end
end

--================ 渲染 ================
local function Update()
  if not frame then return end
  -- 栏显隐: 种族技能页只有左栏(全宽)
  local racial = (state.mode == "racial")
  if racial then
    frame.lhead:SetWidth(716)
    frame.lholder:SetWidth(716)
    frame.rhead:Hide()
    frame.rholder:Hide()
  else
    frame.lhead:SetWidth(COL_W)
    frame.lholder:SetWidth(COL_W)
    frame.rhead:Show()
    frame.rholder:Show()
  end
  for i = 1, VISIBLE do
    RefreshRow(frame.lp[i], state.lrows[state.loff + i])
    RefreshRow(frame.rp[i], state.rrows[state.roff + i])
  end
  local lt = #state.lrows
  local ltext = lt > 0 and ((state.loff + 1) .. "-" .. math.min(lt, state.loff + VISIBLE) .. " / " .. lt) or "0"
  local rtext = ""
  if not racial then
    local rt = #state.rrows
    rtext = "     " .. (rt > 0 and ((state.roff + 1) .. "-" .. math.min(rt, state.roff + VISIBLE) .. " / " .. rt) or "0")
  end
  frame.pageText:SetText(ltext .. rtext)
  frame.hint:SetText(L.hint)
end

frame_update_ref = Update

--================ 顶部页签 + 专精分节页签 ================
local tabs, specTabs = {}, {}

local function SelectSpec(si)
  state.spec = si
  BuildRightRows()
  for i, t in ipairs(specTabs) do
    local on = (i == si)
    t.fs:SetTextColor(on and 1 or 0.6, on and 0.85 or 0.6, on and 0.2 or 0.6)
  end
  Update()
end

local function RefreshSpecTabs()
  local spec = (state.mode ~= "racial") and (FreeLearnSpecs and FreeLearnSpecs[state.cls])
  for i, t in ipairs(specTabs) do
    if spec then
      t:Show()
      t.fs:SetText(spec.names[i] or ("?" .. i))
    else
      t:Hide()
    end
  end
end

local function SetupTabs(f)
  local order = FreeLearnClassOrder or {}
  local items = {}
  for _, c in ipairs(order) do items[#items + 1] = { kind = "class", cls = c } end
  items[#items + 1] = { kind = "racial" }
  local n = #items
  for i, it in ipairs(items) do
    local t = CreateFrame("Button", nil, f)
    t:SetSize(64, TAB_H)
    t:SetPoint("TOPLEFT", f, "TOPLEFT", 6 + (i - 1) * 65, -(30))
    t:SetNormalTexture("")
    t:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight", "ADD")
    t.fs = t:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t.fs:SetPoint("CENTER")
    if it.kind == "class" then
      local tag = FreeLearnClassTag and FreeLearnClassTag[it.cls]
      local loc = LOCALIZED_CLASS_NAMES_MALE and tag and LOCALIZED_CLASS_NAMES_MALE[tag]
      t.fs:SetText(loc or tag or ("C" .. it.cls))
    else
      t.fs:SetText(L.racial)
    end
    t:SetScript("OnClick", function()
      state.mode = it.kind
      if it.kind == "class" then state.cls = it.cls end
      state.spec = 1
      BuildLeftRows()
      BuildRightRows()
      RefreshSpecTabs()
      SelectSpec(1)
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
  state.cls = myClass or order[1]
  for i, it in ipairs(items) do
    if it.kind == "class" and it.cls == state.cls then f.defaultTab = tabs[i] end
  end
end

--================ 框体 ================
local function BuildFrame()
  if frame then return frame, false end
  frame = CreateFrame("Frame", "FreeLearnFrame", UIParent)
  frame:Hide()
  frame:SetSize(732, 560)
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
  title:SetPoint("TOP", 0, -8)
  title:SetText(L.title)

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -4, -4)

  SetupTabs(frame)

  -- 双栏表头 (y: 标题-8..-24, 页签-30..-56)
  local yTop = -(56 + 6)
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
  frame.lhead = mkHead(8, L.left)
  frame.rhead = mkHead(8 + COL_W + 24, L.right)

  -- 专精分节页签 (放右栏表头内, 右对齐)
  for i = 1, 3 do
    local t = CreateFrame("Button", nil, frame.rhead)
    t:SetSize(58, HEAD_H)
    t:SetPoint("RIGHT", frame.rhead, "RIGHT", -(3 - i) * 59 - 2, 0)
    t:SetNormalTexture("")
    t:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight", "ADD")
    t.fs = t:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    t.fs:SetPoint("CENTER")
    t:SetScript("OnClick", function() SelectSpec(i) end)
    specTabs[i] = t
  end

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
      b.__onclick = b:GetScript("OnClick")
      b.__onenter = b:GetScript("OnEnter")
      b.__onleave = b:GetScript("OnLeave")
      pool[i] = b
    end
    return holder, pool
  end
  frame.lholder, frame.lp = mkList(8, "L")
  frame.rholder, frame.rp = mkList(8 + COL_W + 24, "R")
  frame.Update = Update

  -- 底部
  frame.pageText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  frame.pageText:SetPoint("BOTTOM", 0, 30)
  frame.pageText:SetTextColor(0.7, 0.7, 0.7)
  frame.hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  frame.hint:SetPoint("BOTTOM", 0, 14)
  frame.hint:SetTextColor(0.6, 0.9, 0.6)

  frame:SetScript("OnShow", function()
    BuildLeftRows()
    BuildRightRows()
    RefreshSpecTabs()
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
boot:RegisterEvent("PLAYER_LEVEL_UP") -- 升级后重刷红/绿等级标示
boot:RegisterEvent("SPELLS_CHANGED")   -- 学习/遗忘后客户端技能书同步 → 重刷灰/彩与 rank 进度
boot:SetScript("OnEvent", function(self, ev, name)
  if ev == "PLAYER_LEVEL_UP" or ev == "SPELLS_CHANGED" then
    if frame and frame:IsShown() and frame.Update then frame.Update() end
    return
  end
  if name ~= ADDON then return end
  self:UnregisterEvent("ADDON_LOADED")
  if not FreeLearnData or not FreeLearnRacial or not FreeLearnSpecs then
    if DEFAULT_CHAT_FRAME then
      DEFAULT_CHAT_FRAME:AddMessage("|cffff4444FreeLearn: 数据未加载 (Data=" .. tostring(FreeLearnData) ..
        " Racial=" .. tostring(FreeLearnRacial) .. " Specs=" .. tostring(FreeLearnSpecs) .. ")")
    end
  end
end)
