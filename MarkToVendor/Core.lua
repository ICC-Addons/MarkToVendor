-- Bags, bank, merchant button, and saved marks.
local ADDON, ns = ...
local Logic = ns.Logic
local T = ns.Theme

local PREFIX = "|cffffc740Mark to Vendor:|r "
local SELL_DELAY = 0.20

local db, chardb
local merchantOpen, bankOpen = false, false
local markMode = false
local selling, withdrawing = false, false
local confirmUntil = 0
local overlays = setmetatable({}, { __mode = "k" })
local baganatorButtons = setmetatable({}, { __mode = "k" })
local baganatorViews = setmetatable({}, { __mode = "k" })
local bagModeButtons = setmetatable({}, { __mode = "k" })
ns.bagModeButtons = bagModeButtons
local baganatorScanNeeded = true
local lastBaganatorScan = 0
local BaganatorSlot
local spaceHeld = false
local spaceConsumed = false
local hoverBag, hoverSlot, hoverCursor
local hoverCursorActive = false

local function Print(msg)
    print(PREFIX .. tostring(msg))
end

local function Marks()
    chardb.marks = chardb.marks or {}
    return chardb.marks
end

local function ItemGUID(bag, slot)
    if not (ItemLocation and C_Item and C_Item.GetItemGUID) then
        return nil
    end
    local ok, location = pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)
    if not ok or not location then
        return nil
    end
    local valid = true
    if location.IsValid then
        local vok, isValid = pcall(location.IsValid, location)
        valid = vok and isValid
    end
    if not valid then
        return nil
    end
    local gok, guid = pcall(C_Item.GetItemGUID, location)
    if not gok then
        return nil
    end
    return Logic.SafeString(guid)
end

local function SellPrice(link)
    if not link or not C_Item or not C_Item.GetItemInfo then
        return nil, nil
    end
    local ok, _, _, quality, _, _, _, _, _, _, _, sellPrice = pcall(C_Item.GetItemInfo, link)
    if not ok then
        return nil, nil
    end
    return Logic.SafeNumber(sellPrice), Logic.SafeNumber(quality)
end

local function ReadSlot(bag, slot, location)
    if not C_Container or not C_Container.GetContainerItemInfo then
        return nil
    end
    local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
    info = ok and Logic.SafeTable(info) or nil
    if not info then
        return nil
    end
    local itemID = Logic.SafeNumber(info.itemID)
    if not itemID then
        return nil
    end
    local link = Logic.SafeString(info.hyperlink)
    if not link and C_Container.GetContainerItemLink then
        local lok, raw = pcall(C_Container.GetContainerItemLink, bag, slot)
        if lok then
            link = Logic.SafeString(raw)
        end
    end
    local quest = false
    if C_Container.GetContainerItemQuestInfo then
        local qok, qinfo = pcall(C_Container.GetContainerItemQuestInfo, bag, slot)
        qinfo = qok and Logic.SafeTable(qinfo) or nil
        quest = qinfo and Logic.SafeBool(qinfo.isQuestItem, false) or false
    end
    local sellPrice, quality = SellPrice(link)
    quality = quality or Logic.SafeNumber(info.quality, 1)
    return {
        bag = bag,
        slot = slot,
        location = location,
        itemID = itemID,
        guid = ItemGUID(bag, slot),
        name = Logic.SafeString(info.itemName, "Item"),
        link = link,
        quality = quality,
        sellPrice = sellPrice,
        stackCount = Logic.SafeNumber(info.stackCount, 1),
        locked = Logic.SafeBool(info.isLocked, false),
        hasNoValue = Logic.SafeBool(info.hasNoValue, false),
        isQuest = quest,
    }
end

local function NumSlots(bag)
    if not C_Container or not C_Container.GetContainerNumSlots then
        return 0
    end
    local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
    if not ok then
        return 0
    end
    return Logic.SafeNumber(n, 0)
end

local function ScanBags()
    local items = {}
    for bag = 0, 5 do
        for slot = 1, NumSlots(bag) do
            local item = ReadSlot(bag, slot, "bag")
            if item then
                items[#items + 1] = item
            end
        end
    end
    return items
end

local function BankTabIDs(bankType)
    if not (C_Bank and C_Bank.CanViewBank and C_Bank.FetchPurchasedBankTabIDs) then
        return {}
    end
    local vok, view = pcall(C_Bank.CanViewBank, bankType)
    if not vok or not Logic.SafeBool(view, false) then
        return {}
    end
    local iok, ids = pcall(C_Bank.FetchPurchasedBankTabIDs, bankType)
    ids = iok and Logic.SafeTable(ids) or {}
    local out = {}
    for i = 1, #ids do
        local id = Logic.SafeNumber(ids[i])
        if id and id >= 6 then
            out[#out + 1] = id
        end
    end
    return out
end

local function ScanBank()
    local items = {}
    if not bankOpen then
        return items
    end
    local types = { 0, 2 }
    if Enum and Enum.BankType then
        types = { Enum.BankType.Character or 0, Enum.BankType.Account or 2 }
    end
    for t = 1, #types do
        local tabs = BankTabIDs(types[t])
        for i = 1, #tabs do
            local bag = tabs[i]
            for slot = 1, NumSlots(bag) do
                local item = ReadSlot(bag, slot, "bank")
                if item then
                    items[#items + 1] = item
                end
            end
        end
    end
    return items
end

local function FindLiveItem(bag, slot)
    local location = "bag"
    if bag and bag >= 6 then
        location = "bank"
    end
    return ReadSlot(bag, slot, location)
end

local function ToggleMarkItem(item)
    if not item then
        return
    end
    local key = Logic.MarkKey(item)
    local marks = Marks()
    if key and marks[key] then
        marks[key] = nil
        Print("Unmarked " .. (item.link or item.name) .. ".")
        return
    end
    local ok, reason = Logic.CanMark(item)
    if not ok then
        Print(reason)
        return
    end
    marks[key] = {
        itemID = item.itemID,
        name = item.name,
        link = item.link,
        quality = item.quality,
    }
    Print("Marked " .. (item.link or item.name) .. " for vendor sale.")
end

local function EnsureOverlay(button)
    if overlays[button] then
        return overlays[button]
    end
    local overlay = CreateFrame("Button", nil, button)
    overlay:SetAllPoints(button)
    overlay:SetFrameLevel((button:GetFrameLevel() or 1) + 10)
    overlay:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    overlay.border = overlay:CreateTexture(nil, "OVERLAY")
    overlay.border:SetAllPoints()
    overlay.border:SetColorTexture(1, 0.78, 0.25, 0.35)
    overlay.label = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    overlay.label:SetPoint("BOTTOM", 0, 2)
    overlay.label:SetText("SELL")
    overlay.label:SetTextColor(1, 0.82, 0.25)
    overlay:EnableMouse(false)
    overlay:Hide()
    overlays[button] = overlay
    return overlay
end

local function PaintButton(button, bag, slot)
    if not button or not bag or not slot then
        return
    end
    local marks = Marks()
    local marked = false
    if next(marks) ~= nil then
        local guid = ItemGUID(bag, slot)
        marked = guid ~= nil and marks[guid] ~= nil
    end
    local overlay = overlays[button]
    if not marked then
        if overlay then
            overlay.border:Hide()
            overlay.label:Hide()
            overlay:Hide()
        end
        return
    end
    overlay = EnsureOverlay(button)
    local level = button:GetFrameLevel() or 1
    if button.widgetContainer and button.widgetContainer.GetFrameLevel then
        level = math.max(level, button.widgetContainer:GetFrameLevel() or level)
    end
    overlay:SetFrameLevel(level + 10)
    overlay.bag, overlay.slot = bag, slot
    overlay.border:Show()
    overlay.label:Show()
    overlay:Show()
end

BaganatorSlot = function(button)
    if not button then
        return nil, nil
    end
    local bag, slot
    if button.GetBagID then
        local ok, value = pcall(button.GetBagID, button)
        if ok then
            bag = Logic.SafeNumber(value)
        end
    end
    if bag == nil and button.GetParent then
        local parent = button:GetParent()
        if parent and parent.GetID then
            bag = Logic.SafeNumber(parent:GetID())
        end
    end
    if button.GetID then
        slot = Logic.SafeNumber(button:GetID())
    end
    if not bag or not slot or bag < 0 or slot < 1 then
        return nil, nil
    end
    return bag, slot
end

local function ButtonSlot(button)
    if not button then
        return nil, nil
    end
    if button.GetBankTabID and button.GetContainerSlotID then
        local tabOk, tab = pcall(button.GetBankTabID, button)
        local slotOk, slot = pcall(button.GetContainerSlotID, button)
        tab = tabOk and Logic.SafeNumber(tab) or nil
        slot = slotOk and Logic.SafeNumber(slot) or nil
        if tab and slot then
            return tab, slot
        end
    end
    return BaganatorSlot(button)
end

local function MouseRegions()
    if not GetMouseFoci then
        return {}
    end
    local ok, foci = pcall(GetMouseFoci)
    if not ok or foci == nil or Logic.IsSecret(foci) or type(foci) ~= "table" then
        return {}
    end
    if foci.GetParent or foci.GetObjectType then
        return { foci }
    end
    return foci
end

local function ItemButtonUnderMouse()
    local regions = MouseRegions()
    for i = 1, #regions do
        local node = regions[i]
        for _ = 1, 6 do
            if not node then
                break
            end
            local bag, slot = ButtonSlot(node)
            if bag and slot and (node.BGRisLive or node.GetBagID or node.GetBankTabID) then
                return node, bag, slot
            end
            node = node.GetParent and node:GetParent() or nil
        end
    end
    return nil, nil, nil
end

local function TypingInEditBox()
    if ACTIVE_CHAT_EDIT_BOX then
        return true
    end
    if GetCurrentKeyBoardFocus then
        local ok, focus = pcall(GetCurrentKeyBoardFocus)
        if ok and focus and focus.IsObjectType and focus:IsObjectType("EditBox") then
            return true
        end
    end
    return false
end

local function CombatLocked()
    if InCombatLockdown then
        local ok, locked = pcall(InCombatLockdown)
        if ok and locked then
            return true
        end
    end
    return false
end

local function PropagateKeys(frame, propagate)
    if not frame or not frame.SetPropagateKeyboardInput or CombatLocked() then
        return
    end
    frame:SetPropagateKeyboardInput(propagate)
end

local function ClearHoverCursor()
    hoverBag, hoverSlot, hoverCursor = nil, nil, nil
    if hoverCursorActive then
        hoverCursorActive = false
        if ResetCursor then
            pcall(ResetCursor)
        elseif SetCursor then
            pcall(SetCursor, nil)
        end
    end
end

local function UpdateHoverCursor()
    if not markMode or not db or CombatLocked() or TypingInEditBox() then
        ClearHoverCursor()
        return
    end
    if CursorHasItem then
        local ok, holding = pcall(CursorHasItem)
        if ok and holding then
            ClearHoverCursor()
            return
        end
    end
    local _, bag, slot = ItemButtonUnderMouse()
    if not bag or not slot then
        ClearHoverCursor()
        return
    end
    if bag ~= hoverBag or slot ~= hoverSlot then
        hoverBag, hoverSlot = bag, slot
        local item = FindLiveItem(bag, slot)
        if not item then
            hoverCursor = nil
        elseif Logic.IsMarked(Marks(), item) or Logic.CanMark(item) then
            hoverCursor = "BUY_CURSOR"
        else
            hoverCursor = "BUY_ERROR_CURSOR"
        end
    end
    if hoverCursor and SetCursor then
        local ok, applied = pcall(SetCursor, hoverCursor)
        if ok and applied ~= false then
            hoverCursorActive = true
        else
            ClearHoverCursor()
        end
    else
        ClearHoverCursor()
    end
end

local function MarkHoveredItem()
    local _, bag, slot = ItemButtonUnderMouse()
    if not bag or not slot then
        return false
    end
    local item = FindLiveItem(bag, slot)
    if not item then
        return false
    end
    ToggleMarkItem(item)
    ns.Refresh()
    return true
end

local function EnsureMarkKeys()
    if ns.markKeys then
        return ns.markKeys
    end
    local keys = CreateFrame("Frame", "MarkToVendorMarkKeys", UIParent)
    keys:SetFrameStrata("BACKGROUND")
    keys:EnableKeyboard(false)
    keys:Hide()
    keys:SetScript("OnKeyDown", function(self, key)
        if key ~= "SPACE" then
            PropagateKeys(self, true)
            return
        end
        if spaceHeld then
            PropagateKeys(self, not spaceConsumed)
            return
        end
        spaceHeld = true
        if not markMode or TypingInEditBox() then
            spaceConsumed = false
            PropagateKeys(self, true)
            return
        end
        if MarkHoveredItem() then
            spaceConsumed = true
            PropagateKeys(self, false)
            return
        end
        spaceConsumed = false
        PropagateKeys(self, true)
    end)
    keys:SetScript("OnKeyUp", function(self, key)
        if key == "SPACE" then
            spaceHeld = false
            spaceConsumed = false
        end
        PropagateKeys(self, true)
    end)
    ns.markKeys = keys
    return keys
end

local function UpdateMarkKeys()
    local keys = EnsureMarkKeys()
    -- SetPropagateKeyboardInput is blocked in combat, so Space stays with the game until combat ends.
    if markMode and not CombatLocked() then
        keys:Show()
        keys:EnableKeyboard(true)
        PropagateKeys(keys, true)
    else
        spaceHeld = false
        spaceConsumed = false
        keys:EnableKeyboard(false)
        keys:Hide()
        ClearHoverCursor()
    end
end

local function RefreshBags()
    if ContainerFrameUtil_EnumerateContainerFrames then
        for _, frame in ContainerFrameUtil_EnumerateContainerFrames() do
            if frame and frame.EnumerateValidItems then
                for _, button in frame:EnumerateValidItems() do
                    -- The iterator can yield a slot whose button is not created yet.
                    if button and button.GetBagID and button.GetID then
                        PaintButton(button, button:GetBagID(), button:GetID())
                    end
                end
            end
        end
    end
end

local function PaintBaganatorButton(button)
    if not button or button.isDummy then
        return
    end
    local bag, slot = BaganatorSlot(button)
    if not bag or not slot then
        local overlay = overlays[button]
        if overlay then
            overlay:Hide()
        end
        return
    end
    PaintButton(button, bag, slot)
end

local function WatchBaganatorButton(button)
    if not button or button.isDummy then
        return
    end
    if not baganatorButtons[button] then
        -- Mark before hooking so buttons without a valid bag/slot (e.g. keyring
        -- bag -2, main bank -1, or unassigned slots) are never hooked more than once.
        baganatorButtons[button] = true
        -- Baganator copies button methods when the button is created, so a later
        -- mixin hook never sees buttons that already exist.
        if button.SetItemDetails then
            hooksecurefunc(button, "SetItemDetails", function(self)
                if db then
                    PaintBaganatorButton(self)
                end
            end)
        end
    end
    PaintBaganatorButton(button)
end

local function ReadKey(frame, key)
    return frame[key]
end

local function SafeField(frame, key)
    if not frame then
        return nil
    end
    local ok, value = pcall(ReadKey, frame, key)
    if ok then
        return value
    end
    return nil
end

local function SafeChildren(frame)
    local getter = SafeField(frame, "GetChildren")
    if type(getter) ~= "function" then
        return {}
    end
    local packed = { pcall(getter, frame) }
    if not packed[1] then
        return {}
    end
    table.remove(packed, 1)
    return packed
end

local function FrameVisible(frame)
    local isVisible = SafeField(frame, "IsVisible")
    if type(isVisible) ~= "function" then
        return false
    end
    local ok, visible = pcall(isVisible, frame)
    return ok and visible and true or false
end

local function WalkBaganator(frame, depth)
    if not frame or depth > 12 or not FrameVisible(frame) then
        return
    end
    if SafeField(frame, "BGRisLive") then
        WatchBaganatorButton(frame)
        return
    end
    local children = SafeChildren(frame)
    for i = 1, #children do
        WalkBaganator(children[i], depth + 1)
    end
end

local BAGANATOR_VIEW_PREFIXES = {
    "Baganator_SingleViewBackpackViewFrame",
    "Baganator_CategoryViewBackpackViewFrame",
    "Baganator_SingleViewBankViewFrame",
    "Baganator_CategoryViewBankViewFrame",
}

local function IsBaganatorViewName(name)
    if type(name) ~= "string" then
        return false
    end
    for i = 1, #BAGANATOR_VIEW_PREFIXES do
        local prefix = BAGANATOR_VIEW_PREFIXES[i]
        if name:sub(1, #prefix) == prefix then
            return true
        end
    end
    return false
end

local EnsureBagModeButton
local StyleModeButton

local function TrackBaganatorView(frame, name)
    if baganatorViews[frame] then
        return
    end
    baganatorViews[frame] = true
    if EnsureBagModeButton and type(name) == "string" and name:find("BackpackViewFrame", 1, true) then
        EnsureBagModeButton(frame)
    end
    if type(frame.HookScript) == "function" then
        pcall(frame.HookScript, frame, "OnShow", function(self)
            if db then
                WalkBaganator(self, 0)
                if StyleModeButton and bagModeButtons[self] then
                    StyleModeButton(bagModeButtons[self])
                end
            end
        end)
    end
end

local function IsFrameObject(obj)
    if type(obj) ~= "table" then
        return false
    end
    local isType = SafeField(obj, "IsObjectType")
    if type(isType) == "function" then
        local ok, res = pcall(isType, obj, "Frame")
        return ok and res and true or false
    end
    return type(SafeField(obj, "GetChildren")) == "function"
end

local function IsTopLevelBaganatorView(frame)
    if not IsFrameObject(frame) then
        return false
    end
    local getParent = SafeField(frame, "GetParent")
    if type(getParent) == "function" then
        local ok, parent = pcall(getParent, frame)
        if ok and parent ~= nil and parent ~= UIParent then
            return false
        end
    end
    local isType = SafeField(frame, "IsObjectType")
    if type(isType) == "function" then
        for _, sub in ipairs({ "Button", "EditBox", "ScrollFrame", "Slider", "StatusBar" }) do
            local ok, res = pcall(isType, frame, sub)
            if ok and res then
                return false
            end
        end
    end
    return true
end

local function DiscoverBaganatorViews()
    -- UIParent children include forbidden frames. Read Baganator views by name
    -- instead of calling GetName on every child, and cache them so _G is not
    -- scanned on every bag update. Only keep top-level Frame views (skipping
    -- named child Textures, FontStrings, EditBoxes, and Buttons).
    for name, frame in pairs(_G) do
        if IsBaganatorViewName(name) and IsTopLevelBaganatorView(frame) then
            TrackBaganatorView(frame, name)
        end
    end
    baganatorScanNeeded = false
    if GetTime then
        lastBaganatorScan = GetTime()
    end
end

local function RefreshBaganator(forceWalk)
    local needScan = baganatorScanNeeded
    if not needScan and next(baganatorViews) == nil and _G.Baganator then
        local now = GetTime and GetTime() or 0
        if now == 0 or (now - lastBaganatorScan) >= 2 then
            needScan = true
        end
    end
    if needScan then
        DiscoverBaganatorViews()
        forceWalk = true
    end
    if forceWalk then
        for view in pairs(baganatorViews) do
            WalkBaganator(view, 0)
        end
        return
    end
    for button in pairs(baganatorButtons) do
        if FrameVisible(button) then
            PaintBaganatorButton(button)
        end
    end
end

local function RefreshBank()
    if not bankOpen then
        return
    end
    local panel = BankFrame and BankFrame.BankPanel
    local pool = panel and panel.itemButtonPool
    if not (pool and pool.EnumerateActive) then
        return
    end
    for button in pool:EnumerateActive() do
        if button and button.GetBankTabID and button.GetContainerSlotID then
            PaintButton(button, button:GetBankTabID(), button:GetContainerSlotID())
        end
    end
end

local function MerchantButton()
    if ns.sellButton or not MerchantFrame then
        return ns.sellButton
    end
    local button = T.TextButton(MerchantFrame, "Sell marked (0)")
    if T.Flat and T.C then
        T.Flat(button, T.C.bg, T.C.accent)
    end
    button:SetPoint("TOPRIGHT", MerchantFrame, "BOTTOMRIGHT", -6, -4)
    button:SetScript("OnClick", function()
        ns.SellMarked()
    end)
    ns.sellButton = button
    return button
end

local function BankButton()
    if ns.withdrawButton or not BankFrame then
        return ns.withdrawButton
    end
    local button = T.TextButton(BankFrame, "Withdraw marked")
    if T.Flat and T.C then
        T.Flat(button, T.C.bg, T.C.accent)
    end
    button:SetPoint("TOPRIGHT", BankFrame, "BOTTOMRIGHT", -12, -4)
    button:SetScript("OnClick", function()
        ns.WithdrawMarked()
    end)
    ns.withdrawButton = button
    return button
end

local function PlaceMinimapButton(button)
    local angle = math.rad((db and db.minimapAngle) or 220)
    local radius = (Minimap:GetWidth() / 2) + 6
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function MinimapButton()
    if ns.minimapButton then
        return ns.minimapButton
    end
    -- Underscores keep the display name "Mark to Vendor" when a minimap collector
    -- builds its label from the frame name.
    local button = CreateFrame("Button", "Mark_to_VendorMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetSize(20, 20)
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    background:SetPoint("TOPLEFT", 7, -5)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", 7, -6)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)

    local ring = button:CreateTexture(nil, "OVERLAY")
    ring:SetSize(53, 53)
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetPoint("TOPLEFT")

    button:SetScript("OnClick", function(self)
        ns.ShowMinimapMenu(self)
    end)
    button:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local scale = Minimap:GetEffectiveScale()
            local cx, cy = GetCursorPosition()
            if db then
                db.minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
            end
            PlaceMinimapButton(self)
        end)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Mark to Vendor", 1, 0.78, 0.25)
        GameTooltip:AddLine("Mark items for vendor sale", 1, 1, 1, true)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Click: options", 0.56, 0.72, 0.88)
        GameTooltip:AddLine("Drag: move", 0.56, 0.72, 0.88)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    PlaceMinimapButton(button)
    button:SetShown(not (db and db.minimapHidden))
    ns.minimapButton = button
    return button
end

StyleModeButton = function(button)
    if not button then
        return
    end
    button:SetLabel(markMode and "Mark mode: on" or "Mark mode: off")
    if T.Flat and T.C then
        if markMode then
            T.Flat(button, { 0.28, 0.21, 0.05, 0.97 }, T.C.accent)
        else
            T.Flat(button, T.C.bg, T.C.border)
        end
    end
end

EnsureBagModeButton = function(host)
    if not IsFrameObject(host) or bagModeButtons[host] then
        return bagModeButtons[host]
    end
    local ok, button = pcall(T.TextButton, host, "Mark mode: off")
    if not ok or not button then
        return nil
    end
    button:SetPoint("TOPRIGHT", host, "BOTTOMRIGHT", -6, -4)
    button:SetScript("OnClick", function()
        ns.SetMarkMode(not markMode)
    end)
    button:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Mark to Vendor", 1, 0.78, 0.25)
        GameTooltip:AddLine("Click to toggle Mark mode. Hover items and press Space to mark for sale.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    StyleModeButton(button)
    bagModeButtons[host] = button
    return button
end

local function EnsureDefaultBagModeButtons()
    if ContainerFrameCombinedBags then
        EnsureBagModeButton(ContainerFrameCombinedBags)
    end
    if ContainerFrame1 then
        EnsureBagModeButton(ContainerFrame1)
    end
end

local function ModeBar()
    if ns.modeBar then
        return ns.modeBar
    end
    local bar = T.TextButton(UIParent, "Mark mode: off")
    bar:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -220, 140)
    bar:SetScript("OnClick", function()
        ns.SetMarkMode(not markMode)
    end)
    StyleModeButton(bar)
    ns.modeBar = bar
    return bar
end

local function UpdateButtons()
    if merchantOpen then
        local sell = MerchantButton()
        if sell then
            local queue = Logic.SellQueue(ScanBags(), Marks())
            sell:SetLabel("Sell marked (" .. #queue .. ")")
            sell:Show()
        end
    elseif ns.sellButton then
        ns.sellButton:Hide()
    end
    if bankOpen then
        local withdraw = BankButton()
        if withdraw then
            withdraw:Show()
        end
    elseif ns.withdrawButton then
        ns.withdrawButton:Hide()
    end
    EnsureDefaultBagModeButtons()
    local hasBagButton = false
    for _, button in pairs(bagModeButtons) do
        hasBagButton = true
        StyleModeButton(button)
    end
    if hasBagButton then
        if ns.modeBar then
            ns.modeBar:Hide()
        end
    else
        local bar = ModeBar()
        StyleModeButton(bar)
        bar:Show()
    end
end

local SyncHoverTicker

function ns.Refresh(forceWalk)
    hoverBag, hoverSlot = nil, nil
    RefreshBags()
    RefreshBank()
    RefreshBaganator(forceWalk)
    UpdateButtons()
end

function ns.SetMarkMode(enabled)
    markMode = enabled and true or false
    Print(markMode and "Mark mode on. Hover a bag or bank item and press Space to mark it." or "Mark mode off.")
    UpdateMarkKeys()
    if SyncHoverTicker then
        SyncHoverTicker()
    end
    if markMode then
        baganatorScanNeeded = true
    end
    ns.Refresh(markMode)
end

local function EmptyBagSlot()
    for bag = 0, 4 do
        for slot = 1, NumSlots(bag) do
            if not ReadSlot(bag, slot, "bag") then
                return bag, slot
            end
        end
    end
end

local function FinishSell(sold, skipped)
    selling = false
    Print(string.format("Sold %d marked item%s.", sold, sold == 1 and "" or "s"))
    if skipped > 0 then
        Print(skipped .. " marked bag item(s) were skipped.")
    end
    local banked = Logic.BankMarked(ScanBank(), Marks())
    if not bankOpen then
        local waiting = 0
        for key in pairs(Marks()) do
            waiting = waiting + 1
        end
        -- Remaining marks after a bag sell are either bank items or items that moved.
        if waiting > 0 then
            Print(waiting .. " mark(s) remain. Open the bank to withdraw marked bank items, then sell again.")
        end
    elseif #banked > 0 then
        Print(#banked .. " marked item(s) are still in the bank. Use Withdraw marked, then sell again.")
    end
    ns.Refresh()
end

function ns.SellMarked()
    if InCombatLockdown and InCombatLockdown() then
        Print("Wait until out of combat.")
        return
    end
    if not merchantOpen then
        Print("Open a merchant window first.")
        return
    end
    if selling then
        Print("Already selling marked items.")
        return
    end
    local queue, skipped = Logic.SellQueue(ScanBags(), Marks())
    if #queue == 0 then
        Print("No marked bag items to sell.")
        if #skipped > 0 then
            Print(skipped[1].reason or "Some marked items were skipped.")
        end
        local banked = Logic.BankMarked(ScanBank(), Marks())
        if #banked > 0 then
            Print(#banked .. " marked item(s) are in the bank.")
        end
        return
    end
    if db.confirmRare and Logic.NeedsConfirm(queue) and GetTime() > confirmUntil then
        confirmUntil = GetTime() + 8
        Print("Some marked items are rare or better. Click Sell marked again within 8 seconds to confirm.")
        return
    end
    confirmUntil = 0
    selling = true
    local sold, skippedCount = 0, #skipped
    local index = 1
    local function step()
        if not merchantOpen or (InCombatLockdown and InCombatLockdown()) then
            FinishSell(sold, skippedCount)
            return
        end
        local item = queue[index]
        if not item then
            FinishSell(sold, skippedCount)
            return
        end
        local live = ReadSlot(item.bag, item.slot, "bag")
        if live and Logic.MarkKey(live) == Logic.MarkKey(item) and Logic.CanSell(live) then
            local ok = pcall(C_Container.UseContainerItem, item.bag, item.slot)
            if ok then
                Marks()[Logic.MarkKey(item)] = nil
                sold = sold + 1
            else
                skippedCount = skippedCount + 1
            end
        else
            skippedCount = skippedCount + 1
        end
        index = index + 1
        C_Timer.After(SELL_DELAY, step)
    end
    step()
end

function ns.WithdrawMarked()
    if InCombatLockdown and InCombatLockdown() then
        Print("Wait until out of combat.")
        return
    end
    if not bankOpen then
        Print("Open the bank first.")
        return
    end
    if withdrawing then
        return
    end
    local banked = Logic.BankMarked(ScanBank(), Marks())
    if #banked == 0 then
        Print("No marked bank items to withdraw.")
        return
    end
    withdrawing = true
    local moved, index = 0, 1
    local function step()
        local item = banked[index]
        if not item or not bankOpen then
            withdrawing = false
            Print(string.format("Moved %d marked item%s to bags.", moved, moved == 1 and "" or "s"))
            ns.Refresh()
            return
        end
        local bag, slot = EmptyBagSlot()
        if not bag then
            withdrawing = false
            Print("Bags are full. Free a bag slot and withdraw again.")
            ns.Refresh()
            return
        end
        local live = ReadSlot(item.bag, item.slot, "bank")
        if live and Logic.MarkKey(live) == Logic.MarkKey(item) then
            pcall(C_Container.PickupContainerItem, item.bag, item.slot)
            pcall(C_Container.PickupContainerItem, bag, slot)
            moved = moved + 1
        end
        index = index + 1
        C_Timer.After(SELL_DELAY, step)
    end
    step()
end

function ns.ShowMinimapMenu(button)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then
        SlashCmdList.VENDORMARK("help")
        return
    end
    MenuUtil.CreateContextMenu(button, function(_, root)
        root:CreateTitle("Mark to Vendor")
        root:CreateCheckbox("Mark mode", function()
            return markMode
        end, function()
            ns.SetMarkMode(not markMode)
        end)
        root:CreateButton("List marked items", function()
            SlashCmdList.VENDORMARK("list")
        end)
        root:CreateButton("Clear marks", function()
            SlashCmdList.VENDORMARK("clear")
        end)
        root:CreateDivider()
        root:CreateButton("Sell marked", function()
            ns.SellMarked()
        end)
        root:CreateButton("Withdraw marked", function()
            ns.WithdrawMarked()
        end)
    end)
end

local function ListMarks()
    local marks = Marks()
    local n = Logic.CountMarks(marks)
    if n == 0 then
        Print("No items marked for sale.")
        return
    end
    Print(n .. " marked item(s):")
    for _, mark in pairs(marks) do
        Print("  " .. (mark.link or mark.name or "Item"))
    end
end

SLASH_VENDORMARK1 = "/mtv"
SLASH_VENDORMARK2 = "/marktovendor"
SLASH_VENDORMARK3 = "/vm"
SlashCmdList.VENDORMARK = function(msg)
    local cmd = Logic.ParseSlash(msg)
    if cmd == "mark" then
        ns.SetMarkMode(not markMode)
    elseif cmd == "sell" then
        ns.SellMarked()
    elseif cmd == "clear" then
        chardb.marks = {}
        Print("Cleared all sale marks.")
        ns.Refresh()
    elseif cmd == "list" then
        ListMarks()
    elseif cmd == "minimap" then
        if db then
            db.minimapHidden = nil
        end
        local button = MinimapButton()
        button:Show()
        PlaceMinimapButton(button)
        Print("Minimap button shown.")
    elseif cmd == "status" then
        Print(string.format("%d marked. Mark mode %s. /mtv mark | sell | list | clear | help",
            Logic.CountMarks(Marks()), markMode and "on" or "off"))
    else
        Print("/mtv mark toggles mark mode. Hover an item and press Space to mark it.")
        Print("/mtv sell sells marked bag items at a merchant.")
        Print("/mtv list shows marks. /mtv clear removes every mark.")
        Print("/mtv minimap shows the minimap button.")
        Print("Open the bank and use Withdraw marked to pull marked bank items into bags.")
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("MERCHANT_SHOW")
events:RegisterEvent("MERCHANT_CLOSED")
events:RegisterEvent("BANKFRAME_OPENED")
events:RegisterEvent("BANKFRAME_CLOSED")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == "Baganator" then
        baganatorScanNeeded = true
        if db then
            ns.Refresh(true)
        end
    elseif event == "ADDON_LOADED" and name == ADDON then
        VendorMarkDB = VendorMarkDB or {}
        VendorMarkCharDB = VendorMarkCharDB or {}
        db, chardb = VendorMarkDB, VendorMarkCharDB
        if db.confirmRare == nil then
            db.confirmRare = true
        end
        -- Right-click used to hide the button. Keep it visible so a click can open the menu.
        db.minimapHidden = nil
        chardb.marks = chardb.marks or {}
    elseif event == "PLAYER_LOGIN" then
        MinimapButton()
        UpdateMarkKeys()
        baganatorScanNeeded = true
        ns.Refresh(true)
    elseif event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_REGEN_DISABLED" then
        UpdateMarkKeys()
    elseif event == "MERCHANT_SHOW" then
        merchantOpen = true
        baganatorScanNeeded = true
        ns.Refresh(true)
    elseif event == "MERCHANT_CLOSED" then
        merchantOpen = false
        selling = false
        ns.Refresh()
    elseif event == "BANKFRAME_OPENED" then
        bankOpen = true
        baganatorScanNeeded = true
        ns.Refresh(true)
    elseif event == "BANKFRAME_CLOSED" then
        bankOpen = false
        withdrawing = false
        ns.Refresh()
    elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYERBANKSLOTS_CHANGED" then
        if db then
            ns.Refresh()
        end
    end
end)

local hoverElapsed = 0
local function OnHoverUpdate(_, elapsed)
    if not markMode or not db then
        events:SetScript("OnUpdate", nil)
        ClearHoverCursor()
        return
    end
    hoverElapsed = hoverElapsed + (elapsed or 0)
    if hoverElapsed < 0.05 then
        return
    end
    hoverElapsed = 0
    UpdateHoverCursor()
end

SyncHoverTicker = function()
    if markMode and db then
        hoverElapsed = 0.05
        events:SetScript("OnUpdate", OnHoverUpdate)
    else
        hoverElapsed = 0
        events:SetScript("OnUpdate", nil)
        ClearHoverCursor()
    end
end

if BankPanelItemButtonMixin and BankPanelItemButtonMixin.Refresh then
    hooksecurefunc(BankPanelItemButtonMixin, "Refresh", function(self)
        if db and bankOpen and self and self.GetBankTabID and self.GetContainerSlotID then
            PaintButton(self, self:GetBankTabID(), self:GetContainerSlotID())
        end
    end)
end

local function OnBagsToggled()
    if db and next(baganatorViews) == nil and _G.Baganator then
        baganatorScanNeeded = true
        RefreshBaganator(true)
        UpdateButtons()
    end
end

if hooksecurefunc then
    if type(_G.ToggleAllBags) == "function" then
        hooksecurefunc("ToggleAllBags", OnBagsToggled)
    end
    if type(_G.OpenAllBags) == "function" then
        hooksecurefunc("OpenAllBags", OnBagsToggled)
    end
end
