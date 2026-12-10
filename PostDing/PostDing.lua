local root = UIParent
local asset = "Interface\\AddOns\\PostDing\\"
local de = GetLocale() == "deDE"
local function L(german, english)
    if de then return german end
    return english
end

local options = {}
local category
local activity
local activities = { party = true, raid = true, pvp = true, arena = true }
local inCombat = false

local function Scope()
    if activities[activity] then
        return activity == "arena" and "pvp" or activity
    end
    if inCombat and (not activity or activity == "none") then
        return "combat"
    end
end

local function Muted(channel)
    local scope = Scope()
    return scope and options[scope .. channel]
end

local function SummaryScope()
    local scope = Scope()
    if scope == "combat" and options.combatSummary then return "combat" end
    if scope and scope ~= "combat" and options.instanceSummary then return "instance" end
end

local function RegisterOptions(onChanged)
    local layout
    category, layout = Settings.RegisterVerticalLayoutCategory("PostDing")

    local function Section(name)
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(name))
    end

    local function Checkbox(key, name, tooltip)
        if type(options[key]) ~= "boolean" then options[key] = false end
        local setting = Settings.RegisterAddOnSetting(category, "PostDing_" .. key,
            key, options, Settings.VarType.Boolean, name, false)
        setting:SetValueChangedCallback(onChanged)
        Settings.CreateCheckbox(category, setting, tooltip)
    end

    local function ActivityCheckboxes(key, name)
        Section(name)
        Checkbox(key .. "Popup", L("Pop-ups ausblenden", "Hide pop-ups"))
        Checkbox(key .. "Sound", L("Töne stummschalten", "Mute sounds"))
    end

    ActivityCheckboxes("party", L("Dungeons", "Dungeons"))
    ActivityCheckboxes("raid", L("Schlachtzüge", "Raids"))
    ActivityCheckboxes("pvp", L("Schlachtfelder und Arenen", "Battlegrounds and arenas"))

    Section(L("Instanz-Zusammenfassung", "Instance summary"))
    Checkbox("instanceSummary", L("Zusammenfassung nach dem Verlassen anzeigen", "Show a summary after leaving"),
        L("Sammelt Meldungen in Dungeons, Schlachtzügen, Schlachtfeldern und Arenen.",
            "Collects notifications in dungeons, raids, battlegrounds, and arenas."))

    ActivityCheckboxes("combat", L("Kampf in der offenen Welt", "Open-world combat"))
    Checkbox("combatSummary", L("Zusammenfassung nach dem Kampf anzeigen", "Show a summary after combat"),
        L("Sammelt Meldungen während eines laufenden Kampfes.", "Collects notifications during combat."))

    Section(L("Auktionshaus", "Auction House"))
    Checkbox("hideSales", L("Verkaufsmeldungen ausschalten", "Disable sale notifications"))
    Checkbox("hideExpired", L("Ablaufmeldungen ausschalten", "Disable expiry notifications"))
    Settings.RegisterAddOnCategory(category)
end

local function Overlay()
    local frame = CreateFrame("Frame", nil, root)
    frame:SetFrameStrata("TOOLTIP")
    frame:SetFrameLevel(100)
    frame:EnableMouse(false)
    return frame
end

local driver = Overlay()
driver:SetSize(1, 1)
driver:SetPoint("CENTER", 0, 115)
local letter = Overlay()
local seal = letter:CreateTexture(nil, "ARTWORK")
seal:SetAllPoints()
local envelopeTexture = asset .. "Envelope.tga"
local coinsTexture = asset .. "Coins.tga"
local hourglassTexture = asset .. "Hourglass.tga"
seal:SetHorizTile(false)
seal:SetVertTile(false)

local copy = Overlay()
copy:SetSize(660, 240)
copy:SetPoint("TOP", driver, "CENTER", 0, -53)
local shade = copy:CreateTexture(nil, "BACKGROUND")
shade:SetAllPoints()
shade:SetTexture(asset .. "Shade.tga")

local heading = copy:CreateFontString(nil, "OVERLAY", "GameFontNormal")
heading:SetPoint("TOP", 0, -8)
heading:SetText(L("PostDing · Zusammenfassung", "PostDing · Summary"))

local message = copy:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
message:SetFont(STANDARD_TEXT_FONT, 26, "OUTLINE")
message:SetShadowColor(0, 0, 0, 1)
message:SetShadowOffset(0, -2)
message:SetJustifyH("CENTER")
message:SetSpacing(3)

local itemIcon = copy:CreateTexture(nil, "OVERLAY")
itemIcon:SetSize(34, 34)
itemIcon:Hide()

local lifetime = 3.4
local flightTime = 0.73
local age, intro, pulse = 0, 0, 0
local originX, originY, targetX, targetY
local current, count, isSummary
local live = {}
local deferred = { combat = {}, instance = {}, login = {} }
local collectLoginSummary = false
local summaries = {}
local Advance

local function Ease(x)
    x = math.max(0, math.min(1, x))
    return x * x * (3 - 2 * x)
end

local function Centre(frame)
    local x, y = frame:GetCenter()
    if x and y then
        local scale = frame:GetEffectiveScale() / root:GetEffectiveScale()
        return x * scale, y * scale
    end
end

local function MailIcon()
    local indicator = MinimapCluster and MinimapCluster.IndicatorFrame
    return (indicator and indicator.MailFrame) or MiniMapMailFrame
end

local badge, badgeText, badgeParent, fallbackBadgeAnchor
local mailboxCount, badgePreview
local inboxRevision, estimatedArrivals = 0, 0
local pendingPurchaseMail, purchaseMailDeadline = 0, 0
local seenSinceSnapshot = {}
local hookedMailIcons = {}

local function Destination()
    local icon = MailIcon()
    local destination = icon and (icon.MailIcon or icon) or fallbackBadgeAnchor or Minimap
    if destination then
        local x, y = Centre(destination)
        if x and y then return x, y end
    end
    return root:GetWidth() - 42, root:GetHeight() - 42
end

local badgePulseTime
local badgePulseDuration = 0.34

local function AnimateBadge(self, delta)
    badgePulseTime = badgePulseTime + delta
    local progress = math.min(1, badgePulseTime / badgePulseDuration)
    self:SetScale(1 + 0.18 * math.sin(math.pi * progress))
    if progress == 1 then
        self:SetScript("OnUpdate", nil)
        self:SetScale(1)
    end
end

local function UpdateBadge()
    if not Minimap then return end
    local icon = MailIcon()
    if icon and not hookedMailIcons[icon] then
        hookedMailIcons[icon] = true
        local function UpdateAfterLayout()
            C_Timer.After(0, UpdateBadge)
        end
        icon:HookScript("OnShow", UpdateAfterLayout)
        icon:HookScript("OnHide", UpdateAfterLayout)
    end
    if not badge then
        fallbackBadgeAnchor = CreateFrame("Frame", nil, root)
        fallbackBadgeAnchor:SetSize(26, 26)
        fallbackBadgeAnchor:SetPoint("TOPRIGHT", Minimap, "TOPRIGHT", -5, -12)
        fallbackBadgeAnchor:EnableMouse(false)

        badge = CreateFrame("Frame", nil, root)
        badge:SetFrameStrata("TOOLTIP")
        badge:SetFrameLevel(50)
        badge:SetSize(24, 24)
        badge:EnableMouse(false)

        local background = badge:CreateTexture(nil, "BACKGROUND")
        background:SetAllPoints()
        background:SetTexture(asset .. "MailBadge.tga")

        badgeText = badge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        badgeText:SetPoint("CENTER", 0, 0)
        badgeText:SetTextColor(1, 1, 1)
        badgeText:SetShadowColor(0, 0, 0, 0.8)
        badgeText:SetShadowOffset(0, -1)
    end
    local total = badgePreview or mailboxCount
    if not badgePreview and estimatedArrivals > 0 then
        total = (mailboxCount or 0) + estimatedArrivals
    end
    if not total or total <= 0 then
        badge:SetScript("OnUpdate", nil)
        badge:SetScale(1)
        badge:Hide()
        return
    end
    local nativeVisible = icon and icon:IsVisible()
    local nativeTexture = icon and icon.MailIcon
    local anchor = nativeVisible and (nativeTexture or icon) or fallbackBadgeAnchor
    if anchor ~= badgeParent then
        badgeParent = anchor
        badge:ClearAllPoints()
        badge:SetPoint("CENTER", anchor, "BOTTOMRIGHT", -5, 1)
    end
    local label = total >= 99 and "99+" or tostring(total)
    badgeText:SetFont(STANDARD_TEXT_FONT, #label > 2 and 10 or 13, "OUTLINE")
    badgeText:SetText(label)
    badge:Show()
end

local function PulseBadge()
    if badge and badge:IsVisible() then
        badgePulseTime = 0
        badge:SetScale(1)
        badge:SetScript("OnUpdate", AnimateBadge)
    end
end

local function IsMail(kind)
    return kind == "mail" or kind == "auction" or kind == "cancelled"
end

local function UsesEnvelope(kind)
    return IsMail(kind) or kind == "removed" or kind == "purchase"
end

local function TextFor(entry, n)
    local kind, name = entry.kind, entry.name
    if kind == "cancelled" then
        if n == 1 then
            return L("Du hast eine Rückerstattung von der Auktion erhalten. (1×)", "You received an auction refund. (1×)")
        end
        return L("Du hast Rückerstattungen von der Auktion erhalten. (%d×)", "You received auction refunds. (%d×)"):format(n)
    elseif kind == "removed" then
        return L("Rücksendung: Auktion abgebrochen", "Return: Auction canceled")
    elseif kind == "auction" or kind == "purchase" then
        local text = L("Du hast Post von der Auktion erhalten.", "You received auction mail.")
        return n > 1 and ("%s (%d×)"):format(text, n) or text
    elseif kind == "sale" then
        if name then return L("„%s“ verkauft (%d×)", "“%s” sold (%d×)"):format(name, n) end
        return L("Auktionshaus · Verkauft (%d×)", "Auction House · Sold (%d×)"):format(n)
    elseif kind == "expired" then
        if name then return L("Auktion für „%s“ abgelaufen (%d×)", "Auction for “%s” expired (%d×)"):format(name, n) end
        return L("Auktionshaus · Abgelaufen (%d×)", "Auction House · Expired (%d×)"):format(n)
    elseif name then
        return L("Du hast Post von %s erhalten. (%d×)", "You received mail from %s. (%d×)"):format(name, n)
    end
    return L("Du hast Post erhalten. (%d×)", "You received mail. (%d×)"):format(n)
end

local function Render()
    local hasIcon = current.icon ~= nil
    local width = math.min(680, root:GetWidth() - 24)
    copy:SetWidth(width)
    heading:SetShown(isSummary == true)
    message:ClearAllPoints()
    local top = isSummary and -29 or -12
    message:SetPoint("TOPLEFT", copy, "TOPLEFT", hasIcon and 58 or 18, top)
    message:SetPoint("TOPRIGHT", copy, "TOPRIGHT", -18, top)
    message:SetText(TextFor(current, count))
    if hasIcon then
        local textWidth = math.min(message:GetStringWidth(), width - 76)
        itemIcon:ClearAllPoints()
        itemIcon:SetPoint("CENTER", message, "CENTER", -textWidth / 2 - 22, 0)
        itemIcon:SetTexture(current.icon)
    end
    itemIcon:SetShown(hasIcon)
    copy:SetHeight(math.max(38, message:GetStringHeight()) + (isSummary and 43 or 25))
end

local function Draw()
    local mail = UsesEnvelope(current.kind)
    local flight = Ease((age - lifetime) / flightTime)
    local arc = math.sin(math.pi * flight)
    local appear = Ease(intro / 0.22)
    local bump = math.sin(math.pi * math.min(1, pulse / 0.24))
    local iconSize = mail and (150 - 129 * flight) or 94
    local size = iconSize * (0.92 + 0.08 * appear)
    local x, y = originX, originY
    if targetX then
        x = x + (targetX - x) * flight - 32 * arc
        y = y + (targetY - y) * flight + 46 * arc
    end
    letter:ClearAllPoints()
    letter:SetPoint("CENTER", root, "BOTTOMLEFT", x, y)
    letter:SetSize(size, size)
    letter:SetAlpha(appear * (1 - (mail and Ease((flight - 0.83) / 0.17) or flight)))
    seal:SetRotation(mail and 0.24 * arc or 0)
    message:SetScale(1 + 0.045 * bump)
    copy:SetAlpha(appear * (1 - Ease((age - lifetime) / 0.40)))
end

local function ClosePopup()
    driver:Hide()
    letter:Hide()
    copy:Hide()
    current, count, isSummary = nil, nil, nil
end

local sounds = {
    mail = "Ding.ogg", auction = "Ding.ogg", cancelled = "Ding.ogg", removed = "Ding.ogg",
    purchase = "Ding.ogg", sale = "Sale.ogg", expired = "Expired.ogg",
}

local function Enabled(kind)
    return not ((kind == "sale" and options.hideSales) or (kind == "expired" and options.hideExpired))
end

local function Sound(kind)
    if Enabled(kind) and not Muted("Sound") then
        PlaySoundFile(asset .. sounds[kind], "Master")
    end
end

local function StartPopup(entry, summary)
    current, count, isSummary = entry, 1, summary
    age, intro, pulse = 0, 0, 0.24
    originX, originY = Centre(driver)
    if not originX then
        originX, originY = root:GetWidth() / 2, root:GetHeight() / 2 + 115
    end
    targetX, targetY = nil, nil
    seal:SetTexture(UsesEnvelope(entry.kind) and envelopeTexture
        or entry.kind == "expired" and hourglassTexture or coinsTexture)
    letter:Show()
    copy:Show()
    driver:Show()
    Render()
    Draw()
    Sound(entry.kind)
end

local function MergeArrivals(group, entry)
    if entry == group or entry.inboxRevision ~= inboxRevision then return end
    local previous = group.inboxRevision == inboxRevision and group.arrivals or 0
    group.inboxRevision = inboxRevision
    group.arrivals = previous + entry.arrivals
end

local function Increment(entry)
    MergeArrivals(current, entry)
    count = count + 1
    current.icon = current.icon or entry.icon
    age, pulse = 0, 0
    Render()
    Draw()
    Sound(entry.kind)
end

local function Matches(first, second)
    return first.kind == second.kind and first.key == second.key
        and (first.key ~= nil or IsMail(first.kind) or first.kind == "removed" or first.kind == "purchase")
end

local function Append(queue, entry, groupAll)
    for index = #queue, groupAll and 1 or math.max(1, #queue), -1 do
        local group = queue[index]
        if Matches(group, entry) then
            MergeArrivals(group, entry)
            group.remaining = group.remaining + entry.remaining
            group.icon = group.icon or entry.icon
            return
        end
    end
    queue[#queue + 1] = entry
end

local function Deliver(kind, name, icon, key, closedMailboxArrival)
    if not Enabled(kind) then return end
    local entry = {
        kind = kind, name = name and name:gsub("|", "||"), icon = icon,
        key = key or name, remaining = 1,
        inboxRevision = closedMailboxArrival and inboxRevision or nil,
        arrivals = closedMailboxArrival and 1 or 0,
    }
    local scope = collectLoginSummary and "login" or SummaryScope()
    if scope then
        Append(deferred[scope], entry, true)
    elseif Muted("Popup") then
        Sound(kind)
    elseif current and not isSummary and age < lifetime and Matches(current, entry) then
        Increment(entry)
    else
        Append(live, entry)
        Advance()
    end
end

Advance = function()
    if current or SummaryScope() or Muted("Popup") then return end
    local queue = #summaries > 0 and summaries or live
    while #queue > 0 do
        local entry = table.remove(queue, 1)
        if Enabled(entry.kind) then
            entry.remaining = entry.remaining - 1
            StartPopup(entry, queue == summaries)
            return
        end
    end
    if queue == summaries then Advance() end
end

local function ReleaseSummary(scope)
    local entries = deferred[scope]
    -- Preserve first arrival order within each section.
    for _, kind in ipairs({ "mail", "sale", "expired", "purchase", "removed" }) do
        for _, entry in ipairs(entries) do
            if (kind == "mail" and IsMail(entry.kind) or entry.kind == kind) and Enabled(entry.kind) then
                Append(summaries, entry)
            end
        end
    end
    deferred[scope] = {}
end

local function SaveUnplayedSummary()
    local pending = {}
    local function Save(entry)
        if entry.remaining > 0 and Enabled(entry.kind) then
            Append(pending, {
                kind = entry.kind, name = entry.name, icon = entry.icon,
                key = entry.key, remaining = entry.remaining,
            }, true)
        end
    end
    if current then Save(current) end
    for _, queue in ipairs({ summaries, deferred.login, deferred.combat, deferred.instance, live }) do
        for _, entry in ipairs(queue) do Save(entry) end
    end
    PostDingMailbox.pendingSummary = pending
end

local function UpdateVisibility()
    if SummaryScope() ~= "combat" then ReleaseSummary("combat") end
    if not activities[activity] or not options.instanceSummary then ReleaseSummary("instance") end
    if current and not Enabled(current.kind) then ClosePopup() end
    local blocked = Muted("Popup") or SummaryScope()
    if current then
        if blocked and not isSummary then
            ClosePopup()
        else
            driver:SetShown(not blocked)
            letter:SetShown(not blocked)
            copy:SetShown(not blocked)
        end
    end
    Advance()
end

driver:SetScript("OnUpdate", function(_, delta)
    age, intro, pulse = age + delta, intro + delta, pulse + delta
    if not Enabled(current.kind) then
        ClosePopup()
        Advance()
        return
    end
    if current.remaining > 0 and age >= 0.65 then
        current.remaining = current.remaining - 1
        Increment(current)
        return
    end
    if age >= lifetime + flightTime then
        if UsesEnvelope(current.kind) then
            if current.inboxRevision == inboxRevision then
                estimatedArrivals = estimatedArrivals + current.arrivals
                UpdateBadge()
            end
            PulseBadge()
        end
        ClosePopup()
        Advance()
        return
    end
    if age >= lifetime and UsesEnvelope(current.kind) and not targetX then
        targetX, targetY = Destination()
    end
    Draw()
end)
ClosePopup()

local function IsAuctionHouse(sender)
    return type(sender) == "string" and sender ~= ""
        and (sender == AUCTION_HOUSE or sender == "Auktionshaus" or sender == "Auction House"
            or sender == "Auktionshaus der Horde" or sender == "Auktionshaus der Allianz"
            or sender == "Horde Auction House" or sender == "Alliance Auction House")
end

local function IsAuctionReturn(sender, subject, canReply)
    local template = AUCTION_REMOVED_MAIL_SUBJECT
    if canReply or not IsAuctionHouse(sender) or type(subject) ~= "string"
        or type(template) ~= "string" or template == "" then
        return false
    end
    local first, last = template:find("%%[1-9]%d*%$s")
    if not first then first, last = template:find("%s", 1, true) end
    if not first then return subject == template end

    local prefix, suffix = template:sub(1, first - 1), template:sub(last + 1)
    return #prefix + #suffix > 0 and #subject > #prefix + #suffix
        and subject:sub(1, #prefix) == prefix
        and (suffix == "" or subject:sub(-#suffix) == suffix)
end

local function AddMail(sender, invoice, subject, canReply, closedMailboxArrival)
    if closedMailboxArrival then
        local key = IsAuctionHouse(sender) and "auction" or sender or ""
        seenSinceSnapshot[key] = (seenSinceSnapshot[key] or 0) + 1
    end
    if IsAuctionReturn(sender, subject, canReply) then
        Deliver("cancelled")
    elseif invoice == "buyer" or invoice == "seller" or (not canReply and IsAuctionHouse(sender)) then
        -- A nearby closed-inbox signal can be the delivery already announced at purchase.
        if closedMailboxArrival and pendingPurchaseMail > 0 and GetTime() <= purchaseMailDeadline then
            pendingPurchaseMail = pendingPurchaseMail - 1
        else
            Deliver("auction", nil, nil, nil, closedMailboxArrival)
        end
    else
        Deliver("mail", sender, nil, nil, closedMailboxArrival)
    end
end

local ownedItems, previousOwnedItems = {}, {}

local function UpdateOwnedItems()
    previousOwnedItems, ownedItems = ownedItems, {}
    for _, auction in ipairs(C_AuctionHouse.GetOwnedAuctions()) do
        ownedItems[auction.auctionID] = auction.itemKey.itemID
    end
end

local function AuctionItem(item, knownID)
    local name, id = nil, knownID
    if type(item) == "number" then
        id = item
    elseif type(item) == "string" and item ~= "" then
        name = item:match("|h%[(.-)%]|h") or item
        id = tonumber(item:match("|Hitem:(%d+)")) or id
    end
    if not id and not name then return end

    local lookup = id or name
    local resolvedID, _, _, _, icon = C_Item.GetItemInfoInstant(lookup)
    id = resolvedID or id
    if id then
        name = name or C_Item.GetItemNameByID(id)
        icon = icon or C_Item.GetItemIconByID(id)
    end
    if not icon and name then
        local _, link, _, _, _, _, _, _, _, texture = C_Item.GetItemInfo(lookup)
        icon = texture
        id = id or (link and tonumber(link:match("|Hitem:(%d+)")))
    end
    return name, icon, id and tostring(id) or name
end

local function SaleSnapshotKey(name)
    return "sale:" .. (name or "")
end

local function AddAuction(kind, item, knownID, reportedSale)
    local name, icon, identity = AuctionItem(item, knownID)
    if reportedSale and Enabled(kind) then
        local key = SaleSnapshotKey(name)
        seenSinceSnapshot[key] = (seenSinceSnapshot[key] or 0) + 1
    end
    Deliver(kind, name, kind ~= "expired" and icon or nil, identity)
end

local function MailSignal()
    local first, second, third = GetLatestThreeSenders()
    return HasNewMail(), first, { first, second, third }
end

local function NotifyPendingMail(senders, previous)
    local counts = {}
    for _, name in ipairs(previous) do
        counts[name] = (counts[name] or 0) + 1
    end
    for _, name in ipairs(senders) do
        local count = counts[name] or 0
        if count == 0 then
            AddMail(name, nil, nil, nil, true)
        else
            counts[name] = count - 1
        end
    end
end

-- Headers have no stable mail ID. Compare sender/subject multiplicity so a
-- reorder, read or attachment change cannot turn an old letter into new mail.
local function InboxHeaders(loaded)
    local headers, counts = {}, {}
    for index = 1, loaded do
        local _, _, sender, subject, _, _, _, _, wasRead, _, _, canReply = GetInboxHeaderInfo(index)
        if sender or subject then
            local key = table.concat({ sender or "", subject or "", tostring(canReply == true) }, "\031")
            headers[#headers + 1] = {
                sender = sender, subject = subject, canReply = canReply, wasRead = wasRead,
                key = key,
            }
            headers[#headers].invoice, headers[#headers].itemName = GetInboxInvoiceInfo(index)
            counts[key] = (counts[key] or 0) + 1
        end
    end
    return headers, counts
end

local watcher = CreateFrame("Frame")
for _, event in ipairs({
    "ADDON_LOADED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT", "UPDATE_PENDING_MAIL",
    "MAIL_SHOW", "MAIL_CLOSED", "MAIL_INBOX_UPDATE",
    "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE",
    "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", "AUCTION_HOUSE_SHOW_NOTIFICATION",
    "AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION", "AUCTION_CANCELED", "OWNED_AUCTIONS_UPDATED",
}) do
    watcher:RegisterEvent(event)
end

local inboxOpen, lastTotal, lastLoaded = false, nil, nil
local lastHeaders = {}
local sampledVisibleInbox = false
local hadNew, lastSenders, awaitingSender
local recentAuctions = {}
local pendingMailRetry
local loginInboxSnapshot, firstLoginSnapshot

local function IsValidMailCount(value)
    return type(value) == "number" and value >= 0 and value < math.huge and value % 1 == 0
end

local function IsMailFrameVisible()
    return MailFrame and MailFrame:IsVisible()
end

local function ReadInboxCount(confirmedUpdate)
    local loaded, total = GetInboxNumItems()
    if not IsValidMailCount(total) or (IsValidMailCount(loaded) and total < loaded) then return end
    -- A newly opened mailbox can report zero while its first fetch is pending.
    if total == 0 and not confirmedUpdate and not lastTotal and not sampledVisibleInbox then return end

    inboxRevision = inboxRevision + 1
    pendingPurchaseMail = 0
    if mailboxCount ~= total or badgePreview or estimatedArrivals > 0 then
        estimatedArrivals = 0
        mailboxCount = total
        PostDingMailbox.total = total
        badgePreview = nil
        UpdateBadge()
    end
    return loaded, total
end

local function ObserveInbox(confirmedUpdate)
    local loaded, total = ReadInboxCount(confirmedUpdate)
    if not total then return end
    loaded = IsValidMailCount(loaded) and loaded or 0
    if not confirmedUpdate and total == lastTotal and loaded == lastLoaded then return end

    local headers, counts = InboxHeaders(loaded)
    local buildLoginSummary = loginInboxSnapshot and #headers == total
    if buildLoginSummary then
        collectLoginSummary = true
        for _, header in ipairs(headers) do
            local known = loginInboxSnapshot[header.key] or 0
            local senderKey = header.invoice == "seller" and SaleSnapshotKey(header.itemName)
                or (IsAuctionHouse(header.sender) and "auction" or header.sender or "")
            local announced = seenSinceSnapshot[senderKey] or 0
            if known > 0 then
                loginInboxSnapshot[header.key] = known - 1
            elseif firstLoginSnapshot and header.wasRead ~= false then
                -- With no earlier snapshot, use only explicitly unread mail.
            elseif announced > 0 then
                seenSinceSnapshot[senderKey] = announced - 1
            elseif header.invoice == "seller" then
                AddAuction("sale", header.itemName)
            else
                AddMail(header.sender, header.invoice, header.subject, header.canReply)
            end
        end
        collectLoginSummary = false
        loginInboxSnapshot, firstLoginSnapshot = nil, nil
        ReleaseSummary("login")
        Advance()
    end
    if not buildLoginSummary and lastTotal and total > lastTotal then
        local remaining = total - lastTotal
        for _, header in ipairs(lastHeaders.complete and headers or {}) do
            local old = lastHeaders[header.key] or 0
            if old > 0 then
                lastHeaders[header.key] = old - 1
            elseif remaining > 0 then
                AddMail(header.sender, header.invoice, header.subject, header.canReply)
                remaining = remaining - 1
            end
        end
        for _ = 1, remaining do AddMail() end
    end
    counts.complete = #headers == total
    if counts.complete then
        PostDingMailbox.inboxSnapshot = counts
        seenSinceSnapshot = {}
        PostDingMailbox.seenSinceSnapshot = seenSinceSnapshot
    end
    lastTotal, lastLoaded, lastHeaders = total, loaded, counts
end

local function ObservePendingMail(afterEvent)
    local hasNew, sender, senders = MailSignal()
    if not hasNew then awaitingSender = false end
    if inboxOpen or IsMailFrameVisible() then
        awaitingSender = false
        if hasNew and IsMailFrameVisible() and MailFrame.RefreshInbox then
            MailFrame:RefreshInbox()
        end
    elseif lastSenders and hasNew then
        if not hadNew then
            if not sender and (not afterEvent
                or (pendingPurchaseMail > 0 and GetTime() <= purchaseMailDeadline)) then return end
            AddMail(sender, nil, nil, nil, true)
            awaitingSender = not sender
        elseif awaitingSender and sender then
            awaitingSender = false
            NotifyPendingMail(senders, { sender })
        else
            NotifyPendingMail(senders, lastSenders)
        end
    end
    hadNew, lastSenders = hasNew, senders
end

-- Pair the two purchase event variants only when they identify the same item.
-- Repeated confirmations from the same variant can be separate purchases.
local recentPurchaseEvents = {}
local function AnnouncePurchase(source, item)
    if type(item) == "string" and item ~= "" then
        local name = item:match("|h%[(.-)%]|h") or item
        local previous = recentPurchaseEvents[name]
        if previous then
            if previous.source ~= source then
                previous.count = previous.count - 1
                if previous.count == 0 then recentPurchaseEvents[name] = nil end
                return
            end
            previous.count = previous.count + 1
        else
            local record = { source = source, count = 1 }
            recentPurchaseEvents[name] = record
            C_Timer.After(1, function()
                if recentPurchaseEvents[name] == record then recentPurchaseEvents[name] = nil end
            end)
        end
    end
    local closedMailbox = not inboxOpen and not IsMailFrameVisible()
    if closedMailbox then
        local now = GetTime()
        if now > purchaseMailDeadline then pendingPurchaseMail = 0 end
        pendingPurchaseMail = pendingPurchaseMail + 1
        purchaseMailDeadline = now + 60
    end
    Deliver("purchase", nil, nil, nil, closedMailbox)
end

local function SeenAuction(notification, auctionID)
    if not auctionID or auctionID == 0 then return false end
    local key = notification .. ":" .. auctionID
    if recentAuctions[key] then return true end
    recentAuctions[key] = true
    C_Timer.After(30, function() recentAuctions[key] = nil end)
    return false
end

-- Only attribute a cancellation confirmation to a cancellation we requested.
local pendingCancellation = {}
hooksecurefunc(C_AuctionHouse, "CancelAuction", function(auctionID)
    if type(auctionID) == "number" and auctionID > 0 then
        pendingCancellation[auctionID] = GetTime() + 30
    end
end)

watcher:SetScript("OnEvent", function(_, event, notification, item, auctionID)
    if event == "ADDON_LOADED" and notification == "PostDing" then
        PostDingSettings = type(PostDingSettings) == "table" and PostDingSettings or {}
        options = PostDingSettings
        PostDingMailbox = type(PostDingMailbox) == "table" and PostDingMailbox or {}
        local saved = PostDingMailbox.total
        if IsValidMailCount(saved) then
            mailboxCount = saved
        end
        seenSinceSnapshot = PostDingMailbox.seenSinceSnapshot or {}
        PostDingMailbox.seenSinceSnapshot = seenSinceSnapshot
        deferred.login = PostDingMailbox.pendingSummary or {}
        PostDingMailbox.pendingSummary = nil
        watcher:UnregisterEvent("ADDON_LOADED")
        RegisterOptions(function()
            for _, queue in ipairs({ live, summaries, deferred.combat, deferred.instance, deferred.login }) do
                for index = #queue, 1, -1 do
                    if not Enabled(queue[index].kind) then table.remove(queue, index) end
                end
            end
            UpdateVisibility()
        end)
    elseif event == "PLAYER_LOGOUT" then
        SaveUnplayedSummary()
    elseif event == "PLAYER_REGEN_DISABLED" then
        inCombat = true
        UpdateVisibility()
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
        UpdateVisibility()
    elseif event == "OWNED_AUCTIONS_UPDATED" then
        UpdateOwnedItems()
    elseif event == "AUCTION_CANCELED" then
        local deadline = pendingCancellation[notification]
        if deadline then
            pendingCancellation[notification] = nil
            if GetTime() <= deadline then Deliver("removed") end
        end
    elseif event == "AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION" then
        AnnouncePurchase("commodity", notification)
    elseif event == "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION"
        or event == "AUCTION_HOUSE_SHOW_NOTIFICATION" then
        local types = Enum.AuctionHouseNotification
        local kind
        if notification == types.AuctionSold then
            kind = "sale"
        elseif notification == types.AuctionExpired then
            kind = "expired"
        elseif notification == types.AuctionWon and event == "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION" then
            kind = "purchase"
        end
        if kind and auctionID then pendingCancellation[auctionID] = nil end
        if kind and not SeenAuction(notification, auctionID) then
            if kind == "purchase" then
                AnnouncePurchase("formatted", item)
            else
                AddAuction(kind, item, ownedItems[auctionID] or previousOwnedItems[auctionID], kind == "sale")
            end
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        pendingCancellation = {}
        if not lastSenders then
            if notification == true then
                local saved = PostDingMailbox.inboxSnapshot
                if saved and saved.complete then
                    loginInboxSnapshot = saved
                else
                    loginInboxSnapshot = {}
                    firstLoginSnapshot = mailboxCount ~= 0
                end
            end
            ReleaseSummary("login")
            local hasNew, _, senders = MailSignal()
            hadNew, lastSenders = hasNew, senders
        end
        UpdateBadge()
        C_Timer.After(1, UpdateBadge)
        local _, instanceType = IsInInstance()
        activity = instanceType
        inCombat = InCombatLockdown()
        UpdateVisibility()
    elseif event == "MAIL_SHOW" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW"
        and notification == Enum.PlayerInteractionType.MailInfo) then
        if not inboxOpen then
            inboxOpen, lastTotal, lastLoaded, lastHeaders = true, nil, nil, {}
            C_Timer.After(0, function()
                if inboxOpen and IsMailFrameVisible() then ObserveInbox(false) end
            end)
        end
    elseif event == "MAIL_CLOSED" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE"
        and notification == Enum.PlayerInteractionType.MailInfo) then
        inboxOpen, lastTotal, lastLoaded, lastHeaders = false, nil, nil, {}
        sampledVisibleInbox = false
        UpdateBadge()
        C_Timer.After(0, UpdateBadge)
    elseif event == "MAIL_INBOX_UPDATE" and (inboxOpen or IsMailFrameVisible()) then
        ObserveInbox(true)
    elseif event == "UPDATE_PENDING_MAIL" then
        ObservePendingMail()
        if not pendingMailRetry then
            pendingMailRetry = true
            C_Timer.After(0.25, function()
                pendingMailRetry = false
                ObservePendingMail(true)
            end)
        end
        UpdateBadge()
        C_Timer.After(0, UpdateBadge)
    end
end)

-- Some inbox changes become visible after the event's synchronous handlers run.
-- Sample only while the mailbox window is visible, without requesting server mail.
C_Timer.NewTicker(0.1, function()
    if IsMailFrameVisible() then
        ObserveInbox(false)
        if lastTotal then sampledVisibleInbox = true end
    elseif sampledVisibleInbox and not inboxOpen then
        sampledVisibleInbox = false
        lastTotal, lastLoaded, lastHeaders = nil, nil, {}
    end
end)

-- The client can expose new sender data without dispatching another event.
C_Timer.NewTicker(0.25, function()
    if lastSenders and not inboxOpen and not IsMailFrameVisible() then
        ObservePendingMail(false)
    end
end)

local function ExampleItem()
    return C_Item.GetItemNameByID(4304) and 4304
        or ("|Hitem:4304|h[%s]|h"):format(L("Dickes Leder", "Thick Leather"))
end

SLASH_POSTDING1 = "/postding"
SlashCmdList.POSTDING = function(command)
    command = command:match("^%s*(.-)%s*$"):lower()
    if command == "" and category then
        Settings.OpenToCategory(category:GetID())
    elseif command == "test" then
        AddMail(UnitName("player"))
        C_Timer.After(0.6, function() AddMail(UnitName("player")) end)
        C_Timer.After(1.2, function() AddMail(UnitName("player")) end)
    elseif command == "test zaehler" then
        badgePreview = 3
        UpdateBadge()
        C_Timer.After(5, function()
            badgePreview = nil
            UpdateBadge()
        end)
    elseif command == "test kauf" then
        Deliver("purchase")
    elseif command == "test verkauf" then
        AddAuction("sale", ExampleItem())
    elseif command == "test abbruch" then
        Deliver("cancelled")
    elseif command == "test abgelaufen" then
        AddAuction("expired", ExampleItem())
    elseif command == "test zusammenfassung" then
        local name, icon, key = AuctionItem(ExampleItem())
        for _, entry in ipairs({
            { kind = "mail", name = UnitName("player"), remaining = 3 },
            { kind = "sale", name = name, icon = icon, key = key, remaining = 3 },
            { kind = "expired", name = name, key = key, remaining = 3 },
        }) do
            if Enabled(entry.kind) then summaries[#summaries + 1] = entry end
        end
        Advance()
    elseif command == "test auktion" then
        Deliver("purchase")
        AddAuction("sale", ExampleItem())
        AddAuction("expired", ExampleItem())
        AddMail(AUCTION_HOUSE or L("Auktionshaus", "Auction House"))
        Deliver("cancelled")
    else
        print("PostDing: /postding test | /postding test zaehler | /postding test kauf | /postding test verkauf | /postding test abgelaufen | /postding test abbruch | /postding test auktion | /postding test zusammenfassung")
    end
end
