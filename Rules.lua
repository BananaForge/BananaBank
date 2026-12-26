-- BananaBank Regelsatz: wer darf anfragen, und welche Qualitaet ab welchem Rang.
-- Wird nur von einem Char mit dem Rang Gildenbank gepflegt und mit der Gilde synchronisiert.
-- Ohne gespeicherten Regelsatz sind alle Anfragen gesperrt.

local BB = BananaBank
local getn = table.getn

BB.rulesModule = true
BB.RULE_KEYS = { "req", "q2", "q3", "q4" }

-- ------------------------------------------------------------
-- Raenge: Name und Position (0 = hoechster Rang)
-- ------------------------------------------------------------
function BB:RankList()
  if self.rankListCache then return self.rankListCache end
  local out, seen = {}, {}
  local n = GuildControlGetNumRanks and GuildControlGetNumRanks() or 0
  if n and n > 0 and GuildControlGetRankName then
    for i = 1, n do
      local name = GuildControlGetRankName(i)
      if name and name ~= "" then
        table.insert(out, { i = i - 1, n = name })
        seen[i - 1] = true
      end
    end
  end
  for _, e in pairs(BananaBankDB.ranks) do
    if e.r and e.i and not seen[e.i] then
      seen[e.i] = true
      table.insert(out, { i = e.i, n = e.r })
    end
  end
  table.sort(out, function(a, b) return a.i < b.i end)
  self.rankListCache = out
  return out
end

-- Rang einer Regel aufloesen: erst nach Name, sonst nach Position (Rang wurde umbenannt).
-- Gibt Position, aktuellen Namen und ob der Name noch stimmt zurueck.
function BB:RuleRank(spec)
  if not spec then return nil end
  local list = self:RankList()
  local want = string.lower(spec.n or "")
  for i = 1, getn(list) do
    if string.lower(list[i].n) == want then return list[i].i, list[i].n, true end
  end
  for i = 1, getn(list) do
    if list[i].i == spec.i then return spec.i, list[i].n, false end
  end
  return spec.i, nil, false
end

-- ------------------------------------------------------------
-- Pruefung
-- ------------------------------------------------------------
local QKEY = { [2] = "q2", [3] = "q3" }

-- Darf dieser Spieler anfragen (und dieses Qualitaetsstufe)? true | false, Grund, Rangname
-- Gruende: NORULES, UNKNOWN, RANK, QUALITY (dann Rangname und Regelschluessel)
function BB:CanRequest(name, q)
  name = name or self:Me()
  if self:MayBeBank(name) then return true end
  local rules = BananaBankDB.rules
  if not rules or not rules.req then return false, "NORULES" end
  local e = BananaBankDB.ranks[name]
  if not e then return false, "UNKNOWN" end
  local reqI, reqN = self:RuleRank(rules.req)
  if not reqI or e.i > reqI then return false, "RANK", reqN or rules.req.n end
  if q and q >= 2 then
    local key = q >= 4 and "q4" or QKEY[q]
    local qi, qn = self:RuleRank(rules[key])
    if not qi or e.i > qi then return false, "QUALITY", qn or (rules[key] and rules[key].n) or "?", key end
  end
  return true
end

-- Text fuer den Spieler, warum etwas gesperrt ist (nil = erlaubt)
function BB:BlockText(name, q)
  local ok, why, rank, key = self:CanRequest(name, q)
  if ok then return nil end
  if why == "NORULES" then return self.T("RB_NORULES") end
  if why == "UNKNOWN" then return self.T("RB_UNKNOWN") end
  if why == "RANK" then return string.format(self.T("RB_RANK"), rank or "?") end
  return string.format(self.T("RB_QUALITY"), self.T("RB_" .. string.upper(key or "q2")), rank or "?")
end

function BB:ItemBlockText(name, id, reqTs)
  local _, q = self:ItemInfo(id)
  local t = self:BlockText(name, q)
  if t then return t end
  if self:MayBeBank(name) then return nil end
  -- Klassen-Items nur fuer die passende Klasse
  if self.ClassBlockText then
    local ct = self:ClassBlockText(name, id)
    if ct then return ct end
  end
  -- nur Verkaufsliste: BOE, Rezepte, Taschen und freigegebene Items (aeltere Anfragen bleiben gueltig)
  if self:SaleRuleApplies(reqTs) and not self:IsForSale(id)
      and not (self.MatEligible and self:MatEligible(id, name)) then
    return self.T("RB_NOSALE")
  end
  -- ohne Preis nicht anfragbar: nicht im Auktionshaus gefunden oder noch nicht gescannt
  if not self:GetPrice(id) then return self.T("RB_NOPRICE") end
  -- Rezepte: nur einmal ueber die Gildenbank, und nur, wenn der Char es benutzen kann
  local rt = self:RecipeBlockText(name, id)
  if rt then return rt end
  if self:InDepotOnly(id) then return self.T("RB_DEPOT") end
  return nil
end

-- Pruefung einer fertigen Anfrage durch die Bank. Gibt true oder false und die Liste der Verstoesse zurueck.
-- Rezepte (zum AH-Preis wie zum Gildencrafter-Anspruch): 1. hat dieser Char es schon ueber die Gildenbank
-- bekommen (laut Buch), dann kein zweites; 2. auf dem eigenen Client: Beruf gescannt, Rezept noch nicht
-- gelernt, Skill reicht. Berufe und gelernte Rezepte kennt nur der eigene Client, die Bank prueft das Buch.
BB.RECIPE_CHECK_FROM = 50000   -- Kupfer: Rezept-Regeln nur ueber 5 Gold
function BB:RecipeBlockText(name, id)
  local e = self.stockCache and self.stockCache[id]
  if not e then return nil end
  local k, sub = self:ResolveCategory(id, e)
  if k ~= "recipe" then return nil end
  -- guenstige Rezepte (bis 5 Gold Verkaufspreis) ohne diese Pruefungen
  local price = self:GetPrice(id)
  if price and price <= BB.RECIPE_CHECK_FROM then return nil end
  local got = self.RecipeReceived and self:RecipeReceived(name, e.n or "")
  if got then return string.format(self.T("RB_RECIPE_OWNED"), BB.Date(got)) end
  if name == self:Me() and sub and self.RecipeUsable then
    local ok, why, n = self:RecipeUsable(id, e, sub)
    if not ok then
      if why == "NOSCAN" then return string.format(self.T("CR_NOSCAN"), self.T("SUB_" .. string.upper(n or "other"))) end
      if why == "SKILL" then return string.format(self.T("CR_SKILL"), n or 0) end
      return self.T("CR_" .. why)
    end
  end
  return nil
end

function BB:CheckRequestRules(r)
  local bad = {}
  local ok, why = self:CanRequest(r.p, nil)
  if not ok then
    table.insert(bad, { why = why, text = self:BlockText(r.p, nil) })
    return false, bad
  end
  for id in pairs(r.items) do
    local t = self:ItemBlockText(r.p, id, r.ts)
    if t then
      table.insert(bad, { id = id, text = t })
    elseif r.items[id] > 1 and not self:MayBeBank(r.p) then
      -- ein Rezept nur einmal pro Anfrage
      local e = self.stockCache and self.stockCache[id]
      if e and (self:ResolveCategory(id, e)) == "recipe" then
        table.insert(bad, { id = id, text = self.T("RB_RECIPE_ONE") })
      end
    end
  end
  return getn(bad) == 0, bad
end

-- ------------------------------------------------------------
-- Speichern und Synchronisieren
-- ------------------------------------------------------------

-- Lagertypen: frei benennbar, erscheinen im Baum unter "Nur ansehen". Standard: Willkommenspakete und Raid Stuff.
BB.DEPOT_TYPE_MAX = 6
BB.DEPOT_MAX = 4

local function cleanLabel(x)
  x = BB.Clean(x or "")
  x = string.gsub(x, "[;:,]", "")
  x = string.gsub(x, "^%s+", "")
  x = string.gsub(x, "%s+$", "")
  if string.len(x) > 24 then x = string.sub(x, 1, 24) end
  return x
end
BB.CleanDepotLabel = cleanLabel

-- Liste { id = , name = } mit aufgeloesten Namen (Standardtypen ohne Namen heissen wie in der Sprache)
function BB:DepotTypes()
  local rules = BananaBankDB.rules
  local out = {}
  local list = rules and rules.depotTypes
  if list then
    for i = 1, getn(list) do
      local t = list[i]
      local name = t.name
      if not name or name == "" then
        if t.id == "welcome" then name = self.T("DEPOT_WELCOME") elseif t.id == "raid" then name = self.T("DEPOT_RAID") else name = t.id end
      end
      table.insert(out, { id = t.id, name = name })
    end
    return out
  end
  return { { id = "welcome", name = self.T("DEPOT_WELCOME") }, { id = "raid", name = self.T("DEPOT_RAID") } }
end

-- Arbeitskopie der Typen fuer die Einstellungen
function BB:DepotTypeListForEdit()
  local out = {}
  local list = self:DepotTypes()
  for i = 1, getn(list) do table.insert(out, { id = list[i].id, name = list[i].name }) end
  return out
end

function BB:DepotTypeById(id)
  local list = self:DepotTypes()
  for i = 1, getn(list) do
    if list[i].id == id then return list[i] end
  end
  return nil
end

-- Lagerchars: Liste { n = Name, k = Typ-ID }. Ihr Bestand ist nur im eigenen Eintrag zu sehen.
-- (Aeltere Staende hatten eine Zuordnung Art -> Name; die wird hier mit gelesen.)
function BB:DepotList()
  local out = {}
  local d = BananaBankDB.rules and BananaBankDB.rules.depots
  if not d then return out end
  if d[1] ~= nil then
    for i = 1, getn(d) do
      if d[i].n and d[i].n ~= "" then table.insert(out, { n = d[i].n, k = d[i].k }) end
    end
  else
    for kind, name in pairs(d) do
      if type(name) == "string" and name ~= "" then table.insert(out, { n = name, k = kind }) end
    end
  end
  return out
end

function BB:DepotChars()
  local map = {}
  local list = self:DepotList()
  for i = 1, getn(list) do map[list[i].n] = list[i].k end
  return map
end

function BB:DepotHas(kind)
  local list = self:DepotList()
  for i = 1, getn(list) do
    if list[i].k == kind then return true end
  end
  return false
end

function BB:DepotOf(name)
  if not name then return nil end
  return self:DepotChars()[name]
end

-- Bestand der Lagerchars einer Art, wie GetStock aufgebaut
function BB:DepotStock(kind)
  local out = {}
  local db = BananaBankDB
  for name, k in pairs(self:DepotChars()) do
    local snap = k == kind and db.snaps[name]
    if snap and self:MayBeBank(name) then
      for id, it in pairs(snap.items) do
        local e = out[id]
        if not e then
          e = { c = 0, q = it.q, t = it.t, n = it.n, per = {} }
          out[id] = e
        end
        if it.k and not e.k then e.k = it.k end
        if it.s and not e.s then e.s = it.s end
        e.c = e.c + it.c
        e.per[name] = (e.per[name] or 0) + it.c
      end
    end
  end
  return out
end

function BB:SaveRules(edit)
  local me = self:Me()
  if not self:MayBeBank(me) then
    self:Print("|cffff4040" .. self.T("RL_NOPERM") .. "|r")
    return false
  end
  for i = 1, getn(BB.RULE_KEYS) do
    local sp = edit[BB.RULE_KEYS[i]]
    if not sp or not sp.n then
      self:Print("|cffff4040" .. self.T("RL_INCOMPLETE") .. "|r")
      return false
    end
  end
  local db = BananaBankDB
  local old = db.rules and db.rules.ts or 0
  local rules = { ts = math.max(time(), old + 1), by = me }
  for i = 1, getn(BB.RULE_KEYS) do
    local sp = edit[BB.RULE_KEYS[i]]
    rules[BB.RULE_KEYS[i]] = { n = sp.n, i = sp.i }
  end
  -- Lagertypen (nur wenn bearbeitet, sonst bleiben die bisherigen)
  local types = {}
  local ids = {}
  if edit.depotTypes then
    local nextNum = 1
    for i = 1, getn(edit.depotTypes) do
      local id = edit.depotTypes[i].id
      local num = id and tonumber(string.sub(id, 2))
      if num and string.sub(id, 1, 1) == "c" and num >= nextNum then nextNum = num + 1 end
    end
    for i = 1, getn(edit.depotTypes) do
      local t = edit.depotTypes[i]
      local name = cleanLabel(t.name)
      local id = t.id
      if name ~= "" and getn(types) < BB.DEPOT_TYPE_MAX then
        if not id or id == "" then id = "c" .. nextNum nextNum = nextNum + 1 end
        if not ids[id] then
          ids[id] = true
          table.insert(types, { id = id, name = name })
        end
      end
    end
    rules.depotTypes = types
  else
    local cur = self:DepotTypes()
    for i = 1, getn(cur) do ids[cur[i].id] = true end
    if db.rules and db.rules.depotTypes then rules.depotTypes = db.rules.depotTypes end
  end
  -- Lagerchars (optional)
  rules.depots = {}
  local seen = {}
  for i = 1, getn(edit.depots or {}) do
    local d = edit.depots[i]
    local n = d.n and d.n ~= "" and BB.CleanCharName(d.n) or nil
    if n and d.k and ids[d.k] and not seen[n] and getn(rules.depots) < BB.DEPOT_MAX then
      seen[n] = true
      table.insert(rules.depots, { n = n, k = d.k })
    end
  end
  -- Keywords (Offiziersnotiz): nur wenn bearbeitet, sonst bleiben die bisherigen
  if edit.keywords then
    rules.keywords = {}
    local used = {}
    for i = 1, getn(edit.keywords) do
      local k = edit.keywords[i]
      local kw = BB.CleanKeyword(k.kw)
      if kw ~= "" and k.prof and BB.KW_PROF_SET[k.prof] and not used[kw] and getn(rules.keywords) < BB.KW_MAX then
        used[kw] = true
        table.insert(rules.keywords, { kw = kw, prof = k.prof })
      end
    end
  elseif db.rules and db.rules.keywords then
    rules.keywords = db.rules.keywords
  end
  db.rules = rules
  self:PushRules()
  self:Print(self.T("RL_SAVED_MSG"))
  if self.UI then self.UI:Refresh() end
  return true
end

local function cleanName(s)
  s = BB.Clean(s or "")
  s = string.gsub(s, ",", "")
  return s
end

function BB:SerializeRules(rules)
  local parts = { rules.ts, BB.Clean(rules.by or "") }
  for i = 1, getn(BB.RULE_KEYS) do
    local sp = rules[BB.RULE_KEYS[i]]
    table.insert(parts, cleanName(sp.n) .. "," .. (sp.i or 0))
  end
  local dep = {}
  local list = {}
  local d = rules.depots
  if d and d[1] ~= nil then list = d
  elseif d then for kind, name in pairs(d) do table.insert(list, { n = name, k = kind }) end end
  for i = 1, getn(list) do
    if list[i].n and list[i].n ~= "" then table.insert(dep, list[i].k .. ":" .. cleanName(list[i].n)) end
  end
  table.insert(parts, table.concat(dep, ";"))
  local ty = {}
  local tl = rules.depotTypes
  if tl then
    for i = 1, getn(tl) do
      if tl[i].id and tl[i].name and tl[i].name ~= "" then table.insert(ty, tl[i].id .. ":" .. cleanLabel(tl[i].name)) end
    end
  end
  local tyStr = "*"                       -- Standardtypen
  if tl then tyStr = (getn(ty) > 0) and table.concat(ty, ";") or "-" end
  table.insert(parts, tyStr)
  local kws = {}
  for i = 1, getn(rules.keywords or {}) do
    local k = rules.keywords[i]
    table.insert(kws, k.kw .. ":" .. k.prof)
  end
  table.insert(parts, (getn(kws) > 0) and table.concat(kws, ";") or "-")
  return table.concat(parts, "~")
end

function BB:ParseRules(payload)
  local f = BB.Split(payload or "", "~")
  local ts = tonumber(f[1])
  if not ts or not f[2] or f[2] == "" then return nil end
  local rules = { ts = ts, by = f[2] }
  for i = 1, getn(BB.RULE_KEYS) do
    local sp = BB.Split(f[2 + i] or "", ",")
    if not sp[1] or sp[1] == "" or not tonumber(sp[2]) then return nil end
    rules[BB.RULE_KEYS[i]] = { n = sp[1], i = tonumber(sp[2]) }
  end
  -- Typen zuerst, damit die Lagerchars auf gueltige Typen zeigen ("*" oder fehlend = Standardtypen)
  if f[8] ~= nil and f[8] ~= "*" then
    local types = {}
    if f[8] ~= "-" then
      for _, part in ipairs(BB.Split(f[8], ";")) do
        local d = BB.Split(part, ":")
        local id, name = d[1], cleanLabel(d[2] or "")
        if id and string.find(id, "^[%a%d]+$") and name ~= "" and getn(types) < BB.DEPOT_TYPE_MAX then
          table.insert(types, { id = id, name = name })
        end
      end
    end
    rules.depotTypes = types
  end
  rules.keywords = {}
  if f[9] and f[9] ~= "-" then
    for _, part in ipairs(BB.Split(f[9], ";")) do
      local d = BB.Split(part, ":")
      local kw = BB.CleanKeyword(d[1])
      if kw ~= "" and d[2] and BB.KW_PROF_SET[d[2]] and getn(rules.keywords) < BB.KW_MAX then
        table.insert(rules.keywords, { kw = kw, prof = d[2] })
      end
    end
  end
  local valid = { welcome = true, raid = true }
  if rules.depotTypes then
    valid = {}
    for i = 1, getn(rules.depotTypes) do valid[rules.depotTypes[i].id] = true end
  end
  rules.depots = {}
  for _, part in ipairs(BB.Split(f[7] or "", ";")) do
    local d = BB.Split(part, ":")
    local kind = d[1]
    if valid[kind] and BB.CleanCharName and d[2] and BB.CleanCharName(d[2]) and getn(rules.depots) < BB.DEPOT_MAX then
      table.insert(rules.depots, { n = BB.CleanCharName(d[2]), k = kind })
    end
  end
  return rules
end

function BB:PushRules()
  local rules = BananaBankDB.rules
  if not rules then return end
  self:SendTransfer("R", "one", self:SerializeRules(rules))
end

-- Nur von einem verifizierten Bank-Char (Rang laut eigener Gildenliste), neuerer Stand gewinnt
function BB:MergeRules(payload)
  local r = self:ParseRules(payload)
  if not r then return false end
  local cur = BananaBankDB.rules
  if r.ts > time() + 86400 or (cur and r.ts <= (cur.ts or 0)) then return false end
  if not self:MayBeBank(r.by) then
    self:Debug("Regeln von " .. tostring(r.by) .. " verworfen (kein Bank-Rang)")
    return false
  end
  BananaBankDB.rules = r
  if self.UI then self.UI:Refresh() end
  return true
end


-- ------------------------------------------------------------
-- Keywords in der Offiziersnotiz: [B, GSN, GE]
-- ------------------------------------------------------------
BB.KW_PROFS = { "alch", "bs", "ench", "eng", "lw", "tail", "jc", "cook", "fa" }
BB.KW_PROF_SET = {}
for i = 1, getn(BB.KW_PROFS) do BB.KW_PROF_SET[BB.KW_PROFS[i]] = true end
BB.KW_MAX = 10

function BB.CleanKeyword(x)
  x = string.upper(BB.Clean(x or ""))
  x = string.gsub(x, "[^%w]", "")
  if string.len(x) > 6 then x = string.sub(x, 1, 6) end
  return x
end

-- alle Keywords aus einem Notiztext: "[B, GS]" gibt { "B", "GS" }
function BB:ParseNoteKeywords(note)
  local out = {}
  note = note or ""
  local pos = 1
  while true do
    local a, b, inner = string.find(note, "%[([^%]]*)%]", pos)
    if not a then break end
    for _, part in ipairs(BB.Split(inner, ",")) do
      local kw = BB.CleanKeyword(part)
      if kw ~= "" then table.insert(out, kw) end
    end
    pos = b + 1
  end
  return out
end

-- Keywords eines Spielers: aus der Offiziersnotiz, wenn dieser Client sie lesen darf, sonst aus der
-- Liste, die die Bank-Chars an die Gilde senden
function BB:KeywordsOf(name)
  local e = BananaBankDB.ranks[name]
  if self.canSeeNotes then
    local list = {}
    if e and e.kw then list = BB.Split(e.kw, ",") end
    return list
  end
  local r = BananaBankDB.rights
  local kw = r and r.map and r.map[name]
  if kw then return BB.Split(kw, ",") end
  return {}
end

-- Hat der Spieler ein Keyword, das laut Regelsatz zu diesem Beruf gehoert?
function BB:HasProfKeyword(name, prof)
  local rules = BananaBankDB.rules
  if not rules or not rules.keywords then return false end
  local mine = self:KeywordsOf(name)
  for i = 1, getn(mine) do
    for j = 1, getn(rules.keywords) do
      if rules.keywords[j].kw == mine[i] and rules.keywords[j].prof == prof then return true end
    end
  end
  return false
end

-- ------------------------------------------------------------
-- Rechte-Liste: Bank-Chars mit "Offiziersnotiz sehen" senden Spieler -> Keywords an die Gilde,
-- damit jeder Client seine eigenen Rechte kennt (die eigene Notiz sieht er sonst nicht).
-- ------------------------------------------------------------
function BB:RightsMap()
  local map = {}
  for name, e in pairs(BananaBankDB.ranks) do
    if e.kw and e.kw ~= "" then map[name] = e.kw end
  end
  return map
end

local function rightsDigest(map)
  local keys = {}
  for name in pairs(map) do table.insert(keys, name) end
  table.sort(keys)
  local h = 0
  for i = 1, getn(keys) do h = mod(h + BB.Hash(keys[i] .. map[keys[i]]), 16777213) end
  return getn(keys) .. ":" .. h
end

function BB:RightsRefresh()
  if not self:MayBeBank(self:Me()) then return end
  local map = self:RightsMap()
  local dg = rightsDigest(map)
  local db = BananaBankDB
  if db.rights and db.rights.dg == dg then return end
  db.rights = { ts = math.max(time(), ((db.rights and db.rights.ts) or 0) + 1), by = self:Me(), map = map, dg = dg }
  self:SchedulePush("K")
end

function BB:SchedulePush(kind)
  if kind == "K" and self.After then
    self:After(2 + math.random() * 3, function() BB:PushRights() end, "push:K")
  end
end

function BB:SerializeRights(r)
  local parts = { r.ts, BB.Clean(r.by or "") }
  local n = 0
  for name, kw in pairs(r.map) do
    if n < 120 then
      table.insert(parts, BB.Clean(name) .. ":" .. BB.Clean(kw))
      n = n + 1
    end
  end
  return table.concat(parts, "~")
end

function BB:ParseRights(payload)
  local f = BB.Split(payload or "", "~")
  local ts = tonumber(f[1])
  if not ts or not f[2] or f[2] == "" then return nil end
  local r = { ts = ts, by = f[2], map = {} }
  for i = 3, getn(f) do
    local d = BB.Split(f[i], ":")
    if d[1] and d[1] ~= "" and d[2] and d[2] ~= "" then r.map[d[1]] = d[2] end
  end
  return r
end

function BB:PushRights()
  local r = BananaBankDB.rights
  if not r then return end
  self:SendTransfer("K", "one", self:SerializeRights(r))
end

function BB:MergeRights(payload)
  local r = self:ParseRights(payload)
  if not r then return false end
  local cur = BananaBankDB.rights
  if r.ts > time() + 86400 or (cur and r.ts <= (cur.ts or 0)) then return false end
  if not self:MayBeBank(r.by) then return false end
  r.dg = rightsDigest(r.map)
  BananaBankDB.rights = r
  if self.UI then self.UI:Refresh() end
  return true
end

-- ------------------------------------------------------------
-- Items: Taschen nur mit Keyword B, Lager nie
-- ------------------------------------------------------------
-- liegt das Item nur in einem Lager (und nicht im normalen Bestand)?
function BB:InDepotOnly(id)
  if not (self.DepotChars and next(self:DepotChars())) then return false end
  local main = self.stockCache and self.stockCache[id]
  if main and main.c > 0 then return false end
  local db = BananaBankDB
  for name in pairs(self:DepotChars()) do
    local snap = db.snaps[name]
    if snap and snap.items[id] then return true end
  end
  return false
end

function BB:ItemIsBag(id)
  local e = self.stockCache and self.stockCache[id]
  if not e then return false end
  local k = self:ResolveCategory(id, e)
  return k == "bag"
end

function BB:KeywordProfLabel(prof)
  if prof == "bags" then return self.T("KW_BAGS") end
  return self.T("SUB_" .. string.upper(prof or "other"))
end

-- ------------------------------------------------------------
-- Verkaufsliste: was dürfen Gildenmitglieder kaufen?
-- Automatisch im Verkauf: alle BOE-Items, alle Rezepte, alle Taschen.
-- Alles andere nur, wenn ein Bank-Char es per Rechtsklick "zum Verkauf freigegeben" hat.
-- saleOv[id] = { s = "y" (freigegeben) | "a" (Freigabe zurueckgenommen), ts =, by = }, unter allen geteilt
-- ------------------------------------------------------------
function BB:SaleOverride(id)
  local o = BananaBankDB.saleOv and BananaBankDB.saleOv[id]
  if o and o.s == "y" then return o end
  return nil
end

-- true, wenn das Item von sich aus verkaufbar ist (BOE, Rezept, Tasche)
function BB:SaleAuto(id)
  if not id then return false end
  if self.IsBOE and self:IsBOE(id) then return true end
  local e = self.stockCache and self.stockCache[id]
  if e then
    local k = self:ResolveCategory(id, e)
    if k == "bag" or k == "boe" or k == "recipe" then return true end
  end
  return false
end

-- Gildenitem: bleibt fuer die Gilde, wird nie angeboten und taucht im normalen Export nicht auf
function BB:IsGuildItem(id)
  local o = BananaBankDB.saleOv and BananaBankDB.saleOv[id]
  return (o and o.s == "g") and true or false
end

function BB:IsForSale(id)
  if self:IsGuildItem(id) then return false end
  return (self:SaleOverride(id) or self:SaleAuto(id)) and true or false
end

-- Anfragen vor der Einfuehrung der Verkaufsliste bleiben gueltig
function BB:SaleRuleApplies(reqTs)
  local since = BananaBankDB.saleSince
  if not since then
    since = time()
    BananaBankDB.saleSince = since
  end
  if reqTs and reqTs < since then return false end
  return true
end

-- state: "y" = zum Verkauf freigegeben, "g" = Gildenitem, "a" = Markierung zurueckgenommen
function BB:SetSaleState(id, state)
  if not id or not self:IsBank() or not self:MayBeBank(self:Me()) then return false end
  local db = BananaBankDB
  db.saleOv = db.saleOv or {}
  local ts = time()
  local cur = db.saleOv[id]
  if cur and cur.ts >= ts then ts = cur.ts + 1 end
  db.saleOv[id] = { s = state, ts = ts, by = self:Me() }
  self:After(3, function() BB:PushSale() end, "salepush")
  return true
end

function BB:SetSale(id, on)
  return self:SetSaleState(id, on and "y" or "a")
end

function BB:SetGuildItem(id, on)
  return self:SetSaleState(id, on and "g" or "a")
end

function BB:SaleCount()
  local n = 0
  for _, o in pairs(BananaBankDB.saleOv or {}) do
    if o.s == "y" then n = n + 1 end
  end
  return n
end

function BB:SerializeSale()
  local recs = {}
  for id, o in pairs(BananaBankDB.saleOv or {}) do
    table.insert(recs, id .. ":" .. o.s .. ":" .. o.ts .. ":" .. BB.Clean(o.by or ""))
  end
  return table.concat(recs, ";")
end

function BB:ParseSale(payload)
  local out = {}
  for _, rec in ipairs(BB.Split(payload or "", ";")) do
    local f = BB.Split(rec, ":")
    local id, ts = tonumber(f[1]), tonumber(f[3])
    if id and ts and (f[2] == "y" or f[2] == "a" or f[2] == "g") and f[4] and f[4] ~= "" then
      table.insert(out, { id = id, s = f[2], ts = ts, by = f[4] })
    end
  end
  return out
end

-- nur von verifizierten Bank-Chars, je Item gewinnt der neuere Eintrag
function BB:MergeSale(payload)
  local db = BananaBankDB
  db.saleOv = db.saleOv or {}
  local changed = false
  for _, r in ipairs(self:ParseSale(payload)) do
    local cur = db.saleOv[r.id]
    if r.ts <= time() + 86400 and (not cur or r.ts > cur.ts) and self:MayBeBank(r.by) then
      db.saleOv[r.id] = { s = r.s, ts = r.ts, by = r.by }
      changed = true
    end
  end
  if changed and self.UI then self.UI:Refresh() end
  return changed
end

function BB:SaleDigest()
  local n, sum = 0, 0
  for id, o in pairs(BananaBankDB.saleOv or {}) do
    n = n + 1
    sum = mod(sum + BB.Hash(id .. o.s .. o.ts), 16777213)
  end
  return n, sum
end

function BB:PushSale()
  if BB.Count(BananaBankDB.saleOv or {}) == 0 then return end
  self:SendTransfer("F", "one", self:SerializeSale())
end

function BB:PrintSale()
  local list = {}
  for id, o in pairs(BananaBankDB.saleOv or {}) do
    if o.s == "y" then table.insert(list, id) end
  end
  self:Print(string.format(self.T("SALE_LIST_HEAD"), getn(list)))
  table.sort(list)
  for i = 1, getn(list) do
    local o = BananaBankDB.saleOv[list[i]]
    DEFAULT_CHAT_FRAME:AddMessage("  " .. self:ColoredName(list[i]) .. "  |cff999999(" .. tostring(o.by) .. ")|r")
  end
  local gl = {}
  for id, o in pairs(BananaBankDB.saleOv or {}) do
    if o.s == "g" then table.insert(gl, id) end
  end
  table.sort(gl)
  self:Print(string.format(self.T("GI_LIST_HEAD"), getn(gl)))
  for i = 1, getn(gl) do
    local o = BananaBankDB.saleOv[gl[i]]
    DEFAULT_CHAT_FRAME:AddMessage("  " .. self:ColoredName(gl[i]) .. "  |cff999999(" .. tostring(o.by) .. ")|r")
  end
end

-- ------------------------------------------------------------
-- Export fuer die Pruefung der Verkaufsliste (PDF / HTML ausserhalb des Spiels)
-- /bb export        = alle Items, die noch NICHT verkaufsfaehig sind
-- /bb export sale   = alle verkaufsfaehigen Items (Kontrolle rueckwaerts)
-- /bb export guild  = alle als Gildenitem markierten Items (Kontrolle)
-- /bb export all    = alles
-- Das Ergebnis steht in den SavedVariables (db.exportData) und liegt nach /reload in der Datei.
-- ------------------------------------------------------------
local exportTip
local function exportTipFrame()
  if not exportTip then
    exportTip = BBCreateFrame("GameTooltip", "BananaBankExportTip", UIParent, "GameTooltipTemplate")
    exportTip:SetOwner(UIParent, "ANCHOR_NONE")
  end
  return exportTip
end

local function hex2(v) return string.format("%02x", math.floor((v or 1) * 255 + 0.5)) end

-- Tooltip-Zeilen eines Items: { {links, rechts, "rrggbb"}, ... } oder nil, wenn der Client das Item nicht kennt
function BB:ExportTooltip(id)
  local ok, res = pcall(function()
    local t = exportTipFrame()
    t:ClearLines()
    t:SetOwner(UIParent, "ANCHOR_NONE")
    t:SetHyperlink("item:" .. id .. ":0:0:0")
    local n = t:NumLines() or 0
    if n < 1 then return nil end
    local lines = {}
    for i = 1, math.min(n, 30) do
      local L = BBGetGlobal("BananaBankExportTipTextLeft" .. i)
      local R = BBGetGlobal("BananaBankExportTipTextRight" .. i)
      local l = L and L:GetText() or ""
      local r = R and R:GetText() or ""
      if r == "" then r = nil end
      local cr, cg, cb = 1, 1, 1
      if L and L.GetTextColor then cr, cg, cb = L:GetTextColor() end
      if l ~= "" or r then
        table.insert(lines, { string.sub(l, 1, 120), r and string.sub(r, 1, 60) or "", hex2(cr) .. hex2(cg) .. hex2(cb) })
      end
    end
    if getn(lines) == 0 then return nil end
    return lines
  end)
  if ok then return res end
  return nil
end

function BB:ExportStart(mode)
  mode = mode or "open"
  local stock = self:GetStock()
  local ids = {}
  for id in pairs(stock) do
    local sale = self:IsForSale(id)
    local gi = self:IsGuildItem(id)
    if mode == "all" or (mode == "guild" and gi) or (mode == "sale" and sale) or (mode == "open" and not sale and not gi) then
      table.insert(ids, id)
    end
  end
  table.sort(ids)
  if getn(ids) == 0 then self:Print(self.T("EXP_NONE")) return end
  self.exportJob = { mode = mode, ids = ids, pos = 1, items = {}, noTip = 0 }
  self:Print(string.format(self.T("EXP_START"), getn(ids)))
  self:ExportStep()
end

function BB:ExportStep()
  local job = self.exportJob
  if not job then return end
  local stock = self.stockCache or self:GetStock()
  local last = math.min(job.pos + 14, getn(job.ids))
  for i = job.pos, last do
    local id = job.ids[i]
    local e = stock[id]
    if e then
      local k, s = self:ResolveCategory(id, e)
      local per = {}
      for bank, c in pairs(e.per or {}) do table.insert(per, bank .. " " .. c) end
      table.sort(per)
      local tip = self:ExportTooltip(id)
      if not tip then job.noTip = job.noTip + 1 end
      -- AH-Preis laut letztem Scan: Rohschnitt der guenstigsten Angebote, wenn gespeichert;
      -- sonst aus dem Gildenpreis zurueckgerechnet (pderived = 1, "ca.")
      local ah = {}
      local pr = BananaBankDB.prices[id]
      if pr and pr.u and pr.u > 0 then
        ah.src, ah.ts, ah.n, ah.lo = pr.src, pr.ts, pr.n, pr.lo
        ah.a = pr.a
        if not ah.a and pr.src == "ah" then
          ah.a = math.floor(pr.u / (BB.PRICE_FACTOR or 0.5))
          ah.derived = true
        end
      end
      table.insert(job.items, {
        id = id, n = e.n or ("#" .. id), q = e.q or 1, c = e.c or 0, tex = e.t or "", k = k or "", s = s or "",
        cr = e.cr or "", p = (self:GetPrice(id)) or 0, sale = self:IsForSale(id) and 1 or 0, gi = self:IsGuildItem(id) and 1 or 0,
        pa = ah.a or 0, pl = ah.lo or 0, pn = ah.n or 0, pts = ah.ts or 0, psrc = ah.src or "", pderived = ah.derived and 1 or 0,
        per = table.concat(per, ", "), tip = tip,
      })
    end
  end
  job.pos = last + 1
  if job.pos <= getn(job.ids) then
    self:After(0.05, function() BB:ExportStep() end, "exportstep")
    return
  end
  BananaBankDB.exportData = { ts = time(), mode = job.mode, by = self:Me(), version = self.VERSION, items = job.items }
  self:Print(string.format(self.T("EXP_DONE"), getn(job.items), job.noTip))
  self.exportJob = nil
end

-- Import: Liste von Item-IDs.
--   "123" = zum Verkauf freigeben      "-123"  = Freigabe zuruecknehmen
--   "g123" = als Gildenitem markieren  "-g123" = Gildenitem-Markierung entfernen
-- Nur Bank-Raenge.
function BB:SaleImport(text)
  if not self:IsBank() or not self:MayBeBank(self:Me()) then
    self:Print("|cffff4040" .. self.T("ERR_NOT_BANK") .. "|r")
    return
  end
  local on, off, gon, goff, skipped = 0, 0, 0, 0, 0
  for tok in BBgfind(text or "", "%-?[gG]?%d+") do
    local neg = (string.sub(tok, 1, 1) == "-")
    local body = neg and string.sub(tok, 2) or tok
    local guild = (string.find(body, "^[gG]") ~= nil)
    if guild then body = string.sub(body, 2) end
    local id = tonumber(body)
    if id and id > 0 then
      if guild and not neg then
        if self:IsGuildItem(id) then skipped = skipped + 1
        elseif self:SetGuildItem(id, true) then gon = gon + 1 end
      elseif guild and neg then
        if self:IsGuildItem(id) and self:SetGuildItem(id, false) then goff = goff + 1 else skipped = skipped + 1 end
      elseif not neg then
        if self:IsForSale(id) then
          skipped = skipped + 1
        elseif self:SetSale(id, true) then
          on = on + 1
        end
      else
        if self:SaleOverride(id) and self:SetSale(id, false) then off = off + 1 else skipped = skipped + 1 end
      end
    end
  end
  self:Print(string.format(self.T("SALE_IMPORT_DONE"), on, off, gon, goff, skipped))
  if self.UI then self.UI:Refresh() end
end

-- ------------------------------------------------------------
-- Zustaendige fuer Bankanfragen: diese Gildenmitglieder bekommen neue Anfragen aktiv angezeigt
-- notifyOv[name] = { s = "y" (zustaendig) | "a" (nicht mehr), ts =, by = }, unter allen geteilt
-- ------------------------------------------------------------
function BB:IsNotifyTarget(name)
  local o = BananaBankDB.notifyOv and BananaBankDB.notifyOv[name or self:Me()]
  return (o and o.s == "y") and true or false
end

function BB:SetNotifyTarget(name, on)
  if not name or name == "" or not self:IsBank() or not self:MayBeBank(self:Me()) then return false end
  local db = BananaBankDB
  db.notifyOv = db.notifyOv or {}
  local ts = time()
  local cur = db.notifyOv[name]
  if cur and cur.ts >= ts then ts = cur.ts + 1 end
  db.notifyOv[name] = { s = on and "y" or "a", ts = ts, by = self:Me() }
  self:After(3, function() BB:PushNotify() end, "notifypush")
  return true
end

function BB:NotifyTargets()
  local out = {}
  for name, o in pairs(BananaBankDB.notifyOv or {}) do
    if o.s == "y" then table.insert(out, name) end
  end
  table.sort(out)
  return out
end

function BB:SerializeNotify()
  local recs = {}
  for name, o in pairs(BananaBankDB.notifyOv or {}) do
    table.insert(recs, name .. ":" .. o.s .. ":" .. o.ts .. ":" .. BB.Clean(o.by or ""))
  end
  return table.concat(recs, ";")
end

function BB:ParseNotify(payload)
  local out = {}
  for _, rec in ipairs(BB.Split(payload or "", ";")) do
    local f = BB.Split(rec, ":")
    local ts = tonumber(f[3])
    if f[1] and f[1] ~= "" and ts and (f[2] == "y" or f[2] == "a") and f[4] and f[4] ~= "" then
      table.insert(out, { n = f[1], s = f[2], ts = ts, by = f[4] })
    end
  end
  return out
end

-- nur von verifizierten Bank-Raengen, je Name gewinnt der neuere Eintrag
function BB:MergeNotify(payload)
  local db = BananaBankDB
  db.notifyOv = db.notifyOv or {}
  local changed = false
  for _, r in ipairs(self:ParseNotify(payload)) do
    local cur = db.notifyOv[r.n]
    if r.ts <= time() + 86400 and (not cur or r.ts > cur.ts) and self:MayBeBank(r.by) then
      db.notifyOv[r.n] = { s = r.s, ts = r.ts, by = r.by }
      changed = true
    end
  end
  if changed and self.UI then self.UI:Refresh() end
  return changed
end

function BB:NotifyDigest()
  local n, sum = 0, 0
  for name, o in pairs(BananaBankDB.notifyOv or {}) do
    n = n + 1
    sum = mod(sum + BB.Hash(name .. o.s .. o.ts), 16777213)
  end
  return n, sum
end

function BB:PushNotify()
  if BB.Count(BananaBankDB.notifyOv or {}) == 0 then return end
  self:SendTransfer("W", "one", self:SerializeNotify())
end

-- Anzeige: Toast, Chat und Ton. Mehrere Anfragen kurz hintereinander werden zusammengefasst.
function BB:ShowBankAlert(title, sub, sound)
  self:Print("|cffffd100" .. title .. "|r " .. sub)
  if self.UI and self.UI.ShowQuestToast then self.UI:ShowQuestToast(title, sub, false) end
  if sound and PlaySound then BBPlaySound("QUESTADDED") end
end

function BB:OnNewRequest(r)
  if not r or r.p == self:Me() or r.s ~= "open" then return end
  if not self:IsNotifyTarget(self:Me()) then return end
  if time() - (r.ts or 0) > 900 then return end   -- alte Anfragen beim Abgleich nach dem Einloggen: nicht melden
  self.alertNew = self.alertNew or {}
  table.insert(self.alertNew, r)
  self:After(2, function() BB:FlushBankAlert() end, "bankalert")
end

function BB:FlushBankAlert()
  local list = self.alertNew
  self.alertNew = nil
  if not list or getn(list) == 0 then return end
  local from = {}
  for i = 1, getn(list) do from[list[i].p] = true end
  local names = {}
  for n in pairs(from) do table.insert(names, n) end
  table.sort(names)
  local sub
  if getn(list) == 1 then
    sub = string.format(self.T("BA_ONE"), names[1], BB.Count(list[1].items))
  else
    sub = string.format(self.T("BA_MANY"), getn(list), table.concat(names, ", "))
  end
  self:ShowBankAlert(self.T("BA_TITLE"), sub, true)
end

-- Erinnerung: kurz nach dem Einloggen und danach alle 20 Minuten, solange Anfragen offen sind
function BB:BankReminder()
  if self:IsNotifyTarget(self:Me()) and self.Ready and self:Ready() and self.OpenRequestCount then
    local n = self:OpenRequestCount()
    if n > 0 then self:ShowBankAlert(self.T("BA_TITLE"), string.format(self.T("BA_OPEN"), n), false) end
  end
  self:After(1200, function() BB:BankReminder() end, "bankreminder")
end

local alertFrame = BBCreateFrame("Frame")
alertFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
alertFrame:SetScript("OnEvent", function()
  if BB.alertArmed then return end
  BB.alertArmed = true
  BB:After(60, function() BB:BankReminder() end, "bankreminder")
end)
