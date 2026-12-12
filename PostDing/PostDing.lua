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

-- Convert the dropdown indices saved in 1.7.2 to the new slider values.
local legacySliders = {
    popupDelayTenths = { key = "popupInterval", values = { 3, 5, 8, 10, 15, 20, 34 } },
    popupFontPixels = { key = "popupFontSize", values = { 18, 22, 26, 30, 34, 38 } },
    popupItemIconPixels = { key = "popupItemIconSize", values = { 32, 40, 48, 56 } },
    popupSymbolPercent = { key = "popupSymbolScale", values = { 75, 100, 125, 150 } },
}

local function PopupInterval()
    return (options.popupDelayTenths or 3) / 10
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

    local function Dropdown(key, name, default, labels, tooltip)
        if not labels[options[key]] then options[key] = default end
        local setting = Settings.RegisterAddOnSetting(category, "PostDing_" .. key,
            key, options, Settings.VarType.Number, name, default)
        setting:SetValueChangedCallback(onChanged)
        Settings.CreateDropdown(category, setting, function()
            local choices = Settings.CreateControlTextContainer()
            for value, label in ipairs(labels) do choices:Add(value, label) end
            return choices:GetData()
        end, tooltip)
    end

    local function Slider(key, name, default, minimum, maximum, step, formatter, tooltip)
        local legacy = legacySliders[key]
        local value = options[key]
        if type(value) ~= "number" or value ~= value then
            value = legacy.values[options[legacy.key]] or default
        end
        value = math.max(minimum, math.min(maximum, value))
        options[key] = minimum + math.floor((value - minimum) / step + 0.5) * step
        options[legacy.key] = nil

        local setting = Settings.RegisterAddOnSetting(category, "PostDing_" .. key,
            key, options, Settings.VarType.Number, name, default)
        setting:SetValueChangedCallback(onChanged)
        local slider = Settings.CreateSliderOptions(minimum, maximum, step)
        slider:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, formatter)
        Settings.CreateSlider(category, setting, slider, tooltip)
    end

    Section(L("Pop-up-Anzeige", "Pop-up display"))
    options.popupLimit = nil
    Dropdown("popupAnimation", L("Animation", "Animation"), 1,
        { L("Nach oben gleiten", "Slide up"), L("Nur überblenden", "Fade only") })

    Slider("popupDelayTenths", L("Abstand bei aufeinanderfolgenden Pop-ups", "Interval between queued pop-ups"),
        3, 1, 34, 1, function(value)
            local seconds = ("%.1f"):format(value / 10)
            if de then seconds = seconds:gsub("%.", ",") end
            return seconds .. " s"
        end, L("Gilt, wenn mehrere Meldungen warten. Einzelne Meldungen bleiben länger lesbar.",
            "Applies when several notifications are queued. Single notifications stay visible longer."))
    Checkbox("previewSizes", L("Größenvorschau", "Size preview"),
        L("Zeigt beim Einstellen ein Beispiel für Schrift und Symbole.",
            "Shows a sample of the text and icons while you adjust their sizes."))
    local function PixelLabel(value) return ("%d px"):format(value) end
    Slider("popupFontPixels", L("Schriftgröße", "Font size"), 26, 18, 38, 1, PixelLabel)
    Slider("popupItemIconPixels", L("Item-Icon-Größe", "Item icon size"), 40, 32, 56, 1, PixelLabel)
    Slider("popupSymbolPercent", L("Größe der Pop-up-Symbole", "Pop-up symbol size"), 100, 75, 150, 5,
        function(value) return ("%d%%"):format(value) end)

    Checkbox("disableFlight", L("Brief-Fluganimation ausschalten", "Disable envelope flight"),
        L("Der Zähler springt ohne Umschlagflug. Beim Öffnen des Postfachs übernimmt PostDing die Zahl von WoW.",
            "The count updates without a flying envelope. Opening the mailbox syncs the count with WoW."))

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

local function CreatePopupCopy()
    local copy = Overlay()
    local shade = copy:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    shade:SetTexture(asset .. "Shade.tga")

    local heading = copy:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heading:SetPoint("TOP", 0, -8)
    heading:SetText(L("PostDing · Zusammenfassung", "PostDing · Summary"))

    local messageRow = CreateFrame("Frame", nil, copy)
    messageRow:EnableMouse(false)

    local message = messageRow:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    message:SetFont(STANDARD_TEXT_FONT, 26, "OUTLINE")
    message:SetShadowColor(0, 0, 0, 1)
    message:SetShadowOffset(0, -2)
    message:SetJustifyH("CENTER")
    message:SetWordWrap(false)
    message:SetNonSpaceWrap(false)
    message:SetMaxLines(1)

    local itemIcon = messageRow:CreateTexture(nil, "OVERLAY")
    itemIcon:SetPoint("LEFT", messageRow, "LEFT", 0, 0)
    itemIcon:Hide()

    return { frame = copy, heading = heading, row = messageRow, message = message, icon = itemIcon }
end

local popup = CreatePopupCopy()
local copy = popup.frame

local lifetime = 3.4
local flightTime = 0.73
local age, intro, pulse = 0, 0, 0
local originX, originY, targetX, targetY
local current, isSummary
local live = {}
local deferred = { combat = {}, instance = {} }
local summaries = {}
local leavingWorld, loadingScreen, waitForStep = false, false, false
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
local expectedAuctionMail = {}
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

local function TextFor(entry)
    local kind, name = entry.kind, entry.name
    if kind == "cancelled" then
        return L("Du hast eine Rückerstattung von der Auktion erhalten.", "You received an auction refund.")
    elseif kind == "removed" then
        return L("Rücksendung: Auktion abgebrochen", "Return: Auction canceled")
    elseif kind == "auction" or kind == "purchase" then
        return L("Du hast Post von der Auktion erhalten.", "You received auction mail.")
    elseif kind == "listed" then
        return L("Auktion eingestellt.", "Auction listed.")
    elseif kind == "bid" then
        return L("Gebot abgegeben.", "Bid placed.")
    elseif kind == "outbid" then
        if name then return L("Bei „%s“ überboten.", "Outbid on “%s”."):format(name) end
        return L("Du wurdest überboten.", "You were outbid.")
    elseif kind == "sale" then
        if name then return L("„%s“ verkauft", "“%s” sold"):format(name) end
        return L("Auktionshaus · Verkauft", "Auction House · Sold")
    elseif kind == "expired" then
        if name then return L("Auktion für „%s“ abgelaufen", "Auction for “%s” expired"):format(name) end
        return L("Auktionshaus · Abgelaufen", "Auction House · Expired")
    elseif name then
        return L("Du hast Post von %s erhalten.", "You received mail from %s."):format(name)
    end
    return L("Du hast Post erhalten.", "You received mail.")
end

local function Render(display, entry, headingVisible)
    local copy, heading, messageRow = display.frame, display.heading, display.row
    local message, itemIcon = display.message, display.icon
    local hasIcon = entry.icon ~= nil
    local configuredIconSize = options.popupItemIconPixels or 40
    local iconSpace = hasIcon and configuredIconSize + 10 or 0
    local maxWidth = math.max(1, root:GetWidth() - 48)
    local availableTextWidth = math.max(1, maxWidth / 1.05 - iconSpace)
    local fontSize = options.popupFontPixels or 26

    heading:SetShown(headingVisible == true)
    message:SetFont(STANDARD_TEXT_FONT, fontSize, "OUTLINE")
    message:SetText(TextFor(entry))
    local textWidth = message:GetUnboundedStringWidth()
    if textWidth + 3 > availableTextWidth then
        fontSize = math.max(8, math.floor(fontSize * (availableTextWidth - 3) / textWidth))
        message:SetFont(STANDARD_TEXT_FONT, fontSize, "OUTLINE")
        textWidth = message:GetUnboundedStringWidth()
    end
    textWidth = math.ceil(textWidth) + 3
    local rowScale = math.min(1, maxWidth / ((textWidth + iconSpace) * 1.05))
    message:SetWidth(textWidth)
    message:ClearAllPoints()
    message:SetPoint("LEFT", messageRow, "LEFT", iconSpace, 0)

    if hasIcon then
        itemIcon:SetSize(configuredIconSize, configuredIconSize)
        itemIcon:SetTexture(entry.icon)
    end
    itemIcon:SetShown(hasIcon)

    local rowHeight = math.max(hasIcon and configuredIconSize or 0, math.ceil(message:GetStringHeight()))
    local top = headingVisible and 28 or 12
    display.rowScale = rowScale
    messageRow:SetScale(rowScale)
    messageRow:SetSize(textWidth + iconSpace, rowHeight)
    messageRow:SetPoint("TOP", copy, "TOP", 0, -top)
    copy:SetSize(math.min(maxWidth, math.max(250, (textWidth + iconSpace) * rowScale * 1.05 + 30)),
        rowHeight * rowScale + top + 14)
end

local function LargeSymbolSize(kind)
    return (UsesEnvelope(kind) and 150 or 94) * (options.popupSymbolPercent or 100) / 100
end

local function RapidInterval()
    local interval = PopupInterval()
    if not isSummary and #live > 0 and current.remaining == 0 and interval < lifetime then
        return interval
    end
end

local function Draw()
    local mail = UsesEnvelope(current.kind)
    local flight = Ease((age - lifetime) / flightTime)
    local rapid = RapidInterval()
    local fastFade = rapid and math.min(0.10, rapid / 3)
    local fadeOut = fastFade and Ease((age - rapid + fastFade) / fastFade) or Ease((age - lifetime) / 0.40)
    local arc = math.sin(math.pi * flight)
    local appear = Ease(intro / (fastFade or 0.22))
    local bump = math.sin(math.pi * math.min(1, pulse / 0.24))
    local fullIconSize = LargeSymbolSize(current.kind)
    local iconSize = mail and (fullIconSize + (21 - fullIconSize) * flight) or fullIconSize
    local size = iconSize * (0.92 + 0.08 * appear)
    local offset = 0
    if options.popupAnimation == 1 then
        offset = 22 * (appear - 1 + fadeOut)
    end
    copy:SetPoint("TOP", driver, "CENTER", 0, -(fullIconSize / 2 + 6) + offset)
    local x, y = originX, originY
    if not targetX then y = y + offset end
    if targetX and not options.disableFlight then
        x = x + (targetX - x) * flight - 32 * arc
        y = y + (targetY - y) * flight + 46 * arc
    end
    letter:ClearAllPoints()
    letter:SetPoint("CENTER", root, "BOTTOMLEFT", x, y)
    letter:SetSize(size, size)
    letter:SetAlpha(appear * (1 - (rapid and fadeOut or (mail and Ease((flight - 0.83) / 0.17) or flight))))
    seal:SetRotation(mail and 0.24 * arc or 0)
    popup.row:SetScale(popup.rowScale * (1 + 0.045 * bump))
    copy:SetAlpha(appear * (1 - fadeOut))
end

local function ClosePopup()
    driver:Hide()
    letter:Hide()
    copy:Hide()
    current, isSummary = nil, nil
end

local sounds = {
    mail = "Ding.ogg", auction = "Ding.ogg", cancelled = "Ding.ogg", removed = "Ding.ogg",
    purchase = "Ding.ogg", sale = "Sale.ogg", expired = "Expired.ogg",
    listed = "Ding.ogg", bid = "Ding.ogg", outbid = "Ding.ogg",
}

local function Enabled(kind)
    return not ((kind == "sale" and options.hideSales) or (kind == "expired" and options.hideExpired))
end

local function Sound(kind)
    if not leavingWorld and not loadingScreen and Enabled(kind) and not Muted("Sound") then
        PlaySoundFile(asset .. sounds[kind], "Master")
    end
end

local function StartPopup(entry, summary)
    current, isSummary = entry, summary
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
    Render(popup, current, isSummary)
    Draw()
    Sound(entry.kind)
end

local function MergeArrivals(group, entry)
    if entry == group or entry.inboxRevision ~= inboxRevision then return end
    local previous = group.inboxRevision == inboxRevision and group.arrivals or 0
    group.inboxRevision = inboxRevision
    group.arrivals = previous + entry.arrivals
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
    local scope = SummaryScope()
    if scope then
        Append(deferred[scope], entry, true)
    elseif Muted("Popup") then
        Sound(kind)
    else
        live[#live + 1] = entry
        Advance()
    end
end

Advance = function()
    if current or leavingWorld or loadingScreen or SummaryScope() or Muted("Popup") then return end
    local queue = not waitForStep and #summaries > 0 and summaries or live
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
    for _, kind in ipairs({ "mail", "sale", "expired", "purchase", "removed", "listed", "bid", "outbid" }) do
        for _, entry in ipairs(entries) do
            if (kind == "mail" and IsMail(entry.kind) or entry.kind == kind) and Enabled(entry.kind) then
                Append(summaries, entry)
            end
        end
    end
    deferred[scope] = {}
end

local function UpdateVisibility()
    if SummaryScope() ~= "combat" then ReleaseSummary("combat") end
    if not activities[activity] or not options.instanceSummary then ReleaseSummary("instance") end
    if current and not Enabled(current.kind) then ClosePopup() end
    local blocked = leavingWorld or loadingScreen or Muted("Popup") or SummaryScope()
        or (isSummary and waitForStep)
    if current then
        driver:SetShown(not blocked)
        letter:SetShown(not blocked)
        copy:SetShown(not blocked)
    end
    Advance()
end

local function CompleteDelivery(entry)
    if entry.inboxRevision == inboxRevision then
        estimatedArrivals = estimatedArrivals + entry.arrivals
        entry.inboxRevision = nil
        UpdateBadge()
    end
    if not options.disableFlight then PulseBadge() end
end

-- Keep the envelope in flight while the next notification gets its own row.
local availableFlights = {}
local function LaunchEnvelope(entry)
    local frame = table.remove(availableFlights)
    if not frame then
        frame = Overlay()
        frame.envelope = frame:CreateTexture(nil, "ARTWORK")
        frame.envelope:SetAllPoints()
        frame.envelope:SetTexture(envelopeTexture)
    end
    local x, y = originX, originY
    local destinationX, destinationY = Destination()
    local startSize = LargeSymbolSize("mail")
    local elapsed = 0
    local summaryFlight = isSummary
    frame:SetPoint("CENTER", root, "BOTTOMLEFT", x, y)
    frame:SetSize(startSize, startSize)
    frame:SetAlpha(1)
    frame.envelope:SetRotation(0)
    frame:Show()
    frame:SetScript("OnUpdate", function(self, delta)
        if leavingWorld or loadingScreen or (summaryFlight and waitForStep) then
            self:SetAlpha(0)
            return
        end
        elapsed = elapsed + delta
        if elapsed >= flightTime or options.disableFlight then
            self:Hide()
            self:SetScript("OnUpdate", nil)
            availableFlights[#availableFlights + 1] = self
            CompleteDelivery(entry)
            return
        end
        local progress = Ease(elapsed / flightTime)
        local arc = math.sin(math.pi * progress)
        self:SetPoint("CENTER", root, "BOTTOMLEFT",
            x + (destinationX - x) * progress - 32 * arc,
            y + (destinationY - y) * progress + 46 * arc)
        local size = startSize + (21 - startSize) * progress
        self:SetSize(size, size)
        self:SetAlpha(1 - Ease((progress - 0.83) / 0.17))
        self.envelope:SetRotation(0.24 * arc)
    end)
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
        age, pulse = 0, 0
        Draw()
        Sound(current.kind)
        return
    end
    local rapid = RapidInterval()
    if (rapid and age >= rapid) or age >= lifetime + flightTime then
        local envelope = UsesEnvelope(current.kind)
        local hasArrival = current.inboxRevision == inboxRevision
        if options.disableFlight then
            if envelope or hasArrival then CompleteDelivery(current) end
        elseif (rapid and envelope) or (not envelope and hasArrival) then
            LaunchEnvelope(current)
        elseif envelope then
            CompleteDelivery(current)
        end
        ClosePopup()
        Advance()
        return
    end
    if age >= lifetime and UsesEnvelope(current.kind) and not options.disableFlight and not targetX then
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

local function PendingAuctionDelivery(kind)
    local now = GetTime()
    while expectedAuctionMail[1] and expectedAuctionMail[1].expires < now do
        table.remove(expectedAuctionMail, 1)
    end
    for index, delivery in ipairs(expectedAuctionMail) do
        if not kind or delivery.kind == kind then return index end
    end
end

local function ObserveAuctionMailSignal(kind, closedMailboxArrival)
    local revision = inboxRevision
    -- The inbox and the auction house can report the same delivery in either order.
    C_Timer.After(0.35, function()
        if closedMailboxArrival and revision ~= inboxRevision then return end
        local index = PendingAuctionDelivery(kind)
        local delivery = index and table.remove(expectedAuctionMail, index)
        if delivery and delivery.kind == "pendingSale" then return end
        if not delivery or (closedMailboxArrival and delivery.revision ~= revision) then
            Deliver(kind == "removed" and "cancelled" or "auction", nil, nil, nil, closedMailboxArrival)
        end
    end)
end

local function AddMail(sender, invoice, subject, canReply, closedMailboxArrival)
    if invoice == "seller_temp_invoice" then
        local index = PendingAuctionDelivery("pendingSale")
        if index then table.remove(expectedAuctionMail, index) end
    elseif IsAuctionReturn(sender, subject, canReply) then
        ObserveAuctionMailSignal("removed", closedMailboxArrival)
    elseif invoice == "buyer" or invoice == "seller" or (not canReply and IsAuctionHouse(sender)) then
        local kind = invoice == "buyer" and "purchase" or invoice == "seller" and "sale" or nil
        if closedMailboxArrival or kind or PendingAuctionDelivery() then
            ObserveAuctionMailSignal(kind, closedMailboxArrival)
        else
            Deliver("auction")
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

local function AddAuction(kind, item, knownID, pendingArrival)
    local name, icon, identity = AuctionItem(item, knownID)
    Deliver(kind, name, icon, identity, pendingArrival)
end

local function MailSignal()
    local first, second, third = GetLatestThreeSenders()
    return HasNewMail(), first, { first, second, third }
end

local function NotifyPendingMail(senders, previous, allowReorder)
    local counts = {}
    local foundNewSender = false
    for _, name in ipairs(previous) do
        counts[name] = (counts[name] or 0) + 1
    end
    for _, name in ipairs(senders) do
        local count = counts[name] or 0
        if count == 0 then
            foundNewSender = true
            AddMail(name, nil, nil, nil, true)
        else
            counts[name] = count - 1
        end
    end

    local first = senders[1]
    if foundNewSender or not first or first == previous[1] or #senders ~= #previous then return end
    -- A new letter can move an existing sender to the front without changing the list size.
    local nextIndex, moved = 2, false
    for _, name in ipairs(previous) do
        if name == first and not moved then
            moved = true
        elseif name == senders[nextIndex] then
            nextIndex = nextIndex + 1
        else
            return
        end
    end
    if moved and allowReorder then AddMail(first, nil, nil, nil, true) end
    return moved and not allowReorder
end

-- Headers have no stable mail ID. Compare sender/subject multiplicity so a
-- reorder, read or attachment change cannot turn an old letter into new mail.
local function InboxHeaders(loaded)
    local headers, counts = {}, { pendingSales = {} }
    for index = 1, loaded do
        local _, _, sender, subject, _, _, _, _, _, _, _, canReply = GetInboxHeaderInfo(index)
        if sender or subject then
            local invoice, itemName = GetInboxInvoiceInfo(index)
            local key = table.concat({ sender or "", subject or "", tostring(canReply == true),
                invoice or "" }, "\031")
            headers[#headers + 1] = {
                sender = sender, subject = subject, canReply = canReply,
                invoice = invoice, itemName = itemName, key = key,
            }
            counts[key] = (counts[key] or 0) + 1
            if invoice == "seller_temp_invoice" and itemName then
                counts.pendingSales[itemName] = (counts.pendingSales[itemName] or 0) + 1
            end
        end
    end
    return headers, counts
end

local watcher = CreateFrame("Frame")
for _, event in ipairs({
    "ADDON_LOADED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_STARTED_MOVING", "UPDATE_PENDING_MAIL",
    "LOADING_SCREEN_ENABLED", "LOADING_SCREEN_DISABLED",
    "MAIL_SHOW", "MAIL_CLOSED", "MAIL_INBOX_UPDATE",
    "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE",
    "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", "AUCTION_HOUSE_SHOW_NOTIFICATION",
    "AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION", "AUCTION_CANCELED", "OWNED_AUCTIONS_UPDATED",
    "AUCTION_HOUSE_AUCTION_CREATED",
}) do
    watcher:RegisterEvent(event)
end

local inboxOpen, lastTotal, lastLoaded = false, nil, nil
local lastHeaders = {}
local sampledVisibleInbox = false
local hadNew, lastSenders, awaitingSender
local recentAuctions = {}
local auctionEventOrder = {}
local pendingMailRetry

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
    if lastTotal then
        local remaining = math.max(0, total - lastTotal)
        local replacedInvoices = {}
        for itemName, previousCount in pairs(lastHeaders.pendingSales or {}) do
            replacedInvoices[itemName] = math.max(0, previousCount - (counts.pendingSales[itemName] or 0))
        end
        for _, header in ipairs(lastHeaders.complete and headers or {}) do
            local old = lastHeaders[header.key] or 0
            local replacements = replacedInvoices[header.itemName] or 0
            if old > 0 then
                lastHeaders[header.key] = old - 1
            elseif header.invoice == "seller" and replacements > 0 then
                -- A payment may replace its temporary invoice without growing the inbox.
                replacedInvoices[header.itemName] = replacements - 1
                AddMail(header.sender, header.invoice, header.subject, header.canReply)
            elseif remaining > 0 then
                AddMail(header.sender, header.invoice, header.subject, header.canReply)
                remaining = remaining - 1
            end
        end
        for _ = 1, remaining do AddMail() end
    end
    counts.complete = #headers == total
    lastTotal, lastLoaded, lastHeaders = total, loaded, counts
    local hasNew, _, senders = MailSignal()
    hadNew, lastSenders, awaitingSender = hasNew, senders, false
end

local function ObservePendingMail(fromEvent, allowUnknown)
    if leavingWorld or loadingScreen then return end
    local hasNew, sender, senders = MailSignal()
    local waitingForReorderSignal
    if not hasNew then awaitingSender = false end
    if inboxOpen or IsMailFrameVisible() then
        awaitingSender = false
        if fromEvent and hasNew and IsMailFrameVisible() and MailFrame.RefreshInbox then
            MailFrame:RefreshInbox()
        end
    elseif lastSenders and hasNew then
        if not hadNew then
            if not sender and (not allowUnknown or PendingAuctionDelivery()) then return end
            AddMail(sender, nil, nil, nil, true)
            awaitingSender = not sender
        elseif awaitingSender and sender then
            awaitingSender = false
            NotifyPendingMail(senders, { sender }, false)
        elseif sender then
            waitingForReorderSignal = NotifyPendingMail(senders, lastSenders, fromEvent)
        end
    end
    hadNew = hasNew
    -- A temporary empty sender list while the flag remains set is incomplete data.
    if not waitingForReorderSignal and (sender or not hasNew or not lastSenders) then
        lastSenders = senders
    end
end

local function RememberAuctionMail(kind, revision)
    PendingAuctionDelivery()
    expectedAuctionMail[#expectedAuctionMail + 1] = {
        kind = kind,
        expires = GetTime() + 120,
        revision = revision,
    }
end

local function ExpectAuctionDelivery(kind)
    if Muted("Popup") and not SummaryScope() then return false end
    local closedMailbox = not inboxOpen and not IsMailFrameVisible()
    RememberAuctionMail(kind, closedMailbox and inboxRevision or nil)
    return closedMailbox
end

local function AnnounceAuctionDelivery(kind)
    Deliver(kind, nil, nil, nil, ExpectAuctionDelivery(kind))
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
    AnnounceAuctionDelivery("purchase")
end

local function SeenAuction(notification, auctionID)
    if not auctionID or auctionID == 0 then return false end
    local key = notification .. ":" .. auctionID
    if recentAuctions[key] then return true end
    recentAuctions[key] = true
    auctionEventOrder[#auctionEventOrder + 1] = key
    if #auctionEventOrder > 256 then
        recentAuctions[table.remove(auctionEventOrder, 1)] = nil
    end
    return false
end

-- Only attribute a cancellation confirmation to a cancellation we requested.
local pendingCancellation = {}
hooksecurefunc(C_AuctionHouse, "CancelAuction", function(auctionID)
    if type(auctionID) == "number" and auctionID > 0 then
        local request = { expires = GetTime() + 30 }
        pendingCancellation[auctionID] = request
        C_Timer.After(31, function()
            if pendingCancellation[auctionID] == request then pendingCancellation[auctionID] = nil end
        end)
    end
end)

local sizePreview
local function UpdateSizePreview()
    if not options.previewSizes or not SettingsPanel or not SettingsPanel:IsVisible()
        or SettingsPanel:GetCurrentCategory() ~= category then
        if sizePreview then sizePreview.frame:Hide() end
        return
    end

    if not sizePreview then
        sizePreview = CreatePopupCopy()
        sizePreview.frame:SetPoint("BOTTOM", root, "BOTTOM", 0, 64)
        sizePreview.heading:SetText(L("Größenvorschau", "Size preview"))
        sizePreview.symbol = sizePreview.frame:CreateTexture(nil, "ARTWORK")
        sizePreview.symbol:SetPoint("BOTTOM", sizePreview.frame, "TOP", 0, 6)
        sizePreview.symbol:SetTexture(coinsTexture)
    end
    local example = {
        kind = "sale",
        name = C_Item.GetItemNameByID(4304) or L("Dickes Leder", "Thick Leather"),
        icon = C_Item.GetItemIconByID(4304),
    }
    local size = LargeSymbolSize(example.kind)
    sizePreview.symbol:SetSize(size, size)
    Render(sizePreview, example, true)
    sizePreview.frame:Show()
end

watcher:SetScript("OnEvent", function(_, event, notification, item, auctionID)
    if event == "ADDON_LOADED" and notification == "PostDing" then
        PostDingSettings = type(PostDingSettings) == "table" and PostDingSettings or {}
        options = PostDingSettings
        PostDingMailbox = type(PostDingMailbox) == "table" and PostDingMailbox or {}
        PostDingMailbox.pendingSummary = nil
        local saved = PostDingMailbox.total
        if IsValidMailCount(saved) then
            mailboxCount = saved
        end
        watcher:UnregisterEvent("ADDON_LOADED")
        RegisterOptions(function()
            for _, queue in ipairs({ live, summaries, deferred.combat, deferred.instance }) do
                for index = #queue, 1, -1 do
                    if not Enabled(queue[index].kind) then table.remove(queue, index) end
                end
            end
            if current then Render(popup, current, isSummary) end
            UpdateSizePreview()
            UpdateVisibility()
        end)
        if SettingsPanel then
            SettingsPanel:HookScript("OnShow", UpdateSizePreview)
            SettingsPanel:HookScript("OnHide", UpdateSizePreview)
            EventRegistry:RegisterCallback("Settings.CategoryChanged", UpdateSizePreview, watcher)
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        inCombat = true
        UpdateVisibility()
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
        UpdateVisibility()
    elseif event == "OWNED_AUCTIONS_UPDATED" then
        UpdateOwnedItems()
    elseif event == "AUCTION_CANCELED" then
        local request = pendingCancellation[notification]
        if request and not request.confirmed and GetTime() <= request.expires then
            request.confirmed = true
            C_Timer.After(0.18, function()
                if pendingCancellation[notification] == request then
                    pendingCancellation[notification] = nil
                    AnnounceAuctionDelivery("removed")
                end
            end)
        end
    elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
        Deliver("listed")
    elseif event == "AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION" then
        AnnouncePurchase("commodity", notification)
    elseif event == "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION"
        or event == "AUCTION_HOUSE_SHOW_NOTIFICATION" then
        local types = Enum.AuctionHouseNotification
        local formatted = event == "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION"
        local kind
        if notification == types.BidPlaced and not formatted then
            kind = "bid"
        elseif formatted and notification == types.AuctionOutbid then
            kind = "outbid"
        elseif formatted and notification == types.AuctionSold then
            kind = "sale"
        elseif formatted and notification == types.AuctionExpired then
            kind = "expired"
        elseif formatted and notification == types.AuctionWon then
            kind = "purchase"
        end
        if kind and kind ~= "bid" and kind ~= "outbid" and auctionID then pendingCancellation[auctionID] = nil end
        if kind and (kind == "bid" or kind == "outbid" or not SeenAuction(notification, auctionID)) then
            if kind == "purchase" then
                C_Timer.After(0.18, function() AnnouncePurchase("formatted", item) end)
            else
                if kind == "sale" then RememberAuctionMail("pendingSale") end
                local pendingArrival = kind == "expired" and Enabled(kind) and ExpectAuctionDelivery(kind)
                AddAuction(kind, item, ownedItems[auctionID] or previousOwnedItems[auctionID], pendingArrival)
            end
        end
    elseif event == "PLAYER_LEAVING_WORLD" then
        leavingWorld = true
        waitForStep = current and isSummary or #summaries > 0 or #deferred.instance > 0 or #deferred.combat > 0
        UpdateVisibility()
    elseif event == "LOADING_SCREEN_ENABLED" then
        loadingScreen = true
        UpdateVisibility()
    elseif event == "LOADING_SCREEN_DISABLED" then
        loadingScreen = false
        UpdateVisibility()
    elseif event == "PLAYER_STARTED_MOVING" then
        if waitForStep and not leavingWorld and not loadingScreen then
            waitForStep = false
            UpdateVisibility()
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        leavingWorld = false
        pendingCancellation = {}
        if not lastSenders then
            local hasNew, _, senders = MailSignal()
            hadNew, lastSenders = hasNew, senders
        end
        UpdateBadge()
        C_Timer.After(1, UpdateBadge)
        local _, instanceType = IsInInstance()
        if activities[activity] and not activities[instanceType] and #deferred.instance > 0 then
            waitForStep = true
        end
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
        ObservePendingMail(true)
        if not pendingMailRetry then
            pendingMailRetry = true
            C_Timer.After(0.25, function()
                pendingMailRetry = false
                ObservePendingMail(false, true)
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
    elseif command == "test folge" then
        AddMail(UnitName("player"))
        AddAuction("expired", ExampleItem())
        Deliver("purchase")
        Deliver("removed")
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
        print("PostDing: /postding test | /postding test zaehler | /postding test folge | /postding test kauf | /postding test verkauf | /postding test abgelaufen | /postding test abbruch | /postding test auktion | /postding test zusammenfassung")
    end
end
