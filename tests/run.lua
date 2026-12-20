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

io.write(string.format("Mark to Vendor tests: %d passed, %d failed, %d total\n", passed, failed, passed + failed))
if failed > 0 then
    os.exit(1)
end
