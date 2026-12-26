-- BananaBank Einstieg: Events und Befehle

local BB = BananaBank
local getn = table.getn
local started = false

-- Hello erst senden, wenn die Gildenliste da ist und den Bank-Rang zeigt
function BB:TryHello(n)
  if self:Ready() then
    self:SendHello()
  elseif n < 12 then
    self:RequestRoster()
    self:After(5, function() BB:TryHello(n + 1) end, "hello")
  end
end

-- Taschen oeffnen loest bei Bank-Chars eine Pruefung des Bestands aus (gesendet wird nur bei Aenderung)
function BB:HookBags()
  if BB_FOREVER then return end   -- Forever: Blizzard-Funktionen nicht ersetzen (Taint), spaeter mit hooksecurefunc
  if self.bagsHooked then return end
  self.bagsHooked = true
  local names = { "ToggleBackpack", "ToggleBag", "OpenAllBags" }
  for i = 1, getn(names) do
    local name = names[i]
    local orig = BBGetGlobal(name)
    if type(orig) == "function" then
      setglobal(name, function(a, b, c)
        local r = orig(a, b, c)
        if BB:IsBank() and BB.worldReady then BB:ScheduleSnapshot(1) end
        return r
      end)
    end
  end
end

-- Protokoll aller gesendeten Chat-Nachrichten (auch blockierter, "You are unable to speak yet") mit Herkunft:
-- /bb chatlog zeigt die letzten, damit klar ist, welches Addon was senden wollte
BB.chatLog = {}
local origSendChat = SendChatMessage
if origSendChat and not BB_FOREVER then
  SendChatMessage = function(msg, ctype, lang, target)
    local stack = debugstack and debugstack(2, 1, 0) or ""
    local _, _, addon = string.find(stack, "AddOns\\([^\\]+)\\")
    local _, _, line = string.find(stack, "([^\n]+)")
    table.insert(BB.chatLog, { t = time(), ctype = ctype or "SAY", to = target, msg = msg or "", addon = addon or "?", src = line or "" })
    while table.getn(BB.chatLog) > 40 do table.remove(BB.chatLog, 1) end
    return origSendChat(msg, ctype, lang, target)
  end
end

function BB:PrintChatLog()
  local log = self.chatLog
  if table.getn(log) == 0 then self:Print(self.T("CHATLOG_EMPTY")) return end
  self:Print(string.format(self.T("CHATLOG_HEAD"), table.getn(log)))
  for i = math.max(1, table.getn(log) - 14), table.getn(log) do
    local e = log[i]
    DEFAULT_CHAT_FRAME:AddMessage(date("%H:%M:%S", e.t) .. " [" .. e.ctype .. (e.to and ("->" .. tostring(e.to)) or "") .. "] "
      .. string.sub(e.msg, 1, 90) .. "  |cff9a9cb3(" .. e.addon .. ")|r")
  end
end

local ev = BBCreateFrame("Frame", "BananaBankEvents")
local EVENTS = {
  "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "CHAT_MSG_ADDON",
  "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BAG_UPDATE", "PLAYERBANKSLOTS_CHANGED", "PLAYERBANKBAGSLOTS_CHANGED", "UNIT_INVENTORY_CHANGED", "PLAYER_MONEY",
  "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "CRAFT_SHOW", "CRAFT_UPDATE", "MAIL_SHOW", "MAIL_INBOX_UPDATE", "MAIL_CLOSED", "MAIL_SEND_SUCCESS", "MAIL_FAILED",
  "TRADE_SHOW", "TRADE_CLOSED", "TRADE_ACCEPT_UPDATE", "TRADE_TARGET_ITEM_CHANGED",
  "TRADE_PLAYER_ITEM_CHANGED", "TRADE_MONEY_CHANGED", "UI_INFO_MESSAGE",
  "AUCTION_ITEM_LIST_UPDATE", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_SHOW",
  "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
  "GUILD_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE",
}
for i = 1, table.getn(EVENTS) do ev:RegisterEvent(EVENTS[i]) end

ev:SetScript("OnEvent", function()
  if event == "ADDON_LOADED" then
    if arg1 ~= "BananaBank" then return end
    BB:InitDB()
    if not BananaBankDB.saleSince then BananaBankDB.saleSince = time() end
    BB:ApplyLanguage()
    BB:HookMail()
    BB:HookBags()
    pcall(math.randomseed, time())

  elseif event == "PLAYER_ENTERING_WORLD" then
    if started then return end
    started = true
    BB.UI:Init()
    BB.UI:BuildMinimap()
    BB:Print(string.format(BB.T("MSG_LOADED"), BB.VERSION))
    BB:CheckModules()
    BB:RequestRoster()
    BB:After(6, function() BB:RequestRoster() end, "roster")
    BB:After(5, function() BB:QuestTick() end, "questbase")
    -- ab jetzt zaehlen Taschen-Ereignisse; einmal pruefen, ob sich seit dem Abmelden etwas geaendert hat
    BB:After(6, function()
      BB.worldReady = true
      BB:ScheduleSnapshot(1)
    end, "worldready")
    BB:After(12, function() BB:TryHello(1) end, "hello")

  elseif event == "CHAT_MSG_ADDON" then
    BB:OnAddonMessage(arg1, arg2, arg3, arg4)

  elseif event == "BANKFRAME_OPENED" then
    BB.bankOpen = true
    if BB:IsBank() then BB:ScheduleSnapshot(1) end
    if BB.UI.ShowBankOverview then pcall(function() BB.UI:ShowBankOverview() end) end
    BB.UI:Refresh()

  elseif event == "BANKFRAME_CLOSED" then
    -- Scan vor dem Schliessen-Flag, damit der Bankinhalt noch lesbar ist
    if BB:IsBank() and BB.bankOpen then BB:UpdateSnapshot(false) end
    BB.bankOpen = false
    if BB.UI.HideBankOverview then pcall(function() BB.UI:HideBankOverview() end) end
    if BB:IsBank() then BB:ScheduleSnapshot(1) end
    BB.UI:Refresh()

  elseif event == "BAG_UPDATE" or event == "PLAYERBANKSLOTS_CHANGED" or event == "PLAYERBANKBAGSLOTS_CHANGED"
      or (event == "UNIT_INVENTORY_CHANGED" and arg1 == "player") then
    -- Taschen anlegen oder tauschen aendert den Bestand ebenfalls (die Tasche im Einsatz zaehlt nicht mehr)
    -- auch bei geschlossener Bank: Post verschicken, Taschen oeffnen, Items abgeben ...
    if BB:IsBank() and BB.worldReady and not BB.job then BB:ScheduleSnapshot(3) end
    if BB.UI.page == "bank" then BB:After(0.5, function() BB.UI:Refresh() end, "bagrefresh") end

  elseif event == "PLAYER_MONEY" then
    if BB:IsBank() then
      local snap = BananaBankDB.snaps[BB:Me()]
      if snap then snap.gold = GetMoney() end
    end

  elseif event == "MAIL_SHOW" then
    BB.mailOpen = true
    -- neue Mitglieder kennen: Gildenliste beim Oeffnen des Postfachs auffrischen
    if BB:IsBank() then BB:RequestRoster() end
    if BB:IsBank() and GetInboxNumItems then
      local cnt = GetInboxNumItems()
      BB:MailLog("-", true, "", 0, 0, "open", tostring(cnt or 0))
    end
    -- Briefkasten-Pruefung nie direkt im Ereignis: Post-Addons (TurtleMail) loesen beim Oeffnen viele Updates aus
    BB.inboxSnap = nil
    BB:After(1.5, function() pcall(function() BB:InboxWatch(true) end) end, "inboxwatch")
    if BB.UI.ShowMailBanks then pcall(function() BB.UI:ShowMailBanks() end) end
    BB.UI:Refresh()

  elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_UPDATE" then
    if BB.ScanTradeSkills then BB:ScanTradeSkills() end

  elseif event == "CRAFT_SHOW" or event == "CRAFT_UPDATE" then
    if BB.ScanCrafts then BB:ScanCrafts() end

  elseif event == "MAIL_INBOX_UPDATE" then
    -- der Briefkasten hat sich geaendert: die naechste gleiche Entnahme ist ein neuer Brief, kein doppelter Aufruf
    BB.inboxSerial = (BB.inboxSerial or 0) + 1
    -- verzoegert und gebuendelt (der Timer wird bei jedem Update neu gesetzt)
    if BB.InboxWatch and BB.inboxSnap then
      BB:After(0.8, function() pcall(function() BB:InboxWatch() end) end, "inboxwatch")
    end

  elseif event == "MAIL_CLOSED" then
    BB.mailOpen = false
    BB.inboxSnap = nil
    if BB.UI.HideMailBanks then pcall(function() BB.UI:HideMailBanks() end) end
    BB:Cancel("automail")
    BB.UI:Refresh()

  elseif event == "MAIL_SEND_SUCCESS" then
    BB:OnMailSent()
    if BB:IsBank() then BB:ScheduleSnapshot(2) end

  elseif event == "MAIL_FAILED" then
    BB:OnMailFailed()

  elseif event == "TRADE_SHOW" then
    BB:TradeShow()
    BB:TradeAuto()
    BB:BuyerTradeShow()
    if BB.UI then BB.UI:Refresh() end

  elseif event == "TRADE_ACCEPT_UPDATE" or event == "TRADE_TARGET_ITEM_CHANGED"
      or event == "TRADE_PLAYER_ITEM_CHANGED" or event == "TRADE_MONEY_CHANGED" then
    BB:TradeCapture()

  elseif event == "UI_INFO_MESSAGE" then
    -- Forever: arg1 = Meldungstyp, arg2 = Text; 1.12: arg1 = Text
    local msg = BB_FOREVER and arg2 or arg1
    if msg == ERR_TRADE_COMPLETE then
      BBFLog("Handel abgeschlossen erkannt, BB.trade=" .. tostring(BB.trade ~= nil))
      if BB.trade then BB:TradeCommit() end
    end

  elseif event == "TRADE_CLOSED" then
    BB:TradeClosed()
    BB:BuyerTradeClosed()

  elseif event == "AUCTION_ITEM_LIST_UPDATE" then
    BB:OnAuctionUpdate()

  elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED"
      or event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_UPDATED" then
    if BB.OnAHResult then BB:OnAHResult(event, arg1) end

  elseif event == "GUILD_ROSTER_UPDATE" or event == "PLAYER_GUILD_UPDATE" then
    BB:ReadRoster()
    BB.UI:Refresh()

  elseif event == "AUCTION_HOUSE_SHOW" then
    BB.ahOpen = true
    BB.UI:Refresh()

  elseif event == "AUCTION_HOUSE_CLOSED" then
    BB.ahOpen = false
    if BB.scan then BB:StopAHScan() end
  end
end)

-- ------------------------------------------------------------
-- Befehle
-- ------------------------------------------------------------
SLASH_BANANABANK1 = "/bb"
SLASH_BANANABANK2 = "/bananabank"
SlashCmdList["BANANABANK"] = function(msg)
  msg = msg or ""
  -- Rangnamen brauchen die Gross-/Kleinschreibung, deshalb rest im Original
  local _, _, rawCmd, rest = string.find(msg, "^(%S*)%s*(.-)$")
  local cmd = string.lower(rawCmd or "")
  rest = rest or ""
  local restLower = string.lower(rest)
  if cmd == "" or cmd == "show" then
    BB.UI:Toggle()
  elseif cmd == "anleitung" or cmd == "guide" or cmd == "tutorial" then
    BB.UI:Init()
    BB.UI:ToggleHelp()
  elseif cmd == "setbank" then
    BB:SetBank(true)
  elseif cmd == "removebank" then
    BB:SetBank(false)
  elseif cmd == "scan" then
    if BB:IsBank() then BB:UpdateSnapshot(true) else BB:Print(BB.T("ERR_NOT_BANK")) end
  elseif cmd == "quests" or cmd == "quest" then
    BB.UI:Init()
    BB.UI.frame:Show()
    BB.UI:ShowPage("quests")
  elseif cmd == "banks" or cmd == "banken" then
    if not BB:IsBank() then BB:Print(BB.T("ERR_NOT_BANK")) return end
    BB.UI:Init()
    BB.UI.frame:Show()
    BB.UI:ShowPage("banks")
  elseif cmd == "totals" or cmd == "summen" then
    BB.UI:OpenTotalsWindow("in")
  elseif cmd == "tracker" then
    BB.UI:ToggleQuestTracker()
  elseif cmd == "questlog" then
    BB:PrintQuestLog(rest)
  elseif cmd == "rights" or cmd == "rechte" then
    BB:PrintRights(rest)
  elseif cmd == "craft" then
    BB:PrintCraft(rest)
  elseif cmd == "items" or cmd == "load" then
    if BB.UI.PreloadStart then BB.UI:PreloadStart(true) end
  elseif cmd == "reissue" or cmd == "neu" then
    -- /bb reissue <Code> [Item] [Anzahl]
    local _, _, code, tail = string.find(rest or "", "^(%S+)%s*(.*)$")
    local r
    for c, req in pairs(BananaBankDB.reqs) do
      if code and string.lower(c) == string.lower(code) then r = req end
    end
    if not r then BB:Print("/bb reissue <Code> [Item] [Anzahl]") return end
    local item, num = tail, nil
    local _, _, it2, n2 = string.find(tail or "", "^(.-)%s+(%d+)$")
    if it2 then item, num = it2, tonumber(n2) end
    BB:Reissue(r, item, num)
  elseif cmd == "ahstats" then
    BB:PrintAHStats()
  elseif cmd == "ahfee" then
    -- /bb ahfee <Gold> [Anzahl]: eine Einstell-Gebuehr von Hand nachtragen (z. B. fuer Auktionen vor der Statistik)
    local _, _, g, cnt = string.find(rest or "", "^(%d+)%s*(%d*)$")
    if g and BB:IsBank() then
      BB:AddLedger({ k = "ahfee", p = BB:Me(), n = "manuell", c = tonumber(cnt) or 1, q = 1, m = tonumber(g) * BB.GOLD, code = "" })
      BB:PrintAHStats()
    else
      BB:Print("/bb ahfee <Gold> [Anzahl]")
    end
  elseif cmd == "chatlog" then
    BB:PrintChatLog()
  elseif cmd == "ah" and restLower == "check" then
    BB:AHCheck()
  elseif cmd == "ah" then
    -- /bb ah: Kandidaten fuers Auktionshaus; /bb ah keep <N>, /bb ah gold <Gold>
    local _, _, what, num = string.find(rest or "", "^(%a+)%s*(%d*)$")
    if what == "keep" and tonumber(num) then
      BananaBankDB.ahKeep = tonumber(num)
    elseif what == "gold" and tonumber(num) then
      BananaBankDB.ahKeepGold = tonumber(num)
    end
    local list, total = BB:AHCandidates(true)
    local pieces = 0
    for i = 1, table.getn(list) do pieces = pieces + list[i].sell end
    BB:Print(string.format(BB.T("AHS_COUNT"), table.getn(list), pieces, BB.Money(total)))
    BB:Print(string.format(BB.T("AHS_RULE"), BB:AHKeep(), BB:AHKeepGold()))
    for i = 1, math.min(table.getn(list), 15) do
      DEFAULT_CHAT_FRAME:AddMessage("  " .. list[i].sell .. "x " .. (list[i].n or "?") .. "  " .. BB.Money(list[i].price))
    end
  elseif cmd == "overview" or cmd == "uebersicht" then
    if BB.UI.OpenSendOverview then BB.UI:OpenSendOverview() end
  elseif cmd == "nocod" or cmd == "ohnenachnahme" then
    local r
    for c, req in pairs(BananaBankDB.reqs) do
      if string.lower(c) == string.lower(rest or "") then r = req end
    end
    if not r then BB:Print("/bb nocod <Code>") return end
    BB:SetNoCod(r)
  elseif cmd == "sent" or cmd == "versendet" then
    -- /bb sent <Code> [Anzahl]: Anfrage als versendet buchen; mit Anzahl (nur bei einem Item) gilt der Rest als nicht lieferbar
    local _, _, code, num = string.find(rest, "^(%S+)%s*(%d*)$")
    local r
    if code then
      for c, req in pairs(BananaBankDB.reqs) do
        if string.lower(c) == string.lower(code) then r = req end
      end
    end
    if not r then BB:Print("/bb sent <Code> [Anzahl]") return end
    if r.s ~= "confirmed" then BB:Print(string.format(BB.T("MSG_SENT_NEED_CONFIRMED"), r.id)) return end
    local amount = tonumber(num)
    if amount and BB.Count(r.items) ~= 1 then BB:Print(BB.T("MSG_SENT_ONE_ITEM")) return end
    BB:MarkSent(r, amount)
  elseif cmd == "reject" or cmd == "ablehnen" then
    -- /bb reject <Code>|all : Anfrage(n) auf "abgelehnt" setzen (nur Bank-Chars; die Anfragende erhaelt die Standard-Mitteilung)
    if not BB:IsBank() then BB:Print(BB.T("ERR_NOT_BANK")) return end
    local n = 0
    for code, r in pairs(BananaBankDB.reqs) do
      if (restLower == "all" or string.lower(code) == restLower) then
        local st = BB:ReqState(r)
        if st == "open" or st == "confirmed" or st == "expired" then BB:RejectRequest(r) n = n + 1 end
      end
    end
    BB:Print("reject: " .. n .. " Anfrage(n) abgelehnt")
  elseif cmd == "deliver" or cmd == "lieferung" then
    -- /bb deliver mail|trade : Lieferweg fuer Anfragen (Post oder Handel)
    if restLower == "trade" or restLower == "handel" then BB:SetDeliverMode("trade")
    elseif restLower == "mail" or restLower == "post" then BB:SetDeliverMode("mail") end
    BB:Print("deliver: " .. BB:DeliverMode())
  elseif cmd == "autopay" then
    -- /bb autopay on|off : Zahlung bei Lieferung per Handel automatisch ins Handelsfenster legen
    if restLower == "off" then BananaBankDB.autoPay = false elseif restLower == "on" then BananaBankDB.autoPay = nil end
    BB:Print("autopay: " .. (BananaBankDB.autoPay == false and "off" or "on"))
  elseif cmd == "mailconfirm" then
    -- Forever: Abfrage "Really send X these items?" beim Versand durch das Addon automatisch bestaetigen
    if restLower == "off" then BananaBankDB.mailConfirm = false elseif restLower == "on" then BananaBankDB.mailConfirm = nil end
    BB:Print("mailconfirm: " .. (BananaBankDB.mailConfirm == false and "off" or "on"))
  elseif cmd == "scale" then
    -- nur Forever-Client: Fenstergroesse (Standard 1.25)
    if not BB.FOREVER then BB:Print("scale: nur im Forever-Client")
    else
      local v = tonumber(restLower)
      if restLower == "reset" then BananaBankDB.uiScale = nil BBApplyScale() 
      elseif v and v >= 0.8 and v <= 1.6 then BananaBankDB.uiScale = v BBApplyScale() end
      BB:Print("scale: " .. BBScaleValue() .. " (0.8-1.6, reset)")
    end
  elseif cmd == "inboxwatch" then
    BananaBankDB.noInboxWatch = (rest == "off") or nil
    BB:Print("inboxwatch: " .. (BananaBankDB.noInboxWatch and "off" or "on"))
  elseif cmd == "export" then
    local m = restLower
    if m == "sale" or m == "verkauf" then m = "sale" elseif m == "guild" or m == "gilde" then m = "guild" elseif m == "all" or m == "alle" then m = "all" else m = "open" end
    if BB.ExportStart then BB:ExportStart(m) end
  elseif cmd == "saleimport" then
    if rest ~= "" then BB:SaleImport(rest) elseif BB.UI.OpenSaleImport then BB.UI:OpenSaleImport() end
  elseif cmd == "craftmats" then
    if restLower == "off" then BananaBankDB.craftMatsOff = true elseif restLower == "on" then BananaBankDB.craftMatsOff = nil end
    BB:Print("craftmats: " .. (BananaBankDB.craftMatsOff and "off" or "on"))
    if restLower ~= "on" and restLower ~= "off" and restLower ~= "" then
      BB:GetStock()
      for id, e in pairs(BB.stockCache or {}) do
        if string.find(string.lower(e.n or ""), restLower, 1, true) then
          local profs = BB:MatProfs(id)
          DEFAULT_CHAT_FRAME:AddMessage("  " .. e.n .. ": " .. (table.getn(profs) > 0 and table.concat(profs, ", ") or "-"))
        end
      end
    end
  elseif cmd == "tempbanks" then
    if restLower == "off" then BananaBankDB.tempBanksOff = true elseif restLower == "on" then BananaBankDB.tempBanksOff = nil end
    local names = {}
    for n in pairs(BB.TEMP_BANKS) do table.insert(names, n .. (BB:TempBank(n) and " (aktiv)" or "")) end
    table.sort(names)
    BB:Print("tempbanks: " .. (BananaBankDB.tempBanksOff and "off" or "on") .. " - " .. table.concat(names, ", ")
      .. " - bis " .. date("%d.%m. %H:%M", BB.TEMP_BANK_UNTIL))
  elseif cmd == "move" or cmd == "umzug" then
    local _, _, sub, a1, a2 = string.find(rest or "", "^(%a*)%s*(%S*)%s*(%S*)$")
    if sub == "now" or sub == "jetzt" then
      BB:MoveStart()
    elseif sub == "set" and a1 ~= "" then
      local valid = false
      for i = 1, table.getn(BB.MOVE_ROLES) do if BB.MOVE_ROLES[i] == a1 then valid = true end end
      if not valid then
        BB:Print(string.format(BB.T("MV_ROLE_BAD"), a1, table.concat(BB.MOVE_ROLES, ", ")))
      else
        BananaBankDB.moveChars = BananaBankDB.moveChars or {}
        if a2 == "" then BananaBankDB.moveChars[a1] = nil else BananaBankDB.moveChars[a1] = a2 end
        BB:Print(string.format(BB.T("MV_ROLE_SET"), a1, BB:MoveChar(a1) or "?"))
      end
    elseif sub == "roles" then
      for i = 1, table.getn(BB.MOVE_ROLES) do
        local r = BB.MOVE_ROLES[i]
        DEFAULT_CHAT_FRAME:AddMessage("  " .. r .. " = " .. tostring(BB:MoveChar(r)))
      end
    else
      BB.UI:OpenMoveWindow()
    end
  elseif cmd == "mailboxes" then
    if BB.MailBoxesDebug then BB:MailBoxesDebug() end
  elseif cmd == "mailbanks" then
    BananaBankDB.mailBanks = (restLower == "off") and false or nil
    if restLower == "reset" then BananaBankDB.mailBanksPos = nil end
    BB:Print("mailbanks: " .. (BB:MailBanksOn() and "on" or "off"))
  elseif cmd == "sale" or cmd == "verkauf" then
    if BB.PrintSale then BB:PrintSale() end
  elseif cmd == "reserved" or cmd == "reserviert" then
    BB:PrintReserved(rest)
  elseif cmd == "why" or cmd == "warum" then
    BB:PrintWhy(rest)
  elseif cmd == "maildebug" then
    local info = BB:MailDebugInfo()
    for i = 1, table.getn(info) do BB:Print(info[i]) end
  elseif cmd == "abgleich" or cmd == "reconcile" then
    local _, _, sub, who, nums = string.find(rest, "^(%S+)%s+(%S+)%s+(.+)$")
    if sub and (string.lower(sub) == "buchen" or string.lower(sub) == "book") then
      BB:ReconcileBook(who, nums)
    else
      BB:PrintReconcile(rest)
    end
  elseif cmd == "maillog" or cmd == "postlog" then
    BB:PrintMailLog(rest)
  elseif cmd == "ledger" or cmd == "buch" then
    BB:PrintLedger(rest)
  elseif cmd == "credit" then
    BB:CreditQuestDeliveries()
  elseif cmd == "book" then
    local _, _, player, cnt, item = string.find(rest, "^(%S+)%s+(%d+)%s+(.+)$")
    BB:ManualBook(player, cnt, item)
  elseif cmd == "stock" then
    BB:StockDebug(rest)
  elseif cmd == "find" then
    BB:FindItems(rest)
  elseif cmd == "status" then
    BB:Status()
  elseif cmd == "unhide" then
    BananaBankDB.hidden = {}
    BB:Print(BB.T("MSG_UNHIDDEN"))
    BB.UI:Refresh()
  elseif cmd == "ahscan" then
    -- /bb ahscan reset: nicht gefundene Items ("Trash" ohne Preis) beim Scan erneut suchen
    if restLower == "reset" or restLower == "none" then
      BB:Print(string.format(BB.T("MSG_AH_RESET"), BB:ResetNoPrice()))
    end
    BB:StartAHScan()
  elseif cmd == "prices" or cmd == "preise" then
    BB.UI:Init()
    BB.UI.frame:Show()
    BB.UI:ShowPage("prices")
  elseif cmd == "sync" then
    if not BB:Ready() then BB:Print("|cffff4040" .. string.format(BB.T("ERR_RANK_MISSING"), BB.BANK_RANK_LABEL) .. "|r") return end
    BB:SendHello()
    BB:Print(BB.T("MSG_SYNC"))
  elseif cmd == "lang" then
    if restLower == "de" then BB.UI:SetLanguage("deDE")
    elseif restLower == "en" then BB.UI:SetLanguage("enUS")
    else BB.UI:SetLanguage("auto") end
  elseif cmd == "minimap" then
    BananaBankDB.minimap.hide = not BananaBankDB.minimap.hide
    if BananaBankDB.minimap.hide then BB.UI.minimap:Hide() else BB.UI.minimap:Show() end
  elseif cmd == "debug" then
    BananaBankDB.debug = not BananaBankDB.debug
    BB:Print("Debug: " .. (BananaBankDB.debug and "an/on" or "aus/off"))
  elseif cmd == "gz" then
    if restLower == "test" or restLower == "test60" then
      if BB.UI.LevelTest then BB.UI:LevelTest(restLower == "test60") end
    elseif restLower == "status" then
      local held = BB.GuildHoldsGz and BB:GuildHoldsGz()
      if held then BB:Print(string.format(BB.T("LV_BLOCKED"), held))
      else BB:Print(BB.T(BB:GzOn() and "LV_STATUS_ON" or "LV_STATUS_OFF")) end
    elseif BB.SendGZ then
      BB:SendGZ(rest ~= "" and rest or nil)
    end
  elseif cmd == "support" or cmd == "spenden" then
    BB.UI:ShowThanks()
  else
    BB:Print(BB.T("HELP"))
  end
end
