local _,G=...
local active,tooltip
local attempted={}
-- A manual link click hands the profession window back to the player.
if hooksecurefunc and type(SetItemRef)=="function" then
    hooksecurefunc("SetItemRef",function(link)
        if type(link)=="string" and link:match("^trade:") then active=nil end
    end)
end
local function short(name) return name and name:match("^[^%-]+") end

function G.professionLinks(text,guid)
    local links={}
    if type(guid)~="string" or #guid>64 then return links end
    for owner,spell,line in text:gmatch("|Htrade:(Player%-%w+%-%w+):(%d+):(%d+)|h") do
        local id=tonumber(line)
        if owner==guid and G.professions[id] then links[id]="trade:"..owner..":"..spell..":"..line end
    end
    return links
end

local function read(job,api)
    if api.IsDataSourceChanging and api.IsDataSourceChanging() then return end
    if api.IsTradeSkillReady and not api.IsTradeSkillReady() then return end
    local linked,owner=api.IsTradeSkillLinked()
    if not linked or short(owner)~=short(job.ad.owner) then return end
    local profession=api.GetBaseProfessionInfo()
    if not profession or profession.professionID~=(job.ad.profession or 333) then return end
    local ids=api.GetAllRecipeIDs()
    if not ids or #ids==0 then return end
    for _,id in ipairs(ids) do
        local info=api.GetRecipeInfo(id)
        if info and info.learned and info.name and G.Model.matches(info.name,job.query) then
            job.ad.verified={name=info.name,id=id}
            return true
        end
    end
end

function G.checkAdvertisedBooks()
    local api=C_TradeSkillUI
    if not api or not api.IsTradeSkillLinked or not G.findVisible or not G.findVisible() or InCombatLockdown() or IsInInstance() then active=nil; return end
    local query=G.exchange.query
    local now=GetServerTime()
    if active then
        local job=active
        if query~=job.query or G.adverts[job.key]~=job.ad then active=nil; return end
        if read(job,api) or now-job.start>=6 then
            active=nil
            local linked,owner=api.IsTradeSkillLinked()
            if linked and short(owner)==short(job.ad.owner) and api.CloseTradeSkill then api.CloseTradeSkill() end
        end
        return
    end
    if not query or query=="" or G.professionID(query) then return end
    if (ProfessionsFrame and ProfessionsFrame:IsShown()) or (TradeSkillFrame and TradeSkillFrame:IsShown()) then return end
    for link,stamp in pairs(attempted) do if now-stamp>=60 then attempted[link]=nil end end
    local line=G.searchProfession(query)
    for key,ad in pairs(G.adverts) do
        if ad.link and (not line or line==(ad.profession or 333)) and now-ad.heard<600 and not attempted[ad.link.."|"..query] and G.allowed(ad.owner)
            and not (ad.verified and G.Model.matches(ad.verified.name,query)) then
            attempted[ad.link.."|"..query]=now
            active={key=key,ad=ad,query=query,start=now}
            tooltip=tooltip or CreateFrame("GameTooltip","CraftsWithBenefitsBookTip",UIParent,"GameTooltipTemplate")
            tooltip:SetOwner(UIParent,"ANCHOR_NONE")
            local ok=pcall(tooltip.SetHyperlink,tooltip,ad.link)
            tooltip:Hide()
            if not ok then active=nil end
            return
        end
    end
end
