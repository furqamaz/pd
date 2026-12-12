-- Run from the repository root with: lua tests/postding_smoke.lua
local frames, timers, sounds, settings
local registeredCategory, settingsEvents
local time, activity, combat, unread, senders, inbox, total, opened
local methods = {}
local function frame(parent)
    local object = setmetatable({ scripts = {}, events = {}, visible = true, parent = parent },
        { __index = methods })
    frames[#frames + 1] = object
    return object
end

function methods:CreateTexture() return frame(self) end
function methods:CreateFontString() return frame(self) end
function methods:SetScript(name, callback) self.scripts[name] = callback end
function methods:RegisterEvent(name) self.events[name] = true end
function methods:UnregisterEvent(name) self.events[name] = nil end
function methods:HookScript(name, callback)
    assert(not self.scripts[name])
    self.scripts[name] = callback
end
function methods:Show()
    local changed = not self.visible
    self.visible = true
    if changed and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function methods:Hide()
    local changed = self.visible
    self.visible = false
    if changed and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:SetShown(value)
    assert(type(value) == "boolean")
    self.visible = value
end
function methods:IsVisible()
    return self.visible and (not self.parent or self.parent:IsVisible())
end
function methods:SetPoint(...) self.point = { ... } end
function methods:GetCenter() return 500, 300 end
function methods:GetEffectiveScale() return 1 end
function methods:GetWidth() return self.width or 1000 end
function methods:GetHeight() return self.height or 600 end
function methods:SetWidth(width) self.width = width end
function methods:SetHeight(height) self.height = height end
function methods:GetStringHeight() return 30 end
function methods:GetUnboundedStringWidth() return #(self.text or "") * (self.fontSize or 26) * 0.5 end
function methods:SetFont(_, size) self.fontSize = size end
function methods:SetSize(width, height) self.width, self.height = width, height end
function methods:SetWordWrap(value) self.wordWrap = value end
function methods:SetNonSpaceWrap(value) self.nonSpaceWrap = value end
function methods:SetMaxLines(value) self.maxLines = value end
function methods:SetTexture(texture) self.texture = texture end
function methods:SetText(text) self.text = text end
function methods:SetAlpha(alpha) self.alpha = alpha end
function methods:SetScale(scale) self.scale = scale end
for _, name in ipairs({ "ClearAllPoints", "SetAllPoints", "SetFrameStrata",
    "SetFrameLevel", "EnableMouse", "SetHorizTile", "SetVertTile",
    "SetShadowColor", "SetShadowOffset", "SetTextColor", "SetJustifyH", "SetSpacing",
    "SetRotation" }) do
    methods[name] = function() end
end

function CreateFrame(_, _, parent) return frame(parent) end
function GetLocale() return "deDE" end
function GetTime() return time end
function UnitName() return "Nekrot" end
function IsInInstance() return activity ~= "none", activity end
function InCombatLockdown() return combat end
function HasNewMail() return unread end
function GetLatestThreeSenders() return senders[1], senders[2], senders[3] end
function GetInboxNumItems() return #inbox, total end
function GetInboxHeaderInfo(index)
    local mail = inbox[index]
    return nil, nil, mail.sender, mail.subject, nil, nil, nil, nil, nil, nil, nil, mail.reply
end
function GetInboxInvoiceInfo(index) return inbox[index].invoice, inbox[index].itemName end
function PlaySoundFile(path, channel)
    assert(channel == "Master")
    sounds[#sounds + 1] = path:match("[^\\]+$")
end
function CreateSettingsListSectionHeaderInitializer(name) return name end

C_Timer = {
    After = function(delay, callback)
        timers[#timers + 1] = { when = time + delay, callback = callback }
    end,
}
function C_Timer.NewTicker(delay, callback)
    local function tick()
        callback()
        C_Timer.After(delay, tick)
    end
    C_Timer.After(delay, tick)
end
AUCTION_HOUSE = "Auktionshaus"
AUCTION_REMOVED_MAIL_SUBJECT = "Auktion abgebrochen: %1$s"
STANDARD_TEXT_FONT = "font"
Enum = { PlayerInteractionType = { MailInfo = 17 }, AuctionHouseNotification = { AuctionSold = 1, AuctionWon = 2,
    AuctionExpired = 3, AuctionRemoved = 4, BidPlaced = 5, AuctionOutbid = 6 } }
C_Item = {
    GetItemNameByID = function(id)
        return ({ [4304] = "Dickes Leder", [2592] = "Wollstoff" })[id]
    end,
    GetItemInfoInstant = function(item)
        if type(item) == "number" then return item, nil, nil, nil, item + 100000 end
    end,
    GetItemIconByID = function(id) return id + 100000 end,
    GetItemInfo = function(name)
        local id = ({ ["Dickes Leder"] = 4304, Wollstoff = 2592 })[name]
        if id then
            return name, "|Hitem:" .. id .. "|h[" .. name .. "]|h",
                nil, nil, nil, nil, nil, nil, nil, id + 100000
        end
    end,
}
MinimalSliderWithSteppersMixin = { Label = { Right = "right" } }
Settings = {
    VarType = { Boolean = "boolean", Number = "number" },
    RegisterVerticalLayoutCategory = function()
        registeredCategory = { GetID = function() return 42 end }
        return registeredCategory, { AddInitializer = function() end }
    end,
    RegisterAddOnSetting = function(_, _, key, saved, _, _, default)
        assert(type(saved[key]) == type(default))
        local setting = { SetValueChangedCallback = function(self, callback)
            self.change = function(value) saved[key] = value; callback(self, value) end
        end }
        settings[key] = setting
        return setting
    end,
    CreateCheckbox = function() end,
    CreateControlTextContainer = function()
        local choices = {}
        return {
            Add = function(_, value, label) choices[value] = label end,
            GetData = function() return choices end,
        }
    end,
    CreateDropdown = function(_, setting, options) setting.choices = options() end,
    CreateSliderOptions = function(minimum, maximum, step)
        return {
            minimum = minimum, maximum = maximum, step = step,
            SetLabelFormatter = function(self, side, callback)
                assert(side == MinimalSliderWithSteppersMixin.Label.Right)
                self.label = callback
            end,
        }
    end,
    CreateSlider = function(_, setting, options) setting.slider = options end,
    RegisterAddOnCategory = function() end,
    OpenToCategory = function(id)
        opened = id
        SettingsPanel.selectedCategory = registeredCategory
        SettingsPanel:Show()
        settingsEvents["Settings.CategoryChanged"]()
    end,
}

local function fire(event, ...)
    for _, object in ipairs(frames) do
        if object.events[event] then object.scripts.OnEvent(object, event, ...) end
    end
end

local function advance(duration)
    local finish = time + duration
    while time < finish do
        local delta = math.min(0.05, finish - time)
        time = time + delta
        for index = #timers, 1, -1 do
            if timers[index].when <= time then table.remove(timers, index).callback() end
        end
        for _, object in ipairs(frames) do
            if object.scripts.OnUpdate and object:IsVisible() then
                object.scripts.OnUpdate(object, delta)
            end
        end
    end
end

function hooksecurefunc(object, method, callback)
    local original = object[method]
    object[method] = function(...)
        original(...)
        callback(...)
    end
end

local function start(savedOptions, savedMailbox, oldSenders)
    frames, timers, sounds, settings = {}, {}, {}, {}
    time, activity, combat, opened = 0, "none", false, nil
    unread, senders, inbox, total = oldSenders ~= nil, oldSenders or {}, {}, nil
    savedOptions = savedOptions or {}
    if not savedOptions.popupDelayTenths and not savedOptions.popupInterval then
        savedOptions.popupDelayTenths = 34
    end
    PostDingSettings, PostDingMailbox = savedOptions, savedMailbox
    UIParent, Minimap, SlashCmdList = frame(), frame(), {}
    settingsEvents = {}
    EventRegistry = { RegisterCallback = function(_, event, callback) settingsEvents[event] = callback end }
    SettingsPanel = frame(UIParent)
    SettingsPanel.GetCurrentCategory = function(self) return self.selectedCategory end
    SettingsPanel:Hide()
    MinimapCluster = { IndicatorFrame = { MailFrame = frame(Minimap) } }
    MinimapCluster.IndicatorFrame.MailFrame:Hide()
    C_AuctionHouse = {
        CancelAuction = function() end,
        GetOwnedAuctions = function() return {} end,
    }
    dofile("PostDing/PostDing.lua")
    fire("ADDON_LOADED", "PostDing")
    fire("PLAYER_ENTERING_WORLD")
    advance(1.1)
end

local function textObject(fragment)
    for _, object in ipairs(frames) do
        if object:IsVisible() and object.text and object.text:find(fragment, 1, true) then return object end
    end
end

local function expect(fragment)
    assert(textObject(fragment), "Missing visible text: " .. fragment)
end

local function expectItemIcon(id)
    for _, object in ipairs(frames) do
        if object:IsVisible() and object.texture == id then
            assert(object.point[1] == "LEFT" and object.point[2] == object.parent)
            return object
        end
    end
    error("Missing visible item texture: " .. id)
end

local function texture(file)
    for _, object in ipairs(frames) do
        if object:IsVisible() and type(object.texture) == "string" and object.texture:sub(-#file) == file then return object end
    end
end

local function badge(expected)
    if expected then
        local background = assert(texture("MailBadge.tga"))
        local found = false
        for _, object in ipairs(frames) do
            if object.parent == background.parent and object.text == expected and object:IsVisible() then
                found = true
                break
            end
        end
        assert(found, "Missing badge label: " .. expected)
    else
        assert(not texture("MailBadge.tga"))
    end
end

local function auction(kind, item, id)
    fire("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", Enum.AuctionHouseNotification[kind], item, id)
end

local function mailbox(headers, count)
    inbox, total = headers, count
    fire("MAIL_INBOX_UPDATE")
end

start()
SlashCmdList.POSTDING("")
assert(opened == 42)
fire("AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION", "Dickes Leder", 35)
expect("Du hast Post von der Auktion erhalten.")
assert(texture("Envelope.tga") and not texture("Coins.tga"))
badge(nil)
unread, senders = true, { "Auktionshaus der Horde" }
fire("UPDATE_PENDING_MAIL")
fire("UPDATE_PENDING_MAIL")
advance(3.75)
assert(texture("Envelope.tga").parent.point[4] ~= 500)
advance(0.6)
assert(#sounds == 1 and not textObject("Post von der Auktion"))
badge("1")

-- One purchase can have two confirmation variants and a delayed mail signal.
start(nil, { total = 0 })
fire("AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION", "Dickes Leder", 35)
auction("AuctionWon", "|Hitem:4304|h[Dickes Leder]|h", 44)
advance(11)
badge("1")
unread = true
fire("UPDATE_PENDING_MAIL")
advance(0.5)
senders = { AUCTION_HOUSE }
fire("UPDATE_PENDING_MAIL")
advance(5)
badge("1")
assert(#sounds == 1)
fire("MAIL_SHOW")
mailbox({}, 1)
badge("1")

start({ popupDelayTenths = 3 }, { total = 5 })
for _ = 1, 3 do
    fire("AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION", "Dickes Leder", 35)
end
expect("Du hast Post von der Auktion erhalten.")
badge("5")
advance(5)
badge("8")
unread, senders = true, { AUCTION_HOUSE }
fire("UPDATE_PENDING_MAIL")
advance(4.5)
badge("8")
assert(#sounds == 3 and PostDingMailbox.total == 5)
fire("MAIL_SHOW")
mailbox({}, 9)
badge("9")

start()
auction("AuctionSold", "|Hitem:4304|h[Dickes Leder]|h", 13)
auction("AuctionSold", "Wollstoff", 14)
auction("AuctionSold", "Dickes Leder", 15)
auction("AuctionSold", "Dickes Leder", 15)
expect("„Dickes Leder“ verkauft")
expectItemIcon(104304)
advance(4.3)
expect("„Wollstoff“ verkauft")
expectItemIcon(102592)
advance(4.3)
assert(#sounds == 3)

start()
C_AuctionHouse.GetOwnedAuctions = function()
    return { { auctionID = 99, itemKey = { itemID = 2592 }, quantity = 14 } }
end
fire("OWNED_AUCTIONS_UPDATED")
C_AuctionHouse.GetOwnedAuctions = function() return {} end
fire("OWNED_AUCTIONS_UPDATED")
fire("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", Enum.AuctionHouseNotification.AuctionSold, nil, 99)
expect("„Wollstoff“ verkauft")
expectItemIcon(102592)

start()
fire("AUCTION_CANCELED", 15)
auction("AuctionSold", "Dickes Leder", 15)
expect("„Dickes Leder“ verkauft")
advance(9)
assert(#sounds == 1 and not textObject("Rücksendung: Auktion abgebrochen"))

start(nil, { total = 2 })
C_AuctionHouse.CancelAuction(15)
fire("AUCTION_CANCELED", 15)
fire("AUCTION_CANCELED", 15)
advance(0.2)
expect("Rücksendung: Auktion abgebrochen")
assert(texture("Envelope.tga") and not textObject("eine Rückerstattung"))
advance(3.75)
local indicator = assert(texture("Envelope.tga"))
assert(indicator.parent.point[4] ~= 500)
advance(0.6)
badge("3")
assert(texture("MailBadge.tga").parent.scripts.OnUpdate)
assert(PostDingMailbox.total == 2 and #sounds == 1)

-- Three separately confirmed cancellations can share one pending-mail signal.
start({ popupDelayTenths = 3 }, { total = 0 })
for id = 21, 23 do
    C_AuctionHouse.CancelAuction(id)
    fire("AUCTION_CANCELED", id)
end
advance(0.2)
expect("Rücksendung: Auktion abgebrochen")
unread, senders = true, { AUCTION_HOUSE }
fire("UPDATE_PENDING_MAIL")
advance(5)
badge("3")
assert(#sounds == 3 and PostDingMailbox.total == 0)
fire("MAIL_SHOW")
mailbox({}, 3)
badge("3")

start(nil, nil, { AUCTION_HOUSE })
fire("UPDATE_PENDING_MAIL")
assert(#sounds == 0)
auction("AuctionRemoved", "Dickes Leder", 15)
assert(#sounds == 0)
fire("MAIL_SHOW")
local old = { sender = AUCTION_HOUSE, subject = "Alter Brief" }
local sold = { sender = AUCTION_HOUSE, subject = "Auktion erfolgreich" }
local returned = { sender = AUCTION_HOUSE, subject = "Auktion abgebrochen: Dickes Leder" }
local spoof = { sender = AUCTION_HOUSE, subject = returned.subject, reply = true }
mailbox({ old }, 1)
assert(#sounds == 0)
mailbox({ sold, old }, 2)
mailbox({ old, returned, sold }, 3)
mailbox({ spoof, old, returned, sold }, 4)
advance(5)
badge("4")
assert(not texture("Envelope.tga") and #sounds == 0)
fire("MAIL_CLOSED")
fire("PLAYER_LEAVING_WORLD")
fire("PLAYER_ENTERING_WORLD")
advance(2)
fire("UPDATE_PENDING_MAIL")
assert(#sounds == 0)

start()
badge(nil)
fire("MAIL_SHOW")
for _, entry in ipairs({ { 0 }, { 1, "1" }, { 98, "98" }, { 99, "99+" }, { 100, "99+" } }) do
    fire("MAIL_CLOSED")
    fire("MAIL_SHOW")
    mailbox({}, entry[1])
    badge(entry[2])
    assert(PostDingMailbox.total == entry[1])
end
fire("MAIL_CLOSED")
settings.popupDelayTenths.change(3)
SlashCmdList.POSTDING("test")
advance(1.3)
expect("Nekrot erhalten.")
advance(3.9)
local pulsingBadge = texture("MailBadge.tga").parent
assert(pulsingBadge.scale == 1 and not pulsingBadge.scripts.OnUpdate)
advance(0.2)
badge("99+")
assert(PostDingMailbox.total == 100)
assert(pulsingBadge.scale > 1 and pulsingBadge.scale <= 1.18)
advance(0.5)
assert(pulsingBadge.scale == 1 and not pulsingBadge.scripts.OnUpdate)
local nativeFrame = MinimapCluster.IndicatorFrame.MailFrame
nativeFrame.MailIcon = nativeFrame:CreateTexture()
nativeFrame:Show()
fire("UPDATE_PENDING_MAIL")
local counter = texture("MailBadge.tga").parent
assert(counter.parent == UIParent and counter.point[2] == nativeFrame.MailIcon)
assert(counter.point[3] == "BOTTOMRIGHT" and counter.point[4] == -5 and counter.point[5] == 1)

-- A native mail indicator can hide without a pending-mail event.
MinimapCluster.IndicatorFrame.MailFrame:Hide()
advance(0.05)
badge("99+")
assert(texture("MailBadge.tga").parent.point[2] ~= MinimapCluster.IndicatorFrame.MailFrame)
assert(not texture("Envelope.tga"))

-- New mail immediately after a zone change or closing the inbox is still shown.
start(nil, { total = 3 }, { "Nekrot" })
fire("PLAYER_ENTERING_WORLD")
senders = { "Nekrot", "Nekrot" }
fire("UPDATE_PENDING_MAIL")
fire("UPDATE_PENDING_MAIL")
expect("Nekrot erhalten.")
badge("3")
fire("MAIL_SHOW")
assert(not textObject("Nekrot erhalten.") and not texture("Envelope.tga"))
mailbox({}, 3)
fire("MAIL_CLOSED")
senders = { "Andere", "Nekrot", "Nekrot" }
fire("UPDATE_PENDING_MAIL")
expect("Andere erhalten.")
badge("3")
advance(4.3)
badge("4")
assert(PostDingMailbox.total == 3 and #sounds == 2)
fire("MAIL_SHOW")
mailbox({}, 6)
badge("6")
assert(PostDingMailbox.total == 6)

-- Pending-mail signals request an inbox refresh while it can return a total.
start()
local refreshed = 0
MailFrame = frame()
MailFrame.RefreshInbox = function() refreshed = refreshed + 1 end
fire("MAIL_SHOW")
mailbox({}, 0)
unread, senders = true, { "Nekrot" }
fire("UPDATE_PENDING_MAIL")
assert(refreshed == 1 and #sounds == 0)
mailbox({ { sender = "Nekrot", subject = "Neu" } }, 1)
assert(not textObject("Nekrot erhalten.") and not texture("Envelope.tga"))
badge("1")
fire("MAIL_CLOSED")
MailFrame = nil

-- Forever can open the mailbox via the interaction-manager event.
start()
SlashCmdList.POSTDING("test zaehler")
badge("3")
assert(PostDingMailbox.total == nil)
advance(5.1)
badge(nil)
fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", Enum.PlayerInteractionType.MailInfo)
mailbox({}, 7)
badge("7")
fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.MailInfo)
mailbox({}, 0)
badge("7")
start(nil, PostDingMailbox)
badge("7")

-- Read delayed inbox data even when no second event arrives.
start()
MailFrame = frame()
fire("MAIL_SHOW")
mailbox({}, 0)
badge(nil)
total = 5
advance(0.12)
badge("5")
assert(PostDingMailbox.total == 5)
MailFrame:Hide()
fire("MAIL_CLOSED")
total = 0
advance(0.3)
badge("5")
MailFrame:Show()
fire("MAIL_SHOW")
advance(0.3)
badge("5")
total = 4
advance(0.3)
badge("4")
total = 0
advance(0.3)
badge(nil)
assert(PostDingMailbox.total == 0)
MailFrame = nil

-- Additional senders can become visible without another client event.
start(nil, nil, { AUCTION_HOUSE })
fire("UPDATE_PENDING_MAIL")
advance(1.2)
assert(#sounds == 0)
senders = { "Nekrot", AUCTION_HOUSE }
advance(0.3)
expect("Du hast Post von Nekrot erhalten.")
advance(4.5)
assert(#sounds == 1)

-- Sender details can arrive just after the pending-mail event.
start()
unread = true
fire("UPDATE_PENDING_MAIL")
assert(#sounds == 0)
senders = { "Nekrot" }
advance(0.3)
expect("Du hast Post von Nekrot erhalten.")
advance(3.75)
assert(texture("Envelope.tga").parent.point[4] ~= 500)
advance(1)
assert(#sounds == 1)

-- A delayed inbox count drives the badge without re-announcing existing mail.
start()
MailFrame = frame()
fire("MAIL_SHOW")
mailbox({}, 0)
inbox = { { sender = AUCTION_HOUSE, subject = "Auktion erfolgreich" } }
total = 1
advance(0.3)
badge("1")
fire("MAIL_INBOX_UPDATE")
advance(4.5)
assert(#sounds == 0 and not texture("Envelope.tga"))
fire("MAIL_CLOSED")
MailFrame = nil

start({ combatSummary = true, hideExpired = true }, { total = 98 })
badge("98")
assert(PostDingSettings.combatSummary and PostDingSettings.hideExpired)
assert(not texture("Envelope.tga"))
fire("PLAYER_REGEN_DISABLED")
auction("AuctionSold", "Dickes Leder", 1)
auction("AuctionExpired", "Dickes Leder", 2)
fire("AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION", "Wollstoff", 55)
auction("AuctionSold", "Wollstoff", 3)
auction("AuctionSold", "Dickes Leder", 4)
unread, senders = true, { "Nekrot" }
fire("UPDATE_PENDING_MAIL")
fire("UPDATE_PENDING_MAIL")
assert(#sounds == 0)
fire("PLAYER_REGEN_ENABLED")
expect("Nekrot erhalten.")
advance(4.3)
expect("Dickes Leder“ verkauft")
advance(0.7)
expect("Dickes Leder“ verkauft")
advance(4.2)
expect("Wollstoff“ verkauft")
advance(4.3)
expect("Du hast Post von der Auktion erhalten.")
advance(10)
assert(table.concat(sounds, ",") == "Ding.ogg,Sale.ogg,Sale.ogg,Sale.ogg,Ding.ogg")

start({ instanceSummary = true, partyPopup = true, partySound = true })
activity = "party"
fire("PLAYER_ENTERING_WORLD")
auction("AuctionExpired", "Dickes Leder", 21)
auction("AuctionExpired", "Dickes Leder", 22)
auction("AuctionSold", "Dickes Leder", 23)
assert(#sounds == 0 and not texture("Hourglass.tga"))
settings.hideSales.change(true)
settings.hideSales.change(false)
fire("LOADING_SCREEN_ENABLED")
fire("PLAYER_LEAVING_WORLD")
activity = "none"
fire("PLAYER_ENTERING_WORLD")
fire("PLAYER_STARTED_MOVING")
advance(0.5)
assert(#sounds == 0 and not textObject("Zusammenfassung"))
fire("LOADING_SCREEN_DISABLED")
advance(0.5)
assert(#sounds == 0 and not textObject("Zusammenfassung"))
fire("PLAYER_STARTED_MOVING")
expect("abgelaufen")
advance(0.7)
expect("abgelaufen")
assert(texture("Hourglass.tga"))
advance(9)
assert(table.concat(sounds, ",") == "Expired.ogg,Expired.ogg")

-- A prior version's login summary is discarded, while its count is retained.
start(nil, { total = 5, pendingSummary = { { kind = "mail", remaining = 3 } } }, { "Nekrot" })
badge("5")
assert(#sounds == 0 and not textObject("Zusammenfassung"))
assert(PostDingMailbox.pendingSummary == nil)

-- Sender updates remain active while idle, including a known sender moving to first.
start(nil, { total = 1 }, { "Nekrot", "Andere" })
advance(30)
senders = { "Andere", "Nekrot" }
advance(0.3)
assert(#sounds == 0)
fire("UPDATE_PENDING_MAIL")
expect("Andere erhalten.")
advance(4.3)
badge("2")
assert(#sounds == 1)

-- A stack uses the same notice as a single item, with one postal arrival.
start(nil, { total = 0 })
fire("AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION", "Dickes Leder", 14)
local stackNotice = assert(textObject("Post von der Auktion erhalten."))
assert(stackNotice.text == "Du hast Post von der Auktion erhalten.")
advance(4.3)
badge("1")

-- Different expired items retain their icons and order at the slower interval.
start({ popupAnimation = 1 })
auction("AuctionExpired", "Dickes Leder", 110)
auction("AuctionExpired", "Wollstoff", 111)
expect("„Dickes Leder“ abgelaufen")
expectItemIcon(104304)
assert(texture("Hourglass.tga").parent.point[5] < 300)
advance(1)
assert(texture("Hourglass.tga").parent.point[5] == 300)
advance(2.75)
assert(texture("Hourglass.tga").parent.point[5] > 300)
advance(0.5)
expect("„Wollstoff“ abgelaufen")
expectItemIcon(102592)

start({ popupAnimation = 2 })
auction("AuctionExpired", "Wollstoff", 112)
assert(texture("Hourglass.tga").parent.point[5] == 300)

-- The quantity-free text and larger item texture share one row.
start({ popupFontSize = 6, popupItemIconSize = 4, popupSymbolScale = 4 })
UIParent:SetWidth(430)
auction("AuctionSold", "Dickes Leder", 130)
local label = assert(textObject("„Dickes Leder“ verkauft"))
local saleIcon = expectItemIcon(104304)
assert(label.maxLines == 1 and label.wordWrap == false and label.nonSpaceWrap == false)
assert(label.text == "„Dickes Leder“ verkauft" and label.fontSize < 38)
assert(saleIcon.width == 56 and saleIcon.parent == label.parent and saleIcon.point[5] == 0)
assert(label.point[1] == "LEFT" and label.point[4] == 66 and label.point[5] == 0)
advance(0.3)
assert(texture("Coins.tga").parent.width == 141)
settings.popupItemIconPixels.change(32)
assert(saleIcon.width == 32 and label.point[4] == 42)

-- Fast notifications start at the configured interval, with separate arrivals.
start({ popupInterval = 1 }, { total = 0 })
auction("AuctionExpired", "Dickes Leder", 210)
auction("AuctionExpired", "Wollstoff", 211)
fire("AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION", "Wollstoff", 14)
expect("„Dickes Leder“ abgelaufen")
advance(0.31)
expect("„Wollstoff“ abgelaufen")
advance(0.31)
expect("Post von der Auktion erhalten.")
badge(nil)
assert(texture("Envelope.tga"))
advance(0.6)
badge("1")
advance(0.3)
badge("2")
advance(4)
badge("3")
assert(#sounds == 3)

start({ popupInterval = 1, disableFlight = true }, { total = 0 })
auction("AuctionExpired", "Dickes Leder", 212)
fire("AUCTION_HOUSE_AUCTION_CREATED")
advance(0.35)
expect("Auktion eingestellt.")
badge("1")
assert(not texture("Envelope.tga"))
advance(4.5)
badge("1")

-- A mail signal can precede both confirmations of the same purchase.
start(nil, { total = 0 })
unread, senders = true, { AUCTION_HOUSE }
fire("UPDATE_PENDING_MAIL")
advance(0.1)
auction("AuctionWon", "|Hitem:4304|h[Dickes Leder]|h", 301)
fire("AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION", "Dickes Leder", 14)
expect("Post von der Auktion erhalten.")
advance(5)
badge("1")
assert(#sounds == 1)
fire("MAIL_SHOW")
mailbox({}, 1)
fire("MAIL_CLOSED")
fire("UPDATE_PENDING_MAIL")
advance(5)
badge("1")
assert(#sounds == 1)

-- An empty sender list is sometimes temporary and must not replay old mail.
start(nil, { total = 0 })
unread, senders = true, { "Nekrot" }
fire("UPDATE_PENDING_MAIL")
advance(5)
badge("1")
senders = {}
fire("UPDATE_PENDING_MAIL")
advance(1)
senders = { "Nekrot" }
fire("UPDATE_PENDING_MAIL")
advance(5)
badge("1")
assert(#sounds == 1)

-- A formatted sale accompanied by a bare signal is a single notification.
-- A simultaneous sale wins over a cancellation for the same auction ID.
start()
C_AuctionHouse.CancelAuction(302)
fire("AUCTION_CANCELED", 302)
fire("AUCTION_HOUSE_SHOW_NOTIFICATION", Enum.AuctionHouseNotification.AuctionSold)
auction("AuctionSold", "Wollstoff", 302)
expect("Wollstoff“ verkauft")
advance(6)
badge(nil)
assert(#sounds == 1 and not textObject("Rücksendung"))

-- A sale and the pending-funds signal produce only the sale popup.
start(nil, { total = 0 })
unread, senders = true, { AUCTION_HOUSE }
fire("UPDATE_PENDING_MAIL")
auction("AuctionSold", "Wollstoff", 304)
expect("Wollstoff“ verkauft")
assert(texture("Coins.tga") and not texture("Envelope.tga"))
advance(3.75)
assert(not texture("Envelope.tga"))
advance(2)
badge(nil)
assert(#sounds == 1)

-- A pending invoice and its payment stay silent while browsing the inbox.
start(nil, { total = 0 })
fire("MAIL_SHOW")
mailbox({}, 0)
auction("AuctionSold", "Wollstoff", 305)
local pending = { sender = AUCTION_HOUSE, subject = "Verkauft: Wollstoff",
    invoice = "seller_temp_invoice", itemName = "Wollstoff" }
mailbox({ pending }, 1)
advance(5)
assert(#sounds == 1 and not texture("Envelope.tga"))
local payment = { sender = AUCTION_HOUSE, subject = pending.subject,
    invoice = "seller", itemName = "Wollstoff" }
mailbox({ payment }, 1)
mailbox({ payment }, 1)
advance(4.5)
badge("1")
assert(#sounds == 1 and not texture("Envelope.tga"))

-- A late purchase confirmation also stays silent while the mailbox is open.
start(nil, { total = 0 })
fire("MAIL_SHOW")
mailbox({}, 0)
mailbox({ { sender = AUCTION_HOUSE, subject = "Gewonnen", invoice = "buyer" } }, 1)
fire("AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION", "Dickes Leder", 14)
advance(5)
badge("1")
assert(#sounds == 0 and not texture("Envelope.tga"))

-- A retransmission of a terminal notification must not create another flight.
start(nil, { total = 0 })
auction("AuctionExpired", "Dickes Leder", 303)
advance(35)
badge("1")
auction("AuctionExpired", "Dickes Leder", 303)
advance(5)
badge("1")
assert(#sounds == 1)

-- A burst continues in order without a cap or a pause after the fourth popup.
start({ popupDelayTenths = 3, popupLimit = 1 }, { total = 0 })
for id = 1, 10 do auction("AuctionExpired", "Artikel " .. id, 400 + id) end
expect("Artikel 1“")
for id = 2, 10 do
    advance(0.31)
    expect("Artikel " .. id .. "“")
end
advance(5.3)
badge("10")
assert(#sounds == 10)
assert(settings.popupLimit == nil and PostDingSettings.popupLimit == nil)

-- The size preview applies the live sliders without adding a sound or mail arrival.
start(nil, { total = 2 })
SlashCmdList.POSTDING("")
assert(not textObject("Größenvorschau"))
settings.previewSizes.change(true)
expect("Größenvorschau")
local demoMessage = assert(textObject("Dickes Leder“ verkauft"))
local demoIcon = expectItemIcon(104304)
local demoSymbol = assert(texture("Coins.tga"))
settings.popupFontPixels.change(34)
settings.popupItemIconPixels.change(50)
settings.popupSymbolPercent.change(125)
assert(demoMessage.fontSize == 34 and demoIcon.width == 50 and demoSymbol.width == 117.5)
badge("2")
assert(#sounds == 0)
SettingsPanel.selectedCategory = {}
settingsEvents["Settings.CategoryChanged"]()
assert(not textObject("Größenvorschau"))
SlashCmdList.POSTDING("")
expect("Größenvorschau")
SettingsPanel:Hide()
assert(not textObject("Größenvorschau"))
SettingsPanel:Show()
expect("Größenvorschau")
settings.previewSizes.change(false)
assert(not textObject("Größenvorschau"))

-- Old dropdown choices migrate, and the interval slider accepts tenths of a second.
start({ popupInterval = 3, popupFontSize = 4, popupItemIconSize = 3, popupSymbolScale = 1 })
assert(PostDingSettings.popupDelayTenths == 8 and PostDingSettings.popupInterval == nil)
assert(PostDingSettings.popupFontPixels == 30 and PostDingSettings.popupFontSize == nil)
assert(PostDingSettings.popupItemIconPixels == 48 and PostDingSettings.popupSymbolPercent == 75)
local intervalSlider = settings.popupDelayTenths.slider
assert(intervalSlider.minimum == 1 and intervalSlider.maximum == 34 and intervalSlider.step == 1)
assert(intervalSlider.label(1) == "0,1 s" and intervalSlider.label(2) == "0,2 s")
settings.popupDelayTenths.change(1)
auction("AuctionExpired", "Dickes Leder", 501)
auction("AuctionExpired", "Wollstoff", 502)
expect("„Dickes Leder“ abgelaufen")
advance(0.06)
expect("„Dickes Leder“ abgelaufen")
advance(0.05)
expect("„Wollstoff“ abgelaufen")
start(PostDingSettings)
assert(PostDingSettings.popupDelayTenths == 1)

-- Opening cancels a callback from a pending-mail signal, even before a count arrives.
start(nil, { total = 3 })
unread, senders = true, { AUCTION_HOUSE }
fire("UPDATE_PENDING_MAIL")
fire("MAIL_SHOW")
advance(0.5)
badge("3")
assert(not texture("Envelope.tga") and #sounds == 0)
mailbox({}, 5)
badge("5")
fire("MAIL_CLOSED")
fire("UPDATE_PENDING_MAIL")
advance(1)
assert(not texture("Envelope.tga") and #sounds == 0)

-- A letter already in flight is discarded when the mailbox is opened.
start({ popupDelayTenths = 3 }, { total = 0 })
unread, senders = true, { "Nekrot" }
fire("UPDATE_PENDING_MAIL")
auction("AuctionSold", "Wollstoff", 808)
advance(0.31)
assert(texture("Envelope.tga"))
fire("MAIL_SHOW")
advance(0.1)
assert(not texture("Envelope.tga"))
mailbox({}, 1)
badge("1")
advance(5)
badge("1")

for command, expected in pairs({
    ["test kauf"] = "Du hast Post von der Auktion erhalten.",
    ["test verkauf"] = "verkauft",
    ["test abgelaufen"] = "abgelaufen",
    ["test abbruch"] = "eine Rückerstattung",
    ["test auktion"] = "Du hast Post von der Auktion erhalten.",
    ["test zusammenfassung"] = "Nekrot erhalten.",
}) do
    start()
    SlashCmdList.POSTDING(command)
    expect(expected)
end

print("PostDing: simulated mailbox, auction, badge, summary, settings and slash command checks passed")
