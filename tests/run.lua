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
        function f:SetPoint() end
        function f:ClearAllPoints() end
        function f:SetSize() end
        function f:SetFrameLevel(l) self.level = l end
        function f:GetFrameLevel() return self.level or 1 end
        function f:RegisterForClicks() end
        function f:RegisterForDrag() end
        function f:EnableMouse() end
        function f:EnableKeyboard() end
        function f:SetMovable() end
        function f:SetClampedToScreen() end
        function f:SetLabel() end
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
    local eventFrame
    _G.CreateFrame = function()
        local f = mockFrame()
        eventFrame = f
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

    for _ = 1, 300 do
        ns.Refresh()
    end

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
end

io.write(string.format("Mark to Vendor tests: %d passed, %d failed, %d total\n", passed, failed, passed + failed))
if failed > 0 then
    os.exit(1)
end
