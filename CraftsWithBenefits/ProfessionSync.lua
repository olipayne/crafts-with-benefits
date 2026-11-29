local _,G=...
local M=G.Model
local nextAsk,greeted=0,false
local requestWindow,requests=0,0
local spellNames={}

-- Resolve an exact localized recipe name through the game when possible.
local queryCache={}
function G.searchProfession(query)
    if not query then return end
    local cached=queryCache[query]
    if cached and (cached.id or GetServerTime()<cached.retry) then return cached.id end
    local spell=C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(query)
    local api=C_TradeSkillUI
    local info=spell and api and api.GetProfessionInfoByRecipeID and api.GetProfessionInfoByRecipeID(spell.spellID)
    local id=info and (info.parentProfessionID or info.professionID)
    if info and not G.professions[id] then
        local name=info.parentProfessionName or info.professionName
        if name then id=G.professionID(name) end
    end
    if not G.professions[id] then
        for _,r in pairs(G.broadcasts) do
            local match,name=G.sharedRecipe(r,query)
            if match and name:lower()==query:lower() and r.lines and r.lines[match] then
                id=G.professionID(r.lines[match]); break
            end
        end
    end
    if M.count(queryCache)>=64 then queryCache={} end
    id=id and G.professions[id] and id or nil
    queryCache[query]={id=id,retry=GetServerTime()+10}
    return id
end

-- Linked Inn's login-only greeting for clients sharing no profession list.
-- Use its normal discovery exchange once the channel is actually joined.
function G.syncDiscovery()
    if G.exchange.db.social or InCombatLockdown() or IsInInstance() then return end
    if C_AddOns and C_AddOns.IsAddOnLoaded("LinkedInn") then return end
    local channel=GetChannelName("LinkedInnSync")
    if not channel or channel==0 then return end
    local now=GetServerTime()
    if not greeted and (G.exchange.db.lastHello or 0)+30<=now then
        local _,class=UnitClass("player")
        local sid=(UnitGUID("player") or ""):match("^Player%-(%d+)%-") or ""
        local message="H1|0|"..(class or "").."||"..(GetNormalizedRealmName() or "").."|"..sid.."||J"
        local ok,result=pcall(C_ChatInfo.SendAddonMessage,"LinkedInn",message,"CHANNEL",tostring(channel))
        greeted=ok and (result==nil or result==true or result==0)
        G.exchange.db.lastHello=now
    end
    if not G.findVisible() or G.exchange.query=="" or G.professionID(G.exchange.query) or now<nextAsk then return end
    local line=G.searchProfession(G.exchange.query)
    local wanted=line and G.professions[line][1]:lower()
    if now-requestWindow>=60 then requestWindow,requests=now,0 end
    if requests>=6 then return end
    local sid=(UnitGUID("player") or ""):match("^Player%-(%d+)%-")
    local bestOwner,bestScore
    for owner,r in pairs(G.broadcasts) do
        if r.version and not r.ids and r.counts and now-r.heard<90 and (r.asked or 0)+300<=now then
            local count=wanted and r.counts[wanted] or 0
            if not wanted then
                for _,n in pairs(r.counts) do count=math.max(count,n) end
            end
            if count and count>0 then
                local score=math.min(count,1500)+(sid and r.sid==sid and 1501 or 0)
                if not bestScore or score>bestScore then bestScore,bestOwner=score,owner end
            end
        end
    end
    if bestOwner then
        local r=G.broadcasts[bestOwner]
        r.asked=now
        requests=requests+1
        nextAsk=now+4
        pcall(C_ChatInfo.SendAddonMessage,"LinkedInn","Q1|"..r.version,"WHISPER",bestOwner)
    end
end

local function decode(text)
    local ids,lines,sections={},{},0
    for part in (text..";"):gmatch("(.-);") do
        local prof,codes=part:match("^([a-z ]+)~[0-9a-z]+~[0-9a-z]+~[%w:%-]*~([a-z0-9.%-]*)$")
        sections=sections+1
        if not prof or sections>8 then return end
        if codes~="-" and codes~="" then
            local last,count=0,0
            for code in (codes.."."):gmatch("(.-)%.") do
                local delta=code:match("^[a-z0-9]+$") and tonumber(code,36)
                count=count+1
                if not delta or delta<1 or last+delta>2147483647 or count>1500 then return end
                last=last+delta
                ids[#ids+1]=last
                lines[last]=prof
            end
        end
    end
    return ids,lines
end

function G.hearRecipes(msg,sender)
    local owner,realm=sender:match("^(.-)%-(.*)$")
    if realm and realm~="" and realm~=GetNormalizedRealmName() then return end
    local r=G.broadcasts[owner or sender]
    if not r or r.ids or GetServerTime()-r.heard>=900 then return end
    local ver,i,n,chunk=msg:match("^D1|([a-z0-9]+)|([a-z0-9]+)|([a-z0-9]+)|([^|]+)$")
    if ver~=r.version or not chunk or #chunk>200 then return end
    i,n=tonumber(i,36),tonumber(n,36)
    if i<1 or i>n or n>40 then return end
    if r.parts and n~=r.total then return end
    r.parts,r.total=r.parts or {},n
    r.parts[i]=chunk
    if M.count(r.parts)==n then
        r.ids,r.lines=decode(table.concat(r.parts))
        r.parts,r.total=nil,nil
    end
end

function G.sharedRecipe(r,query)
    if not r.ids then return end
    if r.lastQuery==query and GetServerTime()<(r.retry or 0) then return r.matchID,r.matchName end
    r.lastQuery,r.retry=query,GetServerTime()+30
    r.matchID,r.matchName=nil,nil
    for _,id in ipairs(r.ids) do
        local name=spellNames[id] or (C_Spell and C_Spell.GetSpellName(id))
        if name then
            spellNames[id]=name
            if M.matches(name,query) then r.matchID,r.matchName=id,name; return id,name end
        end
    end
end
