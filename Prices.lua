-- BananaBank Preise
-- Bindung per Tooltip erkennen (1.12 hat dafuer kein API-Feld),
-- Auktionshaus seitenweise scannen (kein getAll in 1.12),
-- Gildenpreis = Schnitt der guenstigsten 30 Prozent, halbiert.

local BB = BananaBank
local getn = table.getn
local floor = math.floor

BB.priceModule = true
BB.PRICE_FACTOR = 0.5   -- Haelfte des Marktpreises
BB.PRICE_SHARE = 0.30   -- Schnitt ueber die guenstigsten 30 Prozent
BB.PRICE_MIN_OLD = 5000 -- der frueher eingebaute Mindestpreis (50 Silber): solche Preise werden neu gescannt
BB.AH_PAGE = 50
BB.AH_MAX_PAGES = 5     -- kurze Namen treffen viel; mehr als das brauchen wir nicht

-- ------------------------------------------------------------
-- Bindung per Tooltip
-- ------------------------------------------------------------
local tip
local function scanTip()
  if not tip then
    tip = BBCreateFrame("GameTooltip", "BananaBankScanTip", UIParent, "GameTooltipTemplate")
    tip:SetOwner(UIParent, "ANCHOR_NONE")
  end
  return tip
end

local SOUL = { ["Soulbound"] = true, ["Seelengebunden"] = true }
local BOE = { ["Binds when equipped"] = true, ["Wird beim Anlegen gebunden"] = true }
local BOP = { ["Binds when picked up"] = true, ["Wird beim Aufheben gebunden"] = true }
if ITEM_SOULBOUND then SOUL[ITEM_SOULBOUND] = true end
if ITEM_BIND_ON_EQUIP then BOE[ITEM_BIND_ON_EQUIP] = true end
if ITEM_BIND_ON_PICKUP then BOP[ITEM_BIND_ON_PICKUP] = true end

-- liefert "soul" (nicht versendbar), "boe", "bop" oder "none"
function BB:BindOfSlot(bag, slot)
  local t = scanTip()
  t:ClearLines()
  if bag == -1 and not BB_FOREVER then
    if not BankButtonIDToInvSlotID then return "none" end
    t:SetInventoryItem("player", BankButtonIDToInvSlotID(slot))
  else
    t:SetBagItem(bag, slot)
  end
  local n = t:NumLines() or 0
  local kind = "none"
  for i = 2, n do
    local fs = BBGetGlobal("BananaBankScanTipTextLeft" .. i)
    local line = fs and fs:GetText()
    if line then
      if SOUL[line] then return "soul" end
      if BOE[line] then kind = "boe" end
      if BOP[line] then kind = "bop" end
    end
  end
  return kind
end

-- Cache je Item-ID: Grundbindung. Seelengebunden haengt am Stapel, nicht am Item.
function BB:BindOfItem(id, bag, slot)
  local db = BananaBankDB
  db.bind = db.bind or {}
  local known = db.bind[id]
  if known == "none" then return "none" end
  local here = self:BindOfSlot(bag, slot)
  if here ~= "soul" then db.bind[id] = here end
  return here
end

-- verkaufsfaehig: bindet beim Anlegen (jede Itemart) oder ist ein Rezept. Die Kategorie kommt aus den
-- Bestaenden aller Banken, nicht nur aus den Taschen dieses Chars.
function BB:IsBOE(id)
  local db = BananaBankDB
  if db.bind and db.bind[id] == "boe" then return true end
  local e = self.stockCache and self.stockCache[id]
  return (e and (e.k == "boe" or e.k == "recipe")) and true or false
end

-- ------------------------------------------------------------
-- Preise
-- ------------------------------------------------------------
function BB:GetPrice(id)
  local p = BananaBankDB.prices[id]
  if p and p.u and p.u > 0 then
    return p.u, p.src, p.ts, p.n
  end
  -- ohne AH-Preis (und ohne Handpreis) gibt es keinen Preis
  return nil
end

-- Jedes Item bekommt seinen Gildenpreis aus dem AH (Ausnahmen gibt es nicht).
function BB:NeedsPrice(id)
  return true
end

-- Laut AH-Scan nicht im Auktionshaus gefunden (gesucht, nichts da)? Ein Handpreis hebt das auf.
function BB:AHAbsent(id)
  local p = BananaBankDB.prices[id]
  return p ~= nil and p.src == "none" and (p.u or 0) == 0
end

function BB:PriceTotal(items)
  local sum = 0
  local missing = 0
  for id, n in pairs(items) do
    local u = self:GetPrice(id)
    if u then
      sum = sum + u * n
    elseif self:NeedsPrice(id) then
      missing = missing + 1
    end
  end
  return sum, missing
end

function BB:SetPrice(id, copper, src)
  local db = BananaBankDB
  local ts = time()
  if db.priceTs and ts <= db.priceTs then ts = db.priceTs + 1 end
  if copper and copper > 0 then
    db.prices[id] = { u = floor(copper), src = src or "man", ts = ts, n = 0 }
  else
    db.prices[id] = { u = 0, src = src or "man", ts = ts, n = 0 }
  end
  db.priceTs = ts
  self:SchedulePricePush()
  if self.UI then self.UI:Refresh() end
end

-- Handpreis loeschen: der naechste Scan setzt wieder den AH-Preis
function BB:ResetPrice(id)
  local db = BananaBankDB
  local ts = time()
  if db.priceTs and ts <= db.priceTs then ts = db.priceTs + 1 end
  db.prices[id] = { u = 0, src = "ah", ts = ts, n = 0 }
  db.priceTs = ts
  self:SchedulePricePush()
  if self.UI then self.UI:Refresh() end
end

local function fromSamples(list)
  table.sort(list)
  local n = getn(list)
  local take = floor(n * BB.PRICE_SHARE + 0.5)
  if take < 1 then take = 1 end
  local sum = 0
  for i = 1, take do sum = sum + list[i] end
  local p = floor(sum / take * BB.PRICE_FACTOR)
  -- ab 1 Silber auf ganze Silber abrunden, darunter in Kupfer lassen; nie 0 (0 heisst "kein Preis")
  if p >= 100 then p = floor(p / 100) * 100 end
  if p < 1 then p = 1 end
  return p, n
end
BB.PriceFromSamples = fromSamples

-- ------------------------------------------------------------
-- Auktionshaus-Scan
-- ------------------------------------------------------------
-- Ob das Auktionshaus offen ist, entscheidet das Event. Addons wie aux
-- verstecken den Standardrahmen, dann taeuscht IsVisible.
function BB:AHOpen()
  if self.ahOpen then return true end
  if AuctionFrame and AuctionFrame.IsVisible and AuctionFrame:IsVisible() then return true end
  return false
end

-- Gezielte Suche: fuer jedes BOE-Item im Bestand eine Abfrage mit dem
-- Item-Namen. Das ganze AH durchzublaettern dauert in 1.12 Minuten und
-- liefert fast nur Angebote, die uns nicht interessieren.
-- Wie alt (in Tagen) darf ein AH-Preis sein, bevor der Scan ihn erneut holt? Einstellbar, Standard 10.
BB.PRICE_MAX_AGE_DEFAULT = 10
function BB:PriceMaxAgeDays()
  local d = BananaBankDB.priceMaxAge
  if type(d) ~= "number" or d < 0 then return BB.PRICE_MAX_AGE_DEFAULT end
  return d
end

-- Gezielte Suche: erst alle Items ohne Preis (nie gescannt oder nicht gefunden), dann die mit dem aeltesten Scan,
-- und nur die, deren Preis aelter als die eingestellten Tage ist. Von Hand gesetzte Preise bleiben.
-- Das ganze AH durchzublaettern dauert in 1.12 Minuten und liefert fast nur Angebote, die uns nicht interessieren.
function BB:PriceTargets()
  local db = BananaBankDB
  local stock = self:GetStock()
  local fresh, old = {}, {}
  local limit = self:PriceMaxAgeDays() * 86400
  local now = time()
  -- einmalige Neuberechnung (3.9.2): jeder Preis, der vor diesem Zeitpunkt entstand, wird neu geholt
  local rescanTs = db.priceRescanTs
  if rescanTs == nil and not db.priceRescanDone then
    rescanTs = now
    db.priceRescanTs = now
  end
  local stale = 0
  for id in pairs(stock) do
    local cur = db.prices[id]
    -- graue Items sind ohnehin Trash und werden nicht gesucht
    local e = stock[id]
    if not (cur and cur.src == "man") and not (e and e.q == 0) then
      local name = self:ItemInfo(id)
      if name and name ~= "" and not string.find(name, "^#%d") then
        -- nie gescannt oder zurueckgesetzt: sofort; gescannt (Preis gefunden oder nicht im AH): erst nach den eingestellten Tagen
        -- "nicht im AH gefunden" gilt nach /bb ahscan reset (oder Umschalt+Klick auf AH scannen) als nicht gescannt, wenn es aelter ist
        local noneReset = db.priceNoneResetTs or 0
        local scanned = cur and ((cur.src == "ah" and (cur.u or 0) > 0) or (cur.src == "none" and (cur.ts or 0) > noneReset))
        -- ein Preis von genau 50 Silber stammt aus der alten Mindestpreis-Regel: neu holen
        if scanned and cur.src == "ah" and cur.u == BB.PRICE_MIN_OLD then scanned = false end
        if scanned and rescanTs and (cur.ts or 0) < rescanTs then
          scanned = false
          stale = stale + 1
        end
        if not scanned then
          table.insert(fresh, id)
        elseif now - (cur.ts or 0) >= limit then
          table.insert(old, id)
        end
      end
    end
  end
  table.sort(fresh)
  table.sort(old, function(a, b)
    local ta, tb = db.prices[a].ts or 0, db.prices[b].ts or 0
    if ta ~= tb then return ta < tb end
    return a < b
  end)
  -- nichts Altes mehr uebrig: die Neuberechnung ist fertig
  self.priceRescanActive = rescanTs ~= nil and stale > 0
  if rescanTs and stale == 0 then
    db.priceRescanTs = nil
    db.priceRescanDone = true
  end
  self.priceFreshCount = getn(fresh)
  local ids = {}
  for i = 1, getn(fresh) do table.insert(ids, fresh[i]) end
  for i = 1, getn(old) do table.insert(ids, old[i]) end
  return ids
end

-- Items, die der letzte Scan nicht gefunden hat ("nicht im AH" = Trash), beim naechsten Scan erneut suchen
-- (z. B. nach einem Scan mit aktivem Filter). Gibt die Zahl der betroffenen Items zurueck.
function BB:ResetNoPrice()
  local db = BananaBankDB
  local n = 0
  for _, p in pairs(db.prices) do
    if p.src == "none" then n = n + 1 end
  end
  db.priceNoneResetTs = time() - 1
  return n
end

function BB:StartAHScan()
  if not self:BankActive() then
    self:Print(self.T("ERR_NOT_BANK"))
    return
  end
  if not self:AHOpen() then
    self:Print(self.T("ERR_NO_AH"))
    return
  end
  if self.scan then return end
  local ids = self:PriceTargets()
  if getn(ids) == 0 then
    self:Print(self.T("MSG_AH_NOTHING"))
    return
  end
  self.scan = { ids = ids, idx = 1, set = 0, seen = 0, none = 0, page = 0, hits = {},
    started = GetTime() }
  if self.priceRescanActive then self:Print(self.T("MSG_AH_RESCAN")) end
  self:Print(string.format(self.T("MSG_AH_START"), getn(ids), self.priceFreshCount or 0, self:PriceMaxAgeDays()))
  self:AHQuery()
end

function BB:StopAHScan(silent)
  if not self.scan then return end
  self.scan = nil
  self:Cancel("ahq")
  self:Cancel("ahtimeout")
  if not silent then self:Print(self.T("MSG_AH_ABORT")) end
  if self.UI then self.UI:Refresh() end
end

function BB:ScanItemName()
  local s = self.scan
  if not s then return "" end
  local id = s.ids[s.idx]
  if not id then return "" end
  return (self:ItemInfo(id))
end

-- Zeitueberschreitung je Abfrage. Forever: hat die Angebotssuche nicht geantwortet, gilt der niedrigste Preis der Namenssuche.
local function armTimeout()
  BB:Cancel("ahtimeout")
  BB:After(10, function()
    local sc = BB.scan
    if sc and sc.waiting then
      if BB_FOREVER and sc.phase == "search" and sc.minPrice and getn(sc.hits or {}) == 0 then
        sc.hits = sc.hits or {}
        table.insert(sc.hits, sc.minPrice)
      end
      -- Forever: keine Antwort des Auktionshauses ist kein "nicht gefunden": nichts speichern, spaeter erneut versuchen
      if BB_FOREVER and getn(sc.hits or {}) == 0 then sc.skipNone = true end
      sc.waiting = nil
      BB:FinishTarget()
    end
  end, "ahtimeout")
end

-- Forever (C_AuctionHouse): wie das Blizzard-Fenster erst per Name suchen, dann die Angebote des Items abfragen.
local BROWSE_SORTS = { { sortOrder = 0, reverseSort = false } }
local SEARCH_SORTS = { { sortOrder = 4, reverseSort = false }, { sortOrder = 3, reverseSort = false } }
local function foreverBrowse(self, s, id)
  local A = C_AuctionHouse
  if not A or not A.IsThrottledMessageSystemReady() then
    self:After(0.4, function() BB:AHQuery() end, "ahq")
    return
  end
  local name = self:ItemInfo(id)
  s.waiting = id
  s.phase = "browse"
  s.hits = {}
  s.more = 0
  s.nameRetry = 0
  s.minPrice = nil
  -- diese Form hat im Test Treffer geliefert (Stufen- und Qualitaetsfilter des Fensters liessen Treffer verschwinden)
  local ok, err = pcall(A.SendBrowseQuery, { searchString = name, sorts = BROWSE_SORTS, filters = {}, itemClassFilters = {} })
  BBFLog("AH Namenssuche '" .. tostring(name) .. "' -> " .. tostring(ok) .. " " .. tostring(err))
  if not s.loggedQuery then
    s.loggedQuery = true
    BBFLog("AH Abfrage-Aufbau: ohne Stufen- und Filtereinschraenkung, Sortierung nach Preis")
  end
  if not ok then
    s.waiting = nil
    return self:FinishTarget()
  end
  armTimeout()
end

function BB:AHQuery()
  local s = self.scan
  if not s then return end
  if not self:AHOpen() then return self:StopAHScan() end
  local id = s.ids[s.idx]
  if not id then return self:FinishAHScan() end
  if BB_FOREVER then return foreverBrowse(self, s, id) end
  if CanSendAuctionQuery and not CanSendAuctionQuery() then
    self:After(0.4, function() BB:AHQuery() end, "ahq")
    return
  end
  local name = self:ItemInfo(id)
  s.waiting = id
  s.page = s.page or 0
  s.hits = s.hits or {}
  -- Die Namenssuche ist eine Teilstring-Suche. Gefiltert wird ueber die Item-ID,
  -- und bei vielen Treffern blaettern wir ein paar Seiten weiter.
  QueryAuctionItems(name, nil, nil, nil, nil, nil, s.page, nil, nil)
  armTimeout()
end

-- Forever: Antworten des Auktionshauses (Namenssuche, dann Angebote des Items)
function BB:OnAHResult(ev, a1)
  local s = self.scan
  if not s or not s.waiting then return end
  local A = C_AuctionHouse
  local id = s.waiting
  if ev == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or ev == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
    if s.phase ~= "browse" then return end
    local ok, r = pcall(A.GetBrowseResults)
    local best
    if ok and type(r) == "table" then
      for i = 1, getn(r) do
        local e = r[i]
        if e and e.itemKey and e.itemKey.itemID == id and e.minPrice and e.minPrice > 0 and (not best or e.minPrice < best.minPrice) then best = e end
      end
    end
    if not best and ok and type(r) == "table" then
      -- gleicher Name, andere ID im Auktionshaus? Der Preis wird trotzdem unter unserer ID gespeichert.
      -- Die Item-Daten kommen asynchron: beim ersten Mal anfordern und kurz spaeter noch einmal lesen.
      local want = string.lower(self:ItemInfo(id) or "")
      local missing = false
      for i = 1, math.min(getn(r), 12) do
        local e = r[i]
        if e and e.itemKey and e.itemKey.itemID and e.minPrice and e.minPrice > 0 and want ~= "" then
          local nm
          local okI, ki = pcall(A.GetItemKeyInfo, e.itemKey)
          if okI and type(ki) == "table" then nm = ki.itemName end
          if not nm and C_Item and C_Item.GetItemNameByID then nm = C_Item.GetItemNameByID(e.itemKey.itemID) end
          if not nm then
            missing = true
            if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, e.itemKey.itemID) end
          elseif string.lower(nm) == want and (not best or e.minPrice < best.minPrice) then
            best = e
          end
        end
      end
      if not best and missing and (s.nameRetry or 0) < 2 then
        s.nameRetry = (s.nameRetry or 0) + 1
        self:After(0.6, function() BB:OnAHResult("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end, "ahnameretry")
        return
      end
      if best then BBFLog("AH: Item " .. id .. " nur ueber den Namen gefunden (ID im AH: " .. tostring(best.itemKey.itemID) .. ")") end
    end
    if not best then
      if (s.more or 0) < 3 and not A.HasFullBrowseResults() then
        s.more = (s.more or 0) + 1
        pcall(A.RequestMoreBrowseResults)
        return
      end
      -- Beleg fuer die Fehlersuche: was hat das Auktionshaus auf diesen Namen geliefert?
      local ids = {}
      if ok and type(r) == "table" then
        for i = 1, math.min(getn(r), 6) do ids[i] = tostring(r[i].itemKey and r[i].itemKey.itemID) .. ":" .. tostring(r[i].minPrice) end
      end
      BBFLog("AH nicht gefunden: id=" .. id .. " '" .. tostring(self:ItemInfo(id)) .. "' Treffer=" .. ((ok and type(r) == "table") and getn(r) or -1) .. " voll=" .. tostring(A.HasFullBrowseResults()) .. " erste=" .. table.concat(ids, ","))
      s.waiting = nil
      self:Cancel("ahtimeout")
      return self:FinishTarget()
    end
    s.phase = "search"
    s.key = best.itemKey
    s.keyID = best.itemKey.itemID or id
    s.minPrice = best.minPrice
    self:Cancel("ahtimeout")
    local function sendSearch()
      local sc = BB.scan
      if not sc or sc.waiting ~= id then return end
      if not A.IsThrottledMessageSystemReady() then
        BB:After(0.4, sendSearch, "ahsearch")
        return
      end
      local ok2, err2 = pcall(A.SendSearchQuery, sc.key, SEARCH_SORTS, false)
      BBFLog("AH Angebotssuche id=" .. id .. " -> " .. tostring(ok2) .. " " .. tostring(err2))
      armTimeout()
    end
    sendSearch()
    return
  end
  if s.phase ~= "search" then return end
  local list = {}
  local n = 0
  local kid = s.keyID or id
  if ev == "COMMODITY_SEARCH_RESULTS_UPDATED" and a1 == kid then
    n = tonumber(A.GetNumCommoditySearchResults(kid)) or 0
    for i = 1, math.min(n, 60) do
      local info = A.GetCommoditySearchResultInfo(kid, i)
      if info and info.unitPrice and info.unitPrice > 0 then table.insert(list, info.unitPrice) end
    end
  elseif ev == "ITEM_SEARCH_RESULTS_UPDATED" and type(a1) == "table" and a1.itemID == kid then
    n = tonumber(A.GetNumItemSearchResults(s.key)) or 0
    for i = 1, math.min(n, 60) do
      local info = A.GetItemSearchResultInfo(s.key, i)
      if info and info.buyoutAmount and info.buyoutAmount > 0 then
        table.insert(list, floor(info.buyoutAmount / math.max(1, info.quantity or 1)))
      end
    end
  else
    return
  end
  if getn(list) == 0 and s.minPrice then table.insert(list, s.minPrice) end
  table.sort(list)
  s.hits = list
  s.seen = s.seen + n
  s.waiting = nil
  self:Cancel("ahtimeout")
  BBFLog("AH id=" .. id .. ": " .. n .. " Angebote, niedrigster Einzelpreis " .. tostring(list[1]))
  self:FinishTarget()
end

-- "nicht im AH" fuer ein Item speichern (mit Datum, damit die Liste zeigt, dass gesucht wurde)
local function writeNone(id)
  local db = BananaBankDB
  local ts = time()
  if db.priceTs and ts <= db.priceTs then ts = db.priceTs + 1 end
  db.prices[id] = { u = 0, src = "none", ts = ts, n = 0 }
  db.priceTs = ts
end

-- Auswertung eines Items abschliessen und zum naechsten gehen
function BB:FinishTarget()
  local s = self.scan
  if not s then return end
  local id = s.ids[s.idx]
  local hits = s.hits or {}
  if id and getn(hits) > 0 then
    local db = BananaBankDB
    local ts = time()
    if db.priceTs and ts <= db.priceTs then ts = db.priceTs + 1 end
    local price, samples = fromSamples(hits)
    -- Rohwerte fuer Auswertungen (Export): Schnitt der guenstigsten Angebote und das guenstigste Angebot
    local take = floor(getn(hits) * BB.PRICE_SHARE + 0.5)
    if take < 1 then take = 1 end
    local sum = 0
    for i = 1, take do sum = sum + hits[i] end
    db.prices[id] = { u = price, src = "ah", ts = ts, n = samples, a = floor(sum / take), lo = hits[1] }
    db.priceTs = ts
    s.set = s.set + 1
    -- Forever: erst wenn das Auktionshaus wirklich Treffer liefert, gelten die vorher "nicht gefundenen" als nicht im AH
    s.emptyStreak = 0
    if s.pendingNone then
      for i = 1, getn(s.pendingNone) do writeNone(s.pendingNone[i]) end
      s.pendingNone = nil
    end
  elseif id and s.skipNone then
    s.skipped = (s.skipped or 0) + 1
    BBFLog("AH: keine Antwort fuer Item " .. tostring(id) .. ", nichts gespeichert")
  elseif id and BB_FOREVER then
    -- Forever: "nicht gefunden" erst speichern, wenn spaeter ein Treffer beweist, dass das Auktionshaus antwortet
    s.pendingNone = s.pendingNone or {}
    table.insert(s.pendingNone, id)
    s.none = s.none + 1
    s.emptyStreak = (s.emptyStreak or 0) + 1
    if s.emptyStreak >= 10 and s.set == 0 then
      BBFLog("AH-Scan abgebrochen: " .. s.emptyStreak .. " Suchen hintereinander ohne Treffer")
      self:Print("|cffff4040" .. self.T("MSG_AH_EMPTY") .. "|r")
      s.pendingNone = nil
      return self:StopAHScan(true)
    end
  elseif id then
    -- Nichts im AH gefunden. Das merken wir uns mit Datum, damit in der
    -- Liste steht, dass gesucht wurde und nicht, dass nie jemand geschaut hat.
    local db = BananaBankDB
    local ts = time()
    if db.priceTs and ts <= db.priceTs then ts = db.priceTs + 1 end
    db.prices[id] = { u = 0, src = "none", ts = ts, n = 0 }
    db.priceTs = ts
    s.none = s.none + 1
  end
  self:NextTarget()
end

function BB:NextTarget()
  local s = self.scan
  if not s then return end
  s.idx = s.idx + 1
  s.page = 0
  s.skipNone = nil
  s.hits = {}
  if self.UI then self.UI:Refresh() end
  if s.idx > getn(s.ids) then
    self:FinishAHScan()
  else
    self:After(BB_FOREVER and 0.8 or 0.3, function() BB:AHQuery() end, "ahq")
  end
end

function BB:OnAuctionUpdate()
  local s = self.scan
  if not s or not s.waiting then return end
  local id = s.waiting
  s.waiting = nil
  self:Cancel("ahtimeout")

  local batch, total = GetNumAuctionItems("list")
  batch = batch or 0
  total = total or batch
  s.hits = s.hits or {}
  for i = 1, batch do
    local name, _, count, _, _, _, _, _, buyout = GetAuctionItemInfo("list", i)
    local lid
    if GetAuctionItemLink then lid = BB.ParseLink(GetAuctionItemLink("list", i)) end
    -- Die Namenssuche trifft auch aehnliche Items, deshalb ueber die ID filtern
    if lid == id and buyout and buyout > 0 and count and count > 0 then
      table.insert(s.hits, floor(buyout / count))
    end
    s.seen = s.seen + 1
  end

  -- viele Treffer auf den Namen: noch ein paar Seiten weiter
  local nextPage = (s.page or 0) + 1
  if batch > 0 and nextPage * BB.AH_PAGE < total and nextPage < BB.AH_MAX_PAGES then
    s.page = nextPage
    self:After(0.3, function() BB:AHQuery() end, "ahq")
    return
  end
  self:FinishTarget()
end

function BB:FinishAHScan()
  local s = self.scan
  self.scan = nil
  if not s then return end
  if s.pendingNone then
    if s.set > 0 then
      for i = 1, getn(s.pendingNone) do writeNone(s.pendingNone[i]) end
    else
      BBFLog("AH-Scan: keine Treffer, " .. getn(s.pendingNone) .. " 'nicht gefunden' verworfen")
      self:Print("|cffff4040" .. self.T("MSG_AH_EMPTY") .. "|r")
    end
    s.pendingNone = nil
  end
  local db = BananaBankDB
  local ts = db.priceTs or time()
  db.priceScan = { ts = ts, seen = s.seen, set = s.set, items = getn(s.ids) }
  if (db.priceTs or 0) < ts then db.priceTs = ts end
  self:Print(string.format(self.T("MSG_AH_DONE"), getn(s.ids), s.set,
    floor((GetTime() - (s.started or GetTime())) + 0.5)))
  if s.none > 0 then self:Print(string.format(self.T("MSG_AH_MISSING"), s.none)) end
  self:SchedulePricePush()
  if self.UI then self.UI:Refresh() end
end

-- ------------------------------------------------------------
-- Abgleich
-- ------------------------------------------------------------
function BB:SerializePrices()
  local recs = {}
  for id, p in pairs(BananaBankDB.prices) do
    table.insert(recs, id .. "~" .. (p.u or 0) .. "~" .. (p.src or "ah") .. "~" .. (p.ts or 0) .. "~" .. (p.n or 0))
  end
  return table.concat(recs, "^")
end

function BB:ParsePrices(payload)
  local out = {}
  for _, rec in ipairs(BB.Split(payload, "^")) do
    local f = BB.Split(rec, "~")
    local id = tonumber(f[1])
    if id and tonumber(f[2]) then
      out[id] = { u = tonumber(f[2]), src = f[3] or "ah", ts = tonumber(f[4]) or 0, n = tonumber(f[5]) or 0 }
    end
  end
  return out
end

function BB:MergePrices(list)
  local db = BananaBankDB
  local changed = 0
  for id, p in pairs(list) do
    local cur = db.prices[id]
    if not cur or (p.ts or 0) > (cur.ts or 0) then
      db.prices[id] = p
      changed = changed + 1
      if (p.ts or 0) > (db.priceTs or 0) then db.priceTs = p.ts end
    end
  end
  return changed
end

function BB:PushPrices()
  local payload = self:SerializePrices()
  if payload == "" then return end
  self:SendTransfer("P", tostring(BananaBankDB.priceTs or 0), payload)
end

function BB:SchedulePricePush()
  self:After(5, function() BB:PushPrices() end, "pricepush")
end
