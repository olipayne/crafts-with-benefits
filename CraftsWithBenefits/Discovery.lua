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

-- Optional local view of Linked Inn 1.6.x's same-realm directory.
-- Directory rows are transient UI data. Only CWB's exchange creates leads or quotes.
function G.directoryResults(list,query)
    if query=="" then return end
    local realms=type(LinkedInnDB)=="table" and LinkedInnDB.realms
    local realm=type(realms)=="table" and realms[GetNormalizedRealmName()]
    if type(realm)~="table" or type(realm.crafters)~="table" then return end
    local present={}
    local suffix="-"..GetNormalizedRealmName()
    local function localName(key)
        if key:sub(-#suffix)==suffix then return key:sub(1,-#suffix-1) end
        return key
    end
    for _,r in ipairs(list) do present[localName(r.owner)]=true end
    local now=GetServerTime()
    local faction=UnitFactionGroup("player")
    for key,c in pairs(realm.crafters) do
        if type(key)=="string" and type(c)=="table" and faction and c.fac==faction and type(c.profs)=="table"
            and type(c.seen)=="number" and c.seen<=now and now-c.seen<86400 then
            local owner=localName(key)
            if not present[owner] and G.allowed(owner) and not G.exchange.io.isMe(owner) then
                for profession,p in pairs(c.profs) do
                    if type(profession)=="string" and type(p)=="table" and
                        (M.matches(profession,query) or (type(p.name)=="string" and M.matches(p.name,query))) then
                        list[#list+1]={kind="directory",owner=owner,name=type(p.name)=="string" and p.name or profession,heard=c.seen}
                        break
                    end
                end
            end
        end
    end
end
