local _,G=...
local M=G.Model

-- Client language and the language used in Trade are independent.
local languages={
    {"Enchanting","Enchanting","Search","Whisper","Find","Shop","Inbox","Orders"},
    {"Enchantement","Enchantement","Chercher","Chuchoter","Recherche","Boutique","Messages","Commandes"},
    {"Verzauberkunst","Verzauberkunst","Suchen","Flüstern","Suche","Laden","Postfach","Aufträge"},
    {"Encantamiento","Encantamiento","Buscar","Susurrar","Buscar","Tienda","Buzón","Pedidos"},
    {"Incantamento","Incantamento","Cerca","Sussurra","Ricerca","Negozio","Posta","Ordini"},
    {"Encantamento","Encantamento","Buscar","Sussurrar","Busca","Loja","Entrada","Pedidos"},
    {"Наложение чар","Наложение чар","Поиск","Шепнуть","Поиск","Лавка","Почта","Заказы"},
    {"附魔","附魔","搜索","密语","查找","商店","收件箱","订单"},
    {"附魔","附魔","搜尋","密語","尋找","商店","收件匣","訂單"},
    {"마법부여","마법부여","검색","귓속말","찾기","상점","받은 편지","주문"}
}
local locale={frFR=2,deDE=3,esES=4,esMX=4,itIT=5,ptBR=6,ruRU=7,zhCN=8,zhTW=9,koKR=10}
local labels=languages[locale[GetLocale and GetLocale()] or 1]
G.enchantLabel=labels[1]
G.ui={}
for i=2,#labels do G.ui[languages[1][i]]=labels[i] end

local function fold(s)
    return (strlower or string.lower)(s)
end
local terms={"enchanting","enchanters","enchanter","enchanteur","enchanteuse","verzauberer","encantador","incantatore","Наложение чар","наложение чар"}
for _,row in ipairs(languages) do terms[#terms+1]=row[1] end
function G.enchantTerms(text)
    text=fold(text)
    for _,term in ipairs(terms) do
        local word=fold(term)
        if word:match("^[a-z]+$") then word="%f[%a]"..word.."%f[%A]" end
        text=text:gsub(word,"enchant")
    end
    return text
end

local sellerWords={"dispo","disponible","disponível","disponibile","verfügbar","biete","ofrezco","offro","предлагаю","услуги","代工","接单","接單","제작해"}
local buyerWords={"cherche","recherche","suche","busco","procuro","cerco","ищу","求附魔","找附魔","구합니다"}
local negative={"not available","pas dispo","nicht verfügbar","no disponible","não disponível","non disponibile","не доступен","не предлагаю","不接单","不接單"}
local function contains(s,words)
    for _,word in ipairs(words) do
        if word:match("^[a-z]+$") then
            if s:match("%f[%a]"..word.."%f[%A]") then return true end
        elseif s:find(word,1,true) then return true end
    end
end
function G.tradeIntent(text)
    local s=fold(text)
    if contains(s,negative) then return "closed" end
    if contains(s,buyerWords) or s:match("%f[%a]wtb%f[%A]") or s:match("%f[%a]lf%f[%A]") then return "buyer" end
    if s:find("looking for work",1,true) then return "seller" end
    if s:find("looking for",1,true) then return "buyer" end
    if s:match("%f[%a]lfw%f[%A]") or s:match("%f[%a]wts%f[%A]") or s:find("your mats",1,true) then return "seller" end
    if G.enchantTerms(s):find("enchant",1,true) and (contains(s,sellerWords) or contains(s,{"available"})) then return "seller" end
end

-- Direct H1 announcements only. No asks, replies, relays or saved records.
G.professions={
    [171]={"Alchemy","alchemist"}, [164]={"Blacksmithing","blacksmith"},
    [333]={"Enchanting","enchant","enchanter"}, [202]={"Engineering","engineer"},
    [165]={"Leatherworking","leatherworker","lw"}, [197]={"Tailoring","tailor"},
    [185]={"Cooking","cook","chef"}, [129]={"First Aid","medic"},
    [755]={"Jewelcrafting","jewelcrafter"}, [773]={"Inscription","scribe"},
    [186]={"Mining","miner","smelting"}, [182]={"Herbalism","herbalist"},
    [393]={"Skinning","skinner"}, [356]={"Fishing","fisher"}
}
local localized={}
function G.professionLabel(id)
    if localized[id] then return localized[id] end
    local api=C_TradeSkillUI
    if api and api.GetTradeSkillDisplayName then
        local ok,label=pcall(api.GetTradeSkillDisplayName,id)
        if ok and type(label)=="string" and label~="" then localized[id]=label; return label end
    end
    return (id==333 and G.enchantLabel) or G.professions[id][1]
end
function G.professionID(query)
    local key=fold(query)
    for id,names in pairs(G.professions) do
        for _,name in ipairs(names) do if key==fold(name) then return id end end
        if key==fold(G.professionLabel(id)) then return id end
    end
    if G.enchantTerms(key)=="enchant" then return 333 end
end
local professions={}
for _,names in pairs(G.professions) do professions[fold(names[1])]=true end
G.broadcasts={}
G.signal={count=0,start=0}
function G.hearProfession(msg,who)
    if #msg>255 or msg:sub(1,3)~="H1|" then return end
    local realm=GetNormalizedRealmName()
    local list,origin=msg:match("^H1|%w+|%u*|([^|]*)|([^|]*)")
    if not list then list=msg:match("^H1|%w+|%u*|([^|]*)$") end
    if not list or (origin and origin~="" and origin~=realm) then return end
    local name,suffix=who:match("^(.-)%-(.*)$")
    if suffix and suffix~="" and suffix~=realm then return end
    who=name or who
    local found,counts={},{}
    for entry in (list..";"):gmatch("(.-);") do
        local key,rank,max,count=entry:match("^([a-z ]+)~([a-z0-9]+)~([a-z0-9]+)~([a-z0-9%-]+)$")
        if professions[key] and tonumber(rank,36) and tonumber(max,36) and (count=="-" or tonumber(count,36)) then
            found[key]=true
            counts[key]=tonumber(count,36) or 0
        end
    end
    if not next(found) then G.broadcasts[who]=nil; return end
    local now=GetServerTime()
    if not G.broadcasts[who] and M.count(G.broadcasts)>=200 then
        local oldest
        for k,r in pairs(G.broadcasts) do if not oldest or r.heard<G.broadcasts[oldest].heard then oldest=k end end
        G.broadcasts[oldest]=nil
    end
    local ver=msg:match("^H1|([a-z0-9]+)|")
    local r=G.broadcasts[who]
    if not r or r.version~=ver then r={version=ver}; G.broadcasts[who]=r end
    r.heard,r.professions,r.counts=now,found,counts
    r.sid=msg:match("^H1|[^|]*|[^|]*|[^|]*|[^|]*|(%d+)")
    G.signal.count=G.signal.count+1
    G.signal.first=G.signal.first or now-G.signal.start
    if found.enchanting then G.signal.enchant=G.signal.enchant or now-G.signal.start end
end

local materialStatus={a="Buyer brings all mats",s="Buyer brings some mats",n="Buyer needs all mats"}
function G.hearWork(msg,owner)
    if #msg>255 then return end
    local cancel=msg:match("^X1|([a-z0-9]+)$")
    if cancel then G.customers[owner.."/"..cancel]=nil; return end
    if not G.exchange:available() then return end
    local id,recipe,qty,mats,price,ttl=msg:match("^R1|([a-z0-9]+)|[a-z0-9]+|([a-z0-9]+)|(%d+)|([asn])|([a-z0-9]+)|([a-z0-9]+)")
    if not id or #id>6 then return end
    local r=G.exchange.db.recipes[tonumber(recipe,36)]
    qty,price,ttl=tonumber(qty),tonumber(price,36),tonumber(ttl,36)
    if not r or qty<1 or qty>99 or price>999990000 or ttl<1 or ttl>14460 then return end
    local key=owner.."/"..id
    if not G.customers[key] and M.count(G.customers)>=80 then return end
    local now=GetServerTime()
    G.customers[key]={key=key,owner=owner,recipe=r,heard=now,expires=now+ttl,
        text="Linked Inn request · "..qty.." × "..r.name.." · "..materialStatus[mats].." · Budget "..M.money(price)}
end

-- Optional local view of Linked Inn 1.6.x's same-realm directory.
-- Directory rows are transient UI data. Only CWB's exchange creates leads or quotes.
function G.directoryResults(list,query)
    if query=="" then return end
    local realms=type(LinkedInnDB)=="table" and LinkedInnDB.realms
    local realm=type(realms)=="table" and realms[GetNormalizedRealmName()]
    local present={}
    local suffix="-"..GetNormalizedRealmName()
    local function localName(key)
        if key:sub(-#suffix)==suffix then return key:sub(1,-#suffix-1) end
        return key
    end
    for _,r in ipairs(list) do present[localName(r.owner)]=true end
    local now=GetServerTime()
    for owner,r in pairs(G.broadcasts) do
        if now-r.heard>=900 then G.broadcasts[owner]=nil
        elseif not present[owner] and G.allowed(owner) then
            local id,name=G.sharedRecipe(r,query)
            if id then
                local selling
                for _,ad in pairs(G.adverts) do
                    local prof=ad.profession and G.professions[ad.profession]
                    if localName(ad.owner)==owner and ad.selling and now-ad.selling<600 and prof and
                        r.professions[prof[1]:lower()] and r.lines and r.lines[id]==prof[1]:lower() then selling=ad.selling; break end
                end
                list[#list+1]={kind="shared",id=id,owner=owner,name=name,heard=r.heard,selling=selling}
                present[owner]=true
            end
            for profession in pairs(r.professions) do
                if present[owner] then break end
                if M.matches(profession,query) or professions[profession] and G.professionID(profession)==G.professionID(query) then
                    list[#list+1]={kind="broadcast",owner=owner,name=G.professionLabel(G.professionID(profession)),heard=r.heard}
                    present[owner]=true
                    break
                end
            end
        end
    end
    if type(realm)~="table" or type(realm.crafters)~="table" then return end
    local faction=UnitFactionGroup("player")
    for key,c in pairs(realm.crafters) do
        if type(key)=="string" and type(c)=="table" and faction and c.fac==faction and type(c.profs)=="table"
            and type(c.seen)=="number" and c.seen<=now and now-c.seen<86400 then
            local owner=localName(key)
            if not present[owner] and G.allowed(owner) and not G.exchange.io.isMe(owner) then
                for profession,p in pairs(c.profs) do
                    if type(profession)=="string" and type(p)=="table" and
                        (M.matches(profession,query) or (professions[profession] and G.professionID(profession)==G.professionID(query)) or (type(p.name)=="string" and M.matches(p.name,query))) then
                        list[#list+1]={kind="directory",owner=owner,name=type(p.name)=="string" and p.name or profession,heard=c.seen}
                        break
                    end
                end
            end
        end
    end
end
