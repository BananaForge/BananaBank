-- Banana-Addons: gemeinsame Kompatibilitaetsschicht fuer den OctoWoW-Forever-Client (Lua 5.1, moderne API)
-- Wird als ERSTE Datei geladen. Im 1.12er Client macht sie nichts.
-- Prinzip: der 1.12-Code bleibt, fehlende Alt-Funktionen werden nachgebildet. Blizzard-Funktionen,
-- die es noch gibt (CreateFrame, getglobal, PlaySound, GetInboxItem), werden NICHT ueberschrieben
-- (das wuerde Blizzards eigenen Code "tainten"); stattdessen nutzt der BananaBank-Code die
-- Namen BBCreateFrame, BBGetGlobal, BBPlaySound, BBGetInboxItem, die hier (bzw. im 1.12er Client
-- als einfache Durchreicher) definiert sind.
-- Vorlage ist BananaBank/Compat_Forever.lua; tools/sync_addons.py kopiert sie in alle anderen Addon-Ordner.

local G = _G or getfenv(0)

-- im 1.12er Client (kein C_ChatInfo): nur die Durchreicher anlegen und fertig
-- Forever-Client erkennen: moderne API UND Interface-Nummer > 12000 (ein 1.12er Client, der C_ChatInfo mitbringt, zaehlt nicht)
local function isForeverClient()
  if not G.C_ChatInfo then return false end
  if type(G.GetBuildInfo) ~= "function" then return true end
  local _, _, _, iface = G.GetBuildInfo()
  return (tonumber(iface) or 0) > 12000
end
if not isForeverClient() then
  if G.BBCompat112 then return end   -- schon von einem anderen Banana-Addon angelegt (gleiche Datei)
  G.BBCompat112 = "0.8.3"
  -- eine aeltere Kopie in einem anderen Addon-Ordner kann diesen Client faelschlich als Forever erkannt haben: zuruecknehmen
  G.BB_FOREVER = nil
  G.BBScaled, G.BBScaleValue, G.BBApplyScale = nil, nil, nil
  G.BBCreateFrame = G.CreateFrame
  G.BBGetGlobal = G.getglobal
  G.BBPlaySound = G.PlaySound
  G.BBGetInboxItem = G.GetInboxItem
  G.BBgfind = string.gfind
  G.BBGuildRosterInfo = G.GetGuildRosterInfo
  G.BBFauxScroll = function(h, fn) return G.FauxScrollFrame_OnVerticalScroll(h, fn) end
  G.BBClickMail = function(i) if i then return G.ClickSendMailItemButton(i) end return G.ClickSendMailItemButton() end
  G.BBMailTab = function(i) if G.MailFrameTab_OnClick then return G.MailFrameTab_OnClick(i) end end
  -- Protokoll und /bbfe auch im 1.12er Client (gleiche Fehlersuche wie in Forever)
  local logt = {}
  G.BBFLog = function(s)
    local n = table.getn(logt) + 1
    logt[n] = date("%H:%M:%S") .. " " .. tostring(s)
    if n > 300 then table.remove(logt, 1) end
  end
  local win, edit
  G.SLASH_BBFE1 = "/bbfe"
  G.SlashCmdList["BBFE"] = function(msg)
    if msg == "clear" then logt = {} return end
    if not win then
      win = CreateFrame("Frame", "BananaBankLogWin", UIParent)
      win:SetWidth(620) win:SetHeight(440)
      win:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
      win:SetFrameStrata("DIALOG") win:EnableMouse(true)
      win:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 } })
      local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
      close:SetPoint("TOPRIGHT", win, "TOPRIGHT", -4, -4)
      local sc = CreateFrame("ScrollFrame", "BananaBankLogScroll", win, "UIPanelScrollFrameTemplate")
      sc:SetPoint("TOPLEFT", win, "TOPLEFT", 18, -30)
      sc:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -34, 18)
      edit = CreateFrame("EditBox", "BananaBankLogEdit", sc)
      edit:SetMultiLine(true) edit:SetAutoFocus(false)
      edit:SetFontObject(ChatFontNormal)
      edit:SetWidth(560) edit:SetHeight(400)
      sc:SetScrollChild(edit)
      edit:SetScript("OnEscapePressed", function() win:Hide() end)
    end
    local text = "== Banana-Addons Protokoll (1.12er Client) ==\n" .. table.concat(logt, "\n")
    edit:SetText(text)
    win:Show()
  end
  return
end

-- Mehrere Banana-Addons (BananaBank, BananaGuild) liefern dieselbe Datei mit: die zuerst geladene Kopie gilt, alle anderen tun nichts.
if rawget(G, "BB_FOREVER") then return end

BananaForever = { version = "0.8.3", errors = {}, skipped = {}, log = {} }
local FE = BananaForever
G.BB_FOREVER = true

local function flog(s)
  local n = table.getn(FE.log) + 1
  FE.log[n] = (date and date("%H:%M:%S") or "") .. " " .. tostring(s)
  if n > 300 then table.remove(FE.log, 1) end
end
G.BBFLog = flog   -- Protokoll fuer /bbfe (im 1.12er Client leere Funktion)

-- ---------------------------------------------------------------- Lua 5.0 -> 5.1
-- WICHTIG: nur schreiben, wenn der Name fehlt. Jede Zuweisung an ein vorhandenes Global (tinsert, format, floor ...)
-- oder an table/string/math wuerde es als "von BananaBank" markieren und Blizzards eigenen Code tainten.
local function setIfNil(name, v) if rawget(G, name) == nil then G[name] = v end end
if not table.getn then table.getn = function(t) local n = 0 while t[n + 1] ~= nil do n = n + 1 end return n end end
if not math.mod then math.mod = math.fmod end
-- string.gfind ist im Forever-Client eine Fehler-Attrappe ("renamed to string.gmatch"): eigener Name
G.BBgfind = string.gmatch
setIfNil("getn", table.getn)
setIfNil("tinsert", table.insert)
setIfNil("tremove", table.remove)
setIfNil("mod", function(a, b) return a - math.floor(a / b) * b end)
setIfNil("strlen", string.len)
setIfNil("strsub", string.sub)
setIfNil("strfind", string.find)
setIfNil("strlower", string.lower)
setIfNil("strupper", string.upper)
setIfNil("gsub", string.gsub)
setIfNil("format", string.format)
setIfNil("floor", math.floor)
setIfNil("getglobal", function(n) return G[n] end)
setIfNil("setglobal", function(n, v) G[n] = v end)

local function shim(name, fn)
  if rawget(G, name) == nil then G[name] = fn end
end

-- ---------------------------------------------------------------- Handler: this / event / arg1..arg9
local saveThis, saveEvent
local function setArgs(self, ev, a1, a2, a3, a4, a5, a6, a7, a8, a9)
  G.this = self
  G.event = ev
  G.arg1, G.arg2, G.arg3, G.arg4, G.arg5, G.arg6, G.arg7, G.arg8, G.arg9 = a1, a2, a3, a4, a5, a6, a7, a8, a9
end

-- Ereignisse des alten Clients, die es in Forever unter anderem Namen gibt: wird das alte Ereignis abgelehnt, hoert der Frame auf das
-- neue; der Handler bekommt dann weiter den ALTEN Namen (event == "RAID_ROSTER_UPDATE"), je alter Name einmal.
local EVENT_ALIAS = {
  RAID_ROSTER_UPDATE = "GROUP_ROSTER_UPDATE",
  PARTY_MEMBERS_CHANGED = "GROUP_ROSTER_UPDATE",
}

local function wrapHandler(name, fn)
  if type(fn) ~= "function" then return fn end
  if name == "OnEvent" then
    local run
    local function dispatch(self, ev, a1, a2, a3, a4, a5, a6, a7, a8, a9)
      local map = rawget(self, "__bbalias")
      local olds = map and map[ev]
      if olds then
        for i = 1, table.getn(olds) do run(self, olds[i], a1, a2, a3, a4, a5, a6, a7, a8, a9) end
        return
      end
      return run(self, ev, a1, a2, a3, a4, a5, a6, a7, a8, a9)
    end
    run = function(self, ev, a1, a2, a3, a4, a5, a6, a7, a8, a9)
      -- Im Kampf/Bossbegegnungen sind Chat- und Addon-Texte "geheime Werte": damit kann Addon-Code nicht rechnen
      -- (string.sub & Co. werfen Fehler). Solche Ereignisse ueberspringen.
      local sec = G.issecretvalue
      if sec and (sec(a1) or sec(a2) or sec(a3) or sec(a4)) then return end
      local ot, oe = G.this, G.event
      local o1, o2, o3, o4 = G.arg1, G.arg2, G.arg3, G.arg4
      setArgs(self, ev, a1, a2, a3, a4, a5, a6, a7, a8, a9)
      fn(self, ev, a1, a2, a3, a4, a5)
      G.this, G.event = ot, oe
      G.arg1, G.arg2, G.arg3, G.arg4 = o1, o2, o3, o4
    end
    return dispatch
  elseif name == "OnUpdate" then
    return function(self, elapsed)
      local ot, o1 = G.this, G.arg1
      G.this = self
      G.arg1 = elapsed
      fn(self, elapsed)
      G.this, G.arg1 = ot, o1
    end
  else
    return function(self, a1, a2, a3, a4)
      local ot, o1, o2, o3, o4 = G.this, G.arg1, G.arg2, G.arg3, G.arg4
      G.this = self
      G.arg1, G.arg2, G.arg3, G.arg4 = a1, a2, a3, a4
      local r1, r2 = fn(self, a1, a2, a3, a4)
      G.this, G.arg1, G.arg2, G.arg3, G.arg4 = ot, o1, o2, o3, o4
      return r1, r2
    end
  end
end

-- ---------------------------------------------------------------- Frames
local LAYERS = { BACKGROUND = "BACKGROUND", BORDER = "BORDER", ARTWORK = "ARTWORK", OVERLAY = "OVERLAY", HIGHLIGHT = "HIGHLIGHT" }
local LAYER_MAP = { LOW = "BACKGROUND", MEDIUM = "ARTWORK", HIGH = "OVERLAY", DIALOG = "OVERLAY", TOOLTIP = "OVERLAY" }
local function fixLayer(l)
  if l == nil or LAYERS[l] then return l end
  return LAYER_MAP[l] or "ARTWORK"
end

local function patchTexture(t)
  if type(t) ~= "table" or rawget(t, "__bbpatched") then return t end
  if not pcall(rawset, t, "__bbpatched", true) then return t end
  if t.SetGradient and G.CreateColor then
    rawset(t, "SetGradientAlpha", function(self, orient, r1, g1, b1, a1, r2, g2, b2, a2)
      self:SetGradient(orient, G.CreateColor(r1, g1, b1, a1), G.CreateColor(r2, g2, b2, a2))
    end)
  end
  if t.SetColorTexture and t.SetTexture then
    local oTex = t.SetTexture
    -- 1.12: SetTexture(r, g, b, a) setzt eine Farbe; Forever: SetColorTexture
    rawset(t, "SetTexture", function(self, a, b, c, d)
      if type(a) == "number" and type(b) == "number" and type(c) == "number" then return self:SetColorTexture(a, b, c, d or 1) end
      return oTex(self, a, b, c, d)
    end)
  end
  return t
end

local patch
local function patchFrame(f)
  if type(f) ~= "table" or rawget(f, "__bbpatched") or not f.SetScript then return f end
  if not pcall(rawset, f, "__bbpatched", true) then return f end
  local oSet, oHook, oGet = f.SetScript, f.HookScript, f.GetScript
  local wrapped = {}
  rawset(f, "SetScript", function(self, name, fn)
    local w = wrapHandler(name, fn)
    wrapped[name] = fn and w or nil
    return oSet(self, name, w)
  end)
  if oHook then
    rawset(f, "HookScript", function(self, name, fn) return oHook(self, name, wrapHandler(name, fn)) end)
  end
  if oGet then
    -- die 1.12-Schreibweise frame:GetScript("OnClick")() setzt this auf den Frame
    rawset(f, "GetScript", function(self, name)
      local w = wrapped[name]
      if w then return function(a1, a2, a3, a4) return w(self, a1, a2, a3, a4) end end
      return oGet(self, name)
    end)
  end
  -- unbekannte Ereignisse (im alten Client gueltig) nicht als Fehler werfen
  if f.RegisterEvent then
    local oReg = f.RegisterEvent
    rawset(f, "RegisterEvent", function(self, ev)
      local ok = pcall(oReg, self, ev)
      if not ok then
        local al = EVENT_ALIAS[ev]
        if al and pcall(oReg, self, al) then
          local map = rawget(self, "__bbalias")
          if not map then map = {} rawset(self, "__bbalias", map) end
          local l = map[al]
          if not l then l = {} map[al] = l end
          l[table.getn(l) + 1] = ev
          flog("Ereignis " .. tostring(ev) .. " -> " .. al)
        else
          FE.skipped[ev] = true flog("Ereignis nicht vorhanden: " .. tostring(ev))
        end
      end
    end)
  end
  if f.SetBagItem and f.NumLines then
    local oBag = f.SetBagItem
    rawset(f, "SetBagItem", function(self, bag, slot) return oBag(self, FE.RealBag and FE.RealBag(bag) or bag, slot) end)
  end
  if f.CreateTexture then
    local oTex = f.CreateTexture
    rawset(f, "CreateTexture", function(self, name, layer, a, b)
      return patchTexture(oTex(self, name, fixLayer(layer), a, b))
    end)
  end
  if f.CreateFontString then
    local oFs = f.CreateFontString
    rawset(f, "CreateFontString", function(self, name, layer, a)
      return oFs(self, name, fixLayer(layer), a)
    end)
  end
  return f
end
patch = patchFrame

local origCreateFrame = G.CreateFrame
local NOBACKDROP = { GameTooltip = true, Texture = true, FontString = true, Model = true, Cooldown = true }
function G.BBCreateFrame(ftype, name, parent, template, id)
  local tpl = template
  if not NOBACKDROP[ftype or ""] then
    if tpl == nil or tpl == "" then tpl = "BackdropTemplate"
    elseif not string.find(tpl, "BackdropTemplate", 1, true) then tpl = tpl .. ",BackdropTemplate" end
  end
  local ok, f = pcall(origCreateFrame, ftype, name, parent, tpl, id)
  if not ok then
    ok, f = pcall(origCreateFrame, ftype, name, parent, template, id)
    if not ok then error(f, 2) end
  end
  f = patchFrame(f)
  if G.BBFrameHook and (ftype == "Button" or ftype == "CheckButton") then pcall(G.BBFrameHook, f, name) end
  local sd = name and parent == G.UIParent and G.BBScaled[name]
  if sd and f.SetScale then
    f:SetScale(G.BBScaleValue(sd ~= 1 and sd or nil))
    if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  end
  return f
end

-- Fenster-Skalierung (nur Forever): Standard 125 %, /bb scale bzw. /bgd scale <0.8-1.6>
-- Wert = Name der gespeicherten Variable, aus der uiScale gelesen wird (1 = BananaBankDB).
-- Nur Top-Level-Dialoge an UIParent; keine Toasts, Menues, Tracker oder an Blizzard-Fenster angedockte Fenster.
local BBDB, BGDB, BCDB = "BananaBankDB", "BananaGuildDB", "BananaCraftDB"
local SCALED = {
  BananaBankFrame=BBDB, BananaBankExport=BBDB, BananaBankThanks=BBDB, BananaBankAHSell=BBDB, BananaBankInfoEditor=BBDB,
  BananaBankSaleImport=BBDB, BananaBankNotifyList=BBDB, BananaBankVault=BBDB, BananaBankMove=BBDB, BananaBankHelp=BBDB,
  BananaBankGzTexts=BBDB, BananaBankLotse=BBDB, BananaBankSendOverview=BBDB, BananaBankPay=BBDB, BananaBankPriceDialog=BBDB,
  BananaBankQuestEditor=BBDB, BananaBankGoldGoals=BBDB, BananaBankIconPicker=BBDB, BananaBankCloseDlg=BBDB,
  BananaBankSettings=BBDB, BananaBankBookDlg=BBDB, BananaBankDayWindow=BBDB, BananaBankMemberFrame=BBDB, BananaBankTotalsFrame=BBDB,
  BananaGuildFrame=BGDB, BananaGuildSupport=BGDB, BananaGuildInactiveWin=BGDB, BananaGuildNoteWin=BGDB,
  BananaGuildPromoWin=BGDB, BananaGuildChangeWin=BGDB, BananaGuildRaidAdd=BGDB, BananaGuildRaiderWin=BGDB,
  BananaGuildStandWin=BGDB, BananaGuildStatsWin=BGDB,
  -- BananaCraft
  BCRAFT_BrowserFrame=BCDB, BCRAFT_RecipePopup=BCDB, BCRAFT_SettingsFrame=BCDB,
  BCRAFT_ExportFrame=BCDB, BCRAFT_AltFrame=BCDB, BCRAFT_ThanksFrame=BCDB,
}
G.BBScaled = SCALED
-- dbname optional (Standard BananaBankDB); ungueltige/fehlende Werte -> 1.25
function G.BBScaleValue(dbname)
  local db = G[dbname or BBDB]
  local v = type(db) == "table" and tonumber(db.uiScale)
  if not v or v < 0.5 or v > 2 then v = 1.25 end
  return v
end
function G.BBApplyScale(dbname)
  for n, d in pairs(SCALED) do
    local fr = G[n]
    if type(fr) == "table" and fr.SetScale and (not dbname or d == dbname or (d == 1 and dbname == BBDB)) then
      fr:SetScale(G.BBScaleValue(d == 1 and BBDB or d))
    end
  end
  return G.BBScaleValue(dbname)
end

local OWN = { "BananaBank", "BananaGuild", "BananaLoot", "BananaPresence", "BananaActivity", "BB" }
function G.BBGetGlobal(name)
  -- 1.12: SendMailItemButton1..; Forever: SendMailAttachment1..12
  if type(name) == "string" then
    local n = tonumber(string.sub(name, 19))
    if string.sub(name, 1, 18) == "SendMailItemButton" and n then return G["SendMailAttachment" .. n] end
  end
  local o = G[name]
  if type(o) == "table" and type(name) == "string" and o.SetScript then
    for i = 1, table.getn(OWN) do
      if string.sub(name, 1, string.len(OWN[i])) == OWN[i] then patchFrame(o) break end
    end
  end
  return o
end

-- 1.12: FauxScrollFrame_OnVerticalScroll(itemHeight, updateFunction) nutzt this/arg1; Forever: (self, offset, itemHeight, updateFunction)
function G.BBFauxScroll(itemHeight, updateFunction)
  return G.FauxScrollFrame_OnVerticalScroll(G.this, G.arg1, itemHeight, updateFunction)
end

function G.BBPlaySound(s)
  if type(s) == "number" then pcall(G.PlaySound, s) end
end

-- ---------------------------------------------------------------- Addon-Nachrichten
local registered = {}
local function registerPrefix(p)
  if registered[p] then return end
  registered[p] = true
  pcall(C_ChatInfo.RegisterAddonMessagePrefix, p)
end
registerPrefix("BBNK")   -- BananaBank
registerPrefix("BGLD")   -- BananaPresence / BananaActivity

shim("SendAddonMessage", function(prefix, msg, channel, target)
  registerPrefix(prefix)
  local ok, res = pcall(C_ChatInfo.SendAddonMessage, prefix, msg, channel, target)
  if not ok then flog("SendAddonMessage Fehler: " .. tostring(res)) end
  return ok and res
end)

-- ---------------------------------------------------------------- Gilde
-- Forever liefert die Namen mit "-Realm"; die Banana-Addons rechnen mit dem blossen Namen
function G.BBGuildRosterInfo(i)
  local name, rank, rankIndex, level, class, zone, note, officernote, online, status, classFile = G.GetGuildRosterInfo(i)
  if name then name = string.gsub(name, "%-.*$", "") end
  return name, rank, rankIndex, level, class, zone, note, officernote, online, status, classFile
end
shim("GuildRoster", function() if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end end)

-- ---------------------------------------------------------------- Taschen / Items
-- BananaBank rechnet weiter mit den 1.12-Nummern: Taschen 0-4, -1 = Bank, 5-10 = Bankfaecher.
-- In Forever heisst das: -1 -> Bank-Tab 6 ("Turtle bank"), Fach k (5..12) -> Tab k+2 (7..14). Der echte
-- Reagenzien-Platz 5 und der Schluesselbund -1 werden von BananaBank nicht benutzt.
local C = C_Container
local function R(bag)
  if bag == -1 then return 6 end
  if bag and bag >= 5 and bag <= 12 then return bag + 2 end
  return bag
end
FE.RealBag = R
shim("GetContainerNumSlots", function(bag) return C and C.GetContainerNumSlots(R(bag)) or 0 end)
shim("GetContainerItemLink", function(bag, slot) return C and C.GetContainerItemLink(R(bag), slot) end)
shim("GetContainerItemInfo", function(bag, slot)
  local i = C and C.GetContainerItemInfo(R(bag), slot)
  if not i then return nil end
  -- 1.12: Textur, Anzahl, gesperrt, Qualitaet, lesbar
  return i.iconFileID, i.stackCount, i.isLocked, i.quality, i.isReadable, i.hasLoot, i.hyperlink
end)
shim("PickupContainerItem", function(bag, slot) return C.PickupContainerItem(R(bag), slot) end)
shim("SplitContainerItem", function(bag, slot, n) return C.SplitContainerItem(R(bag), slot, n) end)
shim("UseContainerItem", function(bag, slot, a, b) return C.UseContainerItem(R(bag), slot, a, b) end)
-- Name des eingesetzten Bank-Fachs: aus dem Gegenstand im Inventarplatz der Tasche (sonst leer)
shim("GetBagName", function(bag)
  local real = R(bag)
  if real >= 7 then
    local okInv, inv = pcall(C.ContainerIDToInventoryID, real)
    if okInv and inv then
      local link = G.GetInventoryItemLink and G.GetInventoryItemLink("player", inv)
      if link then
        local name = string.match and string.match(link, "%[(.-)%]")
        if name then return name end
        local id = tonumber(string.match and string.match(link, "item:(%d+)") or "")
        if id then return C_Item.GetItemNameByID(id) end
      end
    end
    return nil
  end
  return C and C.GetBagName(real)
end)
-- Bank-Fach-Plaetze: Forever hat Bank-Tabs; Tab 1 ist die Bank selbst, jeder weitere ein Fach
local CHAR = 0
shim("GetNumBankSlots", function()
  local ok, n = pcall(C_Bank.FetchNumPurchasedBankTabs, CHAR)
  n = (ok and tonumber(n)) or 1
  return math.max(0, n - 1), false
end)
shim("GetBankSlotCost", function()
  local ok, d = pcall(C_Bank.FetchNextPurchasableBankTabData, CHAR)
  return (ok and type(d) == "table" and d.tabCost) or 0
end)
-- 1.12: Name, Link, Qualitaet, Mindeststufe, Typ, Untertyp, Stapelgroesse, Platz, Textur (9 Werte, ohne Gegenstandsstufe).
-- Forever schiebt die Gegenstandsstufe als 4. Wert ein: herausnehmen, damit alle Positionen im Code stimmen.
shim("GetItemInfo", function(a)
  local name, link, q, ilvl, minLevel, itype, sub, stack, equip, tex = C_Item.GetItemInfo(a)
  if not name then return nil end
  return name, link, q, minLevel, itype, sub, stack, equip, tex
end)
shim("GetItemCount", function(a, b, c) return C_Item.GetItemCount(a, b, c) end)

-- ---------------------------------------------------------------- Post
-- 1.12: name, textur, anzahl, qualitaet, nutzbar; Forever: name, itemID, textur, anzahl, qualitaet, nutzbar
function G.BBGetInboxItem(index, j)
  local name, id, tex, count, quality, usable = G.GetInboxItem(index, j or 1)
  return name, tex, count, quality, usable
end

-- Anhang einlegen: Forever braucht den Anhangsplatz (1..12), 1.12 kennt nur einen
function G.BBClickMail(index)
  return G.ClickSendMailItemButton(index or 1)
end
-- Reiter "Senden" des Postfensters
function G.BBMailTab(i)
  local tab = G["MailFrameTab" .. tostring(i)]
  if tab and tab.Click then tab:Click() end
  -- wechselt das Fenster nicht, die Blizzard-Funktion mit dem Reiter aufrufen
  if i == 2 and tab and G.SendMailFrame and G.SendMailFrame.IsShown and not G.SendMailFrame:IsShown() and G.MailFrameTab_OnClick then
    pcall(G.MailFrameTab_OnClick, tab, 2)
  end
  flog("Reiter " .. tostring(i) .. ": SendMailFrame sichtbar = " .. tostring(G.SendMailFrame and G.SendMailFrame:IsShown()))
end

-- ---------------------------------------------------------------- Sonstiges
shim("GetAddOnMetadata", function(addon, field)
  if C_AddOns and C_AddOns.GetAddOnMetadata then return C_AddOns.GetAddOnMetadata(addon, field) end
end)
shim("IsAddOnLoaded", function(addon) return C_AddOns and C_AddOns.IsAddOnLoaded(addon) end)
shim("CursorHasItem", function() return G.GetCursorInfo and G.GetCursorInfo() == "item" end)

-- ---------------------------------------------------------------- Ereignisse fuer die Fehlersuche (Post, blockierte Aktionen)
do
  local logEvents = { "MAIL_SHOW", "MAIL_CLOSED", "MAIL_SEND_SUCCESS", "MAIL_FAILED", "MAIL_SEND_INFO_UPDATE",
    "UI_ERROR_MESSAGE", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN",
    "TRADE_SHOW", "TRADE_CLOSED", "TRADE_ACCEPT_UPDATE", "UI_INFO_MESSAGE",
    "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_UPDATED",
    "ITEM_SEARCH_RESULTS_UPDATED", "REPLICATE_ITEM_LIST_UPDATE", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY",
    "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", "AUCTION_HOUSE_SHOW_ERROR", "OWNED_AUCTIONS_UPDATED" }
  local ef = origCreateFrame("Frame")
  for i = 1, table.getn(logEvents) do pcall(ef.RegisterEvent, ef, logEvents[i]) end
  ef:SetScript("OnEvent", function(self, ev, a1, a2, a3)
    if string.find(ev, "AUCTION", 1, true) or string.find(ev, "SEARCH_RESULTS", 1, true) or string.find(ev, "REPLICATE", 1, true) then
      flog("EVENT " .. ev .. ": " .. tostring(a1) .. ", " .. tostring(a2))
      if FE.ahTest then FE.ahTest(ev, a1) end
    elseif ev == "UI_INFO_MESSAGE" then
      if G.BananaBank and G.BananaBank.trade then flog("EVENT UI_INFO_MESSAGE: " .. tostring(a1) .. " | " .. tostring(a2)) end
    elseif ev == "UI_ERROR_MESSAGE" then
      -- nur waehrend Post/Lieferung protokollieren, sonst fuellen Zauber-Meldungen ("Spell is not ready") das Protokoll
      local mailOpen = G.MailFrame and G.MailFrame.IsShown and G.MailFrame:IsShown()
      local active = G.BananaBank and G.BananaBank.prep
      if mailOpen or active then flog("EVENT " .. ev .. ": " .. tostring(a1) .. " | " .. tostring(a2)) end
    else flog("EVENT " .. ev .. ": " .. tostring(a1) .. ", " .. tostring(a2)) end
  end)
end

-- ---------------------------------------------------------------- Fehler sammeln (/bbfe)
local function isOurs(msg)
  msg = tostring(msg or "")
  return string.find(msg, "BananaBank", 1, true) or string.find(msg, "BananaForever", 1, true)
         or string.find(msg, "BananaPresence", 1, true) or string.find(msg, "BananaActivity", 1, true)
         or string.find(msg, "BananaGuild", 1, true) or string.find(msg, "BananaLoot", 1, true) or string.find(msg, "BananaCraft", 1, true)
end
if G.seterrorhandler and G.geterrorhandler then
  local prev = G.geterrorhandler()
  G.seterrorhandler(function(msg)
    if isOurs(msg) then
      msg = tostring(msg)
      local key = string.sub(msg, 1, 300)
      local e = FE.errors[key]
      if e then e.n = e.n + 1 else FE.errors[key] = { n = 1, msg = msg, t = date and date("%H:%M:%S") or "" } end
    end
    if prev then return prev(msg) end
  end)
end

local win, edit
local function showText(text)
  if not win then
    local ok, f = pcall(origCreateFrame, "Frame", "BananaForeverErrWin", UIParent, "BackdropTemplate")
    win = ok and f or origCreateFrame("Frame", "BananaForeverErrWin", UIParent)
    win:SetWidth(640) win:SetHeight(460) win:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    win:SetFrameStrata("DIALOG") win:EnableMouse(true)
    if win.SetBackdrop then
      win:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 } })
    end
    local okc, cb = pcall(origCreateFrame, "Button", nil, win, "UIPanelCloseButton")
    if okc and cb then cb:SetPoint("TOPRIGHT", win, "TOPRIGHT", -4, -4) end
    local oks, sc = pcall(origCreateFrame, "ScrollFrame", "BananaForeverErrScroll", win, "UIPanelScrollFrameTemplate")
    local parent = (oks and sc) or win
    if oks and sc then sc:SetPoint("TOPLEFT", win, "TOPLEFT", 18, -34) sc:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -34, 18) end
    edit = origCreateFrame("EditBox", "BananaForeverErrEdit", parent)
    edit:SetMultiLine(true) edit:SetAutoFocus(false)
    if G.ChatFontNormal then edit:SetFontObject(G.ChatFontNormal) end
    edit:SetWidth(580) edit:SetHeight(400)
    if oks and sc then sc:SetScrollChild(edit) else edit:SetPoint("TOPLEFT", win, "TOPLEFT", 18, -34) end
    edit:SetScript("OnEscapePressed", function() win:Hide() end)
  end
  local _, nl = string.gsub(text, "\n", "\n")
  edit:SetHeight(math.max(400, (nl + 2) * 14))
  edit:SetText(text)
  win:Show()
end

FE.ShowText = showText   -- fuer die Diagnose-Befehle anderer Banana-Addons (/blfe, /bgfe)

local function report()
  local out = { "== BananaForever " .. FE.version .. " Fehlerbericht ==" }
  local keys, n = {}, 0
  for k, e in pairs(FE.errors) do n = n + 1 keys[n] = e end
  table.sort(keys, function(a, b) return a.t < b.t end)
  out[table.getn(out) + 1] = n .. " verschiedene Fehler:"
  for i = 1, n do
    out[table.getn(out) + 1] = "[" .. keys[i].t .. "] x" .. keys[i].n .. "  " .. keys[i].msg
  end
  local sk = {}
  for ev in pairs(FE.skipped) do sk[table.getn(sk) + 1] = ev end
  out[table.getn(out) + 1] = ""
  out[table.getn(out) + 1] = "uebersprungene Ereignisse: " .. (table.getn(sk) > 0 and table.concat(sk, ", ") or "keine")
  out[table.getn(out) + 1] = ""
  out[table.getn(out) + 1] = "-- Protokoll --"
  for i = 1, table.getn(FE.log) do out[table.getn(out) + 1] = FE.log[i] end
  return table.concat(out, "\n")
end
FE.Report = report

-- ---------------------------------------------------------------- Diagnose fuer Bank/Taschen/Post (nur lesen)
local function dump(v, depth)
  if type(v) ~= "table" then return tostring(v) end
  if (depth or 0) <= 0 then return "{...}" end
  local keys, n = {}, 0
  for k in pairs(v) do n = n + 1 keys[n] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  local parts = {}
  for i = 1, math.min(n, 30) do parts[i] = tostring(keys[i]) .. "=" .. dump(v[keys[i]], (depth or 1) - 1) end
  return "{" .. table.concat(parts, ", ") .. (n > 30 and ", ..." or "") .. "}"
end
local function packed(t)
  local maxn = 0
  for k in pairs(t) do if type(k) == "number" and k > maxn then maxn = k end end
  local parts = {}
  for i = 1, math.min(maxn, 16) do
    local v = t[i]
    local d = type(v)
    if d == "table" then d = dump(v, 2) elseif d == "string" then d = '"' .. string.sub(v, 1, 40) .. '"' else d = tostring(v) end
    parts[i] = d
  end
  return maxn .. " Werte: " .. table.concat(parts, " | ")
end
local function call(name, a, b)
  local f = G[name]
  if type(f) ~= "function" then return name .. ": fehlt" end
  return name .. ": " .. packed({ pcall(f, a, b) })
end
local function enumList(e)
  if type(e) ~= "table" then return "fehlt" end
  local keys, n = {}, 0
  for k, v in pairs(e) do n = n + 1 keys[n] = tostring(k) .. "=" .. tostring(v) end
  table.sort(keys)
  return table.concat(keys, ", ")
end

local function diagBank()
  local o = { "== Bank/Taschen-Diagnose " .. (date and date("%H:%M:%S") or "") .. " ==" }
  local function add(x) o[table.getn(o) + 1] = x end
  add("BankFrame sichtbar: " .. tostring(G.BankFrame and G.BankFrame:IsShown()) .. "   (am offenen Bank-Fenster ausfuehren!)")
  add("Enum.BagIndex: " .. enumList(Enum and Enum.BagIndex))
  add("Enum.BankType: " .. enumList(Enum and Enum.BankType))
  add("")
  add("-- Container-Plaetze (ID: Plaetze, Name, belegt) --")
  for bag = -3, 20 do
    local okn, n = pcall(C_Container.GetContainerNumSlots, bag)
    local okname, name = pcall(C_Container.GetBagName, bag)
    if (okn and n and n > 0) or (okname and name) then
      local used = 0
      for slot = 1, (okn and n or 0) do
        local okl, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if okl and info then used = used + 1 end
      end
      add(bag .. ": " .. tostring(n) .. " Plaetze, Name " .. tostring(name) .. ", belegt " .. used)
    end
  end
  add("")
  add("-- C_Bank --")
  for _, t in ipairs({ "Character", "Account", "Guild" }) do
    local tv = Enum and Enum.BankType and Enum.BankType[t]
    if tv ~= nil then
      add(t .. " (" .. tostring(tv) .. "): CanViewBank " .. packed({ pcall(C_Bank.CanViewBank, tv) }))
      add("   FetchNumPurchasedBankTabs " .. packed({ pcall(C_Bank.FetchNumPurchasedBankTabs, tv) }))
      add("   FetchPurchasedBankTabIDs " .. packed({ pcall(C_Bank.FetchPurchasedBankTabIDs, tv) }))
      add("   FetchPurchasedBankTabData " .. packed({ pcall(C_Bank.FetchPurchasedBankTabData, tv) }))
      add("   FetchNextPurchasableBankTabData " .. packed({ pcall(C_Bank.FetchNextPurchasableBankTabData, tv) }))
      add("   FetchMaxNumBankTabs " .. packed({ pcall(C_Bank.FetchMaxNumBankTabs, tv) }))
    end
  end
  add("FetchViewableBankTypes " .. packed({ pcall(C_Bank.FetchViewableBankTypes) }))
  add("CanUseBank(Character) " .. packed({ pcall(C_Bank.CanUseBank, Enum and Enum.BankType and Enum.BankType.Character) }))
  add("")
  add("-- Item-Info (erster belegter Platz in Tasche 0) --")
  for slot = 1, 40 do
    local okl, info = pcall(C_Container.GetContainerItemInfo, 0, slot)
    if okl and info then
      add("Platz " .. slot .. ": " .. dump(info, 2))
      add("Link: " .. tostring(C_Container.GetContainerItemLink(0, slot)))
      local ok2, a, b, c = pcall(C_Item.GetItemInfo, info.itemID)
      add("C_Item.GetItemInfo: " .. packed({ pcall(C_Item.GetItemInfo, info.itemID) }))
      -- Tooltip-Scan (Bindung): versteckter Tooltip lesen
      local okt, tip = pcall(origCreateFrame, "GameTooltip", "BBFETip", nil, "GameTooltipTemplate")
      if okt and tip then
        tip:SetOwner(UIParent, "ANCHOR_NONE")
        pcall(tip.SetBagItem, tip, 0, slot)
        for i = 1, 8 do
          local fs = G["BBFETipTextLeft" .. i]
          local txt = fs and fs.GetText and fs:GetText()
          if txt then add("   Tooltip-Zeile " .. i .. ": " .. tostring(txt)) end
        end
        add("   C_TooltipInfo.GetBagItem: " .. (C_TooltipInfo and C_TooltipInfo.GetBagItem and "vorhanden" or "fehlt"))
      else
        add("Tooltip-Erzeugung: " .. tostring(tip))
      end
      break
    end
  end
  return table.concat(o, "\n")
end

local function diagMail()
  local o = { "== Post-Diagnose " .. (date and date("%H:%M:%S") or "") .. " ==" }
  local function add(x) o[table.getn(o) + 1] = x end
  add("MailFrame sichtbar: " .. tostring(G.MailFrame and G.MailFrame:IsShown()) .. "   (am offenen Briefkasten ausfuehren!)")
  add("ATTACHMENTS_MAX_SEND=" .. tostring(G.ATTACHMENTS_MAX_SEND) .. "  ATTACHMENTS_MAX_RECEIVE=" .. tostring(G.ATTACHMENTS_MAX_RECEIVE))
  add(call("GetInboxNumItems"))
  local okn, num = pcall(G.GetInboxNumItems)
  num = (okn and tonumber(num)) or 0
  for i = 1, math.min(num, 3) do
    add("Brief " .. i .. ":")
    add("   " .. call("GetInboxHeaderInfo", i))
    for j = 1, 2 do add("   " .. call("GetInboxItem", i, j)) end
    add("   " .. call("GetInboxText", i))
    add("   GetInboxItemLink(i,1): " .. packed({ pcall(G.GetInboxItemLink, i, 1) }))
  end
  add("")
  add("-- Senden (offene Anhangsplaetze) --")
  for j = 1, 3 do add(call("GetSendMailItem", j)) end
  add(call("GetSendMailMoney"))
  add(call("GetSendMailCOD"))
  add(call("GetSendMailPrice"))
  add("SendMailNameEditBox: " .. tostring(G.SendMailNameEditBox ~= nil) .. "  SendMailMailButton: " .. tostring(G.SendMailMailButton ~= nil))
  add("SendMailAttachment1: " .. tostring(G.SendMailAttachment1 ~= nil))
  add("SendMailFrame.SendMailAttachments: " .. tostring(G.SendMailFrame and G.SendMailFrame.SendMailAttachments ~= nil))
  add("")
  add("-- C_Mail (Methoden) --")
  local keys, n = {}, 0
  for k in pairs(C_Mail or {}) do n = n + 1 keys[n] = k end
  table.sort(keys)
  add(table.concat(keys, ", "))
  add(call("HasNewMail"))
  return table.concat(o, "\n")
end

local function diagAH()
  local o = { "== Auktionshaus-Diagnose " .. (date and date("%H:%M:%S") or "") .. " ==" }
  local function add(x) o[table.getn(o) + 1] = x end
  local A = G.C_AuctionHouse
  add("AuctionHouseFrame: " .. tostring(G.AuctionHouseFrame ~= nil) .. "  sichtbar: " .. tostring(G.AuctionHouseFrame and G.AuctionHouseFrame:IsShown()) .. "   (am offenen Auktionshaus ausfuehren!)")
  add("AuctionFrame (alt): " .. tostring(G.AuctionFrame ~= nil))
  if not A then add("C_AuctionHouse fehlt") return table.concat(o, "\n") end
  add("IsThrottledMessageSystemReady: " .. packed({ pcall(A.IsThrottledMessageSystemReady) }))
  add("HasFullBrowseResults: " .. packed({ pcall(A.HasFullBrowseResults) }))
  add("GetNumReplicateItems: " .. packed({ pcall(A.GetNumReplicateItems) }))
  add("SupportsCopperValues: " .. packed({ pcall(A.SupportsCopperValues) }))
  local key = A.MakeItemKey and A.MakeItemKey(3575)
  add("MakeItemKey(3575): " .. dump(key, 2))
  add("GetItemKeyInfo(Eisenbarren): " .. packed({ pcall(A.GetItemKeyInfo, key) }))
  add("Enum.AuctionHouseSortOrder: " .. enumList(Enum and Enum.AuctionHouseSortOrder))
  add("Enum.ItemCommodityStatus: " .. enumList(Enum and Enum.ItemCommodityStatus))
  add("GetBrowseResults (aktuell): " .. packed({ pcall(A.GetBrowseResults) }))
  return table.concat(o, "\n")
end

-- /bbfe ahtest <ItemID> und /bbfe ahbrowse <Name>: wie ein Spieler suchen, alles Passende ins Protokoll schreiben
FE.ahWant = nil
function FE.ahTest(ev, a1)
  local A = G.C_AuctionHouse
  local w = FE.ahWant
  if not A or not w then return end
  if ev == "COMMODITY_SEARCH_RESULTS_UPDATED" and w.id then
    local n = A.GetNumCommoditySearchResults(w.id)
    flog("Ergebnis (Massenware) id=" .. w.id .. ": " .. tostring(n) .. " Angebote")
    for i = 1, math.min(tonumber(n) or 0, 5) do flog("   " .. i .. ": " .. dump(A.GetCommoditySearchResultInfo(w.id, i), 2)) end
  elseif ev == "ITEM_SEARCH_RESULTS_UPDATED" and w.key then
    local n = A.GetNumItemSearchResults(w.key)
    flog("Ergebnis (Einzelitem) id=" .. tostring(w.id) .. ": " .. tostring(n) .. " Angebote")
    for i = 1, math.min(tonumber(n) or 0, 5) do flog("   " .. i .. ": " .. dump(A.GetItemSearchResultInfo(w.key, i), 2)) end
  elseif ev == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
    local ok, r = pcall(A.GetBrowseResults)
    local n = (ok and type(r) == "table") and table.getn(r) or -1
    flog("Ergebnis (Suche nach Name): " .. tostring(n) .. " Treffer")
    for i = 1, math.min(n, 6) do flog("   " .. i .. ": " .. dump(r[i], 3)) end
  end
end

-- kurz alle Ereignisse mit AH-Bezug mitschreiben (damit wir die echten Namen sehen)
local allf = origCreateFrame("Frame")
local CATCH = { "AUCTION", "SEARCH", "COMMODITY", "THROTTL", "BROWSE", "ITEM_KEY", "REPLICATE", "OWNED", "BID" }
allf:SetScript("OnEvent", function(self, ev, a1, a2)
  if not FE.ahCatch then return end
  for i = 1, table.getn(CATCH) do
    if string.find(ev, CATCH[i], 1, true) then
      flog("ALLE " .. ev .. ": " .. tostring(a1) .. ", " .. tostring(a2))
      FE.ahTest(ev, a1)
      return
    end
  end
end)
local ahCatchToken = 0
local function ahCatchOn(seconds)
  seconds = seconds or 10
  ahCatchToken = ahCatchToken + 1
  local mine = ahCatchToken
  FE.ahCatch = true
  pcall(allf.RegisterAllEvents, allf)
  if G.C_Timer and G.C_Timer.After then
    G.C_Timer.After(seconds, function()
      if mine == ahCatchToken then FE.ahCatch = nil pcall(allf.UnregisterAllEvents, allf) end
    end)
  end
end

-- Aufrufe des Blizzard-Auktionshauses mitschreiben (nur lesen: hooksecurefunc), solange die Beobachtung laeuft
do
  local A = G.C_AuctionHouse
  local names = { "SendBrowseQuery", "SendSearchQuery", "SendSellSearchQuery", "RequestMoreBrowseResults", "ReplicateItems",
    "QueryOwnedAuctions", "RefreshCommoditySearchResults", "RefreshItemSearchResults" }
  if A and G.hooksecurefunc then
    for i = 1, table.getn(names) do
      local n = names[i]
      if A[n] then
        pcall(G.hooksecurefunc, A, n, function(a, b, c)
          if FE.ahCatch then flog("AUFRUF C_AuctionHouse." .. n .. "(" .. dump(a, 4) .. ", " .. dump(b, 3) .. ", " .. tostring(c) .. ")") end
        end)
      end
    end
  end
end

local function ahTest(id)
  local A = G.C_AuctionHouse
  if not A or not id then flog("ahtest: keine ID") return end
  local key = A.MakeItemKey(id)
  FE.ahWant = { id = id, key = key }
  flog("ahtest id=" .. id .. " GetItemKeyInfo: " .. packed({ pcall(A.GetItemKeyInfo, key) }))
  ahCatchOn()
  local ok, err = pcall(A.SendSearchQuery, key, {}, true)
  flog("SendSearchQuery(key, {}, true) -> " .. tostring(ok) .. " " .. tostring(err))
end

local function ahBrowse(name)
  local A = G.C_AuctionHouse
  if not A or not name or name == "" then flog("ahbrowse: kein Name") return end
  FE.ahWant = { name = name }
  ahCatchOn()
  local sortOrder = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price or 0
  local q = { searchString = name, sorts = { { sortOrder = sortOrder, reverseSort = false } }, filters = {}, itemClassFilters = {} }
  local ok, err = pcall(A.SendBrowseQuery, q)
  flog("SendBrowseQuery('" .. name .. "') -> " .. tostring(ok) .. " " .. tostring(err))
end

G.SLASH_BBFE1 = "/bbfe"
G.SlashCmdList["BBFE"] = function(msg)
  if msg == "ah" then showText(diagAH()) return end
  if string.sub(msg or "", 1, 6) == "ahtest" then
    ahTest(tonumber(string.sub(msg, 8)))
    DEFAULT_CHAT_FRAME:AddMessage("BananaForever: Suche gesendet, nach ca. 10 Sekunden /bbfe")
    return
  end
  if msg == "ahwatch" then
    -- Suche im Blizzard-Fenster von Hand ausfuehren; 60 Sekunden lang werden Aufrufe und Ereignisse mitgeschrieben
    ahCatchOn(60)
    DEFAULT_CHAT_FRAME:AddMessage("BananaForever: Beobachtung 60 Sekunden aktiv. Jetzt im Auktionshaus von Hand nach Iron Bar suchen, danach /bbfe")
    return
  end
  if string.sub(msg or "", 1, 8) == "ahbrowse" then
    ahBrowse(string.sub(msg, 10))
    DEFAULT_CHAT_FRAME:AddMessage("BananaForever: Suche gesendet, nach ca. 10 Sekunden /bbfe")
    return
  end
  if msg == "bank" then showText(diagBank()) return end
  if msg == "mail" then showText(diagMail()) return end
  if msg == "clear" then FE.errors = {} FE.log = {} DEFAULT_CHAT_FRAME:AddMessage("BananaForever: Fehlerliste geleert") return end
  showText(report())
end
