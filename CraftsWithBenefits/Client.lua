local addon,G=...
local M=G.Model
local prefix,channel="CWB1","CraftsWithBenefits"
local frame=CreateFrame("Frame")
local queue={}
local function zone() return GetRealZoneText() or "" end
local function ready() return not InCombatLockdown() and not IsInInstance() end
local function own(name)
    local first,second=UnitName("player")
    local me=first
    if second and second~="" and second~=GetNormalizedRealmName() then me=first.." "..second end
    local short,realm=name:match("^(.-)%-(.+)$")
    return (short or name)==me and (not realm or realm==GetNormalizedRealmName())
end
local trusted,onlineFriends={},{}
local function fullName(who)
    if who:find("-",1,true) then return who end
    return who.."-"..GetNormalizedRealmName()
end
local function refreshContacts()
    trusted,onlineFriends={},{}
    if GetNumGuildMembers and GetGuildRosterInfo then
        for i=1,GetNumGuildMembers() do
            local who=GetGuildRosterInfo(i)
            if type(who)=="string" then trusted[fullName(who)]=true end
        end
    end
    if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
        for i=1,C_FriendList.GetNumFriends() do
            local f=C_FriendList.GetFriendInfoByIndex(i)
            if f and f.name then
                local who=fullName(f.name)
                if f.connected and not trusted[who] then onlineFriends[#onlineFriends+1]=who end
                trusted[who]=true
            end
        end
    end
end
function G.allowed(who)
    return not G.exchange.db.social or trusted[fullName(who)]==true
end
function G.toggleScope()
    local e=G.exchange
    e.db.social=not e.db.social
    refreshContacts()
    e.rows,e.db.leads,G.adverts,G.customers,queue={},{},{},{},{}
    G.broadcasts={}
    e.db.broadcasts=G.broadcasts
    e.db.adverts=G.adverts
    e.request=""
    e.message=e.db.social and "Discovery limited to guild and WoW friends. Search again." or "Realm discovery enabled. Search again."
end
local function enqueue(target,msg)
    if not ready() then return false end
    local important=msg:match("^[BKXD]%s")~=nil
    if #queue>=80 then
        if not important then return false end
        local drop
        for i=#queue,1,-1 do if not queue[i].important then drop=i; break end end
        if not drop then return false end
        table.remove(queue,drop)
    end
    local entry={target=target,msg=msg,time=GetTime(),important=important}
    local pos=#queue+1
    if important then
        pos=1
        while queue[pos] and queue[pos].important do pos=pos+1 end
    end
    table.insert(queue,pos,entry)
    return true
end
local function transmit(msg,dist,target)
    local ok,result=pcall(C_ChatInfo.SendAddonMessage,prefix,msg,dist,target)
    return ok and (result==nil or result==true or result==0), result
end
local function flush()
    if #queue==0 then return end
    local p=table.remove(queue,1)
    if not ready() or GetTime()-p.time>20 then return end
    if p.target then
        local sent,result=transmit(p.msg,"WHISPER",p.target)
        if not sent then
            if (result==3 or result==8) and (p.retries or 0)<3 then
                p.retries=(p.retries or 0)+1
                queue[#queue+1]=p
            else G.exchange.message="Delivery failed. Try a whisper or refresh." end
        end
    else
        local cid=GetChannelName(channel)
        local delivered=not G.exchange.db.social and cid and cid>0 and transmit(p.msg,"CHANNEL",tostring(cid))
        if IsInGuild() then delivered=transmit(p.msg,"GUILD") or delivered end
        if G.exchange.db.social then
            for i=1,math.min(12,#onlineFriends) do
                delivered=enqueue(onlineFriends[i],p.msg) or delivered
            end
        end
        if not delivered then G.exchange.message="Discovery channel unavailable. Try again after joining the world." end
    end
end
function G.stock(id) return C_Item.GetItemCount(id,false) or 0 end
function G.itemName(id) return C_Item.GetItemNameByID(id) or ("item "..id) end
function G.materialText(packed)
    local out={}
    for id,n in pairs(M.unpack(packed or "") or {}) do out[#out+1]=n.." × "..G.itemName(id) end
    table.sort(out)
    return #out>0 and table.concat(out,", ") or "none"
end
local function scan()
    local t=C_TradeSkillUI
    if not G.exchange or not t or not t.GetAllRecipeIDs or
        (t.IsTradeSkillReady and not t.IsTradeSkillReady()) or
        (t.IsDataSourceChanging and t.IsDataSourceChanging()) then return end
    for _,method in ipairs({"IsTradeSkillLinked","IsTradeSkillGuild","IsNPCCrafting"}) do
        if t[method] and t[method]() then return end
    end
    local profession=t.GetBaseProfessionInfo and t.GetBaseProfessionInfo()
    if not profession or not profession.professionID then
        local id=t.GetTradeSkillLine and t.GetTradeSkillLine()
        if not id or id==0 then return end
        profession={professionID=id}
    end
    local ids=t.GetAllRecipeIDs()
    if not ids or #ids==0 then return end
    local book=G.exchange.db.recipes
    local observed={}
    for _,id in ipairs(ids) do
        local info=t.GetRecipeInfo(id)
        if not info then return end
        if info.learned then
            local s=t.GetRecipeSchematic(id,false)
            if s and s.reagentSlotSchematics and info.name then
                local mats,valid={},true
                for _,slot in ipairs(s.reagentSlotSchematics) do
                    if not slot.reagentType or slot.reagentType==Enum.CraftingReagentType.Basic then
                        local opts=slot.reagents or {}
                        if #opts~=1 or not opts[1].itemID or not slot.quantityRequired then valid=false; break end
                        local item=opts[1].itemID
                        mats[item]=(mats[item] or 0)+slot.quantityRequired
                    end
                end
                local output=s.outputItemID
                if output then
                    local itemName,_,_,_,_,_,_,_,_,_,_,_,_,bind=C_Item.GetItemInfo(output)
                    if not itemName then
                        C_Item.RequestLoadItemDataByID(output)
                        if not (Enum.TradeskillRecipeType and info.recipeType==Enum.TradeskillRecipeType.Enchant) then valid=false end
                    elseif bind==1 or bind==4 then valid=false end
                end
                if valid and #M.pack(mats)<=100 then
                    observed[id]={name=M.clean(info.name,75),mats=mats,profession=profession.professionID}
                end
            end
        end
    end
    for id,r in pairs(book) do if r.profession==profession.professionID then book[id]=nil end end
    for id,r in pairs(observed) do book[id]=r end
end
local pending=false
local function scheduleScan()
    if pending then return end
    pending=true
    C_Timer.After(0.6,function() pending=false; scan() end)
end
local function pruneAdverts()
    local now=GetServerTime()
    for who,r in pairs(G.adverts) do
        if type(r)~="table" or type(r.heard)~="number" or r.heard>now or now-r.heard>=600 then
            G.adverts[who]=nil
        end
    end
end
local function login()
    CraftsWithBenefitsDB=CraftsWithBenefitsDB or {}
    local db=CraftsWithBenefitsDB
    for _,k in ipairs({"recipes","fees","prices","leads","favorites"}) do db[k]=db[k] or {} end
    db.fee,db.meet=db.fee or 0,db.meet or ""
    db.adverts=db.adverts or {}
    G.adverts,G.customers=db.adverts,{}
    db.broadcasts=db.broadcasts or {}
    G.broadcasts=db.broadcasts
    for owner,r in pairs(G.broadcasts) do
        if type(r)~="table" or type(r.heard)~="number" or r.heard>GetServerTime() or GetServerTime()-r.heard>=900 then
            G.broadcasts[owner]=nil
        else
            r.parts,r.lastQuery,r.retry=nil,nil,nil
        end
    end
    pruneAdverts()
    G.exchange=G.Exchange.new({now=GetServerTime,zone=zone,stock=G.stock,ready=ready,isMe=own,allowed=G.allowed,
        invite=function(name)
            if ready() and (not IsInGroup() or UnitIsGroupLeader("player")) then
                C_PartyInfo.InviteUnit(name)
            end
        end,send=enqueue},db)
    refreshContacts()
    G.signal.start=GetServerTime()
    C_ChatInfo.RegisterAddonMessagePrefix("LinkedInn")
    C_ChatInfo.RegisterAddonMessagePrefix(prefix)
    C_Timer.NewTicker(0.25,flush)
    C_Timer.NewTicker(1,function()
        G.syncDiscovery()
        G.checkAdvertisedBooks()
        G.exchange:prune()
        pruneAdverts()
        for who,entry in pairs(G.customers) do
            if GetServerTime()-entry.heard>=600 or (entry.expires and entry.expires<=GetServerTime()) then G.customers[who]=nil end
        end
        if G.refresh then G.refresh() end
    end)
    G.exchange:prune()
end
local function join()
    if not G.exchange.db.social and (GetChannelName("LinkedInnSync") or 0)==0 then
        local joinChannel=JoinTemporaryChannel or JoinChannelByName
        if joinChannel then joinChannel("LinkedInnSync") end
    end
    if not GetChannelName(channel) or GetChannelName(channel)==0 then
        if JoinTemporaryChannel then JoinTemporaryChannel(channel) elseif JoinChannelByName then JoinChannelByName(channel) end
    end
end
local function onTrade(text,sender,base,channelID,guid)
    if not ready() or type(base)~="string" or issecretvalue and (issecretvalue(text) or issecretvalue(sender) or issecretvalue(base)) then return end
    if not G.allowed(sender) then return end
    local trade=(_G.TRADE or "Trade"):lower()
    local channelName=base:lower():gsub("%s*%-.*$", "")
    if channelID~=2 and channelName~=trade and channelName~="trade (services)" then return end
    local links=G.professionLinks(text,guid)
    text=text:gsub("|H.-|h(.-)|h","%1"):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")
    local low=text:lower()
    local intent=G.tradeIntent(text)
    if intent=="closed" then
        for key,ad in pairs(G.adverts) do if ad.owner==sender then G.adverts[key]=nil end end
        return
    end
    if intent=="buyer" then
        if not G.exchange:available() then return end
        local r=G.matchCustomer(low,G.exchange.db.recipes)
        if r then
            if M.count(G.customers)>=80 and not G.customers[sender] then
                local oldest
                for who,entry in pairs(G.customers) do
                    if not oldest or entry.heard<G.customers[oldest].heard then oldest=who end
                end
                G.customers[oldest]=nil
            end
            G.customers[sender]={owner=sender,heard=GetServerTime(),text=M.clean(text,140),recipe=r}
        end
        return
    end
    if next(links) then
        for id,link in pairs(links) do
            local key=sender.."/"..id
            local old=G.adverts[key]
            G.adverts[key]={kind="advert",name=G.professionLabel(id),profession=id,owner=sender,
                heard=GetServerTime(),selling=intent=="seller" and GetServerTime() or (old and old.selling),link=link,verified=old and old.link==link and old.verified}
        end
    elseif intent=="seller" and G.exchange.query~="" and M.matches(text,G.exchange.query) then
        G.adverts[sender]={kind="advert",name=M.clean(text,250),owner=sender,heard=GetServerTime()}
    else return end
    while M.count(G.adverts)>100 do
        local oldest
        for who,r in pairs(G.adverts) do if not oldest or r.heard<G.adverts[oldest].heard then oldest=who end end
        G.adverts[oldest]=nil
    end
end
frame:SetScript("OnEvent",function(_,event,...)
    if event=="PLAYER_LOGIN" then login(); return end
    if not G.exchange then return end
    if event=="GUILD_ROSTER_UPDATE" or event=="FRIENDLIST_UPDATE" then refreshContacts()
    elseif event=="PLAYER_ENTERING_WORLD" then C_Timer.After(3,join); C_Timer.After(12,join)
    elseif event=="CHAT_MSG_ADDON" then
        local p,msg,dist,who=...
        if not ready() or (issecretvalue and (issecretvalue(p) or issecretvalue(msg) or issecretvalue(who))) then return end
        if p=="LinkedInn" and (dist=="CHANNEL" or dist=="WHISPER") and type(msg)=="string" and type(who)=="string"
            and not G.exchange.db.social and not own(who) then
            if not (C_FriendList and C_FriendList.IsIgnored and C_FriendList.IsIgnored(who)) then
                if msg:sub(1,3)=="D1|" then G.hearRecipes(msg,who)
                elseif dist=="CHANNEL" then
                    if msg:sub(1,3)=="H1|" then G.hearProfession(msg,who) else G.hearWork(msg,who) end
                end
            end
            return
        end
        if p==prefix and not own(who) and (dist=="CHANNEL" or dist=="GUILD" or dist=="WHISPER") then
            if C_FriendList and C_FriendList.IsIgnored and C_FriendList.IsIgnored(who) then return end
            local op=msg:sub(1,1)
            if not G.allowed(who) and not (op=="K" or op=="D" or op=="X") then return end
            if G.exchange.db.social and dist=="CHANNEL" then return end
            local before=G.exchange.message
            G.exchange:receive(who,msg,dist~="WHISPER" or (op=="Q" and trusted[fullName(who)]==true))
            if before~=G.exchange.message then print("|cffffc66eCrafts With Benefits|r  "..G.exchange.message) end
        end
    elseif event=="CHAT_MSG_CHANNEL" or event=="CHAT_MSG_YELL" then
        local text,sender,_,_,_,_,channelID,_,base,_,_,guid=...
        if event=="CHAT_MSG_YELL" then
            if type(text)~="string" or (issecretvalue and (issecretvalue(text) or issecretvalue(guid))) or not next(G.professionLinks(text,guid)) then return end
            channelID=2
            base=""
        end
        onTrade(text,sender,base,channelID,guid)
    elseif event=="TRADE_SHOW" then
        local partner=GetUnitName("NPC",true)
        if partner then for _,o in pairs(G.exchange.orders) do
            if o.state=="accepted" and (o.owner==partner or Ambiguate(o.owner,"none")==partner) then
                G.show("Orders"); break
            end
        end end
    elseif event~="GET_ITEM_INFO_RECEIVED" or (ProfessionsFrame and ProfessionsFrame:IsShown()) then scheduleScan() end
end)
for _,ev in ipairs({"PLAYER_LOGIN","PLAYER_ENTERING_WORLD","CHAT_MSG_ADDON","CHAT_MSG_CHANNEL","CHAT_MSG_YELL",
    "TRADE_SKILL_SHOW","TRADE_SKILL_LIST_UPDATE","GET_ITEM_INFO_RECEIVED","TRADE_SHOW","GUILD_ROSTER_UPDATE","FRIENDLIST_UPDATE"}) do frame:RegisterEvent(ev) end

local slots={INVTYPE_FEET="boots",INVTYPE_HAND="gloves",INVTYPE_CHEST="chest",INVTYPE_ROBE="chest",
    INVTYPE_WRIST="bracer",INVTYPE_CLOAK="cloak",INVTYPE_WEAPON="weapon",INVTYPE_2HWEAPON="weapon",
    INVTYPE_WEAPONMAINHAND="weapon",INVTYPE_WEAPONOFFHAND="weapon",INVTYPE_SHIELD="shield"}
function G.matchCustomer(text,recipes)
    -- Generic profession requests stay visibly generic. A tied recipe match needs clarification.
    text=G.enchantTerms(text)
    local requested={}
    for token in text:gmatch("%S+") do
        local id=G.professionID(token)
        if id then requested[id]=true end
    end
    if text:find("first aid",1,true) then requested[129]=true end
    local generic=false
    local best,score,tie=nil,0,false
    for _,r in pairs(recipes) do
        if requested[r.profession] then generic=true end
        local n=0
        for word in r.name:lower():gmatch("[%w]+") do
            if word~="enchant" and word~="minor" and word~="greater" and word~="lesser" and #word>2 and text:find("%f[%w]"..word.."%f[%W]") then n=n+1 end
        end
        if n>score then best,score,tie=r,n,false elseif n==score and n>0 then tie=true end
    end
    if best and not tie then return best end
    if generic or tie then return {name="Ask which recipe"} end
end
function G.queryFrom(text)
    local id=text:match("|Hitem:(%d+)")
    if id and text:lower():match("^enchant%s") then
        local _,_,_,slot=C_Item.GetItemInfoInstant(tonumber(id))
        if slots[slot] then return slots[slot] end
    end
    return text:match("|h%[(.-)%]|h") or text
end
function G.whisper(owner,body)
    local tell=(ChatFrameUtil and ChatFrameUtil.SendTell) or ChatFrame_SendTell
    local active=(ChatFrameUtil and ChatFrameUtil.GetActiveWindow) or ChatEdit_GetActiveWindow
    if tell and active then
        tell(owner)
        local box=active()
        if box then box:Insert(body) end
        return
    end
    local edit=ChatFrame_OpenChat or (ChatFrameUtil and ChatFrameUtil.OpenChat)
    if edit then edit("/w "..owner.." "..body,DEFAULT_CHAT_FRAME) end
end
