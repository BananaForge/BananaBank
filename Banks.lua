-- BananaBank Bank-Verzeichnis: Rollen der Bank-Chars, Item-Kategorien, Abgleich
--
-- Jede Bank pflegt ihre Rolle selbst: eine kurze Rolle, eine Beschreibung und die Kategorien,
-- fuer die sie zustaendig ist. Die Kategorie jedes Items bestimmt der Bank-Char beim Scan
-- (sprachunabhaengiger Code im Bestand), damit alle Clients dasselbe sehen.

local BB = BananaBank
local getn = table.getn

BB.bankModule = true
BB.BANK_ROLE_LEN = 40
BB.BANK_DESC_LEN = 160

-- Reihenfolge wie im Editor
BB.CATS = { "cloth", "leather", "herb", "ore", "trade", "potion", "bag", "recipe", "boe", "other" }
BB.CAT_SET = {}
for i = 1, getn(BB.CATS) do BB.CAT_SET[BB.CATS[i]] = true end

-- ------------------------------------------------------------
-- Item-Kategorie (laeuft auf dem Bank-Char beim Scan)
-- Typnamen sind je nach Client deutsch oder englisch, darum beide Schreibweisen.
-- Verkaufsfaehig: alles, was beim Anlegen bindet (jede Art von Item), und alle Rezepte.
-- Zweite Angabe (sub): bei Rezepten der Beruf, bei BOE die Ruestungs-/Waffenposition.
-- ------------------------------------------------------------
BB.RECIPE_SUBS = { "alch", "bs", "ench", "eng", "lw", "tail", "cook", "fa" }
BB.BOE_SUBS = { "head", "neck", "shoulder", "chest", "waist", "legs", "feet", "wrist", "hands", "finger",
  "trinket", "back", "shield", "weapon" }
BB.SUB_SET = { other = true }
for i = 1, getn(BB.RECIPE_SUBS) do BB.SUB_SET[BB.RECIPE_SUBS[i]] = true end
for i = 1, getn(BB.BOE_SUBS) do BB.SUB_SET[BB.BOE_SUBS[i]] = true end
BB.TRADE_SUBS = { "alch", "ench", "eng", "bs", "jc", "cook", "tail" }
for i = 1, getn(BB.TRADE_SUBS) do BB.SUB_SET[BB.TRADE_SUBS[i]] = true end

local T_CONTAINER = { "container", "behälter" }
local T_RECIPE = { "recipe", "rezept" }
local T_TRADE = { "trade goods", "handwerkswaren" }
local T_CONSUMABLE = { "consumable", "verbrauchbar" }
local S_CLOTH = { "cloth", "stoff" }
local S_LEATHER = { "leather", "leder" }
local S_HERB = { "herb", "kräuter" }
local S_ORE = { "metal", "stone", "metall", "stein" }
local N_POTION = { "potion", "elixir", "flask", "trank", "elixier", "fläschchen" }
local PROF = {
  { "alch", { "alchem", "alchim" } }, { "bs", { "blacksmith", "schmied" } },
  { "ench", { "enchant", "verzauber" } }, { "eng", { "engineer", "ingenieur" } },
  { "lw", { "leatherwork", "lederverarb" } }, { "tail", { "tailor", "schneider" } },
  { "cook", { "cook", "koch" } }, { "fa", { "first aid", "erste hilfe" } },
  { "jc", { "jewelcraft", "juwelen" } },
}
BB.PROF = PROF

-- Beruf (Kurzname) zu einem Berufsnamen des Clients, deutsch oder englisch
function BB:ProfOfName(name)
  local n = string.lower(name or "")
  for i = 1, getn(PROF) do
    for j = 1, getn(PROF[i][2]) do
      if string.find(n, PROF[i][2][j], 1, true) then return PROF[i][1] end
    end
  end
  return nil
end

local SLOT = {
  INVTYPE_HEAD = "head", INVTYPE_NECK = "neck", INVTYPE_SHOULDER = "shoulder", INVTYPE_CHEST = "chest",
  INVTYPE_ROBE = "chest", INVTYPE_BODY = "chest", INVTYPE_WAIST = "waist", INVTYPE_LEGS = "legs",
  INVTYPE_FEET = "feet", INVTYPE_WRIST = "wrist", INVTYPE_HAND = "hands", INVTYPE_FINGER = "finger",
  INVTYPE_TRINKET = "trinket", INVTYPE_CLOAK = "back", INVTYPE_SHIELD = "shield", INVTYPE_HOLDABLE = "shield",
  INVTYPE_WEAPON = "weapon", INVTYPE_2HWEAPON = "weapon", INVTYPE_WEAPONMAINHAND = "weapon",
  INVTYPE_WEAPONOFFHAND = "weapon", INVTYPE_RANGED = "weapon", INVTYPE_THROWN = "weapon",
  INVTYPE_RANGEDRIGHT = "weapon",
}

local function has(s, list)
  for i = 1, getn(list) do
    if string.find(s, list[i], 1, true) then return true end
  end
  return false
end

-- Stoff, Leder und Erz erkennt man an der Namensendung (manche Server melden bei allen Handwerkswaren denselben Untertyp)
function BB:NameCategory(name)
  local n = string.lower(name or "")
  if string.find(n, "cloth$") or string.find(n, "stoff$") then return "cloth" end
  if string.find(n, "leather$") or string.find(n, "leder$") or string.find(n, " hide$") then return "leather" end
  if string.find(n, " ore$") or string.find(n, " bar$") or string.find(n, "erz$") or string.find(n, "barren$") then return "ore" end
  return nil
end

-- Handwerksmaterial nach Beruf: erst Untertyp des Items, dann Namensstichwoerter
local TRADE_SUB_TYPE = {
  { "parts", "eng" }, { "teile", "eng" }, { "explosives", "eng" }, { "sprengstoff", "eng" }, { "devices", "eng" },
  { "enchanting", "ench" }, { "verzauberkunst", "ench" }, { "meat", "cook" }, { "fleisch", "cook" },
  { "jewelcrafting", "jc" }, { "juwelenschleifen", "jc" }, { "gem", "jc" }, { "edelstein", "jc" },
}
local TRADE_NAME = {
  { "jc", { "moonstone", "ruby", "citrine", "jade", "agate", "aquamarine", "opal", "sapphire", "emerald", "diamond", "pearl", "tigerseye", "malachite", "shadowgem", "quartz", "quarz", "mondstein", "rubin", "citrin", "achat", "saphir", "smaragd", "diamant", "perle", "tigerauge" } },
  { "ench", { "dust", "essence", "shard", "vellum", "staub", "essenz", "splitter", "pergament" } },
  { "eng", { "tube", "bolts", "powder", "fuse", "trigger", "casing", "gear", "rohr", "bolzen", "pulver", "zünder" } },
  { "tail", { "thread", "dye", "faden", "farbstoff" } },
  { "bs", { "coal", "flux", "kohle", "flussmittel" } },
  { "alch", { "vial", "oil", "phiole", "öl" } },
  { "cook", { "meat", "egg", "fleisch", "ei " } },
}
function BB:TradeSub(subtype, name)
  local st = string.lower(subtype or "")
  for i = 1, getn(TRADE_SUB_TYPE) do
    if string.find(st, TRADE_SUB_TYPE[i][1], 1, true) then return TRADE_SUB_TYPE[i][2] end
  end
  local n = string.lower(name or "")
  for i = 1, getn(TRADE_NAME) do
    if has(n, TRADE_NAME[i][2]) then return TRADE_NAME[i][1] end
  end
  return "other"
end

-- bind: "boe" | "bop" | "none" (vom Tooltip-Scan, siehe Prices.lua). Gibt Kategorie und Unterart zurueck.
function BB:ItemCategory(id, bind)
  local name, _, _, _, itype, subtype, _, equip = GetItemInfo(id)
  if not name then
    if bind == "boe" then return "boe", "other" end
    return "other", nil
  end
  local t = string.lower(itype or "")
  local s = string.lower(subtype or "")
  if has(t, T_RECIPE) then
    for i = 1, getn(PROF) do
      if has(s, PROF[i][2]) then return "recipe", PROF[i][1] end
    end
    return "recipe", "other"
  end
  if bind == "boe" then return "boe", SLOT[equip or ""] or "other" end
  if has(t, T_CONTAINER) then return "bag", nil end
  if has(t, T_TRADE) then
    if has(s, S_CLOTH) then return "cloth", nil end
    if has(s, S_LEATHER) then return "leather", nil end
    if has(s, S_HERB) then return "herb", nil end
    if has(s, S_ORE) then return "ore", nil end
    local nk = self:NameCategory(name)
    if nk then return nk, nil end
    return "trade", BB:TradeSub(subtype, name)
  end
  if has(t, T_CONSUMABLE) then
    if has(string.lower(name), N_POTION) then return "potion", nil end
    return "other", nil
  end
  return "other", nil
end

-- Filter im Bestand (fuer alle sichtbar): Typ auswaehlen, zum Beispiel alle Alchemie-Rezepte
-- header = Ueberschrift im Menue; k = Kategorie ("sell" = BOE und Rezepte), s = Unterart
-- Baum im Bestand: oberste Ebene Komplette Bank, Berufe, BOE, Traenke, Taschen, Sonstiges.
-- Unter Berufe steht jeder Beruf mit Handwerksmaterialien und Rezepten. rules = Liste von {k=Kategorie, s=Unterart}.
BB.PROFS = { "alch", "bs", "ench", "eng", "lw", "tail", "jc", "cook", "fa", "other" }
BB.PROF_MATS = {
  alch = { { k = "herb" }, { k = "trade", s = "alch" } },
  bs = { { k = "ore" }, { k = "trade", s = "bs" } },
  ench = { { k = "trade", s = "ench" } },
  eng = { { k = "trade", s = "eng" } },
  lw = { { k = "leather" } },
  tail = { { k = "cloth" }, { k = "trade", s = "tail" } },
  jc = { { k = "trade", s = "jc" } },
  cook = { { k = "trade", s = "cook" } },
  fa = {},
  other = { { k = "trade", s = "other" } },
}

BB.TYPE_FILTERS = {}
do
  local F = BB.TYPE_FILTERS
  local allProf = { { k = "recipe" }, { k = "herb" }, { k = "ore" }, { k = "leather" }, { k = "cloth" }, { k = "trade" } }
  table.insert(F, { key = "all", label = "TF_ALL", depth = 0 })
  table.insert(F, { key = "prof", label = "TF_PROF", depth = 0, rules = allProf })
  for i = 1, getn(BB.PROFS) do
    local p = BB.PROFS[i]
    local mats = BB.PROF_MATS[p]
    local rules = {}
    for j = 1, getn(mats) do table.insert(rules, mats[j]) end
    table.insert(rules, { k = "recipe", s = p })
    table.insert(F, { key = "prof:" .. p, label = "SUB_" .. string.upper(p), depth = 1, rules = rules })
    if getn(mats) > 0 then
      table.insert(F, { key = "prof:" .. p .. ":mat", label = "TF_MAT_ALL", depth = 2, rules = mats })
    end
    table.insert(F, { key = "prof:" .. p .. ":rec", label = "TF_REC_ALL", depth = 2, rules = { { k = "recipe", s = p } } })
  end
  table.insert(F, { key = "boe", label = "TF_BOE_ALL", depth = 0, rules = { { k = "boe" } } })
  for i = 1, getn(BB.BOE_SUBS) do
    local sub = BB.BOE_SUBS[i]
    table.insert(F, { key = "boe:" .. sub, label = "SUB_" .. string.upper(sub), depth = 1, rules = { { k = "boe", s = sub } } })
  end
  table.insert(F, { key = "boe:other", label = "SUB_OTHER", depth = 1, rules = { { k = "boe", s = "other" } } })
  table.insert(F, { key = "potion", label = "CAT_POTION", depth = 0, rules = { { k = "potion" } } })
  table.insert(F, { key = "bag", label = "CAT_BAG", depth = 0, rules = { { k = "bag" } } })
  table.insert(F, { key = "other", label = "CAT_OTHER", depth = 0, rules = { { k = "other" } } })
  -- Lager: nur zum Ansehen, der Bestand kommt von den Lagerchars (Regelsatz)
  table.insert(F, { key = "hdrview", label = "TF_H_VIEW", depth = 0, header = true })
end

function BB:FindTypeFilter(key)
  for i = 1, getn(BB.TYPE_FILTERS) do
    if BB.TYPE_FILTERS[i].key == key then return BB.TYPE_FILTERS[i] end
  end
  return nil
end

-- passt ein Bestandseintrag (e.k, e.s) zum Filter? Items ohne Kategorie nur bei "Komplette Bank".
function BB:MatchTypeFilter(spec, e)
  if not spec or spec.key == "all" then return true end
  local k = e.k
  if not k or not spec.rules then return false end
  for i = 1, getn(spec.rules) do
    local r = spec.rules[i]
    if r.k == k and (not r.s or r.s == e.s) then return true end
  end
  return false
end

-- Kategorie fuer die Anzeige: gespeicherte aus dem Snapshot, sonst lokal bestimmt, sonst nach dem Namen.
-- So landen auch Eintraege alter Snapshots (ohne Kategorie) in der richtigen Gruppe.
function BB:ResolveCategory(id, e)
  if not e.k or e.k == "other" or e.k == "trade" then
    local nk = self:NameCategory(e.n)
    if nk then return nk, nil end
  end
  if e.k == "trade" and not e.s then
    local _, _, _, _, _, st = GetItemInfo(id)
    return "trade", self:TradeSub(st, e.n)
  end
  if e.k and e.k ~= "other" then return e.k, e.s end
  local bind = BananaBankDB.bind and BananaBankDB.bind[id]
  local k, sub = self:ItemCategory(id, bind)
  if k and k ~= "other" then return k, sub end
  local n = string.lower(e.n or "")
  if string.find(n, "cloth$") or string.find(n, "stoff$") then return "cloth", nil end
  if string.find(n, "leather$") or string.find(n, "leder$") or string.find(n, " hide$") then return "leather", nil end
  if string.find(n, " ore$") or string.find(n, " bar$") or string.find(n, "erz$") or string.find(n, "barren$") then return "ore", nil end
  if string.find(n, "potion") or string.find(n, "elixir") or string.find(n, "flask") or string.find(n, "trank") then return "potion", nil end
  if not GetItemInfo(id) then
    local sub = self:TradeSub(nil, n)
    if sub ~= "other" then return "trade", sub end
  end
  return "other", nil
end

function BB:CatName(cat)
  return self.T("CAT_" .. string.upper(cat or "other"))
end

-- ------------------------------------------------------------
-- Verzeichnis
-- ------------------------------------------------------------
function BB:IsOnline(name)
  if name == self:Me() then return true end
  local e = BananaBankDB.ranks[name]
  return e and e.online and true or false
end

-- alle aktiven Bank-Chars: Rang laut Gildenliste, oder Bestand von einer verifizierten Bank
function BB:BankList()
  local db = BananaBankDB
  local seen, list = {}, {}
  local function add(name)
    if not seen[name] and self:MayBeBank(name) then
      seen[name] = true
      table.insert(list, name)
    end
  end
  for name in pairs(db.snaps) do add(name) end
  for name in pairs(db.ranks) do add(name) end
  table.sort(list)
  return list
end

function BB:GetBankInfo(name)
  return BananaBankDB.binfo[name]
end

-- Kategorien einer Bank als Liste in Editor-Reihenfolge
function BB:BankTagList(name)
  local info = BananaBankDB.binfo[name]
  local out = {}
  if info then
    for i = 1, getn(BB.CATS) do
      if info.tags[BB.CATS[i]] then table.insert(out, BB.CATS[i]) end
    end
  end
  return out
end

-- Zahlen zu einer Bank: Items gesamt, verschiedene Items, Gold, Scan-Zeit, passende/unpassende Items
function BB:BankStats(name)
  local snap = BananaBankDB.snaps[name]
  if not snap then return nil end
  local info = BananaBankDB.binfo[name]
  local st = { items = 0, kinds = 0, gold = snap.gold or 0, ts = snap.ts or 0, wrong = 0, wrongKinds = 0, wrongList = {} }
  local tagged = info and BB.Count(info.tags) > 0
  for id, it in pairs(snap.items) do
    st.items = st.items + it.c
    st.kinds = st.kinds + 1
    if tagged and it.k and not info.tags[it.k] then
      st.wrong = st.wrong + it.c
      st.wrongKinds = st.wrongKinds + 1
      if getn(st.wrongList) < 12 then table.insert(st.wrongList, { n = it.n or ("#" .. id), c = it.c }) end
    end
  end
  return st
end

-- Banken, die fuer diese Kategorie zustaendig sind
function BB:BankTargets(cat)
  local out = {}
  for name, info in pairs(BananaBankDB.binfo) do
    if info.tags[cat] and self:MayBeBank(name) then table.insert(out, name) end
  end
  table.sort(out)
  return out
end

-- Tooltip-Zeilen zu einem Item: wohin es gehoert, und was falsch liegt
-- stockEntry = Eintrag aus GetStock (e.k = Kategorie, e.per = Menge je Bank)
function BB:BankHintLines(stockEntry)
  if true then return nil end   -- Banken duerfen lagern, was sie wollen: keine Zuordnungshinweise
  local cat = stockEntry and stockEntry.k
  if not cat then return nil end
  local targets = self:BankTargets(cat)
  if getn(targets) == 0 then return nil end
  local lines = {}
  table.insert(lines, { string.format(self.T("TT_BELONGS"), table.concat(targets, ", ")), "", 0.35, 0.88, 0.42 })
  local isTarget = {}
  for i = 1, getn(targets) do isTarget[targets[i]] = true end
  for bank, c in pairs(stockEntry.per or {}) do
    if not isTarget[bank] then
      table.insert(lines, { string.format(self.T("TT_WRONG"), c, bank), "", 1, 0.62, 0.17 })
    end
  end
  return lines
end

-- Menge eines Items auf den anderen Banken (ohne diesen Char): { {bank=, c=}, ... }
function BB:OtherBankCounts(id)
  local out = {}
  local me = self:Me()
  for bank, snap in pairs(BananaBankDB.snaps) do
    if bank ~= me and self:MayBeBank(bank) then
      local it = snap.items[id]
      if it and it.c > 0 then table.insert(out, { bank = bank, c = it.c }) end
    end
  end
  table.sort(out, function(a, b)
    if a.c ~= b.c then return a.c > b.c end
    return a.bank < b.bank
  end)
  return out
end

-- ------------------------------------------------------------
-- Eigene Rolle setzen (nur der Bank-Char selbst)
-- ------------------------------------------------------------
function BB:SetMyBankInfo(role, desc, tags)
  local me = self:Me()
  if not (self:IsBank() and self:MayBeBank(me)) then
    self:Print("|cffff4040" .. string.format(self.T("ERR_BANKINFO_NOBANK"), BB.BANK_RANK_LABEL) .. "|r")
    return false
  end
  local clean = {}
  for cat in pairs(tags or {}) do
    if BB.CAT_SET[cat] then clean[cat] = true end
  end
  local old = BananaBankDB.binfo[me]
  local u = time()
  if old and old.u >= u then u = old.u + 1 end
  local r = {
    name = me, u = u, tags = clean,
    role = BB.QuestClean and BB.QuestClean(role or "", BB.BANK_ROLE_LEN) or BB.Clean(role or ""),
    desc = BB.QuestClean and BB.QuestClean(desc or "", BB.BANK_DESC_LEN) or BB.Clean(desc or ""),
  }
  BananaBankDB.binfo[me] = r
  self:PushBankInfo({ r })
  if self.UI then self.UI:Refresh() end
  return true
end

-- ------------------------------------------------------------
-- Netz
-- ------------------------------------------------------------
function BB:SerializeBankInfo(list)
  local recs = {}
  for i = 1, getn(list) do
    local r = list[i]
    local tags = {}
    for j = 1, getn(BB.CATS) do
      if r.tags[BB.CATS[j]] then table.insert(tags, BB.CATS[j]) end
    end
    table.insert(recs, table.concat({
      BB.Clean(r.name), r.u or 0, table.concat(tags, ","), BB.Clean(r.role or ""), BB.Clean(r.desc or ""),
    }, "~"))
  end
  return table.concat(recs, "^")
end

function BB:ParseBankInfo(payload)
  local out = {}
  for _, rec in ipairs(BB.Split(payload, "^")) do
    local f = BB.Split(rec, "~")
    if f[1] and f[1] ~= "" and tonumber(f[2]) then
      local tags = {}
      for _, c in ipairs(BB.Split(f[3] or "", ",")) do
        if BB.CAT_SET[c] then tags[c] = true end
      end
      table.insert(out, {
        name = f[1], u = tonumber(f[2]), tags = tags,
        role = BB.QuestClean and BB.QuestClean(f[4] or "", BB.BANK_ROLE_LEN) or (f[4] or ""),
        desc = BB.QuestClean and BB.QuestClean(f[5] or "", BB.BANK_DESC_LEN) or (f[5] or ""),
      })
    end
  end
  return out
end

function BB:PushBankInfo(list, full)
  if not list then
    list = {}
    for _, r in pairs(BananaBankDB.binfo) do table.insert(list, r) end
    full = true
  end
  if getn(list) == 0 and not full then return end
  self:SendTransfer("I", full and "full" or "one", self:SerializeBankInfo(list))
end

function BB:BankInfoDigest()
  local n, sum = 0, 0
  for name, r in pairs(BananaBankDB.binfo) do
    n = n + 1
    sum = mod(sum + BB.Hash(name .. (r.u or 0)), 16777213)
  end
  return n, sum
end

-- Eintrag nur uebernehmen, wenn der Char wirklich eine Bank ist (Rang in der eigenen Gildenliste)
function BB:MergeBankInfo(r)
  if not self:MayBeBank(r.name) then
    self:Debug("Bank-Rolle von " .. tostring(r.name) .. " verworfen (keine Bank)")
    return false
  end
  if r.u > time() + 86400 then return false end
  local cur = BananaBankDB.binfo[r.name]
  if cur and cur.u >= r.u then return false end
  BananaBankDB.binfo[r.name] = r
  return true
end

-- ------------------------------------------------------------
-- Hauptbank: der Name, an den Mitglieder Spenden und Post schicken (von Verwaltern gesetzt, synchronisiert)
-- ------------------------------------------------------------
BB.MAIN_BANK_DEFAULT = "Bananenbank"

function BB:MainBank()
  local n = BananaBankDB and BananaBankDB.mainBank
  if n and n ~= "" then return n end
  return BB.MAIN_BANK_DEFAULT
end

-- WoW-Charaktername: nur Buchstaben, 2 bis 12 Zeichen, erster gross
local function cleanCharName(s)
  s = BB.Clean(s or "")
  local out = ""
  for i = 1, string.len(s) do
    local c = string.sub(s, i, i)
    if string.find(c, "[%a\128-\255]") then out = out .. c end
  end
  if string.len(out) < 2 or string.len(out) > 24 then return nil end
  return string.upper(string.sub(out, 1, 1)) .. string.lower(string.sub(out, 2))
end
BB.CleanCharName = cleanCharName

function BB:SetMainBank(name)
  if not self:CanManageQuests() then
    self:Print("|cffff4040" .. self.T("ERR_QUEST_NOPERM") .. "|r")
    return false
  end
  local n = cleanCharName(name)
  if not n then
    self:Print("|cffff4040" .. self.T("SET_MAIN_BAD") .. "|r")
    return false
  end
  local db = BananaBankDB
  db.mainBank = n
  db.mainTs = math.max(time(), (db.mainTs or 0) + 1)
  db.mainBy = self:Me()
  self:PushMainBank()
  self:Print(string.format(self.T("SET_MAIN_OK"), n))
  if self.UI then self.UI:Refresh() end
  return true
end

function BB:PushMainBank()
  local db = BananaBankDB
  if (db.mainTs or 0) == 0 or not db.mainBank then return end
  self:SendTransfer("N", "one", table.concat({ BB.Clean(db.mainBank), db.mainTs, BB.Clean(db.mainBy or "") }, "~"))
end

function BB:MergeMainBank(payload)
  local f = BB.Split(payload or "", "~")
  local name, ts, by = cleanCharName(f[1]), tonumber(f[2]), f[3]
  if not name or not ts or not by or by == "" then return false end
  if ts > time() + 86400 or ts <= (BananaBankDB.mainTs or 0) then return false end
  -- nur von Verwaltern (Gildenmeister, Gildenbank, Offiziere) laut eigener Gildenliste
  if not self:CanManageQuests(by) then return false end
  BananaBankDB.mainBank, BananaBankDB.mainTs, BananaBankDB.mainBy = name, ts, by
  if self.UI then self.UI:Refresh() end
  return true
end

-- ------------------------------------------------------------
-- Umzug: Items aus den Taschen an den passenden Bank-Char verschicken
-- ------------------------------------------------------------
-- Rolle -> Char (aenderbar mit /bb move set <rolle> <char>)
BB.MOVE_CHARS = {
  bank = "Bananenbank", herb = "Bananenweed", potion = "Bananentrank", ore = "Bananenerz", cloth = "Bananenbag",
  gem = "Bananengem", recipe1 = "Bananarezept", recipe2 = "Bananamuster", boe = "Bananenboe",
}
BB.MOVE_ROLES = { "herb", "potion", "ore", "cloth", "gem", "recipe1", "recipe2", "boe", "bank" }
BB.MOVE_MAX_MAILS = 40   -- Briefe je Empfaenger und Durchgang (ein Postfach fasst 50)

-- Umzug: Rolle jedes bekannten Items (aus dem Bestand vom 09.12.2026). Fehlt ein Item, entscheidet die Kategorie.
BB.MOVE_ROLE = {
  -- herb (34)
  [765]="herb", [785]="herb", [2447]="herb", [2449]="herb", [2452]="herb", [2453]="herb",
  [3355]="herb", [3356]="herb", [3357]="herb", [3358]="herb", [3369]="herb", [3818]="herb",
  [3820]="herb", [3821]="herb", [7077]="herb", [7972]="herb", [8146]="herb", [8151]="herb",
  [8152]="herb", [8153]="herb", [8831]="herb", [8838]="herb", [8846]="herb", [10286]="herb",
  [12804]="herb", [12808]="herb", [13464]="herb", [13465]="herb", [13466]="herb", [13467]="herb",
  [13468]="herb", [19943]="herb", [42008]="herb", [42143]="herb",
  -- potion (21)
  [118]="potion", [858]="potion", [929]="potion", [1710]="potion", [2455]="potion", [3385]="potion",
  [3827]="potion", [3928]="potion", [4791]="potion", [6149]="potion", [6453]="potion", [9030]="potion",
  [9154]="potion", [9187]="potion", [10310]="potion", [10592]="potion", [12190]="potion", [12820]="potion",
  [13443]="potion", [13446]="potion", [13456]="potion",
  -- ore (17)
  [2304]="ore", [2836]="ore", [3575]="ore", [3577]="ore", [3860]="ore", [4265]="ore",
  [6037]="ore", [8173]="ore", [10620]="ore", [11370]="ore", [11371]="ore", [11630]="ore",
  [12359]="ore", [12363]="ore", [12365]="ore", [18945]="ore", [19774]="ore",
  -- cloth (20)
  [783]="cloth", [857]="cloth", [1725]="cloth", [3914]="cloth", [4232]="cloth", [4304]="cloth",
  [4305]="cloth", [4306]="cloth", [4337]="cloth", [4338]="cloth", [8169]="cloth", [8170]="cloth",
  [10050]="cloth", [10051]="cloth", [10285]="cloth", [12810]="cloth", [14046]="cloth", [14047]="cloth",
  [14048]="cloth", [14227]="cloth",
  -- gem (22)
  [774]="gem", [1206]="gem", [1705]="gem", [3864]="gem", [5498]="gem", [7067]="gem",
  [7068]="gem", [7081]="gem", [7909]="gem", [7910]="gem", [10939]="gem", [11135]="gem",
  [11137]="gem", [11176]="gem", [14344]="gem", [16204]="gem", [20725]="gem", [55249]="gem",
  [55250]="gem", [55251]="gem", [61673]="gem", [81094]="gem",
  -- recipe1 (56)
  [3869]="recipe1", [3871]="recipe1", [3875]="recipe1", [4417]="recipe1", [5543]="recipe1", [7976]="recipe1",
  [7990]="recipe1", [8028]="recipe1", [9293]="recipe1", [9295]="recipe1", [9296]="recipe1", [10606]="recipe1",
  [11610]="recipe1", [11611]="recipe1", [12683]="recipe1", [12689]="recipe1", [12691]="recipe1", [12693]="recipe1",
  [12694]="recipe1", [12695]="recipe1", [12703]="recipe1", [12824]="recipe1", [12827]="recipe1", [12830]="recipe1",
  [12833]="recipe1", [12834]="recipe1", [12835]="recipe1", [13487]="recipe1", [16048]="recipe1", [16072]="recipe1",
  [18658]="recipe1", [18661]="recipe1", [47415]="recipe1", [53019]="recipe1", [70107]="recipe1", [70112]="recipe1",
  [70113]="recipe1", [70127]="recipe1", [70138]="recipe1", [70148]="recipe1", [70149]="recipe1", [70151]="recipe1",
  [70161]="recipe1", [70163]="recipe1", [70172]="recipe1", [70179]="recipe1", [70184]="recipe1", [70186]="recipe1",
  [70201]="recipe1", [70202]="recipe1", [70207]="recipe1", [70221]="recipe1", [83502]="recipe1", [83505]="recipe1",
  [83506]="recipe1", [83549]="recipe1",
  -- recipe2 (48)
  [2409]="recipe2", [5789]="recipe2", [5974]="recipe2", [8385]="recipe2", [8386]="recipe2", [8399]="recipe2",
  [8400]="recipe2", [10301]="recipe2", [11202]="recipe2", [11204]="recipe2", [11732]="recipe2", [11734]="recipe2",
  [11736]="recipe2", [14470]="recipe2", [14477]="recipe2", [14478]="recipe2", [14479]="recipe2", [14491]="recipe2",
  [14494]="recipe2", [14497]="recipe2", [14498]="recipe2", [14499]="recipe2", [14508]="recipe2", [15731]="recipe2",
  [15732]="recipe2", [15737]="recipe2", [15745]="recipe2", [15749]="recipe2", [15752]="recipe2", [15757]="recipe2",
  [15763]="recipe2", [15765]="recipe2", [15768]="recipe2", [15770]="recipe2", [15772]="recipe2", [15776]="recipe2",
  [16215]="recipe2", [16218]="recipe2", [16220]="recipe2", [17413]="recipe2", [17414]="recipe2", [17682]="recipe2",
  [17683]="recipe2", [17722]="recipe2", [18600]="recipe2", [50748]="recipe2", [55552]="recipe2", [58275]="recipe2",
  -- boe (31)
  [2316]="boe", [4705]="boe", [6388]="boe", [6597]="boe", [8132]="boe", [9852]="boe",
  [10108]="boe", [10329]="boe", [11985]="boe", [12013]="boe", [12020]="boe", [13068]="boe",
  [14202]="boe", [14409]="boe", [14684]="boe", [14764]="boe", [14793]="boe", [14844]="boe",
  [14924]="boe", [14970]="boe", [15185]="boe", [15296]="boe", [15638]="boe", [15671]="boe",
  [16681]="boe", [16683]="boe", [16684]="boe", [16685]="boe", [16702]="boe", [16723]="boe",
  [16735]="boe",
  -- bank (32)
  [125]="bank", [3248]="bank", [3521]="bank", [3658]="bank", [3824]="bank", [4503]="bank",
  [4522]="bank", [4537]="bank", [4638]="bank", [5884]="bank", [6807]="bank", [8950]="bank",
  [12205]="bank", [12207]="bank", [12208]="bank", [12607]="bank", [12811]="bank", [19274]="bank",
  [19279]="bank", [19284]="bank", [41739]="bank", [41864]="bank", [41866]="bank", [41902]="bank",
  [42105]="bank", [42130]="bank", [42131]="bank", [60593]="bank", [60954]="bank", [80250]="bank",
  [81400]="bank", [81403]="bank",
}

-- spaeter bekannt gewordene Items
BB.MOVE_ROLE[22528] = "ore"    -- Dark Iron Scraps
BB.MOVE_ROLE[80251] = "bank"   -- Crusty Flatbread
BB.MOVE_ROLE[42131] = "bank"   -- Aromatic Berries
BB.MOVE_ROLE[42130] = "bank"   -- Spiced Berries

function BB:MoveChar(role)
  local o = BananaBankDB.moveChars and BananaBankDB.moveChars[role]
  if o and o ~= "" then return o end
  return BB.MOVE_CHARS[role]
end

-- Rolle eines Items: bekannte Items aus der Tabelle, sonst nach Kategorie; nil = nicht verschieben
function BB:MoveRole(id)
  local r = BB.MOVE_ROLE[id]
  if r then return r end
  local e = (self.stockCache and self.stockCache[id]) or nil
  local k, s
  if e then
    k, s = self:ResolveCategory(id, e)
  else
    k, s = self:ItemCategory(id, BananaBankDB.bind and BananaBankDB.bind[id])
  end
  if k == "recipe" then
    if s == "bs" or s == "eng" or s == "jc" or s == "alch" or s == "cook" then return "recipe1" end
    return "recipe2"
  end
  if k == "boe" then return "boe" end
  if k == "bag" or k == "cloth" or k == "leather" then return "cloth" end
  if k == "herb" then return "herb" end
  if k == "ore" then return "ore" end
  if k == "potion" then return "potion" end
  return nil
end

function BB:MoveTarget(id)
  local role = self:MoveRole(id)
  if not role then return nil end
  local to = self:MoveChar(role)
  -- Lager-Chars (Willkommenspakete, Raid) sind nie Ziel eines Umzugs
  if to and self.DepotOf and self:DepotOf(to) then return nil end
  return to, role
end

-- Lager-Chars werden nicht umgezogen: ihr Inhalt bleibt dort, wo er ist
function BB:MoveIsDepot(name)
  return (self.DepotOf and self:DepotOf(name or self:Me())) and true or false
end

-- Was in den Taschen liegt und zu einem anderen Bank-Char gehoert: Liste { to =, slots = { {bag, slot, id, c} }, over = n }
function BB:MoveBuild()
  local me = self:Me()
  if self:MoveIsDepot(me) then return {} end
  local by, order = {}, {}
  for _, bag in ipairs(BB.BAG_LIST) do
    for slot = 1, (GetContainerNumSlots(bag) or 0) do
      local link = GetContainerItemLink(bag, slot)
      local id = link and BB.ParseLink(link)
      if id and not BB.IGNORE_IDS[id] then
        local to = self:MoveTarget(id)
        if to and to ~= "" and to ~= me and self:MayBeBank(to) then
          local ok, bind = pcall(self.BindOfSlot, self, bag, slot)
          if not (ok and bind == "soul") then
            local _, count, locked = GetContainerItemInfo(bag, slot)
            if not locked then
              if not by[to] then by[to] = { to = to, slots = {}, over = 0 }; table.insert(order, to) end
              table.insert(by[to].slots, { bag = bag, slot = slot, id = id, c = count or 1 })
            end
          end
        end
      end
    end
  end
  table.sort(order)
  local groups = {}
  local cap = BB.MOVE_MAX_MAILS * (self.MailSlots and self:MailSlots() or 1)
  for i = 1, getn(order) do
    local g = by[order[i]]
    -- ein Postfach fasst 50 Briefe: mehr schicken wir nicht auf einmal
    while getn(g.slots) > cap do
      table.remove(g.slots)
      g.over = g.over + 1
    end
    table.insert(groups, g)
  end
  return groups
end

-- Bank-Fach-Plaetze, deren Item zu einem anderen Char gehoert (zum Holen in die Taschen, solange die Bank offen ist)
function BB:MoveFetchSlots()
  local out = {}
  if not self.bankOpen then return out end
  local me = self:Me()
  if self:MoveIsDepot(me) then return out end
  for _, bag in ipairs(BB.BANK_LIST) do
    for slot = 1, (GetContainerNumSlots(bag) or 0) do
      local link = GetContainerItemLink(bag, slot)
      local id = link and BB.ParseLink(link)
      if id and not BB.IGNORE_IDS[id] then
        local to = self:MoveTarget(id)
        if to and to ~= "" and to ~= me and self:MayBeBank(to) then
          local ok, bind = pcall(self.BindOfSlot, self, bag, slot)
          if not (ok and bind == "soul") then table.insert(out, { bag = bag, slot = slot, id = id }) end
        end
      end
    end
  end
  return out
end

-- Versand starten (Postfach muss offen sein): ein Empfaenger nach dem anderen, ohne weiteren Klick
function BB:MoveStart()
  if not self:IsBank() then return end
  if not self.mailOpen then
    self:Print("|cffff4040" .. self.T("ERR_NO_MAILBOX") .. "|r")
    return
  end
  if self.prep or self.queue or self.job then
    self:Print("|cffff4040" .. self.T("MV_BUSY") .. "|r")
    return
  end
  local groups = self:MoveBuild()
  if getn(groups) == 0 then
    self:Print(self.T("MV_NONE"))
    return
  end
  local preps = {}
  for i = 1, getn(groups) do
    local g = groups[i]
    local r = { id = "UMZUG", p = g.to, s = "confirmed", move = true, qid = "move", items = {}, sent = {} }
    table.insert(preps, { r = r, slots = g.slots, idx = 1 })
  end
  self.moveRun = { mails = 0, pieces = 0, groups = getn(groups), left = 0 }
  for i = 1, getn(groups) do self.moveRun.left = self.moveRun.left + groups[i].over end
  self.prep = table.remove(preps, 1)
  if getn(preps) > 0 then self.queue = preps end
  self:Print(string.format(self.T("MV_START"), getn(groups)))
  self:SendNextMail()
end

-- ------------------------------------------------------------
-- Unterkategorien (fuer das Bank-Fenster): jede Ware landet in genau einer Gruppe
-- ------------------------------------------------------------
BB.SUBCAT_ORDER = {
  "herb_low", "herb_mid", "herb_high", "herb_special", "alch_mats", "elem",
  "p_heal", "p_mana", "p_prot", "elixirs", "flasks", "p_other", "consumables",
  "ores", "bars", "stones", "smith_misc", "kits", "ammo",
  "bolts", "cloth", "silk", "leather", "hides", "bags",
  "gems", "pearls", "dusts", "essences", "shards",
  "meat", "dishes", "fish",
  "rec_bs", "rec_eng", "rec_jc", "rec_alch", "rec_cook", "rec_lw", "rec_tail", "rec_ench", "rec_fa", "rec_other",
  "boe_head", "boe_body", "boe_arms", "boe_legs", "boe_acc", "boe_weapon", "boe_other",
  "cards", "rare", "misc",
}

local function idset(list)
  local t = {}
  for i = 1, getn(list) do t[list[i]] = true end
  return t
end

-- Kraeuter nach Stufe: Anfaenger, Mittel, Spaet
local SC_ID = {}
do
  local function put(list, key) for i = 1, getn(list) do SC_ID[list[i]] = key end end
  put({ 765, 2447, 2449, 785, 2453, 2452, 3820, 3355, 2450, 2455 }, "herb_low")
  put({ 3369, 3356, 3357, 3818, 3821, 3358, 8153, 4625, 8836, 8839, 8845 }, "herb_mid")
  put({ 8838, 13464, 8846, 13466, 13467, 13465, 8831, 13468, 13463 }, "herb_high")
  put({ 42143, 42008 }, "herb_special")
  put({ 42131, 42130, 80251 }, "dishes")
  -- Alchemie-Zutaten und Elementare
  put({ 8151, 8152, 12804, 19943, 8146, 12808, 7972, 10286 }, "alch_mats")
  put({ 7077, 7067, 7068, 7081 }, "elem")
  -- Steine / Schmiede / Ammo / Kits
  put({ 2836, 12365, 2835, 7912 }, "stones")
  put({ 18945, 19774, 12363, 11370, 11371, 22528 }, "smith_misc")
  put({ 2304, 4265, 8173, 4264 }, "kits")
  put({ 11630 }, "ammo")
  -- Stoff-Nebenmaterial
  put({ 4337, 10285, 14227, 4305 }, "silk")
  -- Edelsteine, Perlen, Verzauberer-Material
  put({ 7909, 3864, 55249, 7910, 81094, 55250, 774, 1206 }, "gems")
  put({ 5498, 1705, 55251 }, "pearls")
  put({ 11176, 16204, 11137, 10938, 10940 }, "dusts")
  put({ 61673, 10939, 11135, 11082, 11174, 11175 }, "essences")
  put({ 14344, 20725, 11084, 11138, 11139 }, "shards")
  -- Karten und Besonderes
  put({ 12607, 19284, 19274, 19279 }, "cards")
  put({ 12811, 13468 }, "rare")
  put({ 4638, 42105, 125 }, "fish")
  SC_ID[13468] = "herb_high"
  SC_ID[4638] = "misc"
  SC_ID[42105] = "fish"
  SC_ID[125] = "fish"
  SC_ID[10310] = "consumables"
  SC_ID[6453] = "consumables"
  SC_ID[12820] = "consumables"
  SC_ID[4791] = "consumables"
  SC_ID[3824] = "consumables"
end

local BOE_GROUP = {
  head = "head", neck = "head", shoulder = "head", chest = "body", back = "body",
  hands = "arms", waist = "arms", wrist = "arms", legs = "legs", feet = "legs",
  finger = "acc", trinket = "acc", weapon = "weapon", shield = "weapon",
}

local function nm(name, pat) return name and string.find(name, pat) ~= nil end

-- Schluessel der Unterkategorie eines Items. k/s = Kategorie und Unterart aus dem Bestand.
function BB:SubCat(id, k, s, name)
  local n = string.lower(name or "")
  if SC_ID[id] then return SC_ID[id] end
  if k == "recipe" then return "rec_" .. (s or "other") end
  if k == "boe" then return "boe_" .. (BOE_GROUP[s or ""] or "other") end
  if k == "bag" then return "bags" end
  if k == "cloth" then
    if nm(n, "bolt") then return "bolts" end
    return "cloth"
  end
  if k == "leather" then
    if nm(n, "hide") or nm(n, "scale$") then return "hides" end
    return "leather"
  end
  if k == "ore" or nm(n, " bar$") or nm(n, " ore$") then
    if nm(n, " ore$") then return "ores" end
    return "bars"
  end
  if k == "potion" or nm(n, "potion") or nm(n, "elixir") or nm(n, "flask") then
    if nm(n, "healing potion") then return "p_heal" end
    if nm(n, "mana potion") then return "p_mana" end
    if nm(n, "protection potion") or nm(n, "resistance potion") then return "p_prot" end
    if nm(n, "elixir") then return "elixirs" end
    if nm(n, "flask") then return "flasks" end
    return "p_other"
  end
  if nm(n, "armor kit") then return "kits" end
  if nm(n, "pellet") or nm(n, "arrow") or nm(n, "bullet") then return "ammo" end
  if nm(n, "stone$") then return "stones" end
  if nm(n, "dust$") then return "dusts" end
  if nm(n, "essence") then return "essences" end
  if nm(n, "shard$") or nm(n, "crystal$") then return "shards" end
  if nm(n, "pearl") or nm(n, "moonstone") then return "pearls" end
  if nm(n, "meat$") or nm(n, "egg$") or nm(n, "spider leg") then return "meat" end
  if nm(n, "stew") or nm(n, "pie$") or nm(n, "jumbly") or nm(n, "banana") or nm(n, "berries") or nm(n, "cake") or nm(n, "bread") then return "dishes" end
  if nm(n, "fishing") or nm(n, " rod$") or nm(n, " lure$") then return "fish" end
  if nm(n, " of portals$") or nm(n, " of elementals$") or nm(n, " of warlords$") or nm(n, " of beasts$") then return "cards" end
  if k == "trade" and (s == "jc") then return "gems" end
  if k == "trade" and (s == "ench") then return "essences" end
  if k == "trade" and (s == "cook") then return "meat" end
  return "misc"
end

function BB:SubCatLabel(key)
  return self.T("SC_" .. string.upper(key))
end
