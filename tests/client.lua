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
for _,file in ipairs({"Model","Discovery","Exchange","Client","Window"}) do
    assert(loadfile("CraftsWithBenefits/"..file..".lua"))("CraftsWithBenefits",G)
end
local event=frames[1].scripts.OnEvent
event(nil,"PLAYER_LOGIN"); event(nil,"TRADE_SKILL_SHOW"); table.remove(timers,1)()
assert(G.exchange.db.recipes[20].mats[12]==3 and not G.exchange.db.recipes[21])
C_TradeSkillUI.IsTradeSkillLinked=function() return true end
C_TradeSkillUI.GetAllRecipeIDs=function() error("foreign book must not be scanned") end
event(nil,"TRADE_SKILL_SHOW"); table.remove(timers,1)()
assert(G.exchange:open())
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
assert(G.queryFrom("|Hitem:1|h[Slippers]|h")=="boots")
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
