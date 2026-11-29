-- Exercise actual addon entry points against a minimal Forever API fixture.
local G,frames,timers,clicks={},{},{},{}
local Widget={}
local function noop() end
local function widget()
    local w={scripts={},shown=true}
    setmetatable(w,{__index=function(_,k) return Widget[k] or (k:match("^[A-Z]") and noop or nil) end})
    return w
end
function Widget:SetScript(event,fn) self.scripts[event]=fn end
function Widget:CreateFontString() return widget() end
function Widget:CreateTexture() return widget() end
function Widget:SetText(v) self.value=v end
function Widget:GetText() return self.value or "" end
function Widget:IsShown() return self.shown end
function Widget:Show() self.shown=true end
function Widget:Hide() self.shown=false end
function Widget:GetWidth() return 1400 end
function Widget:GetHeight() return 900 end
function CreateFrame()
    local w=widget(); frames[#frames+1]=w; return w
end
UIParent=widget(); SlashCmdList={}; UISpecialFrames={}
C_Timer={After=function(_,fn) timers[#timers+1]=fn end,NewTicker=noop}
C_ChatInfo={RegisterAddonMessagePrefix=noop}
GetTime=function() return 42 end
GetServerTime=function() return 10000 end
GetRealZoneText=function() return "Ironforge" end
IsInInstance=function() return false end
InCombatLockdown=IsInInstance
GetNormalizedRealmName=function() return "Realm" end
UnitName=function() return "Test","Surname" end
C_Item={GetItemCount=function() return 2 end,GetItemNameByID=function() return "Dust" end,
    GetItemInfoInstant=function() return 12,"Armor","Cloth","INVTYPE_FEET" end}
Enum={CraftingReagentType={Basic=1},TradeskillRecipeType={Enchant=1}}
C_TradeSkillUI={GetBaseProfessionInfo=function() return {professionID=333} end,
    GetAllRecipeIDs=function() return {20,21} end,
    GetRecipeInfo=function(id) return {learned=id==20,name="Enchant Boots - Minor Speed"} end,
    GetRecipeSchematic=function() return {reagentSlotSchematics={{reagents={{itemID=12}},quantityRequired=3}}} end}
for _,file in ipairs({"Model","Discovery","ProfessionSync","LinkReader","Exchange","Client","Window"}) do
    assert(loadfile("CraftsWithBenefits/"..file..".lua"))("CraftsWithBenefits",G)
end
local event=frames[1].scripts.OnEvent
event(nil,"PLAYER_LOGIN"); event(nil,"TRADE_SKILL_SHOW"); table.remove(timers,1)()
assert(G.exchange.db.recipes[20].mats[12]==3 and not G.exchange.db.recipes[21])
C_TradeSkillUI.IsTradeSkillLinked=function() return true end
C_TradeSkillUI.GetAllRecipeIDs=function() error("foreign book must not be scanned") end
event(nil,"TRADE_SKILL_SHOW"); table.remove(timers,1)()
assert(G.exchange:open())
G.exchange.query="enchanter"
event(nil,"CHAT_MSG_CHANNEL","LF enchanter for minor speed boots","Buyer",nil,nil,nil,nil,nil,nil,"Trade")
assert(G.customers.Buyer.recipe.name:find("Boots"))
event(nil,"CHAT_MSG_CHANNEL","WTS Enchant Boots - Minor Speed","Other",nil,nil,nil,nil,nil,nil,"Trade")
assert(G.adverts.Other and not G.customers.Other)
for who,ad in pairs({SellerA="[Enchanting] [Tailoring] Available! <Fiery> /w me",SellerB="[Enchanting] LFW",SellerC="[Enchantement: Ench. d'arme flamboyante] dispo pour 10 po (compo fourni)"}) do
    event(nil,"CHAT_MSG_CHANNEL",ad,who,nil,nil,nil,nil,nil,nil,"Trade - French 42")
    assert(G.adverts[who] and G.Model.matches(G.adverts[who].name,"enchanter"))
end
event(nil,"CHAT_MSG_CHANNEL","[Enchanting] not available","Away",nil,nil,nil,nil,nil,nil,"Trade - French 42")
event(nil,"CHAT_MSG_CHANNEL","LF ENCHANT","Customer",nil,nil,nil,nil,nil,nil,"Trade (Services) - French 42")
assert(not G.adverts.Away and G.customers.Customer and not G.adverts.Customer)
assert(G.Model.matches("Enchant Boots - Minor Speed","enchanter"))
assert(not G.Model.matches("[Enchanting] LFW","Minor Speed"))
print("PASS live advert formats, profession intent and services channel")
assert(G.queryFrom("|Hitem:1|h[Slippers]|h")=="Slippers")
assert(G.queryFrom("enchant |Hitem:1|h[Slippers]|h")=="boots")
assert(G.exchange.io.isMe("Test Surname-Realm") and not G.exchange.io.isMe("Test Other-Realm"))
for _,tab in ipairs({"Find","Shop","Inbox","Orders","Find","Shop"}) do G.show(tab) end
local count=#frames
G.show("Inbox"); G.show("Find"); assert(#frames==count)
G.shareRecipe(G.exchange.db.recipes[20]); assert(G.copyPanel.field:GetText():find("mat=3%%20Dust"))
SlashCmdList.CRAFTSWITHBENEFITS("run speed")
assert(G.exchange.query=="run speed")
G.adverts.Old={heard=9400}
event(nil,"PLAYER_LOGIN")
assert(G.adverts.SellerC and not G.adverts.Old)
GetNumGuildMembers=function() return 1 end
GetGuildRosterInfo=function() return "Guildie-Realm" end
G.toggleScope()
assert(G.allowed("Guildie-Realm") and not G.allowed("Stranger-Realm"))
assert(not next(G.adverts) and not next(G.customers) and not next(CraftsWithBenefitsDB.adverts))
event(nil,"CHAT_MSG_CHANNEL","LF enchanter","Stranger-Realm",nil,nil,nil,nil,nil,nil,"Trade")
assert(not next(G.customers))
print("PASS guild-only collection, scope-change cleanup")
print("PASS profession scan, foreign book guard, Trade inbox, linked gear, identity, navigation, share URL")

for _,ad in ipairs({"[Verzauberkunst] verfügbar","[Encantamiento] disponible","[Incantamento] disponibile",
    "[Encantamento] disponível","Наложение чар услуги","附魔接单","附魔接單","마법부여 제작해 드립니다"}) do
    assert(G.tradeIntent(ad)=="seller" and G.Model.matches(ad,"enchanter"),ad)
end
assert(G.tradeIntent("suche Verzauberer")=="buyer")
assert(G.tradeIntent("[Enchantement] pas dispo")=="closed")
assert(G.Model.clean("ab附魔",4)=="ab")
LinkedInnDB={realms={Realm={crafters={["Example-Realm"]={fac="Horde",seen=9999,profs={enchanting={name="Enchanting"}}}}}}}
UnitFactionGroup=function() return "Horde" end
local rows={}
G.directoryResults(rows,"Verzauberkunst")
assert(#rows==0)
G.toggleScope()
G.directoryResults(rows,"Verzauberkunst")
assert(#rows==1 and rows[1].kind=="directory" and rows[1].owner=="Example")
G.directoryResults(rows,"enchanter")
assert(#rows==1)
rows={}
G.directoryResults(rows,"Crusader")
assert(#rows==0)
print("PASS multilingual trade and scoped local directory")
LinkedInnDB=nil
local function heard(msg,sender,dist)
    event(nil,"CHAT_MSG_ADDON","LinkedInn",msg,dist or "CHANNEL",sender or "Crafter")
end
heard("H1|a|MAGE|enchanting~8c~8c~z|Realm|1")
local live={}
G.directoryResults(live,"enchanter")
assert(#live==1 and live[1].kind=="broadcast")
live={}
G.directoryResults(live,"Crusader")
assert(#live==0)
heard("H1|a|MAGE|alchemy~8c~8c~z","Legacy")
assert(G.broadcasts.Legacy)
heard("H1|a|MAGE|alchemy~8c~8c~z|Other|1","Foreign")
assert(not G.broadcasts.Foreign)
assert(G.exchange:open())
heard("R1|1|0|k|1|a|7ps|1o||","Buyer")
assert(G.customers["Buyer/1"].recipe==G.exchange.db.recipes[20])
heard("X1|1","Buyer")
assert(not G.customers["Buyer/1"])
heard("R1|1|0|zz|1|a|7ps|1o||","Buyer")
assert(not G.customers["Buyer/1"])
print("PASS standalone receiver, profession-only evidence, exact buyer requests and cancellation")
G.exchange.query="Crusader"
G.findVisible=function() return true end
local link="|Htrade:Player-123-ABC:7413:333|h[Enchantement]|h"
event(nil,"CHAT_MSG_CHANNEL",link,"Book Seller",nil,nil,nil,nil,2,nil,"Trade",nil,nil,"Player-123-ABC")
local ad=assert(G.adverts["Book Seller/333"])
assert(ad.link and not ad.verified)
assert(not next(G.professionLinks(link,"Player-999-ABC")))
C_TradeSkillUI.IsTradeSkillLinked=function() return true,"Book Seller" end
C_TradeSkillUI.GetAllRecipeIDs=function() return {50} end
local learned=false
C_TradeSkillUI.GetRecipeInfo=function() return {name="Enchant Weapon - Crusader",learned=learned} end
G.checkAdvertisedBooks(); G.checkAdvertisedBooks()
assert(not ad.verified)
learned=true
C_TradeSkillUI.IsTradeSkillLinked=function() return true,"Other Seller" end
G.checkAdvertisedBooks(); assert(not ad.verified)
C_TradeSkillUI.IsTradeSkillLinked=function() return true,"Book Seller" end
G.checkAdvertisedBooks(); assert(ad.verified.id==50 and not G.exchange.db.recipes[50])
print("PASS link provenance, linked owner, learned recipe verification and separate own book")

heard("H1|tp9emv|PALADIN|alchemy~7p~8c~1a;cooking~5~23~4||6940||J","Observed")
assert(G.broadcasts.Observed.professions.alchemy)

local tailor="|Htrade:Player-123-ABC:3910:197|h[Tailoring]|h"
event(nil,"CHAT_MSG_CHANNEL",link.." "..tailor,"Book Seller",nil,nil,nil,nil,2,nil,"Trade",nil,nil,"Player-123-ABC")
assert(G.adverts["Book Seller/333"] and G.adverts["Book Seller/197"])
G.adverts["Book Seller/333"]=nil
G.exchange.query="Runecloth Bag"
C_TradeSkillUI.GetRecipeInfo=function() return {name="Runecloth Bag",learned=true} end
G.checkAdvertisedBooks(); G.checkAdvertisedBooks()
assert(not G.adverts["Book Seller/197"].verified)
C_TradeSkillUI.GetBaseProfessionInfo=function() return {professionID=197} end
G.checkAdvertisedBooks()
assert(G.adverts["Book Seller/197"].verified.name=="Runecloth Bag")
for id,names in pairs(G.professions) do
    assert(G.professionID(names[1])==id and G.professionID(names[2])==id)
end
print("PASS multiple advertised professions, matching linked profession, tailoring recipe and profession aliases")

C_Spell={GetSpellName=function(id) if id==18405 then return "Runecloth Bag" end end}
heard("H1|a|MAGE|tailoring~8c~8c~1|Realm|1","Bag Maker")
local chunk="tailoring~8c~8c~~e79"
heard("D1|a|2|2|"..chunk:sub(12),"Bag Maker","WHISPER")
heard("D1|a|1|2|"..chunk:sub(1,11),"Bag Maker","WHISPER")
local results={}
G.directoryResults(results,"Runecloth Bag")
assert(#results==1 and results[1].kind=="shared" and results[1].owner=="Bag Maker")
event(nil,"PLAYER_LOGIN")
results={}
G.directoryResults(results,"Runecloth Bag")
assert(#results==1)
heard("H1|b|MAGE|tailoring~8c~8c~1|Realm|1","Bag Maker")
assert(not G.broadcasts["Bag Maker"].ids)
print("PASS standalone recipe sync, out-of-order fragments, reload and version invalidation")
UnitGUID=function() return "Player-42-ABC" end
UnitClass=function() return "Mage","MAGE" end
GetChannelName=function() return 7 end
local sent={}
C_ChatInfo.SendAddonMessage=function(_,msg,route,who) sent[#sent+1]={msg,route,who}; return 0 end
G.broadcasts={}
G.exchange.db.social=false
G.exchange.query="Runecloth Bag"
GetServerTime=function() return 10015 end
C_Spell.GetSpellInfo=function() return {spellID=18405} end
C_TradeSkillUI.GetProfessionInfoByRecipeID=function() return {professionID=197} end
heard("H1|c|MAGE|tailoring~8c~8c~2|Realm|42","Local Tailor")
heard("H1|b|MAGE|tailoring~8c~8c~2|Realm|99","Remote Tailor")
heard("H1|a|MAGE|alchemy~8c~8c~2|Realm|42","Local Alchemist")
G.syncDiscovery();G.syncDiscovery()
assert(#sent==2 and sent[1][1]=="H1|0|MAGE||Realm|42||J")
assert(sent[2][1]=="Q1|c" and sent[2][3]=="Local Tailor")
print("PASS single login greeting and targeted same-server recipe request")
