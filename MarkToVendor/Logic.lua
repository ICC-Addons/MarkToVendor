-- Pure mark and sell rules. No WoW API calls.
local ADDON, ns = ...
ns = ns or {}

local Logic = {}
ns.Logic = Logic

Logic.VERSION = "0.1.3"
Logic.CONFIRM_QUALITY = 3 -- Rare or better asks for a second click.

function Logic.IsSecret(value)
    if _G.issecretvalue then
        local ok, secret = pcall(_G.issecretvalue, value)
        if ok and secret then
            return true
        end
    end
    return false
end

function Logic.SafeNumber(value, fallback)
    if value == nil or Logic.IsSecret(value) then
        return fallback
    end
    local n = tonumber(value)
    if n == nil then
        return fallback
    end
    return n
end

function Logic.SafeString(value, fallback)
    if value == nil or Logic.IsSecret(value) then
        return fallback
    end
    if type(value) ~= "string" then
        return fallback
    end
    return value
end

function Logic.SafeBool(value, fallback)
    if value == nil or Logic.IsSecret(value) then
        return fallback and true or false
    end
    return value and true or false
end

function Logic.SafeTable(value)
    if value == nil or Logic.IsSecret(value) then
        return nil
    end
    if type(value) ~= "table" then
        return nil
    end
    return value
end

function Logic.MarkKey(item)
    if not item then
        return nil
    end
    local guid = Logic.SafeString(item.guid)
    if guid and guid ~= "" then
        return guid
    end
    return nil
end

function Logic.CanMark(item)
    if not item or not item.itemID then
        return false, "empty"
    end
    if not Logic.MarkKey(item) then
        return false, "This item has no stable id yet."
    end
    if item.isQuest then
        return false, "Quest items cannot be marked for sale."
    end
    if item.hasNoValue or (item.sellPrice ~= nil and item.sellPrice <= 0) then
        return false, "This item cannot be sold to a vendor."
    end
    return true
end

function Logic.CanSell(item)
    local ok, reason = Logic.CanMark(item)
    if not ok then
        return false, reason
    end
    if item.locked then
        return false, "locked"
    end
    if item.sellPrice == nil then
        return false, "Vendor price is not loaded yet."
    end
    return true
end

function Logic.IsMarked(marks, item)
    local key = Logic.MarkKey(item)
    return key ~= nil and marks ~= nil and marks[key] ~= nil
end

function Logic.SellQueue(items, marks)
    local queue, skipped = {}, {}
    for i = 1, #(items or {}) do
        local item = items[i]
        if Logic.IsMarked(marks, item) and item.location == "bag" then
            local ok, reason = Logic.CanSell(item)
            if ok then
                queue[#queue + 1] = item
            else
                skipped[#skipped + 1] = { item = item, reason = reason }
            end
        end
    end
    return queue, skipped
end

function Logic.BankMarked(items, marks)
    local found = {}
    for i = 1, #(items or {}) do
        local item = items[i]
        if Logic.IsMarked(marks, item) and item.location == "bank" then
            found[#found + 1] = item
        end
    end
    return found
end

function Logic.NeedsConfirm(queue)
    for i = 1, #(queue or {}) do
        local quality = Logic.SafeNumber(queue[i].quality, 0)
        if quality >= Logic.CONFIRM_QUALITY then
            return true
        end
    end
    return false
end

function Logic.CountMarks(marks)
    local n = 0
    for _ in pairs(marks or {}) do
        n = n + 1
    end
    return n
end

function Logic.ParseSlash(msg)
    msg = tostring(msg or "")
    msg = msg:gsub("^%s+", ""):gsub("%s+$", ""):lower()
    if msg == "" or msg == "status" then
        return "status"
    end
    local cmd = msg:match("^(%S+)") or ""
    if cmd == "mark" or cmd == "sell" or cmd == "clear" or cmd == "list" or cmd == "help" or cmd == "minimap" then
        return cmd
    end
    return "help"
end
