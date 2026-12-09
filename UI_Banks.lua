-- BananaBank UI Teil 6: Banken-Reiter, Rollen-Editor, Bankwahl im Bestand

local BB = BananaBank
local UI = BB.UI
local C = UI.C
local T = function(k) return BB.T(k) end
local getn = table.getn
local floor = math.floor
local WHITE, FONT, FONT_TITLE = UI.WHITE, UI.FONT, UI.FONT_TITLE

UI.bankUIModule = true
UI.bk = {}

local ROW_H = 38
local VISIBLE = 8
local MENU_ROW = 38
local MENU_MAX = 9

local ON = { 0.35, 0.88, 0.42 }
local OFF = { 0.50, 0.50, 0.56 }

local function dotColor(name)
  if BB:IsOnline(name) then return ON end
  return OFF
end

-- ------------------------------------------------------------
-- Bankwahl im Bestand
-- ------------------------------------------------------------
function UI:RefreshBankButton()
  local S = self.stock
  if not S or not S.bankBtn then return end
  -- Die Bankauswahl als Menue entfaellt: einen einzelnen Bank-Char zeigt Banken > "Inhalt zeigen".
  -- Dann steht in der Werkzeugleiste ein Knopf "Bank: X x", der zurueck auf alle Banken schaltet.
  S.bankBtn:Hide()
  S.role:SetText("")
  self:CloseBankMenu()
  if not BB:IsBank() then
    S.bank = nil
    S.onlyTrash = false
    if S.trashChk then S.trashChk:Hide() end
    if S.bankChip then S.bankChip:Hide() end
    return
  end
  if S.trashChk then S.trashChk:Show() end
  if S.bankChip then
    if S.bank then
      S.bankChip.fs:SetText(string.format(T("SB_CHIP"), S.bank))
      S.bankChip:SetActive(true)
      S.bankChip:Show()
    else
      S.bankChip:Hide()
    end
  end
end

function UI:BuildBankMenu()
  if self.bmenu then return end
  local catch = CreateFrame("Button", nil, UIParent)
  catch:SetAllPoints(UIParent)
  catch:SetFrameStrata("DIALOG")
  catch:Hide()
  catch:SetScript("OnClick", function() UI:CloseBankMenu() end)
  -- voll deckend: eigener Hintergrund aus einfarbiger Flaeche statt des halbtransparenten Tooltip-Hintergrunds
  local m = CreateFrame("Frame", nil, UIParent)
  m:SetWidth(330)
  m:SetHeight(100)
  m:SetBackdrop({
    bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  m:SetBackdropColor(0.015, 0.025, 0.06, 1)
  m:SetBackdropBorderColor(C.gold[1], C.gold[2], C.gold[3], 1)
  m:SetFrameStrata("FULLSCREEN_DIALOG")
  m:EnableMouse(true)
  m:Hide()
  m.catch = catch
  m.rows = {}
  for i = 1, MENU_MAX do
    local row = CreateFrame("Button", nil, m)
    row:SetHeight(MENU_ROW - 2)
    row:SetPoint("TOPLEFT", m, "TOPLEFT", 6, -6 - (i - 1) * MENU_ROW)
    row:SetPoint("TOPRIGHT", m, "TOPRIGHT", -6, -6 - (i - 1) * MENU_ROW)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetTexture(WHITE)
    row.bg:SetAllPoints(row)
    row.bg:SetGradientAlpha("HORIZONTAL", 1, 0.82, 0.26, 0.38, 1, 0.82, 0.26, 0.05)
    row.sep = row:CreateTexture(nil, "BORDER")
    row.sep:SetTexture(WHITE)
    row.sep:SetHeight(1)
    row.sep:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 4, -1)
    row.sep:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, -1)
    row.sep:SetVertexColor(C.brass[1], C.brass[2], C.brass[3], 0.35)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture(WHITE)
    hl:SetAllPoints(row)
    hl:SetVertexColor(1, 0.82, 0.3, 0.10)
    row.dot = row:CreateTexture(nil, "ARTWORK")
    row.dot:SetTexture(WHITE)
    row.dot:SetWidth(8)
    row.dot:SetHeight(8)
    row.dot:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -8)
    row.stripe = row:CreateTexture(nil, "BACKGROUND")
    row.stripe:SetTexture(WHITE)
    row.stripe:SetAllPoints(row)
    row.stripe:SetVertexColor(1, 1, 1, mod(i, 2) == 0 and 0.07 or 0.0)
    row.name = self:Font(row, 12, { 1, 1, 1 })
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 20, -5)
    row.name:SetWidth(170)
    row.name:SetHeight(14)
    row.cnt = self:Font(row, 10, { 0.80, 0.82, 0.90 })
    row.cnt:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -7)
    row.cnt:SetJustifyH("RIGHT")
    row.role = self:Font(row, 10, { 0.98, 0.80, 0.38 })
    row.role:SetPoint("TOPLEFT", row, "TOPLEFT", 20, -20)
    row.role:SetWidth(290)
    row.role:SetHeight(12)
    row.index = i
    row:SetScript("OnClick", function()
      local m2 = UI.bmenu
      local e = m2.entries and m2.entries[this.index]
      if not e then return end
      PlaySound("igMainMenuOptionCheckBoxOn")
      UI.stock.bank = e.bank
      UI.stock.page = 1
      UI:CloseBankMenu()
      UI:RefreshStock()
    end)
    table.insert(m.rows, row)
  end
  self.bmenu = m
end

function UI:CloseBankMenu()
  if not self.bmenu then return end
  self.bmenu:Hide()
  self.bmenu.catch:Hide()
end

function UI:ToggleBankMenu()
  if not BB:IsBank() then return end
  self:BuildBankMenu()
  local m = self.bmenu
  if m:IsVisible() then
    self:CloseBankMenu()
    return
  end
  BB:RequestRoster()
  local S = self.stock
  local names = BB:BankList()
  local entries = { { bank = nil } }
  for i = 1, getn(names) do
    if getn(entries) < MENU_MAX then table.insert(entries, { bank = names[i] }) end
  end
  m.entries = entries
  local total = 0
  for i = 2, getn(entries) do
    local st = BB:BankStats(entries[i].bank)
    if st then total = total + st.items end
  end
  for i = 1, MENU_MAX do
    local row = m.rows[i]
    local e = entries[i]
    if e then
      local sel = (e.bank == S.bank)
      if sel then row.bg:Show() else row.bg:Hide() end
      if e.bank then
        local c = dotColor(e.bank)
        row.dot:SetVertexColor(c[1], c[2], c[3], 1)
        row.name:SetText(e.bank)
        if sel then row.name:SetTextColor(C.gold[1], C.gold[2], C.gold[3]) else row.name:SetTextColor(1, 1, 1) end
        local st = BB:BankStats(e.bank)
        row.cnt:SetText(st and string.format(T("SB_ITEMS"), st.items) or T("SB_NOSCAN"))
        local info = BB:GetBankInfo(e.bank)
        row.role:SetText((info and info.role) or "")
      else
        row.dot:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 1)
        row.name:SetText(T("SB_ALL"))
        if sel then row.name:SetTextColor(C.gold[1], C.gold[2], C.gold[3]) else row.name:SetTextColor(1, 1, 1) end
        row.cnt:SetText(string.format(T("SB_ALL_INFO"), total, getn(entries) - 1))
        row.role:SetText("")
      end
      row:Show()
    else
      row:Hide()
    end
  end
  m:SetHeight(12 + getn(entries) * MENU_ROW)
  m:ClearAllPoints()
  m:SetPoint("TOPLEFT", S.bankBtn, "BOTTOMLEFT", 0, -2)
  m.catch:Show()
  m:Show()
end

-- ------------------------------------------------------------
-- Banken-Reiter
-- ------------------------------------------------------------
function UI:BuildBanks(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetAllPoints(parent)
  p:Hide()
  self.pages.banks = p
  local K = self.bk

  -- Kopfzeile: Summe ueber alle Banken auf einen Blick
  local sum = self:Panel(p, 0, 58)
  sum:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
  sum:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
  K.tiles = {}
  local tdefs = { { "BK_T_BANKS", 18 }, { "BK_T_ITEMS", 230 }, { "BK_T_GOLD", 440 } }
  for i = 1, getn(tdefs) do
    local lbl = self:Font(sum, 11, C.goldDim)
    lbl:SetPoint("TOPLEFT", sum, "TOPLEFT", tdefs[i][2], -8)
    self:Loc(lbl, tdefs[i][1])
    local val = self:Font(sum, 24, C.gold, FONT_TITLE)
    val:SetPoint("TOPLEFT", sum, "TOPLEFT", tdefs[i][2], -22)
    val:SetWidth(230)
    val:SetHeight(28)
    K.tiles[i] = val
  end
  K.editBtn = self:Button(sum, 180, 26, "BK_EDIT", function() UI:OpenBankEditor() end, "primary")
  K.editBtn:SetPoint("RIGHT", sum, "RIGHT", -12, 0)

  -- Tabelle: Spaltenkoepfe, eine Zeile je Bank (Name mit Beschreibung darunter), Zebra-Zeilen
  local tbl = self:Panel(p)
  tbl:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -64)
  tbl:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  K.lp = tbl
  local lp = tbl
  local heads = { { "BK_COL_BANK", 24, 184, "LEFT" }, { "BK_COL_ROLE", 212, 98, "LEFT" }, { "BK_COL_ITEMS", 314, 76, "RIGHT" },
    { "BK_COL_GOLD", 394, 86, "RIGHT" }, { "BK_COL_SCAN", 484, 104, "RIGHT" } }
  for i = 1, getn(heads) do
    local h = self:Font(tbl, 10, C.goldDim)
    h:SetPoint("TOPLEFT", tbl, "TOPLEFT", 8 + heads[i][2], -8)
    h:SetWidth(heads[i][3])
    h:SetJustifyH(heads[i][4])
    self:Loc(h, heads[i][1])
  end
  self:HLine(tbl, -24, 8, -8, C.brass, 0.8)
  local sf = CreateFrame("ScrollFrame", "BananaBankBanksScroll", tbl, "FauxScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", tbl, "TOPLEFT", 4, -28)
  sf:SetPoint("BOTTOMRIGHT", tbl, "BOTTOMRIGHT", -30, 4)
  sf:SetScript("OnVerticalScroll", function() FauxScrollFrame_OnVerticalScroll(ROW_H, function() UI:RefreshBanks() end) end)
  sf.offset = 0
  K.sf = sf
  local function wheel()
    local sb = getglobal("BananaBankBanksScrollScrollBar")
    if sb then sb:SetValue(sb:GetValue() - arg1 * ROW_H) end
  end
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", wheel)

  K.rows = {}
  for i = 1, VISIBLE do
    local card = CreateFrame("Frame", nil, tbl)
    card:SetHeight(ROW_H - 2)
    card:SetPoint("TOPLEFT", tbl, "TOPLEFT", 6, -30 - (i - 1) * ROW_H)
    card:SetPoint("TOPRIGHT", tbl, "TOPRIGHT", -30, -30 - (i - 1) * ROW_H)
    card:EnableMouse(true)
    card:EnableMouseWheel(true)
    card:SetScript("OnMouseWheel", wheel)
    card:SetScript("OnEnter", function() UI:BankCardTooltip(this) end)
    card:SetScript("OnLeave", function() GameTooltip:Hide() end)
    card.zebra = card:CreateTexture(nil, "BACKGROUND")
    card.zebra:SetTexture(WHITE)
    card.zebra:SetAllPoints(card)
    card.zebra:SetVertexColor(1, 1, 1, mod(i, 2) == 0 and 0.045 or 0)
    card.dot = card:CreateTexture(nil, "ARTWORK")
    card.dot:SetTexture(WHITE)
    card.dot:SetWidth(9)
    card.dot:SetHeight(9)
    card.dot:SetPoint("LEFT", card, "LEFT", 6, 0)
    card.name = self:Font(card, 13, C.gold)
    card.name:SetPoint("TOPLEFT", card, "TOPLEFT", 24, -5)
    card.name:SetWidth(184)
    card.name:SetHeight(16)
    card.tags = self:Font(card, 10, { 0.62, 0.64, 0.72 })
    card.tags:SetPoint("TOPLEFT", card, "TOPLEFT", 24, -21)
    card.tags:SetWidth(184)
    card.tags:SetHeight(12)
    card.role = self:Font(card, 11, C.text)
    card.role:SetPoint("LEFT", card, "LEFT", 212, 0)
    card.role:SetWidth(98)
    card.role:SetHeight(14)
    card.items = self:Font(card, 12, C.gold)
    card.items:SetPoint("LEFT", card, "LEFT", 314, 0)
    card.items:SetWidth(76)
    card.items:SetHeight(14)
    card.items:SetJustifyH("RIGHT")
    card.gold = self:Font(card, 12, C.gold)
    card.gold:SetPoint("LEFT", card, "LEFT", 394, 0)
    card.gold:SetWidth(86)
    card.gold:SetHeight(14)
    card.gold:SetJustifyH("RIGHT")
    card.scan = self:Font(card, 11, C.muted)
    card.scan:SetPoint("LEFT", card, "LEFT", 484, 0)
    card.scan:SetWidth(104)
    card.scan:SetHeight(14)
    card.scan:SetJustifyH("RIGHT")
    card.show = self:Button(card, 92, 20, "BK_SHOW", function(b)
      local name = b:GetParent().bank
      if not name then return end
      UI:OpenVault(name)
    end)
    card.show:SetPoint("RIGHT", card, "RIGHT", -2, 0)
    table.insert(K.rows, card)
  end
  K.empty = self:Font(lp, 12, C.muted)
  K.empty:SetPoint("TOPLEFT", lp, "TOPLEFT", 20, -40)
  K.empty:SetWidth(600)
  K.empty:SetJustifyV("TOP")
  self:Loc(K.empty, "BK_EMPTY")
end

local lastRoster = 0

function UI:BankCardTooltip(card)
  local info = card.info
  if not card.bank then return end
  local hasDesc = info and info.desc and info.desc ~= ""
  local hasWrong = false
  if not hasDesc then return end
  GameTooltip:SetOwner(card, "ANCHOR_BOTTOMRIGHT")
  GameTooltip:AddLine(card.bank, C.gold[1], C.gold[2], C.gold[3])
  if hasDesc then GameTooltip:AddLine(info.desc, 1, 1, 1, 1) end
  if hasWrong then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(T("BK_WRONG_TT"), 1, 0.62, 0.17, 1)
    for i = 1, getn(st.wrongList) do
      GameTooltip:AddDoubleLine(st.wrongList[i].n, st.wrongList[i].c .. "x", 1, 1, 1, 0.9, 0.9, 0.9)
    end
    if st.wrongKinds > getn(st.wrongList) then
      GameTooltip:AddLine("... +" .. (st.wrongKinds - getn(st.wrongList)), 0.7, 0.7, 0.7)
    end
  end
  GameTooltip:Show()
end

function UI:RefreshBanks()
  local K = self.bk
  if not K.rows or K.busy then return end
  if GetTime() - lastRoster > 30 then
    lastRoster = GetTime()
    BB:RequestRoster()
  end
  local me = BB:Me()
  local names = BB:BankList()
  local totalItems, totalGold = 0, 0
  for i = 1, getn(names) do
    local st = BB:BankStats(names[i])
    if st then
      totalItems = totalItems + st.items
      totalGold = totalGold + st.gold
    end
  end
  local online = 0
  for i = 1, getn(names) do if BB:IsOnline(names[i]) then online = online + 1 end end
  K.tiles[1]:SetText(getn(names) .. "  |cff9a9cb3(" .. string.format(T("BK_T_ONLINE"), online) .. ")|r")
  K.tiles[2]:SetText(totalItems)
  K.tiles[3]:SetText(BB.Money(totalGold))
  if BB:IsBank() and BB:MayBeBank(me) then K.editBtn:Show() else K.editBtn:Hide() end

  local n = getn(names)
  K.busy = true
  local offset = 0
  if FauxScrollFrame_Update then FauxScrollFrame_Update(K.sf, n, VISIBLE, ROW_H) end
  offset = (FauxScrollFrame_GetOffset and FauxScrollFrame_GetOffset(K.sf)) or K.sf.offset or 0
  K.busy = false
  for i = 1, VISIBLE do
    local card = K.rows[i]
    local name = names[offset + i]
    card.bank = name
    if name then
      local info = BB:GetBankInfo(name)
      local st = BB:BankStats(name)
      local c = dotColor(name)
      card.dot:SetVertexColor(c[1], c[2], c[3], 1)
      card.name:SetText(name .. (name == me and ("  " .. T("BK_ME")) or ""))
      if info and info.role ~= "" then
        card.role:SetText(info.role)
        card.role:SetTextColor(C.text[1], C.text[2], C.text[3])
      else
        card.role:SetText(T("BK_NOINFO"))
        card.role:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
      end
      card.info = info
      -- Beschreibung klein unter dem Namen (jede Bank lagert, was sie will)
      local d = (info and info.desc) or ""
      if string.len(d) > 38 then d = string.sub(d, 1, 35) .. "..." end
      card.tags:SetText(d)
      if st then
        card.items:SetText(st.items .. " " .. T("UNIT_ITEMS"))
        card.gold:SetText(BB.Money(st.gold))
        card.scan:SetText(BB.Date(st.ts))
        card.show:SetOn(true)
      else
        card.items:SetText("-")
        card.gold:SetText("")
        card.scan:SetText(T("SB_NOSCAN"))
        card.show:SetOn(false)
      end
      card:Show()
    else
      card:Hide()
    end
  end
  if n == 0 then K.empty:Show() else K.empty:Hide() end
end

-- ------------------------------------------------------------
-- Rollen-Editor (jede Bank pflegt nur ihre eigene Rolle)
-- ------------------------------------------------------------
function UI:BuildBankEditor()
  if self.bke then return end
  local f = CreateFrame("Frame", "BananaBankInfoEditor", UIParent)
  self.bke = f
  f:SetWidth(540)
  f:SetHeight(444)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 10)
  f:SetFrameStrata("DIALOG")
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function() this:StartMoving() end)
  f:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
  f:SetBackdrop({
    bgFile = WHITE,
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 16, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
  })
  f:SetBackdropColor(C.bg[1], C.bg[2], C.bg[3], 1)
  self:Solid(f, 12, 1)
  f:Hide()
  tinsert(UISpecialFrames, "BananaBankInfoEditor")
  local head = f:CreateTexture(nil, "BORDER")
  head:SetTexture(WHITE)
  head:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -12)
  head:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -12, -66)
  head:SetGradientAlpha("VERTICAL", C.bg[1], C.bg[2], C.bg[3], 0, C.blue[1], C.blue[2], C.blue[3], 0.75)
  local h = self:Font(f, 22, C.gold, FONT_TITLE)
  h:SetPoint("TOPLEFT", f, "TOPLEFT", 26, -20)
  self:Loc(h, "BE_TITLE")
  f.who = self:Font(f, 11, C.muted)
  f.who:SetPoint("TOPLEFT", f, "TOPLEFT", 27, -48)
  self:GlowLine(f, -66, 20, -20)

  local function label(key, y)
    local fs = self:Font(f, 10, C.goldDim)
    fs:SetPoint("TOPLEFT", f, "TOPLEFT", 28, y)
    self:Loc(fs, key)
    return fs
  end
  label("BE_ROLE", -78)
  f.role = self:EditBox("BananaBankInfoRole", f, 478)
  f.role:SetPoint("TOPLEFT", f, "TOPLEFT", 30, -92)
  f.role:SetMaxLetters(BB.BANK_ROLE_LEN)

  label("BE_DESC", -120)
  local tp = self:Panel(f, 488, 66)
  tp:SetPoint("TOPLEFT", f, "TOPLEFT", 26, -134)
  f.desc = CreateFrame("EditBox", "BananaBankInfoDesc", tp)
  f.desc:SetMultiLine(true)
  f.desc:SetAutoFocus(false)
  f.desc:SetFontObject("ChatFontNormal")
  f.desc:SetMaxLetters(BB.BANK_DESC_LEN)
  f.desc:SetWidth(466)
  f.desc:SetHeight(54)
  f.desc:SetPoint("TOPLEFT", tp, "TOPLEFT", 10, -7)
  f.desc:SetScript("OnEscapePressed", function() this:ClearFocus() end)
  tp:EnableMouse(true)
  tp:SetScript("OnMouseDown", function() f.desc:SetFocus() end)

  local catLabel = label("BE_CATS", -214)
  catLabel:Hide()
  f.tags = {}
  f.chips = {}
  for i = 1, getn(BB.CATS) do
    local cat = BB.CATS[i]
    local col = floor((i - 1) / 3)
    local rowi = mod(i - 1, 3)
    local chip = self:Chip(f, 156, "CAT_" .. string.upper(cat), function(b)
      f.tags[cat] = (not f.tags[cat]) or nil
      b:SetActive(f.tags[cat] and true or false)
    end)
    chip:SetHeight(22)
    chip:SetPoint("TOPLEFT", f, "TOPLEFT", 28 + rowi * 162, -230 - col * 28)
    f.chips[cat] = chip
    chip:Hide()
  end
  local hint = self:Font(f, 10, { 0.62, 0.64, 0.74 })
  hint:SetPoint("TOPLEFT", f, "TOPLEFT", 28, -346)
  hint:SetWidth(484)
  hint:SetHeight(26)
  hint:SetJustifyV("TOP")
  self:Loc(hint, "BE_HINT")
  hint:Hide()
  f:SetHeight(300)

  f.cancel = self:Button(f, 110, 26, "QE_CANCEL", function() f:Hide() end)
  f.cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -154, 22)
  f.save = self:Button(f, 120, 26, "QE_SAVE", function()
    if BB:SetMyBankInfo(f.role:GetText(), f.desc:GetText(), f.tags) then
      f:Hide()
      UI:RefreshBanks()
    end
  end, "ok")
  f.save:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -26, 22)
end

function UI:OpenBankEditor()
  local me = BB:Me()
  if not (BB:IsBank() and BB:MayBeBank(me)) then
    BB:Print("|cffff4040" .. string.format(T("ERR_BANKINFO_NOBANK"), BB.BANK_RANK_LABEL) .. "|r")
    return
  end
  self:BuildBankEditor()
  local f = self.bke
  local info = BB:GetBankInfo(me)
  f.who:SetText(me)
  f.role:SetText(info and info.role or "")
  f.desc:SetText(info and info.desc or "")
  f.tags = {}
  for cat in pairs(info and info.tags or {}) do f.tags[cat] = true end
  for cat, chip in pairs(f.chips) do chip:SetActive(f.tags[cat] and true or false) end
  f:Show()
  f.role:SetFocus()
end

-- Rechtsklick-Menue auf ein Item (nur Bank-Chars): zum Verkauf freigeben oder zuruecknehmen
function UI:SaleMenu(slot)
  local id = slot and slot.id
  if not id or not UIDropDownMenu_Initialize then return end
  if not self.saleMenuFrame then
    self.saleMenuFrame = CreateFrame("Frame", "BananaBankSaleMenu", UIParent, "UIDropDownMenuTemplate")
  end
  local f = self.saleMenuFrame
  UIDropDownMenu_Initialize(f, function()
    local title = {}
    title.text = BB:ColoredName(id)
    title.isTitle = 1
    title.notCheckable = 1
    UIDropDownMenu_AddButton(title)
    local b = {}
    b.notCheckable = 1
    if BB:IsGuildItem(id) then
      b.text = T("GI_NOSALE")
      b.disabled = 1
    elseif BB:SaleOverride(id) then
      b.text = T("SALE_MENU_OFF")
      b.func = function()
        BB:SetSale(id, false)
        BB:Print(string.format(T("SALE_UNSET"), BB:ColoredName(id)))
        UI:RefreshStock()
      end
    elseif BB:SaleAuto(id) then
      b.text = T("SALE_MENU_AUTO")
      b.disabled = 1
    else
      b.text = T("SALE_MENU_ON")
      b.func = function()
        BB:SetSale(id, true)
        BB:Print(string.format(T("SALE_SET"), BB:ColoredName(id)))
        UI:RefreshStock()
      end
    end
    UIDropDownMenu_AddButton(b)
    -- Gildenitem: bleibt fuer die Gilde, wird nicht angeboten und nicht mehr exportiert
    local g = {}
    g.notCheckable = 1
    if BB:IsGuildItem(id) then
      g.text = T("GI_MENU_OFF")
      g.func = function()
        BB:SetGuildItem(id, false)
        BB:Print(string.format(T("GI_UNSET"), BB:ColoredName(id)))
        UI:RefreshStock()
      end
    else
      g.text = T("GI_MENU_ON")
      g.func = function()
        BB:SetGuildItem(id, true)
        BB:Print(string.format(T("GI_SET"), BB:ColoredName(id)))
        UI:RefreshStock()
      end
    end
    UIDropDownMenu_AddButton(g)
  end, "MENU")
  ToggleDropDownMenu(1, nil, f, "cursor")
end

-- Fenster: Liste der Item-IDs einfuegen, die zum Verkauf freigegeben (oder mit "-" zurueckgenommen) werden
function UI:OpenSaleImport()
  if not self.saleImport then
    local f = CreateFrame("Frame", "BananaBankSaleImport", UIParent)
    self.saleImport = f
    f:SetWidth(560)
    f:SetHeight(190)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() this:StartMoving() end)
    f:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
    f:SetBackdrop({
      bgFile = UI.WHITE, edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
      tile = true, tileSize = 16, edgeSize = 32,
      insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    f:SetBackdropColor(0.015, 0.025, 0.06, 1)
    self:Solid(f, 12, 1)
    f:Hide()
    tinsert(UISpecialFrames, "BananaBankSaleImport")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
    local title = self:Font(f, 18, C.gold, UI.FONT_TITLE)
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 26, -20)
    self:Loc(title, "SALE_IMPORT_TITLE")
    self:GlowLine(f, -48, 20, -20)
    local hint = self:Font(f, 10, C.muted)
    hint:SetPoint("TOPLEFT", f, "TOPLEFT", 26, -58)
    hint:SetWidth(508)
    hint:SetHeight(30)
    hint:SetJustifyV("TOP")
    self:Loc(hint, "SALE_IMPORT_HINT")
    f.box = self:EditBox("BananaBankSaleImportBox", f, 508)
    f.box:SetMaxLetters(0)
    f.box:SetPoint("TOPLEFT", f, "TOPLEFT", 30, -96)
    local ok = self:Button(f, 160, 26, "SALE_IMPORT_BTN", function()
      BB:SaleImport(f.box:GetText())
      f.box:SetText("")
      f:Hide()
    end, "primary")
    ok:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 18)
  end
  self.saleImport:Show()
  self.saleImport.box:SetFocus()
end

-- ------------------------------------------------------------
-- Fenster: Zustaendige fuer Bankanfragen auswaehlen
-- ------------------------------------------------------------
local NT_ROWS, NT_ROW_H = 11, 22

function UI:BuildNotifyList()
  if self.ntWin then return end
  local f = CreateFrame("Frame", "BananaBankNotifyList", UIParent)
  self.ntWin = f
  f:SetWidth(380)
  f:SetHeight(132 + NT_ROWS * NT_ROW_H + 20)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
  f:SetFrameStrata("TOOLTIP")
  f:SetToplevel(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function() this:StartMoving() end)
  f:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
  f:SetBackdrop({
    bgFile = UI.WHITE, edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 16, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
  })
  f:SetBackdropColor(0.015, 0.025, 0.06, 1)
  self:Solid(f, 12, 1)
  f:Hide()
  tinsert(UISpecialFrames, "BananaBankNotifyList")
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
  local title = self:Font(f, 18, C.gold, UI.FONT_TITLE)
  title:SetPoint("TOPLEFT", f, "TOPLEFT", 26, -20)
  self:Loc(title, "NT_TITLE")
  self:GlowLine(f, -48, 20, -20)
  f.hint = self:Font(f, 10, C.muted)
  f.hint:SetPoint("TOPLEFT", f, "TOPLEFT", 26, -56)
  f.hint:SetWidth(330)
  f.hint:SetHeight(28)
  f.hint:SetJustifyV("TOP")
  f.search = self:EditBox("BananaBankNotifySearch", f, 200)
  f.search:SetPoint("TOPLEFT", f, "TOPLEFT", 30, -92)
  f.search:SetScript("OnTextChanged", function() UI:RefreshNotifyList() end)
  f.count = self:Font(f, 10, C.muted)
  f.count:SetPoint("LEFT", f.search, "RIGHT", 10, 0)
  f.count:SetWidth(110)
  local sf = CreateFrame("ScrollFrame", "BananaBankNotifyScroll", f, "FauxScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -120)
  sf:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -46, -120 - NT_ROWS * NT_ROW_H)
  sf:SetScript("OnVerticalScroll", function()
    FauxScrollFrame_OnVerticalScroll(NT_ROW_H, function() UI:RefreshNotifyList() end)
  end)
  sf:EnableMouseWheel(true)
  local function wheel()
    local sb = getglobal("BananaBankNotifyScrollScrollBar")
    if sb then sb:SetValue(sb:GetValue() - (arg1 or 0) * NT_ROW_H) end
  end
  sf:SetScript("OnMouseWheel", wheel)
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", wheel)
  f.sf = sf
  f.rows = {}
  for i = 1, NT_ROWS do
    local r = CreateFrame("Frame", nil, f)
    r:SetHeight(NT_ROW_H - 2)
    r:SetPoint("TOPLEFT", f, "TOPLEFT", 26, -120 - (i - 1) * NT_ROW_H)
    r:SetPoint("TOPRIGHT", f, "TOPRIGHT", -52, -120 - (i - 1) * NT_ROW_H)
    r.chk = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
    r.chk:SetWidth(22)
    r.chk:SetHeight(22)
    r.chk:SetPoint("LEFT", r, "LEFT", -4, 0)
    r.chk:SetScript("OnClick", function()
      local name = this:GetParent().key
      if not name then return end
      if not BB:SetNotifyTarget(name, this:GetChecked() and true or false) then
        BB:Print("|cffff4040" .. T("ERR_NOT_BANK") .. "|r")
      end
      UI:RefreshNotifyList()
    end)
    r.nm = self:Font(r, 11, C.text)
    r.nm:SetPoint("LEFT", r, "LEFT", 22, 0)
    r.nm:SetWidth(150)
    r.rank = self:Font(r, 10, C.muted)
    r.rank:SetPoint("LEFT", r, "LEFT", 176, 0)
    r.rank:SetWidth(110)
    f.rows[i] = r
  end
end

function UI:RefreshNotifyList()
  local f = self.ntWin
  if not f then return end
  local canEdit = BB:IsBank() and BB:MayBeBank(BB:Me())
  f.hint:SetText(T(canEdit and "NT_HINT" or "NT_HINT_RO"))
  local q = string.lower(f.search:GetText() or "")
  local list = {}
  for name, e in pairs(BananaBankDB.ranks or {}) do
    if q == "" or string.find(string.lower(name), q, 1, true) then
      table.insert(list, { name = name, rank = e.r or "?", i = e.i or 99, on = BB:IsNotifyTarget(name), online = e.online })
    end
  end
  table.sort(list, function(a, b)
    if a.on ~= b.on then return a.on end
    if a.i ~= b.i then return a.i < b.i end
    return a.name < b.name
  end)
  f.count:SetText(string.format(T("NT_COUNT"), getn(BB:NotifyTargets())))
  local offset = 0
  if FauxScrollFrame_Update then
    FauxScrollFrame_Update(f.sf, getn(list), NT_ROWS, NT_ROW_H)
    offset = FauxScrollFrame_GetOffset(f.sf)
  end
  for i = 1, NT_ROWS do
    local r = f.rows[i]
    local e = list[offset + i]
    if e then
      r.key = e.name
      r.nm:SetText(e.name)
      if e.online then r.nm:SetTextColor(C.text[1], C.text[2], C.text[3]) else r.nm:SetTextColor(0.55, 0.55, 0.6) end
      r.chk:SetChecked(e.on and 1 or nil)
      if canEdit then r.chk:Enable() else r.chk:Disable() end
      r.rank:SetText(e.rank)
      r:Show()
    else
      r.key = nil
      r:Hide()
    end
  end
end

function UI:OpenNotifyList()
  self:BuildNotifyList()
  self.ntWin:Show()
  self:RefreshNotifyList()
end

-- ------------------------------------------------------------
-- Postkasten: kleines Feld "Banana Bankjars" ueber dem Post-Fenster.
-- Klick zeigt die aktuellen Bank-Chars; ein Klick auf einen Namen traegt ihn als Empfaenger ein
-- (verhindert Tippfehler bei der Schreibweise).
-- ------------------------------------------------------------
local MB_ROW_H, MB_MAX, MB_W = 32, 14, 270

function BB:MailBankNames()
  local me = self:Me()
  local main = self:MainBank()
  local out, mainFirst = {}, nil
  local list = self:BankList()
  for i = 1, getn(list) do
    local n = list[i]
    if n ~= me then
      if n == main then mainFirst = n else table.insert(out, n) end
    end
  end
  if mainFirst then table.insert(out, 1, mainFirst) end
  return out
end

function BB:MailBanksOn() return BananaBankDB.mailBanks ~= false end

-- Was kann man an diesen Bank-Char schicken? Kurztext aus den Umzugs-Rollen (sonst die frei eingetragene Rolle)
function BB:MailBankHint(name)
  if self.DepotOf and self:DepotOf(name) then return self.T("MBH_DEPOT") end
  local parts = {}
  for i = 1, getn(BB.MOVE_ROLES or {}) do
    local role = BB.MOVE_ROLES[i]
    if self:MoveChar(role) == name then table.insert(parts, self.T("MBH_" .. string.upper(role))) end
  end
  if getn(parts) > 0 then return table.concat(parts, "; ") end
  local info = self:GetBankInfo(name)
  if info and info.role and info.role ~= "" then return info.role end
  return ""
end

local function mbPlace(f)
  f:ClearAllPoints()
  local pos = BananaBankDB.mailBanksPos
  if pos and pos.x and pos.y then
    f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y)
  elseif MailFrame then
    f:SetPoint("BOTTOMLEFT", MailFrame, "TOPLEFT", 70, -8)
  else
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 90, -60)
  end
end

-- Empfaenger-Feld finden. Post-Addons (TurtleMail) bringen eigene Eingabefelder mit, deren Namen unbekannt
-- sind. Deshalb: alle sichtbaren Eingabefelder suchen, die zum Postfenster gehoeren, und das oberste ist "An:".
local function mbInMail(f)
  local p, n = f, 0
  while p and n < 8 do
    if p == MailFrame or p == SendMailFrame then return true end
    p = p.GetParent and p:GetParent() or nil
    n = n + 1
  end
  return false
end

-- liegt das Feld im Rechteck des Postfensters (falls ein Post-Addon es anders einhaengt)?
local function mbInside(f)
  if not MailFrame or not MailFrame.GetLeft then return false end
  local l, r, t, b = MailFrame:GetLeft(), MailFrame:GetRight(), MailFrame:GetTop(), MailFrame:GetBottom()
  local fl, ft = f:GetLeft(), f:GetTop()
  if not (l and r and t and b and fl and ft) then return false end
  return fl >= l and fl <= r and ft <= t and ft >= b
end

local function mbAllEditBoxes()
  local out = {}
  if EnumerateFrames then
    local f = EnumerateFrames()
    while f do
      if f.GetObjectType and f:GetObjectType() == "EditBox" and f.IsVisible and f:IsVisible() and (mbInMail(f) or mbInside(f)) then
        local w = f.GetWidth and f:GetWidth() or 0
        if w and w > 60 then table.insert(out, f) end
      end
      f = EnumerateFrames(f)
    end
  end
  table.sort(out, function(a, b) return (a:GetTop() or 0) > (b:GetTop() or 0) end)
  return out
end

local function mbToBoxes()
  local out = {}
  local seen = {}
  local all = mbAllEditBoxes()
  -- das oberste sichtbare Feld im Postfenster ist "An:" (darunter folgen Betreff und Text)
  if all[1] then table.insert(out, all[1]) seen[all[1]] = true end
  if SendMailNameEditBox and not seen[SendMailNameEditBox] then table.insert(out, SendMailNameEditBox) end
  return out
end

-- /bb mailboxes: zeigt, welche Eingabefelder das Addon im Postfenster findet (Fehlersuche)
function BB:MailBoxesDebug()
  local all = mbAllEditBoxes()
  self:Print("Postfenster-Eingabefelder (oben nach unten): " .. getn(all))
  for i = 1, getn(all) do
    local f = all[i]
    DEFAULT_CHAT_FRAME:AddMessage(string.format("  %d. %s  oben=%s  Text=\"%s\"", i, tostring(f:GetName() or "(ohne Name)"),
      tostring(f:GetTop() and floor(f:GetTop()) or "?"), tostring(f:GetText() or "")))
  end
  DEFAULT_CHAT_FRAME:AddMessage("  SendMailNameEditBox: " .. (SendMailNameEditBox and ("Text=\"" .. tostring(SendMailNameEditBox:GetText()) .. "\" sichtbar=" .. tostring(SendMailNameEditBox:IsVisible())) or "nicht vorhanden"))
  DEFAULT_CHAT_FRAME:AddMessage("  EnumerateFrames: " .. (EnumerateFrames and "ja" or "nein"))
end

local function mbApply(name)
  local boxes = mbToBoxes()
  for i = 1, getn(boxes) do
    boxes[i]:SetText(name)
    if boxes[i].SetCursorPosition then boxes[i]:SetCursorPosition(string.len(name)) end
    if boxes[i].HighlightText then boxes[i]:HighlightText(0, 0) end
  end
  return getn(boxes)
end

-- Empfaenger eintragen: mehrere Wege nacheinander, bis der Text wirklich im Feld steht.
-- Hintergrund: Post-Addons (TurtleMail) vervollstaendigen oder ersetzen den Text beim Setzen.
--   1. normales SetText
--   2. Feld leeren, Fokus setzen, Text einfuegen (Insert wie beim Tippen)
--   3. Skript OnTextChanged kurz entfernen (Vervollstaendigung umgehen), Text setzen, Skript zurueckgeben
local function mbText(box) return (box and box.GetText and box:GetText()) or "" end

local function mbTry(box, name, method)
  if method == 1 then
    box:SetText(name)
  elseif method == 2 then
    box:SetText("")
    if box.SetFocus then box:SetFocus() end
    if box.Insert then box:Insert(name) else box:SetText(name) end
  else
    local keep = box.GetScript and box:GetScript("OnTextChanged")
    if box.SetScript then box:SetScript("OnTextChanged", nil) end
    box:SetText(name)
    if box.SetScript then box:SetScript("OnTextChanged", keep) end
  end
  if box.SetCursorPosition then box:SetCursorPosition(string.len(name)) end
end

local MB_METHODS = 3

local function mbFill(name)
  -- zuerst zum Reiter "Senden" wechseln: das Blizzard-Fenster leert beim Anzeigen unter Umstaenden das Feld
  if SendMailFrame and SendMailFrame.IsVisible and not SendMailFrame:IsVisible() then
    if MailFrameTab_OnClick then pcall(MailFrameTab_OnClick, 2) end
  end
  local boxes = mbToBoxes()
  if getn(boxes) == 0 then
    BB:Print("|cffff8000" .. T("MB_NOBOX") .. "|r")
    return
  end
  local box = boxes[1]
  local function step(method)
    -- alle gefundenen Felder bedienen, das erste ist das "An:"-Feld
    local list = mbToBoxes()
    for i = 1, getn(list) do mbTry(list[i], name, method) end
    BB:After(0.35, function()
      local cur = mbToBoxes()[1] or box
      if mbText(cur) == name then
        BB:Print(string.format(T("MB_OK"), name, method))
        if SendMailSubjectEditBox and SendMailSubjectEditBox.SetFocus then SendMailSubjectEditBox:SetFocus() end
      elseif method < MB_METHODS then
        step(method + 1)
      else
        BB:Print("|cffff8000" .. string.format(T("MB_FAIL"), tostring(cur:GetName() or "?"), mbText(cur)) .. "|r")
      end
    end, "mbstep" .. method)
  end
  step(1)
end

function UI:BuildMailBanks()
  if self.mailBanks then return end
  local f = CreateFrame("Button", "BananaBankMailBanks", UIParent)
  self.mailBanks = f
  f:SetWidth(172)
  f:SetHeight(24)
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function() this:StartMoving() this.dragged = true end)
  f:SetScript("OnDragStop", function()
    this:StopMovingOrSizing()
    local x, y = this:GetLeft(), this:GetBottom()
    if x and y then BananaBankDB.mailBanksPos = { x = x, y = y } end
  end)
  f:SetBackdrop({
    bgFile = UI.WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = false, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  f:SetBackdropColor(0.03, 0.045, 0.11, 0.97)
  f:SetBackdropBorderColor(C.brass[1], C.brass[2], C.brass[3], 1)
  f.icon = f:CreateTexture(nil, "OVERLAY")
  f.icon:SetTexture(UI.MEDIA .. "Logo64")
  f.icon:SetWidth(18)
  f.icon:SetHeight(18)
  f.icon:SetPoint("LEFT", f, "LEFT", 5, 0)
  f.t = self:Font(f, 11, C.gold, UI.FONT_TITLE)
  f.t:SetPoint("LEFT", f.icon, "RIGHT", 5, 0)
  f.t:SetText(T("MB_TITLE") .. "  v")
  f:SetScript("OnEnter", function()
    this:SetBackdropBorderColor(C.gold[1], C.gold[2], C.gold[3], 1)
    GameTooltip:SetOwner(this, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(T("MB_TT"), 1, 1, 1)
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function()
    this:SetBackdropBorderColor(C.brass[1], C.brass[2], C.brass[3], 1)
    GameTooltip:Hide()
  end)
  f:SetScript("OnClick", function()
    if UI.mailBanksList and UI.mailBanksList:IsShown() then UI.mailBanksList:Hide() else UI:OpenMailBanksList() end
  end)
  f:Hide()
  -- Umzug: nur auf Bank-Chars und nur, wenn in den Taschen etwas zu einem anderen Bank-Char gehoert
  f.move = self:Button(f, 130, 24, "", function() UI:OpenMoveWindow() end, "primary")
  f.move:SetPoint("LEFT", f, "RIGHT", 6, 0)
  f.move:Hide()
  -- Liste
  local l = CreateFrame("Frame", "BananaBankMailBanksList", f)
  self.mailBanksList = l
  l:SetWidth(MB_W)
  l:SetFrameStrata("DIALOG")
  l:SetBackdrop({
    bgFile = UI.WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = false, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  l:SetBackdropColor(0.03, 0.045, 0.11, 0.98)
  l:SetBackdropBorderColor(C.brass[1], C.brass[2], C.brass[3], 1)
  l:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, 2)
  l.rows = {}
  for i = 1, MB_MAX do
    local r = CreateFrame("Button", nil, l)
    r:SetHeight(MB_ROW_H)
    r:SetPoint("TOPLEFT", l, "TOPLEFT", 6, -6 - (i - 1) * MB_ROW_H)
    r:SetPoint("TOPRIGHT", l, "TOPRIGHT", -6, -6 - (i - 1) * MB_ROW_H)
    r.hl = r:CreateTexture(nil, "BACKGROUND")
    r.hl:SetTexture(UI.WHITE)
    r.hl:SetAllPoints(r)
    r.hl:SetVertexColor(1, 1, 1, 0)
    r.dot = self:Font(r, 11, C.green)
    r.dot:SetPoint("TOPLEFT", r, "TOPLEFT", 2, -3)
    r.dot:SetText("o")
    r.nm = self:Font(r, 11, C.text)
    r.nm:SetPoint("TOPLEFT", r, "TOPLEFT", 16, -3)
    r.nm:SetWidth(MB_W - 30)
    r.nm:SetHeight(13)
    r.hint = self:Font(r, 9, C.muted)
    r.hint:SetPoint("TOPLEFT", r, "TOPLEFT", 16, -17)
    r.hint:SetWidth(MB_W - 30)
    r.hint:SetHeight(12)
    r:SetScript("OnEnter", function()
      this.hl:SetVertexColor(1, 1, 1, 0.12)
      if this.key then
        GameTooltip:SetOwner(this, "ANCHOR_RIGHT")
        GameTooltip:AddLine(this.key, C.gold[1], C.gold[2], C.gold[3])
        local h = BB:MailBankHint(this.key)
        if h ~= "" then GameTooltip:AddLine(T("MBH_TAKES") .. " " .. h, 1, 1, 1, 1) end
        GameTooltip:AddLine(T("MBH_CLICK"), 0.6, 0.6, 0.6)
        GameTooltip:Show()
      end
    end)
    r:SetScript("OnLeave", function() this.hl:SetVertexColor(1, 1, 1, 0) GameTooltip:Hide() end)
    r:SetScript("OnClick", function()
      if this.key then mbFill(this.key) end
      UI.mailBanksList:Hide()
    end)
    l.rows[i] = r
  end
  l:Hide()
end

function UI:OpenMailBanksList()
  local l = self.mailBanksList
  if not l then return end
  local names = BB:MailBankNames()
  local n = math.min(getn(names), MB_MAX)
  for i = 1, MB_MAX do
    local r = l.rows[i]
    local name = names[i]
    if name and i <= n then
      r.key = name
      r.nm:SetText(name)
      local hint = BB:MailBankHint(name)
      r.hint:SetText(hint ~= "" and hint or T("MBH_ANY"))
      if BB:IsOnline(name) then r.dot:SetTextColor(C.green[1], C.green[2], C.green[3]) else r.dot:SetTextColor(0.5, 0.5, 0.55) end
      r:Show()
    else
      r.key = nil
      r:Hide()
    end
  end
  if n == 0 then
    l:SetHeight(32)
  else
    l:SetHeight(12 + n * MB_ROW_H)
  end
  l:Show()
end

function UI:ShowMailBanks()
  if not BB:MailBanksOn() or not BB:Ready() then return end
  if getn(BB:MailBankNames()) == 0 then return end
  self:BuildMailBanks()
  local f = self.mailBanks
  f.t:SetText(T("MB_TITLE") .. "  v")
  mbPlace(f)
  self.mailBanksList:Hide()
  f:Show()
  self:RefreshMoveButton()
end

function UI:RefreshMoveButton()
  local f = self.mailBanks
  if not f or not f.move then return end
  local n = 0
  if BB:IsBank() and BB.MoveBuild then
    local groups = BB:MoveBuild()
    for i = 1, getn(groups) do n = n + getn(groups[i].slots) end
  end
  if n > 0 then
    f.move.fs:SetText(string.format(T("MV_BTN"), n))
    f.move:Show()
  else
    f.move:Hide()
  end
end

function UI:HideMailBanks()
  if self.mailBanks then
    self.mailBanksList:Hide()
    self.mailBanks:Hide()
  end
end

-- ------------------------------------------------------------
-- Lagerorte und Sende-Empfehlung
-- ------------------------------------------------------------
function BB:FachName(bank, b)
  local own = bank == self:Me() and BananaBankDB.bagLabels and BananaBankDB.bagLabels[bank] and BananaBankDB.bagLabels[bank][b.key]
  local label = own or b.label
  if label and label ~= "" then return label end
  if b.key == -1 then return self.T("VT_BANK") end
  if b.key >= 5 then return string.format(self.T("VT_BAG"), b.key - 4) end
  return self.T("VT_BAGS")
end

-- Wo liegt das Item? Liste { bank, c, fach = "Name, Name", online }, groesste Menge zuerst
function BB:ItemLocations(id)
  local out = {}
  for bank, snap in pairs(BananaBankDB.snaps) do
    if self:MayBeBank(bank) and not (self.DepotOf and self:DepotOf(bank)) then
      local it = snap.items and snap.items[id]
      if it and it.c > 0 then
        local names = {}
        if snap.layout then
          for _, b in ipairs(snap.layout.bags or {}) do
            for _, c in pairs(b.cells or {}) do
              if c.id == id then
                local n = self:FachName(bank, b)
                local dup = false
                for i = 1, getn(names) do if names[i] == n then dup = true end end
                if not dup then table.insert(names, n) end
                break
              end
            end
          end
        end
        table.sort(names)
        table.insert(out, { bank = bank, c = it.c, fach = table.concat(names, ", "), online = self:IsOnline(bank) })
      end
    end
  end
  table.sort(out, function(a, b)
    if a.c ~= b.c then return a.c > b.c end
    return a.bank < b.bank
  end)
  return out
end

-- Tooltip-Zeilen im Format von UI:ItemTooltip: Sende-Empfehlung und alle Lagerorte
function BB:LocationLines(id)
  local locs = self:ItemLocations(id)
  local lines = {}
  if getn(locs) == 0 then return lines end
  -- Empfehlung: die Bank mit der groessten Menge; bei gleicher Menge die, die online ist
  local best = locs[1]
  for i = 2, getn(locs) do
    if locs[i].c == best.c and locs[i].online and not best.online then best = locs[i] end
  end
  local who = best.bank
  if best.bank == self:Me() then who = who .. " (" .. self.T("VT_YOU") .. ")" elseif best.online then who = who .. " (" .. self.T("VT_ONLINE") .. ")" end
  table.insert(lines, { self.T("VT_SEND"), who, 1, 0.65, 0.2 })
  for i = 1, getn(locs) do
    local l = locs[i]
    local left = "  " .. l.bank
    if l.fach ~= "" then left = left .. " - " .. l.fach end
    table.insert(lines, { left, l.c, 0.6, 0.75, 1 })
  end
  return lines
end

-- ------------------------------------------------------------
-- Bank-Fenster (Inhalt zeigen): Faecher wie bei einer Gildenbank
-- ------------------------------------------------------------
local V_COLS, V_ROWS, V_CELL, V_GAP = 8, 8, 40, 4
local V_TABS = 12

local function vaultTabs(snap)
  -- Reiter: Alle Items, dann die Bank-Faecher, zuletzt alle Taschen am Char zusammen
  local tabs = { { key = "all", kind = "all" } }
  local invCells, invSlots = {}, 0
  local invCount = 0
  if snap.layout then
    for _, b in ipairs(snap.layout.bags or {}) do
      if b.key == -1 or b.key >= 5 then
        table.insert(tabs, { key = b.key, kind = "bag", bag = b })
      else
        invCount = invCount + 1
        local base = invSlots
        for slot = 1, b.slots do
          invSlots = invSlots + 1
          invCells[invSlots] = b.cells[slot]
        end
      end
    end
    if invSlots > 0 then
      table.insert(tabs, { key = "inv", kind = "inv", bag = { key = 100, slots = invSlots, cells = invCells } })
    end
  end
  return tabs
end

-- Reiter nach Unterkategorien: jede Ware des Bank-Chars in genau einer Gruppe
local function catTabs(snap)
  local groups, order = {}, {}
  for id, it in pairs(snap.items) do
    local k, sub = BB:ResolveCategory(id, it)
    local key = BB:SubCat(id, k, sub, it.n)
    local g = groups[key]
    if not g then
      g = { key = key, kind = "cat", ids = {}, pieces = 0 }
      groups[key] = g
      table.insert(order, key)
    end
    table.insert(g.ids, id)
    g.pieces = g.pieces + (it.c or 0)
  end
  local rank = {}
  for i = 1, getn(BB.SUBCAT_ORDER) do rank[BB.SUBCAT_ORDER[i]] = i end
  table.sort(order, function(a, b)
    local ra, rb = rank[a] or 999, rank[b] or 999
    if ra ~= rb then return ra < rb end
    return a < b
  end)
  local tabs = { { key = "all", kind = "all" } }
  for i = 1, getn(order) do table.insert(tabs, groups[order[i]]) end
  return tabs
end

local function bagFree(b)
  local used = 0
  for _ in pairs(b.cells or {}) do used = used + 1 end
  return (b.slots or 0) - used, b.slots or 0
end

function UI:BuildVault()
  if self.vault then return end
  local f = CreateFrame("Frame", "BananaBankVault", UIParent)
  self.vault = f
  f:SetWidth(640)
  f:SetHeight(600)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 10)
  f:SetFrameStrata("DIALOG")
  f:SetToplevel(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function() this:StartMoving() end)
  f:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
  f:SetBackdrop({
    bgFile = UI.WHITE, edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 16, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
  })
  f:SetBackdropColor(0.015, 0.025, 0.06, 1)
  self:Solid(f, 12, 1)
  f:Hide()
  tinsert(UISpecialFrames, "BananaBankVault")
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
  f.title = self:Font(f, 20, C.gold, UI.FONT_TITLE)
  f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 26, -18)
  f.title:SetWidth(520)
  self:GlowLine(f, -48, 20, -20)
  f.sub = self:Font(f, 11, C.muted)
  f.sub:SetPoint("TOPLEFT", f, "TOPLEFT", 26, -56)
  f.sub:SetWidth(400)
  f.sub:SetHeight(14)
  -- Ansicht umschalten: Kategorien (Unterkategorien der Waren) oder Faecher (echte Bankplaetze)
  f.modeBtn = self:Button(f, 190, 20, "", function()
    local v = UI.vault
    if v.mode == "cat" then v.mode = "fach" else v.mode = "cat" end
    v.tab = 1
    v.scroll = 0
    UI:RefreshVault()
  end, "primary")
  f.modeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -26, -52)
  -- Reiter links
  f.tabs = {}
  for i = 1, V_TABS do
    local t = CreateFrame("Button", nil, f)
    t:SetWidth(168)
    t:SetHeight(34)
    t:SetPoint("TOPLEFT", f, "TOPLEFT", 22, -80 - (i - 1) * 36)
    t.bg = t:CreateTexture(nil, "BACKGROUND")
    t.bg:SetTexture(UI.WHITE)
    t.bg:SetAllPoints(t)
    t.bg:SetVertexColor(0.08, 0.12, 0.26, 0.9)
    t.name = self:Font(t, 12, C.gold)
    t.name:SetPoint("TOPLEFT", t, "TOPLEFT", 8, -4)
    t.name:SetWidth(150)
    t.name:SetHeight(14)
    t.free = self:Font(t, 10, C.muted)
    t.free:SetPoint("TOPLEFT", t, "TOPLEFT", 8, -19)
    t.free:SetWidth(150)
    t.free:SetHeight(12)
    t:SetScript("OnClick", function()
      UI.vault.tab = this.idx
      UI.vault.scroll = 0
      UI:RefreshVault()
    end)
    t:SetScript("OnEnter", function() this.bg:SetVertexColor(0.16, 0.22, 0.42, 1) end)
    t:SetScript("OnLeave", function() UI:RefreshVault() end)
    f.tabs[i] = t
  end
  -- Raster rechts
  f.cells = {}
  for i = 1, V_COLS * V_ROWS do
    local col = (i - 1) - math.floor((i - 1) / V_COLS) * V_COLS
    local row = math.floor((i - 1) / V_COLS)
    local c = CreateFrame("Button", nil, f)
    c:SetWidth(V_CELL)
    c:SetHeight(V_CELL)
    c:SetPoint("TOPLEFT", f, "TOPLEFT", 206 + col * (V_CELL + V_GAP), -80 - row * (V_CELL + V_GAP))
    c.border = c:CreateTexture(nil, "BACKGROUND")
    c.border:SetTexture(UI.WHITE)
    c.border:SetAllPoints(c)
    c.border:SetVertexColor(0.2, 0.22, 0.3, 1)
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetPoint("TOPLEFT", c, "TOPLEFT", 2, -2)
    c.icon:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -2, 2)
    c.count = self:Font(c, 11, C.text, UI.FONT, "OUTLINE")
    c.count:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -3, 3)
    c.count:SetJustifyH("RIGHT")
    c:SetScript("OnEnter", function()
      local d = this.data
      if not d then return end
      local lines = {}
      if d.c then table.insert(lines, { T("VT_HERE"), d.c, 1, 1, 1 }) end
      local loc = BB:LocationLines(d.id)
      for i = 1, getn(loc) do table.insert(lines, loc[i]) end
      local u = BB:GetPrice(d.id)
      if u then table.insert(lines, { T("TT_PRICE"), BB.Money(u), C.gold[1], C.gold[2], C.gold[3] }) end
      UI:ItemTooltip(this, d.id, lines)
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.cells[i] = c
  end
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function()
    this.scroll = math.max(0, (this.scroll or 0) - (arg1 or 0))
    UI:RefreshVault()
  end)
  -- Fusszeilen
  f.free = self:Font(f, 11, C.text)
  f.free:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 26, 74)
  f.free:SetWidth(590)
  f.free:SetHeight(14)
  f.buy = self:Font(f, 11, C.text)
  f.buy:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 26, 54)
  f.buy:SetWidth(590)
  f.buy:SetHeight(14)
  f.rnLabel = self:Font(f, 11, C.muted)
  f.rnLabel:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 26, 28)
  f.rnLabel:SetText(T("VT_RENAME"))
  f.rn = self:EditBox("BananaBankVaultRename", f, 190)
  f.rn:SetMaxLetters(20)
  f.rn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 130, 22)
  f.rn:SetScript("OnEditFocusGained", function() UI.vault.rnFocus = true end)
  f.rn:SetScript("OnEditFocusLost", function() UI.vault.rnFocus = false end)
  f.rn:SetScript("OnEnterPressed", function() UI.vault.rnBtn:Click() end)
  f.rnBtn = self:Button(f, 90, 20, "VT_RENAME_BTN", function()
    local v = UI.vault
    local tab = v.tabsData and v.tabsData[v.tab or 1]
    if not tab or tab.kind ~= "bag" or v.bank ~= BB:Me() then return end
    BananaBankDB.bagLabels[v.bank] = BananaBankDB.bagLabels[v.bank] or {}
    local txt = BB.Clean(v.rn:GetText() or "")
    if txt == "" then BananaBankDB.bagLabels[v.bank][tab.bag.key] = nil else BananaBankDB.bagLabels[v.bank][tab.bag.key] = txt end
    v.rn:ClearFocus()
    v.rnFocus = false
    BB:ScheduleSnapshot(1)
    -- sofort auch lokal sichtbar machen
    local snap = BananaBankDB.snaps[v.bank]
    if snap and snap.layout then
      for _, b in ipairs(snap.layout.bags or {}) do
        if b.key == tab.bag.key then b.label = txt end
      end
    end
    UI:RefreshVault()
  end, "primary")
  f.rnBtn:SetPoint("LEFT", f.rn, "RIGHT", 8, 0)
  f.show = self:Button(f, 200, 20, "VT_STOCKLIST", function()
    local S = UI.stock
    S.bank = UI.vault.bank
    S.page = 1
    UI.vault:Hide()
    UI:ShowPage("stock")
  end, "flat")
  f.show:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -26, 22)
end

function UI:OpenVault(bank, mode)
  if not bank then return end
  self:BuildVault()
  local f = self.vault
  f.bank = bank
  f.mode = mode or "cat"
  f.tab = 1
  f.scroll = 0
  f:Show()
  self:RefreshVault()
end

function UI:RefreshVault()
  local f = self.vault
  if not f or not f:IsShown() then return end
  local bank = f.bank
  local snap = BananaBankDB.snaps[bank]
  if not snap then f:Hide() return end
  local role = BB:GetBankInfo(bank)
  local roleText = role and role.role or ""
  f.title:SetText(bank .. (bank == BB:Me() and "  (" .. T("VT_YOU") .. ")" or "") .. (roleText ~= "" and ("  -  " .. roleText) or ""))
  f.sub:SetText(string.format(T("VT_SUB"), BB.GoldText and BB.GoldText(snap.gold or 0) or BB.Money(snap.gold or 0), BB.Date(snap.ts), BB.Count(snap.items)))
  if not f.mode then f.mode = "cat" end
  local tabs
  if f.mode == "cat" then tabs = catTabs(snap) else tabs = vaultTabs(snap) end
  f.tabsData = tabs
  f.modeBtn.fs:SetText(T(f.mode == "cat" and "VT_MODE_CAT" or "VT_MODE_FACH"))
  if (f.tab or 1) > getn(tabs) then f.tab = 1 end
  -- Reiter
  for i = 1, V_TABS do
    local t = f.tabs[i]
    local d = tabs[i]
    if d then
      t.idx = i
      local label
      if d.kind == "all" then label = T("VT_ALL")
      elseif d.kind == "cat" then label = BB:SubCatLabel(d.key)
      elseif d.kind == "inv" then label = T("VT_BAGS")
      else label = BB:FachName(bank, d.bag) end
      t.name:SetText(label)
      if d.kind == "cat" then
        t.free:SetText(string.format(T("VT_CAT_COUNT"), getn(d.ids), d.pieces))
        t.free:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
      elseif d.bag then
        local free, total = bagFree(d.bag)
        t.free:SetText(string.format(T("VT_FREE_OF"), free, total))
        if free == 0 then t.free:SetTextColor(1, 0.4, 0.3) else t.free:SetTextColor(0.6, 0.75, 0.6) end
      else
        t.free:SetText(string.format(T("VT_ITEMS_N"), BB.Count(snap.items)))
        t.free:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
      end
      if i == f.tab then t.bg:SetVertexColor(0.2, 0.28, 0.55, 1) else t.bg:SetVertexColor(0.08, 0.12, 0.26, 0.9) end
      t:Show()
    else
      t:Hide()
    end
  end
  -- Zellen des gewaehlten Reiters
  local tab = tabs[f.tab or 1]
  local list = {}
  if tab.kind == "all" or tab.kind == "cat" then
    local ids = {}
    if tab.kind == "cat" then
      for i = 1, getn(tab.ids) do table.insert(ids, tab.ids[i]) end
    else
      for id in pairs(snap.items) do table.insert(ids, id) end
    end
    table.sort(ids, function(a, b)
      local x, y = snap.items[a], snap.items[b]
      if (x.q or 1) ~= (y.q or 1) then return (x.q or 1) > (y.q or 1) end
      return (x.n or "") < (y.n or "")
    end)
    for i = 1, getn(ids) do list[i] = { id = ids[i], c = snap.items[ids[i]].c } end
  else
    for slot = 1, tab.bag.slots do list[slot] = tab.bag.cells[slot] or false end
  end
  local n = (tab.kind == "all" or tab.kind == "cat") and getn(list) or tab.bag.slots
  local rows = math.ceil(n / V_COLS)
  local maxScroll = math.max(0, rows - V_ROWS)
  if (f.scroll or 0) > maxScroll then f.scroll = maxScroll end
  local first = (f.scroll or 0) * V_COLS
  for i = 1, V_COLS * V_ROWS do
    local c = f.cells[i]
    local idx = first + i
    if idx > n then
      c:Hide()
      c.data = nil
    else
      c:Show()
      local d = list[idx]
      if d then
        local it = snap.items[d.id]
        c.data = d
        if it then
          c.icon:SetTexture(BB.FullTex(it.t))
          local qc = BB.QUALITY_COLOR[it.q or 1] or BB.QUALITY_COLOR[1]
          c.border:SetVertexColor(qc[1] * 0.8, qc[2] * 0.8, qc[3] * 0.8, 1)
        else
          -- seelengebunden oder noch nicht im Bestand: Platz belegt, Item nicht versendbar
          c.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
          c.border:SetVertexColor(0.5, 0.2, 0.2, 1)
        end
        c.count:SetText((d.c and d.c > 1) and d.c or "")
      else
        c.data = nil
        c.icon:SetTexture(nil)
        c.count:SetText("")
        c.border:SetVertexColor(0.12, 0.14, 0.2, 1)
      end
    end
  end
  -- Fusszeilen: freie Plaetze und Erweiterungen
  local freeAll, totalAll, parts = 0, 0, {}
  if snap.layout then
    for _, b in ipairs(snap.layout.bags or {}) do
      local free, total = bagFree(b)
      if b.key == -1 or b.key >= 5 then
        freeAll = freeAll + free
        totalAll = totalAll + total
      end
    end
  end
  if totalAll > 0 then
    f.free:SetText(string.format(T("VT_FREE_BANK"), freeAll, totalAll))
  else
    f.free:SetText(T("VT_NO_LAYOUT"))
  end
  local buy = snap.layout and snap.layout.buy
  if buy then
    if buy.have >= buy.max then
      f.buy:SetText(string.format(T("VT_BUY_FULL"), buy.have, buy.max))
    else
      local nextCost, total = BB:BankBuyTotals(buy)
      f.buy:SetText(string.format(T("VT_BUY"), buy.have, buy.max, BB.Money(nextCost), BB.Money(total)))
    end
  else
    f.buy:SetText(T("VT_BUY_UNKNOWN"))
  end
  -- Umbenennen nur fuer den eigenen Char und nur bei Bank-Faechern
  local canRename = (bank == BB:Me()) and tab.kind == "bag" and f.mode == "fach"
  if canRename then
    f.rnLabel:Show() f.rn:Show() f.rnBtn:Show()
    if not f.rnFocus then f.rn:SetText(BananaBankDB.bagLabels[bank] and BananaBankDB.bagLabels[bank][tab.bag.key] or "") end
  else
    f.rnLabel:Hide() f.rn:Hide() f.rnBtn:Hide()
  end
end

-- ------------------------------------------------------------
-- Umzug: Vorschau und Start
-- ------------------------------------------------------------
local function moveMails(g)
  local slots = (BB.MailSlots and BB:MailSlots()) or 1
  return math.ceil(getn(g.slots) / slots)
end

function UI:BuildMoveWindow()
  if self.moveWin then return end
  local f = CreateFrame("Frame", "BananaBankMove", UIParent)
  self.moveWin = f
  f:SetWidth(520)
  f:SetHeight(420)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
  f:SetFrameStrata("TOOLTIP")
  f:SetToplevel(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function() this:StartMoving() end)
  f:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
  f:SetBackdrop({
    bgFile = UI.WHITE, edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 16, edgeSize = 32,
    insets = { left = 11, right = 12, top = 12, bottom = 11 },
  })
  f:SetBackdropColor(0.015, 0.025, 0.06, 1)
  self:Solid(f, 12, 1)
  f:Hide()
  tinsert(UISpecialFrames, "BananaBankMove")
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
  local title = self:Font(f, 18, C.gold, UI.FONT_TITLE)
  title:SetPoint("TOPLEFT", f, "TOPLEFT", 26, -20)
  self:Loc(title, "MV_TITLE")
  self:GlowLine(f, -48, 20, -20)
  f.hint = self:Font(f, 10, C.muted)
  f.hint:SetPoint("TOPLEFT", f, "TOPLEFT", 26, -58)
  f.hint:SetWidth(470)
  f.hint:SetHeight(40)
  f.hint:SetJustifyV("TOP")
  f.body = self:Font(f, 11, C.text)
  f.body:SetPoint("TOPLEFT", f, "TOPLEFT", 26, -104)
  f.body:SetWidth(470)
  f.body:SetHeight(200)
  f.body:SetJustifyV("TOP")
  f.warn = self:Font(f, 11, C.orange)
  f.warn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 26, 64)
  f.warn:SetWidth(470)
  f.warn:SetHeight(40)
  f.warn:SetJustifyV("BOTTOM")
  f.go = self:Button(f, 220, 26, "MV_BTN_GO", function()
    UI.moveWin:Hide()
    BB:MoveStart()
  end, "primary")
  f.go:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -26, 22)
  f.cancel = self:Button(f, 120, 26, "MV_BTN_CANCEL", function() UI.moveWin:Hide() end, "flat")
  f.cancel:SetPoint("RIGHT", f.go, "LEFT", -10, 0)
end

function UI:RefreshMoveWindow()
  local f = self.moveWin
  if not f or not f:IsShown() then return end
  f.hint:SetText(T("MV_HINT"))
  local groups = BB:MoveBuild()
  local lines, total, stacks, over = {}, 0, 0, 0
  for i = 1, getn(groups) do
    local g = groups[i]
    local pieces, names, seen = 0, {}, {}
    for j = 1, getn(g.slots) do
      local e = g.slots[j]
      pieces = pieces + e.c
      local n = BB:ItemInfo(e.id) or "?"
      if not seen[n] and getn(names) < 5 then seen[n] = true table.insert(names, n) end
    end
    stacks = stacks + getn(g.slots)
    over = over + g.over
    total = total + moveMails(g)
    table.insert(lines, string.format(T("MV_LINE"), g.to, getn(g.slots), pieces, moveMails(g)))
    table.insert(lines, "   |cff9a9cb3" .. table.concat(names, ", ") .. (getn(g.slots) > getn(names) and " ..." or "") .. "|r")
  end
  if getn(groups) == 0 then
    f.body:SetText(T("MV_NONE_HERE"))
  else
    f.body:SetText(table.concat(lines, "\n"))
  end
  local warn = {}
  if not BB.mailOpen then table.insert(warn, T("MV_NEED_MAIL")) end
  local open = BB.OpenRequestCount and BB:OpenRequestCount() or 0
  if open > 0 then table.insert(warn, string.format(T("MV_OPEN_REQ"), open)) end
  if over > 0 then table.insert(warn, string.format(T("MV_LEFT"), over)) end
  if getn(groups) > 0 then table.insert(warn, string.format(T("MV_COST"), total, BB.Money(total * 30))) end
  f.warn:SetText(table.concat(warn, "\n"))
  f.go:SetOn(BB.mailOpen and getn(groups) > 0 and not BB.prep and not BB.queue)
end

function UI:OpenMoveWindow()
  self:BuildMoveWindow()
  self.moveWin:Show()
  self:RefreshMoveWindow()
end

-- ------------------------------------------------------------
-- Knopf "Bank-Uebersicht" am Bank-Fenster (nur Bank-Chars): oeffnet den Inhalt nach Kategorien
-- ------------------------------------------------------------
function UI:BuildBankOverview()
  if self.bankBtn then return end
  local f = CreateFrame("Button", "BananaBankBankOverview", UIParent)
  self.bankBtn = f
  f:SetWidth(172)
  f:SetHeight(24)
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function() this:StartMoving() end)
  f:SetScript("OnDragStop", function()
    this:StopMovingOrSizing()
    local x, y = this:GetLeft(), this:GetBottom()
    if x and y then BananaBankDB.bankBtnPos = { x = x, y = y } end
  end)
  f:SetBackdrop({
    bgFile = UI.WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = false, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  f:SetBackdropColor(0.03, 0.045, 0.11, 0.97)
  f:SetBackdropBorderColor(C.brass[1], C.brass[2], C.brass[3], 1)
  f.icon = f:CreateTexture(nil, "OVERLAY")
  f.icon:SetTexture(UI.MEDIA .. "Logo64")
  f.icon:SetWidth(18)
  f.icon:SetHeight(18)
  f.icon:SetPoint("LEFT", f, "LEFT", 5, 0)
  f.t = self:Font(f, 11, C.gold, UI.FONT_TITLE)
  f.t:SetPoint("LEFT", f.icon, "RIGHT", 5, 0)
  f:SetScript("OnEnter", function()
    this:SetBackdropBorderColor(C.gold[1], C.gold[2], C.gold[3], 1)
    GameTooltip:SetOwner(this, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(T("VT_OVERVIEW_TT"), 1, 1, 1)
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function()
    this:SetBackdropBorderColor(C.brass[1], C.brass[2], C.brass[3], 1)
    GameTooltip:Hide()
  end)
  f:SetScript("OnClick", function()
    local me = BB:Me()
    if not BananaBankDB.snaps[me] then BB:UpdateSnapshot(false, false) end
    UI:OpenVault(me, "cat")
  end)
  f:Hide()
end

function UI:ShowBankOverview()
  if not BB:IsBank() then return end
  self:BuildBankOverview()
  local f = self.bankBtn
  f.t:SetText(T("VT_OVERVIEW"))
  f:ClearAllPoints()
  local pos = BananaBankDB.bankBtnPos
  if pos and pos.x and pos.y then
    f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y)
  elseif BankFrame then
    f:SetPoint("BOTTOMLEFT", BankFrame, "TOPLEFT", 70, -8)
  else
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 90, -60)
  end
  f:Show()
end

function UI:HideBankOverview()
  if self.bankBtn then self.bankBtn:Hide() end
end
