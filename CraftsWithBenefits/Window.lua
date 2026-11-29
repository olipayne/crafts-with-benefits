local _,G=...
local M=G.Model
local window,body,footer,tab
local page,refreshList=0,nil
local selected,filter="", ""
function G.findVisible() return tab=="Find" and window and window:IsShown() end
local searchBox
local function label(parent,x,y,text,font,w)
    local s=parent:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight")
    s:SetPoint("TOPLEFT",x,-y); s:SetJustifyH("LEFT")
    if w then s:SetWidth(w) end
    s:SetText(text)
    return s
end
local function button(p,x,y,w,title,click)
    local b=CreateFrame("Button",nil,p,"UIPanelButtonTemplate")
    b:SetSize(w,25); b:SetPoint("TOPLEFT",x,-y); b:SetText(G.ui[title] or title); b:SetScript("OnClick",click)
    return b
end
local function input(p,x,y,w,text)
    local e=CreateFrame("EditBox",nil,p,"InputBoxTemplate")
    e:SetSize(w,26); e:SetPoint("TOPLEFT",x,-y); e:SetAutoFocus(false); e:SetText(text or "")
    e:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    return e
end
local function tip(widget,get)
    widget:SetScript("OnEnter",function(self)
        local title,desc=get(self)
        if not title then return end
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:SetText(title)
        if desc then GameTooltip:AddLine(desc,0.92,0.90,0.82,true) end
        GameTooltip:Show()
    end)
    widget:SetScript("OnLeave",function() GameTooltip:Hide() end)
end
local function status(_,text) G.exchange.message=text; footer:SetText(text) end
local function rerender() if refreshList then refreshList() end end
local function listing(y,count,entries,paint,click)
    local rows={}
    for i=1,count do
        local r=CreateFrame("Button",nil,body)
        r:SetPoint("TOPLEFT",0,-y-(i-1)*44); r:SetSize(670,42)
        local bg=r:CreateTexture(nil,"BACKGROUND"); bg:SetAllPoints()
        bg:SetColorTexture(0.32,0.29,0.22,i%2==1 and 0.28 or 0.14)
        r:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight","ADD")
        r.title=label(r,8,3,"","GameFontNormal",650)
        r.sub=label(r,8,22,"","GameFontHighlightSmall",650)
        r.title:SetWordWrap(false); r.sub:SetWordWrap(false)
        r:SetScript("OnClick",function(self) if self.data then click(self.data) end end)
        tip(r,function(self) if self.data then return self.title:GetText(),self.sub:GetText() end end)
        rows[i]=r
    end
    local prev=button(body,0,y+count*44+4,50,"Prev",function() page=math.max(0,page-1); rerender() end)
    local nextPage=button(body,55,y+count*44+4,50,"Next",function() page=page+1; rerender() end)
    local position=label(body,120,y+count*44+11,"","GameFontHighlightSmall")
    refreshList=function()
        local list=entries()
        page=math.min(page,math.max(0,math.ceil(#list/count)-1))
        for i,r in ipairs(rows) do
            r.data=list[page*count+i]
            r:SetShown(r.data~=nil)
            if r.data then
                local a,b=paint(r.data)
                r.title:SetText(a); r.sub:SetText(b)
            end
        end
        prev:SetEnabled(page>0); nextPage:SetEnabled((page+1)*count<#list)
        position:SetText(#list==0 and "No results" or ("Page "..(page+1).." of "..math.ceil(#list/count)))
    end
    rerender()
end

local function gold(v)
    local n=tonumber(v)
    return n and n>=0 and M.integer(math.floor(n*10000+0.5),999999999)
end
local function flyout(width,height)
    local panel=CreateFrame("Frame",nil,body,"BackdropTemplate")
    panel:SetSize(width,height); panel:SetPoint("TOPRIGHT",0,-18)
    panel:SetFrameStrata("FULLSCREEN_DIALOG"); panel:EnableMouse(true)
    panel:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8"})
    panel:SetBackdropColor(0.09,0.08,0.07,1)
    panel:Hide()
    return panel
end
local function find()
    local e=G.exchange
    label(body,0,0,"Find a profession, recipe or effect","GameFontNormal")
    local search=input(body,5,20,315,e.query)
    searchBox=search
    local function run()
        search:ClearFocus(); selected=""; page=0
        status(e:search(G.queryFrom(search:GetText()))); rerender()
    end
    search:SetScript("OnEnterPressed",run)
    local menu=flyout(340,242)
    local names={}
    for id in pairs(G.professions) do names[#names+1]=G.professionLabel(id) end
    table.sort(names)
    for i,name in ipairs(names) do
        local choice=name
        button(menu,6+((i-1)%2)*165,5+math.floor((i-1)/2)*28,161,choice,function()
            menu:Hide(); search:SetText(choice); run()
        end)
    end
    button(menu,170,207,161,"Close",function() menu:Hide() end)
    button(body,542,-8,128,"Professions",function() menu:SetShown(not menu:IsShown()) end)
    button(body,328,20,72,"Search",run)
    local bags=button(body,407,20,130,e.useBags==false and "Crafter's mats" or "Use my bags",function(self)
        e.useBags=e.useBags==false
        self:SetText(e.useBags and "Use my bags" or "Crafter's mats")
        for _,r in pairs(e.rows) do if r.kind=="live" then e:ask(r,e.useBags) end end
    end)
    tip(bags,function() return "Materials","Switch between contributing reagents from your bags and asking the seller to supply everything." end)
    button(body,542,20,128,e.cheapest and "Lowest total" or "Same zone first",function(self)
        e.cheapest=not e.cheapest; self:SetText(e.cheapest and "Lowest total" or "Same zone first"); rerender()
    end)
    local book,whisper,favorite
    local function rowKey(r) return r.owner.."/"..(r.id or r.profession or "chat") end
    local current
    local calculator=flyout(410,200)
    label(calculator,12,10,"Resale estimate for one craft","GameFontNormal")
    local item=label(calculator,12,34,"","GameFontHighlight",390)
    label(calculator,12,64,"Sale proceeds after fees (gold)")
    label(calculator,12,96,"Value of your materials (gold)")
    local sale=input(calculator,272,57,115)
    local materials=input(calculator,272,90,115)
    local result=label(calculator,12,133,"","GameFontHighlight",390)
    local target
    button(calculator,12,164,150,"Estimate",function()
        local net,cost=gold(sale:GetText()),gold(materials:GetText())
        if not current or current~=target or not current.total or current.expires<=e.io.now() then
            result:SetText("Select a current quote."); return
        end
        if not net or not cost then result:SetText("Enter both amounts in gold."); return end
        local margin=net-cost-current.total
        result:SetText((margin<0 and "Estimated loss: " or "Estimated profit: ")..M.money(math.abs(margin)))
    end)
    button(calculator,275,164,115,"Close",function() calculator:Hide() end)
    local resale=button(body,528,310,142,"Resale estimate",function()
        if not current or not current.total then return end
        target=current; item:SetText(current.name.." · Quote "..M.money(current.total))
        sale:SetText(""); materials:SetText(current.held=="" and "0" or "")
        result:SetText(""); menu:Hide(); calculator:Show()
    end)
    local detail=label(body,0,324,"","GameFontHighlight",510)
    listing(60,5,function()
        local list={}
        for _,r in pairs(e.rows) do list[#list+1]=r end
        for _,r in pairs(G.adverts) do
            if G.allowed(r.owner) and e.io.now()-r.heard<600 then
                if r.verified and M.matches(r.verified.name,e.query) then
                    list[#list+1]={kind="verified",name=r.verified.name,id=r.verified.id,owner=r.owner,heard=r.heard,selling=r.selling and e.io.now()-r.selling<600 and r.selling}
                elseif M.matches(r.name,e.query) or (r.profession and r.profession==G.professionID(e.query)) then list[#list+1]=r end
            end
        end
        G.directoryResults(list,e.query)
        M.sort(list,e.io.zone(),e.cheapest,e.db.favorites)
        current=nil
        for _,r in ipairs(list) do if rowKey(r)==selected then current=r end end
        resale:SetEnabled(current and current.total~=nil or false)
        if current~=target then calculator:Hide() end
        if current then
            local r=current
            if r.mats then
                detail:SetText("You bring   "..G.materialText(r.held).."\nRecipe needs   "..G.materialText(M.pack(r.mats)))
            else detail:SetText(r.kind=="shared" and (r.selling and "The crafter shared this recipe and recently advertised this profession. Whisper for current terms." or "The crafter shared this recipe through Linked Inn. Availability and price are unknown.") or r.kind=="verified" and "Learned recipe verified in the advertised book. Whisper for a price and meeting place." or (r.kind=="directory" or r.kind=="broadcast") and "Profession recorded by Linked Inn. Whisper to ask about recipes, price and availability." or r.kind=="advert" and r.name or "Another player remembers this recipe. Whisper to check availability.") end
        elseif #list>0 then detail:SetText("Select a crafter to see materials and contact options.")
        elseif e.query~="" and not e.db.social then
            local n=M.count(G.broadcasts)
            detail:SetText(n==0 and "Listening for crafters’ profession announcements. Matches appear here as they arrive." or
                ("Heard from "..n.." crafters recently. Waiting for a match for “"..e.query.."”."))
        else detail:SetText("Search a profession or recipe, or shift-click the item you want made.") end
        if favorite then favorite:SetEnabled(current~=nil); favorite:SetText(current and e.db.favorites[current.owner] and "Remove favorite" or "Save favorite") end
        if book then book:SetEnabled(current and (current.total~=nil or current.kind=="lead") or false)
            book:SetText(current and current.kind=="lead" and "Check availability" or "Request booking"); whisper:SetEnabled(current~=nil) end
        return list
    end,function(r)
        local title=(selected==rowKey(r) and "> " or "")..r.owner.."   ·   "..r.name..(e.db.favorites[r.owner] and "   ·   Favorite" or "")
        if r.kind=="verified" then
            local selling=r.selling and e.io.now()-r.selling<600
            return title,selling and "Learned recipe verified · Recently advertised for work" or "Learned recipe verified · Availability unknown"
        end
        if r.kind=="shared" then return title,r.selling and "Recipe shared by crafter · Recently advertised for work" or "Recipe shared by this crafter · Availability unknown" end
        if r.kind=="broadcast" then return r.owner.."   ·   "..r.name,"Linked Inn broadcast   ·   Heard "..math.floor((e.io.now()-r.heard)/60).." min ago   ·   Availability unknown" end
        if r.kind=="directory" then return r.owner.."   ·   "..r.name,"Linked Inn directory   ·   Availability unknown" end
        if r.kind=="advert" then return title,"Trade chat · seen "..math.floor((e.io.now()-r.heard)/60).." min ago" end
        if r.kind=="lead" then return title,"Recipe lead · availability unconfirmed" end
        return title,(r.total and M.money(r.total).." total" or r.note or "Checking price…").."   ·   "..r.zone.."   ·   "..r.meet
    end,function(r) selected=rowKey(r); rerender() end)
    whisper=button(body,0,377,120,"Whisper",function()
        if current then
            local msg="Hi! Are you available for "..(current.id and current.name or e.query).."?"
            if current.mats then msg=msg.." I can bring "..G.materialText(current.held).."."
                if current.total then msg=msg.." Your quote was "..M.money(current.total).."." end
            end
            G.whisper(current.owner,msg)
        end
    end)
    book=button(body,130,377,158,"Request booking",function()
        if current and current.kind=="lead" then
            e:send(current.owner,"H",e.request,current.id); status(true,"Checking directly with "..current.owner..".")
        elseif current then status(e:requestBooking(current)); rerender() end
    end)
    favorite=button(body,300,377,145,"Save favorite",function()
        if current then e.db.favorites[current.owner]=not e.db.favorites[current.owner] or nil; rerender() end
    end)
    button(body,455,377,215,e.db.social and "Guild & friends only" or "Scope: realm",function(self)
        G.toggleScope()
        self:SetText(e.db.social and "Guild & friends only" or "Scope: realm")
        G.refresh()
    end)
    rerender()
end

local function shop()
    local e=G.exchange
    label(body,0,0,"Meeting place","GameFontNormal")
    local meet=input(body,5,18,260,e.db.meet)
    label(body,280,0,"Default fee (gold)","GameFontNormal")
    local fee=input(body,285,18,90,tostring(e.db.fee/10000))
    local function save()
        local price=gold(fee:GetText())
        if not price then status(false,"Enter a valid gold amount."); return false end
        e.db.meet=M.clean(meet:GetText(),35)
        if e.db.meet=="" then e.db.meet=e.io.zone() end
        e.db.fee=price; meet:ClearFocus(); fee:ClearFocus()
        return true
    end
    local open=button(body,390,18,145,"Open for 30 min",function()
        if e.openUntil>e.io.now() then e.openUntil=0; status(true,"Shop closed.")
        elseif save() then status(e:open()) end
        rerender()
    end)
    button(body,545,18,125,"Save settings",function() if save() then status(true,"Shop settings saved.") end end)
    button(body,0,55,185,e.db.relay and "Recipe referrals: on" or "Recipe referrals: off",function(self)
        e.db.relay=not e.db.relay
        self:SetText(e.db.relay and "Recipe referrals: on" or "Recipe referrals: off")
        status(true,e.db.relay and "Peers can refer your recipes for up to 24 hours." or "New replies no longer grant referrals. Existing leads expire within 24 hours.")
    end)
    local search=input(body,205,55,235,filter)
    label(body,452,62,"Filter your learned recipes","GameFontHighlightSmall")
    search:SetScript("OnTextChanged",function(self) filter=self:GetText(); page=0; rerender() end)
    local chosen,material,idx
    local per=input(body,5,338,90,"")
    local unit=input(body,310,338,90,"")
    label(body,0,317,"Recipe fee (gold)","GameFontNormal")
    local itemLabel=label(body,305,317,"Supply price per unit (gold)","GameFontNormal",340)
    local function pick()
        local ids={}
        if chosen then for id in pairs(chosen.mats) do ids[#ids+1]=id end end
        table.sort(ids); idx=#ids>0 and ((idx or 0)%#ids)+1 or 0; material=ids[idx]
        itemLabel:SetText(material and (G.itemName(material).." / unit (gold)") or "No material selected")
        unit:SetText(material and e.db.prices[material] and tostring(e.db.prices[material]/10000) or "")
    end
    listing(92,4,function()
        open:SetText(e.openUntil>e.io.now() and "Close shop" or "Open for 30 min")
        local list={}
        for id,r in pairs(e.db.recipes) do
            if M.matches(r.name,filter) then list[#list+1]={id=id,name=r.name,mats=r.mats} end
        end
        table.sort(list,function(a,b) return a.name<b.name end); return list
    end,function(r)
        return (chosen and chosen.id==r.id and "> " or "")..r.name,
            M.money(e.db.fees[r.id] or e.db.fee).." fee   ·   "..G.materialText(M.pack(r.mats))
    end,function(r)
        chosen=r; idx=0; per:SetText(tostring((e.db.fees[r.id] or e.db.fee)/10000)); pick(); rerender()
    end)
    button(body,100,338,106,"Save fee",function()
        if not chosen then status(false,"Select a recipe first."); return end
        local amount=gold(per:GetText())
        if per:GetText()~="" and not amount then status(false,"Enter gold or leave blank for the default."); return end
        e.db.fees[chosen.id]=amount; per:ClearFocus(); status(true,"Recipe fee saved."); rerender()
    end)
    button(body,407,338,112,"Next material",pick)
    button(body,525,338,145,"Save unit price",function()
        if not material then status(false,"Select a recipe with materials."); return end
        local price=gold(unit:GetText())
        if not price and unit:GetText()~="" then status(false,"Enter gold or leave blank to require buyer supply."); return end
        e.db.prices[material]=price; unit:ClearFocus(); status(true,"Material price saved for all recipes using it.")
    end)
    button(body,214,338,82,"Share",function()
        if chosen then G.shareRecipe(chosen) else status(false,"Select a recipe first.") end
    end)
    label(body,0,379,"Open each profession once to learn its recipes. Leave a unit price blank to require the buyer’s mats.","GameFontHighlightSmall",670)
end

local function inbox()
    local current,reply
    local detail=label(body,0,323,"","GameFontHighlight",660)
    listing(5,6,function()
        local list={}
        for _,r in pairs(G.customers) do list[#list+1]=r end
        table.sort(list,function(a,b) return a.heard>b.heard end)
        current=nil
        for _,r in ipairs(list) do if selected==(r.key or r.owner) then current=r end end
        current=current or list[1]
        if reply then reply:SetEnabled(current~=nil) end
        detail:SetText(current and current.text or "Open your shop to see recent buyers asking for crafts in Trade chat.")
        return list
    end,function(r)
        return (current==r and "> " or "")..r.owner.."   ·   "..r.recipe.name,r.text
    end,function(r) selected=r.key or r.owner; rerender() end)
    reply=button(body,0,368,180,"Prepare reply",function()
        if not current then return end
        local recipe=current.recipe
        local msg=recipe.mats and ("I know "..recipe.name..". Materials: "..G.materialText(M.pack(recipe.mats))..".") or "Which recipe are you looking for?"
        G.whisper(current.owner,msg)
    end)
    rerender()
end

local function orders()
    local e=G.exchange
    local current
    local accept,close,whisper
    local detail=label(body,0,285,"","GameFontHighlight",666)
    listing(3,5,function()
        local list={}
        current=nil
        for _,o in pairs(e.orders) do list[#list+1]=o end
        table.sort(list,function(a,b) return a.key<b.key end)
        for _,o in ipairs(list) do if selected==o.key then current=o end end
        current=current or list[1]
        if accept then accept:SetEnabled(current and current.selling and current.state=="pending" or false)
            close:SetEnabled(current~=nil); whisper:SetEnabled(current~=nil) end
        if current then detail:SetText("Buyer brings   "..G.materialText(current.held).."\nSeller supplies   "..G.materialText(M.pack(current.missing)).."\nMeet   "..current.meet)
        else detail:SetText("Your requests and incoming bookings appear here. Accepted orders keep stock reserved for 15 minutes.") end
        return list
    end,function(o)
        return (current==o and "> " or "")..o.name.."   ·   "..o.owner,
            (o.selling and "Selling" or "Buying").."   ·   "..o.state.."   ·   "..M.money(o.total)
    end,function(o) selected=o.key; rerender() end)
    accept=button(body,0,364,155,"Accept & invite",function() if current then status(e:accept(current)); rerender() end end)
    whisper=button(body,165,364,100,"Whisper",function()
        if current then G.whisper(current.owner,"Let's meet at "..current.meet.." for "..current.name..".") end
    end)
    close=button(body,275,364,125,"Close order",function()
        if current then e:finish(current); status(true,"Order closed."); rerender() end
    end)
    rerender()
end

local panels={Find=find,Shop=shop,Orders=orders,Inbox=inbox}
local containers,renderers,tabButtons={},{},{}
function G.show(name)
    if not G.exchange then return end
    if not window then
        window=CreateFrame("Frame","CraftsWithBenefitsWindow",UIParent,"BasicFrameTemplateWithInset")
        window:SetSize(714,536); window:SetPoint("CENTER"); window:SetClampedToScreen(true)
        window:SetFrameStrata("DIALOG"); window:SetMovable(true); window:EnableMouse(true)
        window:RegisterForDrag("LeftButton"); window:SetScript("OnDragStart",window.StartMoving)
        window:SetScript("OnDragStop",window.StopMovingOrSizing)
        table.insert(UISpecialFrames,"CraftsWithBenefitsWindow")
        label(window,14,4,"Crafts With Benefits","GameFontNormal")
        footer=label(window,22,504,"","GameFontHighlightSmall",670)
        for i,title in ipairs({"Find","Shop","Inbox","Orders"}) do
            local dest=title
            tabButtons[dest]=button(window,18+(i-1)*99,35,95,title,function() G.show(dest) end)
        end
    end
    window:SetScale(math.min(1,UIParent:GetWidth()/725,UIParent:GetHeight()/545))
    if body then body:Hide() end
    tab=name or "Find"; selected=""; page=0
    for dest,b in pairs(tabButtons) do b:SetEnabled(dest~=tab) end
    body=containers[tab]
    if body then refreshList=renderers[tab]; body:Show()
    else
        body=CreateFrame("Frame",nil,window); body:SetPoint("TOPLEFT",22,-77); body:SetSize(670,410)
        containers[tab]=body; refreshList=nil; panels[tab](); renderers[tab]=refreshList
    end
    window:Show(); G.refresh()
end
function G.refresh()
    if window and window:IsShown() then footer:SetText(G.exchange.message); rerender() end
end
SLASH_CRAFTSWITHBENEFITS1="/cwb"
SLASH_CRAFTSWITHBENEFITS2="/craftswithbenefits"
SlashCmdList.CRAFTSWITHBENEFITS=function(text)
    if text=="signal" then
        local s=G.signal
        print("CWB Linked Inn listener: channel "..(GetChannelName("LinkedInnSync") or 0)..", profession broadcasts "..s.count..", first "..(s.first or "--").."s, first enchanter "..(s.enchant or "--").."s since login.")
        return
    end
    if text=="shop" then G.show("Shop") elseif text=="orders" then G.show("Orders")
    else
        if text and text~="" and G.exchange then local _,msg=G.exchange:search(G.queryFrom(text)); G.exchange.message=msg end
        G.show("Find")
        if text and text~="" and searchBox then searchBox:SetText(G.exchange.query) end
    end
end
function CraftsWithBenefits_Open() G.show("Find") end

local function encode(s)
    return (tostring(s):gsub("([^%w._~-])",function(c) return string.format("%%%02X",string.byte(c)) end))
end
function G.shareRecipe(r)
    local parts={"recipe="..encode(r.name)}
    local materials={}
    for id,qty in pairs(r.mats) do materials[#materials+1]="mat="..encode(qty.." "..G.itemName(id)) end
    table.sort(materials)
    for _,mat in ipairs(materials) do parts[#parts+1]=mat end
    local url="https://olipayne.github.io/crafts-with-benefits/#"..table.concat(parts,"&")
    if not G.copyPanel then
        local p=CreateFrame("Frame",nil,window,"BasicFrameTemplateWithInset")
        p:SetSize(465,115); p:SetPoint("CENTER"); p:SetFrameStrata("FULLSCREEN_DIALOG"); p:EnableMouse(true)
        label(p,12,4,"Share recipe","GameFontNormal")
        label(p,16,40,"Copy this recipe and materials link for your guild.")
        p.field=input(p,20,64,420,"")
        p.field:SetScript("OnEscapePressed",function() p:Hide() end)
        G.copyPanel=p
    end
    G.copyPanel:Show(); local field=G.copyPanel.field; field:SetText(url); field:SetFocus(); field:HighlightText()
end

if type(HandleModifiedItemClick)=="function" then
    hooksecurefunc("HandleModifiedItemClick",function(link)
        if not link or not IsAltKeyDown() or not IsShiftKeyDown() or InCombatLockdown() then return end
        SlashCmdList.CRAFTSWITHBENEFITS("enchant "..link)
    end)
end
