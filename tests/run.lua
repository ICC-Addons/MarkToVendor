-- Mark to Vendor logic tests. Run from the repo root.

local prefix = io.open("MarkToVendor/Logic.lua", "r") and "" or "../"
local ns = {}
assert(loadfile(prefix .. "MarkToVendor/Logic.lua"))("MarkToVendor", ns)
local Logic = ns.Logic

local passed, failed = 0, 0
local function eq(a, b, msg)
    if a ~= b then
        failed = failed + 1
        io.stderr:write("FAIL  " .. (msg or "eq") .. " got " .. tostring(a) .. " expected " .. tostring(b) .. "\n")
    else
        passed = passed + 1
    end
end
local function ok(cond, msg)
    eq(not not cond, true, msg)
end

local function item(fields)
    fields.guid = fields.guid or ("guid-" .. tostring(fields.itemID or 0))
    fields.location = fields.location or "bag"
    fields.sellPrice = fields.sellPrice or 25
    fields.quality = fields.quality or 1
    return fields
end

ok(Logic.CanMark(item({ itemID = 1, guid = "a" })))
local questOk, questReason = Logic.CanMark(item({ itemID = 2, isQuest = true }))
eq(questOk, false)
ok(questReason:find("Quest", 1, true))
local junkOk = Logic.CanMark(item({ itemID = 3, sellPrice = 0 }))
eq(junkOk, false)
local noGuid = Logic.CanMark({ itemID = 4, sellPrice = 10 })
eq(noGuid, false)

local marks = { a = { itemID = 1 } }
local bags = {
    item({ itemID = 1, guid = "a", bag = 0, slot = 1 }),
    item({ itemID = 9, guid = "b", bag = 0, slot = 2 }),
}
local queue = Logic.SellQueue(bags, marks)
eq(#queue, 1)
eq(queue[1].guid, "a")

local locked = Logic.SellQueue({ item({ itemID = 1, guid = "a", locked = true }) }, marks)
eq(#locked, 0)

local bank = { item({ itemID = 5, guid = "bank", location = "bank" }) }
eq(#Logic.SellQueue(bank, { bank = true }), 0)
eq(#Logic.BankMarked(bank, { bank = true }), 1)

eq(Logic.NeedsConfirm({ item({ itemID = 1, quality = 2 }) }), false)
eq(Logic.NeedsConfirm({ item({ itemID = 1, quality = 3 }) }), true)

eq(Logic.ParseSlash(""), "status")
eq(Logic.ParseSlash("mark"), "mark")
eq(Logic.ParseSlash("SELL"), "sell")
eq(Logic.ParseSlash("clear"), "clear")
eq(Logic.ParseSlash("minimap"), "minimap")
eq(Logic.CountMarks({ a = true, b = true }), 2)

-- Regression: RefreshBaganator must never stack hooksecurefunc on SetItemDetails
-- (previously caused C stack overflow on keyring bag -2 / unassigned / dummy buttons).
do
    local function mockFrame()
        local f = { scripts = {}, shown = true, children = {} }
        function f:RegisterEvent() end
        function f:SetScript(name, fn) self.scripts[name] = fn end
        function f:Show() self.shown = true end
        function f:Hide() self.shown = false end
        function f:SetShown(v) self.shown = not not v end
        function f:IsShown() return self.shown end
        function f:IsVisible() return self.shown end
        function f:SetAllPoints() end
        function f:SetPoint(...) self.point = { ... } end
        function f:ClearAllPoints() self.point = nil end
        function f:SetSize() end
        function f:SetFrameLevel(l) self.level = l end
        function f:GetFrameLevel() return self.level or 1 end
        function f:SetFrameStrata() end
        function f:SetPropagateKeyboardInput() end
        function f:RegisterForClicks() end
        function f:RegisterForDrag() end
        function f:EnableMouse() end
        function f:EnableKeyboard() end
        function f:SetMovable() end
        function f:SetClampedToScreen() end
        function f:SetLabel(t) self.labelText = t end
        function f:CreateTexture() return mockFrame() end
        function f:SetColorTexture() end
        function f:CreateFontString() return mockFrame() end
        function f:SetText() end
        function f:SetTextColor() end
        function f:GetChildren() return unpack(self.children) end
        return f
    end

    _G.UIParent = mockFrame()
    _G.SlashCmdList = {}
    local lastCreated
    _G.CreateFrame = function()
        local f = mockFrame()
        lastCreated = f
        return f
    end
    _G.C_Container = { GetContainerItemInfo = function() return nil end }
    local hookCounts = {}
    _G.hooksecurefunc = function(tbl, key, fn)
        hookCounts[tbl] = (hookCounts[tbl] or 0) + 1
        local orig = tbl[key]
        tbl[key] = function(...)
            orig(...)
            fn(...)
        end
    end
    ns.Theme = {
        TextButton = function() return mockFrame() end,
    }
    assert(loadfile(prefix .. "MarkToVendor/Core.lua"))("MarkToVendor", ns)
    local eventFrame = lastCreated
    eventFrame.scripts.OnEvent(eventFrame, "ADDON_LOADED", "MarkToVendor")

    local function bagButton(bag, slot, isDummy)
        local b = mockFrame()
        b.BGRisLive = true
        b.isDummy = isDummy
        b.GetBagID = function() return bag end
        b.GetID = function() return slot end
        b.calls = 0
        b.SetItemDetails = function(self) self.calls = self.calls + 1 end
        return b
    end

    local validBtn = bagButton(0, 1, false)
    local keyringBtn = bagButton(-2, 1, false)
    local unassignedBtn = bagButton(0, 0, false)
    local dummyBtn = bagButton(0, 2, true)
    local view = mockFrame()
    view.children = { validBtn, keyringBtn, unassignedBtn, dummyBtn }
    _G.Baganator_SingleViewBackpackViewFrameTest = view
    -- Named child Texture / EditBox matching the Baganator prefix must be skipped (never passed to CreateFrame).
    local fakeSearchIcon = {
        IsObjectType = function(_, t) return t == "Texture" end,
        GetParent = function() return view end,
    }
    local fakeSearchBox = {
        IsObjectType = function(_, t) return t == "Frame" or t == "EditBox" end,
        GetParent = function() return view end,
        GetChildren = function() return end,
    }
    _G.Baganator_SingleViewBackpackViewFrameTestSearchIcon = fakeSearchIcon
    _G.Baganator_SingleViewBackpackViewFrameTestSearchBox = fakeSearchBox

    for _ = 1, 300 do
        ns.Refresh()
    end

    eq(ns.bagModeButtons[fakeSearchIcon], nil, "SearchIcon Texture never gets a bag mode button")
    eq(ns.bagModeButtons[fakeSearchBox], nil, "child SearchBox EditBox never gets a bag mode button")
    _G.Baganator_SingleViewBackpackViewFrameTestSearchIcon = nil
    _G.Baganator_SingleViewBackpackViewFrameTestSearchBox = nil

    eq(hookCounts[validBtn], 1, "valid Baganator button hooked once")
    eq(hookCounts[keyringBtn], 1, "keyring Baganator button hooked once")
    eq(hookCounts[unassignedBtn], 1, "unassigned Baganator button hooked once")
    eq(hookCounts[dummyBtn], nil, "dummy Baganator button never hooked")

    validBtn:SetItemDetails()
    keyringBtn:SetItemDetails()
    unassignedBtn:SetItemDetails()
    eq(validBtn.calls, 1, "valid SetItemDetails ran cleanly")
    eq(keyringBtn.calls, 1, "keyring SetItemDetails ran cleanly")
    eq(unassignedBtn.calls, 1, "unassigned SetItemDetails ran cleanly")

    _G.Baganator_SingleViewBackpackViewFrameTest = nil

    -- Hover cursor changes to BUY_CURSOR / BUY_ERROR_CURSOR while mark mode is on, and resets when leaving.
    local currentCursor, resetCount = nil, 0
    local hoveredFoci = {}
    local slotItems = {}
    local slotQuest = {}
    local slotPrices = {}
    local cursorHolding = false
    _G.SetCursor = function(name) currentCursor = name return true end
    _G.ResetCursor = function() currentCursor = nil resetCount = resetCount + 1 end
    _G.CursorHasItem = function() return cursorHolding end
    _G.GetMouseFoci = function() return hoveredFoci end
    _G.ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }
    _G.C_Item = {
        GetItemGUID = function(loc) return "guid-" .. loc.bag .. "-" .. loc.slot end,
        GetItemInfo = function(link)
            local id = tonumber(tostring(link):match("item:(%d+)"))
            return "Item", link, 1, 1, 1, "Misc", "Misc", 1, "", 1, slotPrices[id]
        end,
    }
    _G.C_Container = {
        GetContainerItemInfo = function(bag, slot) return slotItems[bag .. ":" .. slot] end,
        GetContainerItemQuestInfo = function(bag, slot) return slotQuest[bag .. ":" .. slot] end,
    }

    local sellableBtn = bagButton(0, 1, false)
    local questBtn = bagButton(0, 2, false)
    local emptyBtn = bagButton(0, 3, false)
    slotItems["0:1"] = { itemID = 101, hyperlink = "|Hitem:101|h[Worn Axe]|h", itemName = "Worn Axe", quality = 1 }
    slotPrices[101] = 50
    slotItems["0:2"] = { itemID = 102, hyperlink = "|Hitem:102|h[Quest Note]|h", itemName = "Quest Note", quality = 1 }
    slotQuest["0:2"] = { isQuestItem = true }
    slotPrices[102] = 0

    -- Off mark mode: OnUpdate is detached completely (zero idle CPU).
    eq(eventFrame.scripts.OnUpdate, nil, "no OnUpdate script attached while mark mode is off")
    hoveredFoci = { sellableBtn }

    -- Turn mark mode on: OnUpdate attaches and hovering markable item shows BUY_CURSOR.
    ns.SetMarkMode(true)
    local onUpdate = eventFrame.scripts.OnUpdate
    ok(type(onUpdate) == "function", "OnUpdate attached while mark mode is on")
    onUpdate(eventFrame, 0.05)
    eq(currentCursor, "BUY_CURSOR", "markable item shows BUY_CURSOR in mark mode")

    -- Hovering a quest/unsellable item shows BUY_ERROR_CURSOR.
    hoveredFoci = { questBtn }
    onUpdate(eventFrame, 0.05)
    eq(currentCursor, "BUY_ERROR_CURSOR", "unmarkable item shows BUY_ERROR_CURSOR in mark mode")

    -- Hovering an empty slot resets cursor once (and doesn't spam ResetCursor on later frames).
    hoveredFoci = { emptyBtn }
    onUpdate(eventFrame, 0.05)
    eq(currentCursor, nil, "empty slot resets cursor")
    local resetsAfterEmpty = resetCount
    onUpdate(eventFrame, 0.05)
    eq(resetCount, resetsAfterEmpty, "ResetCursor not spammed when cursor is already clear")

    -- Holding an item on the cursor clears our hover cursor.
    hoveredFoci = { sellableBtn }
    onUpdate(eventFrame, 0.05)
    eq(currentCursor, "BUY_CURSOR")
    cursorHolding = true
    onUpdate(eventFrame, 0.05)
    eq(currentCursor, nil, "dragging an item clears hover cursor")
    cursorHolding = false

    -- Turning mark mode off resets cursor and detaches OnUpdate immediately.
    onUpdate(eventFrame, 0.05)
    eq(currentCursor, "BUY_CURSOR")
    ns.SetMarkMode(false)
    eq(currentCursor, nil, "exiting mark mode resets cursor")
    eq(eventFrame.scripts.OnUpdate, nil, "OnUpdate detached when mark mode turns off")

    -- Unmarked refresh must not call GetContainerItemInfo (fast path when no marks exist).
    local containerReads = 0
    _G.C_Container.GetContainerItemInfo = function(bag, slot)
        containerReads = containerReads + 1
        return slotItems[bag .. ":" .. slot]
    end
    ns.Refresh()
    eq(containerReads, 0, "Refresh with no marks makes zero GetContainerItemInfo calls")

    -- Merchant button sits cleanly below MerchantFrame BOTTOMRIGHT (clear of Buyback) and hides on close.
    _G.MerchantFrame = mockFrame()
    eventFrame.scripts.OnEvent(eventFrame, "MERCHANT_SHOW")
    ok(ns.sellButton ~= nil and ns.sellButton:IsShown(), "Sell marked button created and shown on MERCHANT_SHOW")
    eq(ns.sellButton.point and ns.sellButton.point[1], "TOPRIGHT", "Sell marked anchored TOPRIGHT")
    eq(ns.sellButton.point and ns.sellButton.point[3], "BOTTOMRIGHT", "Sell marked anchored below MerchantFrame BOTTOMRIGHT")
    eventFrame.scripts.OnEvent(eventFrame, "MERCHANT_CLOSED")
    eq(ns.sellButton:IsShown(), false, "Sell marked button hidden on MERCHANT_CLOSED")
    _G.MerchantFrame = nil

    -- Bags window Mark mode button attaches to Baganator backpack view & Blizzard bags and toggles mark mode.
    local bagBtn = ns.bagModeButtons[view]
    ok(bagBtn ~= nil, "Mark mode button attached to Baganator backpack view")
    eq(bagBtn.point and bagBtn.point[1], "TOPRIGHT", "Bag Mark mode button anchored TOPRIGHT")
    eq(bagBtn.point and bagBtn.point[3], "BOTTOMRIGHT", "Bag Mark mode button below bags BOTTOMRIGHT")
    eq(bagBtn.labelText, "Mark mode: off", "Bag Mark mode button starts off")
    bagBtn.scripts.OnClick(bagBtn)
    eq(bagBtn.labelText, "Mark mode: on", "Clicking Bag Mark mode button turns mark mode on")
    bagBtn.scripts.OnClick(bagBtn)
    eq(bagBtn.labelText, "Mark mode: off", "Clicking again turns mark mode off")

    _G.ContainerFrameCombinedBags = mockFrame()
    ns.Refresh()
    ok(ns.bagModeButtons[_G.ContainerFrameCombinedBags] ~= nil, "Mark mode button attached to Blizzard combined bags")
    _G.ContainerFrameCombinedBags = nil
end

io.write(string.format("Mark to Vendor tests: %d passed, %d failed, %d total\n", passed, failed, passed + failed))
if failed > 0 then
    os.exit(1)
end
