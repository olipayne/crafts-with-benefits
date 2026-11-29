local _, G = ...
local M = {}
G.Model = M

function M.clean(s, limit)
    local text=tostring(s or ""):gsub("[%c|]", " ")
    local cut=limit or 70
    while cut>0 and text:byte(cut+1) and text:byte(cut+1)>=128 and text:byte(cut+1)<192 do cut=cut-1 end
    return text:sub(1,cut)
end

function M.count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

function M.integer(v, max)
    local n = tonumber(v)
    if n and n >= 0 and n <= max and n == math.floor(n) then return n end
end

function M.pack(t)
    local out = {}
    for id, qty in pairs(t) do
        if qty > 0 then out[#out+1] = id .. ":" .. qty end
    end
    table.sort(out)
    return table.concat(out, ",")
end

function M.unpack(s)
    if type(s) ~= "string" or #s > 120 then return end
    local result = {}
    if s == "" then return result end
    for pair in (s .. ","):gmatch("(.-),") do
        local id, qty = pair:match("^(%d+):(%d+)$")
        id, qty = M.integer(id, 9999999), M.integer(qty, 9999)
        if not id or id == 0 or not qty or qty == 0 or result[id] then return end
        result[id] = qty
    end
    return result
end

local aliases = {["run speed"]="minor speed", ["movement speed"]="minor speed",
    ["2h"]="two-handed", agi="agility", stam="stamina", str="strength", int="intellect"}
function M.matches(name, query)
    local normalize=G.enchantTerms or string.lower
    local text = normalize(name)
    query = normalize(query)
    for phrase, replacement in pairs(aliases) do
        query = query:gsub("%f[%w]" .. phrase .. "%f[%W]", replacement)
    end
    for word in query:gmatch("%S+") do
        if not text:find(word, 1, true) then return false end
    end
    return true
end

-- Every quote is for one craft. The buyer can bring any subset of its reagents.
function M.quote(recipe, buyer, fee, prices, stock)
    local total, missing = fee, {}
    for id, need in pairs(recipe) do
        local short = need - math.min(buyer[id] or 0, need)
        if short > 0 then
            if prices[id] == nil then return nil, "Bring the missing materials" end
            if stock(id) < short then return nil, "Crafter is short on stock" end
            total = total + short * prices[id]
            missing[id] = short
        end
    end
    if total > 999999999 then return nil, "Quote exceeds limit" end
    return total, missing
end

function M.money(copper)
    return string.format("%dg %02ds %02dc", math.floor(copper/10000),
        math.floor(copper/100)%100, copper%100)
end

function M.sort(rows, zone, cheapest, favorites)
    table.sort(rows, function(a,b)
        local function rank(r)
            if r.total then return 0 end
            if r.selling and (r.kind=="verified" or r.kind=="shared") then return 1 end
            return ({live=1, verified=2, shared=3, advert=3, lead=4,broadcast=5,directory=6})[r.kind] or 4
        end
        if rank(a) ~= rank(b) then return rank(a) < rank(b) end
        if cheapest and a.total and b.total and a.total ~= b.total then return a.total < b.total end
        if (a.zone == zone) ~= (b.zone == zone) then return a.zone == zone end
        if a.total and b.total and a.total ~= b.total then return a.total < b.total end
        if favorites and (not not favorites[a.owner]) ~= (not not favorites[b.owner]) then return favorites[a.owner] end
        if a.name ~= b.name then return a.name < b.name end
        return a.owner < b.owner
    end)
end
