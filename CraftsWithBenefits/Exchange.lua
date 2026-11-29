local _, G = ...
local M = G.Model
local E = {}
E.__index = E
G.Exchange = E

local function validName(s)
    return s and #s <= 80 and #s > 0 and not s:find("[%c|/\\:;]")
end
local function key(owner,id) return owner .. "/" .. id end

function E.new(io, db)
    return setmetatable({io=io, db=db, rows={}, quotes={}, orders={}, rates={}, serial=0,
        openUntil=0, query="", request="", message="Search for a recipe or enchant."}, E)
end

function E:token()
    self.serial = self.serial + 1
    return self.io.now() .. "." .. self.serial
end

function E:send(target, ...)
    local fields = {...}
    for i,v in ipairs(fields) do fields[i] = M.clean(v, 150) end
    local wire = table.concat(fields, "\t")
    if #wire <= 250 then return self.io.send(target,wire) end
end

function E:available()
    return self.openUntil > self.io.now() and self.io.ready()
end

function E:open()
    if not next(self.db.recipes) then return false, "Open your own profession window to scan recipes first." end
    self.openUntil = self.io.now()+1800
    return true, "Taking requests for 30 minutes."
end

function E:search(query)
    query = M.clean(query,50):match("^%s*(.-)%s*$")
    if #query < 2 then return false, "Enter at least two characters." end
    if self.lastSearch and self.io.now()-self.lastSearch < 2 then return false, "Try again in a moment." end
    self.lastSearch, self.query, self.request = self.io.now(), query, self:token()
    self.rows = {}
    for k,r in pairs(self.db.leads) do
        if r.untilTime > self.io.now() and M.matches(r.name,query) then
            self.rows[k] = {kind="lead",owner=r.owner,id=r.id,name=r.name,untilTime=r.untilTime}
        end
    end
    local line=G.professionID and G.professionID(query)
    self:send(nil,"Q",self.request,line and G.professions[line][1] or query)
    return true, "Listening for crafters. New matches appear here."
end

function E:emitOffer(target, token, id, recipe, line)
    local now = self.io.now()
    if line then
        self:send(target,"F",token,id,recipe.name,self.io.zone(),self.db.meet,
            M.pack(recipe.mats),self.db.relay and not self.db.social and now+86400 or 0,line)
        return
    end
    self:send(target,"O",token,id,recipe.name,self.io.zone(),self.db.meet,
        M.pack(recipe.mats),self.db.relay and not self.db.social and now+86400 or 0)
end

function E:ask(row, useBags)
    local held = {}
    for id,qty in pairs(row.mats or {}) do
        held[id] = useBags and math.min(qty,self.io.stock(id)) or 0
    end
    row.held, row.total, row.quote = M.pack(held), nil, nil
    row.ask = self:token()
    self:send(row.owner,"A",self.request,row.id,row.ask,row.held)
end

function E:book(row)
    if not row.quote or row.expires <= self.io.now() then return false,"Refresh this quote first." end
    local existing=self.orders[key(row.owner,row.quote)]
    if existing and existing.state=="accepted" then return false,"This booking is already accepted." end
    if self:send(row.owner,"B",row.quote)==false then return false,"Delivery unavailable. Try again outside combat or an instance." end
    return true,"Request sent. Awaiting the crafter."
end

function E:freeStock(id)
    local n = self.io.stock(id)
    for _,o in pairs(self.orders) do
        if o.state=="accepted" and o.selling then n=n-(o.missing[id] or 0) end
    end
    return math.max(0,n)
end

function E:issue(sender,f)
    local id = M.integer(f[3],9999999)
    local r = self.db.recipes[id]
    local held = M.unpack(f[5])
    if not self:available() or not r or not held then return end
    local total, missing = M.quote(r.mats,held,self.db.fees[id] or self.db.fee,
        self.db.prices,function(item) return self:freeStock(item) end)
    if not total then self:send(sender,"N",f[2],id,f[4],missing); return end
    local active=0
    for oldToken,old in pairs(self.quotes) do
        if old.owner==sender then
            if old.id==id and not old.state then self.quotes[oldToken]=nil else active=active+1 end
        end
    end
    if active>=12 or M.count(self.quotes)>=120 then return end
    for material,n in pairs(held) do
        if n>(r.mats[material] or 0) then return end
    end
    local token = self:token()
    self.quotes[token] = {owner=sender,id=id,name=r.name,total=total,held=f[5],
        missing=missing,expires=self.io.now()+90,selling=true,token=token,meet=self.db.meet}
    self:send(sender,"P",f[2],id,f[4],token,total,self.db.meet)
end

function E:accept(o)
    if o.state~="pending" or o.expires<=self.io.now() or not self:available() then
        return false,"Request expired or shop closed."
    end
    for id,qty in pairs(o.missing) do
        if self:freeStock(id)<qty then return false,"Stock already reserved. Ask for a fresh quote." end
    end
    if self:send(o.owner,"K",o.token)==false then return false,"Could not send acceptance. Please retry." end
    o.state,o.expires="accepted",self.io.now()+900
    self.io.invite(o.owner)
    return true,"Order accepted. If already grouped, whisper meeting directions."
end

function E:finish(o)
    self:send(o.owner,"X",o.token)
    self.orders[o.key]=nil
    if o.selling then self.quotes[o.token]=nil end
end

function E:prune()
    local now=self.io.now()
    for _,t in ipairs({self.quotes,self.orders,self.db.leads}) do
        for k,v in pairs(t) do
            if (v.expires or v.untilTime or 0)<=now then t[k]=nil end
        end
    end
    for k,v in pairs(self.rates) do if v<=now then self.rates[k]=nil end end
    for rowKey,r in pairs(self.rows) do
        if r.total and r.expires<=now then r.total,r.quote=nil,nil; r.note="Quote expired" end
        if r.kind=="lead" and r.untilTime and r.untilTime<=now then self.rows[rowKey]=nil end
        if r.kind=="live" and (r.heard or 0)+120<=now then r.kind="lead"; r.zone=nil; r.untilTime=now+120 end
    end
end

local arity={H=3,Q=3,F=9,O=8,L=6,A=5,P=7,N=5,B=2,K=2,X=2,D=3}
function E:receive(sender,wire,public)
    if not validName(sender) or type(wire)~="string" or #wire>250 or wire:find("[|\r\n]") then return end
    local f={}
    for v in (wire.."\t"):gmatch("(.-)\t") do f[#f+1]=v end
    local op=f[1]
    if #f~=arity[op] or public~=(op=="Q") or #f[2]>40 then return end
    local now=self.io.now()
    if op=="H" then
        local gate=sender.."/"..op.."/"..(f[3] or "")
        if (self.rates[gate] or 0)>now or M.count(self.rates)>=256 then return end
        self.rates[gate]=now+2
        local id=M.integer(f[3],9999999)
        local recipe=self.db.recipes[id]
        if self:available() and recipe then self:emitOffer(sender,f[2],id,recipe) end
    elseif op=="Q" then
        if #f[3]<2 or #f[3]>50 then return end
        local gate=sender.."/Q"
        if (self.rates[gate] or 0)>now or M.count(self.rates)>=256 then return end
        self.rates[gate]=now+2
        local ids={}
        local line=G.professionID and G.professionID(f[3])
        if self:available() then
            for id,r in pairs(self.db.recipes) do if (line and line==r.profession) or M.matches(r.name,f[3]) then ids[#ids+1]=id end end
        end
        table.sort(ids)
        for i=1,math.min(6,#ids) do self:emitOffer(sender,f[2],ids[i],self.db.recipes[ids[i]],line and self.db.recipes[ids[i]].profession==line and line) end
        local sent=0
        for _,r in pairs(self.db.leads) do
            if sent>=3 then break end
            if r.untilTime>now and r.owner~=sender and M.matches(r.name,f[3]) then
                self:send(sender,"L",f[2],r.id,r.name,r.owner,r.untilTime)
                sent=sent+1
            end
        end
    elseif op=="O" or op=="F" or op=="L" then
        local profession
        if op=="F" then
            profession=tonumber(f[9])
            if not profession or not G.professionID or G.professionID(self.query)~=profession then return end
            op="O"
        end
        local id=M.integer(f[3],9999999)
        if f[2]~=self.request or not id or #f[4]>90 or (not profession and not M.matches(f[4],self.query)) then return end
        local owner=op=="O" and sender or f[5]
        if not validName(owner) or self.io.isMe(owner) or (self.io.allowed and not self.io.allowed(owner)) then return end
        local k=key(owner,id)
        local expires=M.integer(f[op=="O" and 8 or 6],now+86460)
        if op=="O" then
            local mats=M.unpack(f[7])
            if not mats then return end
            if not self.rows[k] and M.count(self.rows)>=100 then return end
            local r=self.rows[k] or {}
            self.rows[k]=r
            r.kind,r.owner,r.id,r.name,r.zone,r.meet,r.mats,r.heard="live",owner,id,f[4],f[5],f[6],mats,now
            if expires and expires>now and (self.db.leads[k] or M.count(self.db.leads)<400) then
                self.db.leads[k]={owner=owner,id=id,name=r.name,untilTime=expires}
            else self.db.leads[k]=nil end
            self:ask(r,self.useBags~=false)
        elseif expires and expires>now and not self.rows[k] and M.count(self.rows)<100 then
            -- Second-hand records never enter the relay cache.
            self.rows[k]={kind="lead",owner=owner,id=id,name=f[4],untilTime=expires}
        end
    elseif op=="A" then
        self:issue(sender,f)
    elseif op=="P" or op=="N" then
        local r=self.rows[key(sender,f[3])]
        if f[2]~=self.request or not r or r.ask~=f[4] then return end
        if op=="N" then r.note=f[5]; r.total=nil; return end
        local total=M.integer(f[6],999999999)
        if not total then return end
        r.quote,r.total,r.expires,r.meet,r.note=f[5],total,now+85,f[7],nil
    elseif op=="B" then
        local o=self.quotes[f[2]]
        if not o or o.owner~=sender or o.expires<=now then return end
        if o.state=="accepted" then self:send(sender,"K",o.token); return end
        if not self:available() then self:send(sender,"D",o.token,"Shop closed"); return end
        o.state,o.key="pending",key(sender,o.token)
        self.orders[o.key]=o
        self.message="New booking request from "..sender..". Open Orders."
    elseif op=="K" or op=="X" or op=="D" then
        local k=key(sender,f[2])
        local o=self.orders[k]
        if not o then return end
        if op=="K" and not o.selling then o.state,o.expires="accepted",now+900
        elseif op=="X" or op=="D" then
            self.orders[k]=nil
            if o.selling then self.quotes[o.token]=nil end
            self.message=op=="D" and f[3] or "Order closed by "..sender
        end
    end
end

function E:requestBooking(r)
    local ok,text=self:book(r)
    if ok then
        local k=key(r.owner,r.quote)
        self.orders[k]={key=k,owner=r.owner,token=r.quote,name=r.name,id=r.id,held=r.held,
            total=r.total,meet=r.meet,state="requested",expires=r.expires,missing={}}
        local held=M.unpack(r.held) or {}
        for item,qty in pairs(r.mats) do self.orders[k].missing[item]=qty-(held[item] or 0) end
    end
    return ok,text
end
