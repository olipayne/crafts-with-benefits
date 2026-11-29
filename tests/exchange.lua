local G={}
assert(loadfile("CraftsWithBenefits/Model.lua"))("CWB",G)
assert(loadfile("CraftsWithBenefits/Discovery.lua"))("CWB",G)
assert(loadfile("CraftsWithBenefits/Exchange.lua"))("CWB",G)
local M=G.Model
local now=10000
local peers,wire,links={},{},{}
local invites={}
local function player(name,inventory)
    local db={recipes={},fees={},prices={},leads={},fee=20000,meet="Bank",relay=true}
    local e=G.Exchange.new({now=function() return now end,zone=function() return "Ironforge" end,
        ready=function() return true end,isMe=function(who) return who==name end,
        invite=function(who) invites[#invites+1]=who end,stock=function(id) return inventory[id] or 0 end,
        send=function(target,msg) wire[#wire+1]={name,target,msg} end},db)
    peers[name]=e
    return e
end
local function drain()
    local packets=0
    while #wire>0 do
        packets=packets+1
        assert(packets<100,"unbounded exchange")
        local p=table.remove(wire,1)
        assert(#p[3]<=250)
        for n,e in pairs(peers) do
            if n~=p[1] and ((not p[2] and links[p[1]..n]) or n==p[2]) then
                e:receive(p[1],p[3],not p[2])
            end
        end
    end
end
local seller=player("Mira-Realm",{[12]=2})
local first=player("Scout-Realm",{[12]=3})
local buyer=player("Buyer-Realm",{[12]=3})
local rid=100
local function row(e) return assert(e.rows["Mira-Realm/100"]) end
seller.db.recipes[rid]={name="Enchant Boots - Minor Speed",mats={[12]=5}}
seller.db.prices[12]=7500
links["Scout-RealmMira-Realm"]=true
assert(seller:open()); assert(first:search("run speed")); drain()
assert(row(first).total==35000 and row(first).held=="12:3")
assert(next(first.db.leads))
print("PASS direct discovery, synonym search, partial-material quote")
links["Buyer-RealmScout-Realm"]=true
assert(buyer:search("boots")); drain()
assert(row(buyer).kind=="lead" and not row(buyer).total and not next(buyer.db.leads))
buyer:send("Mira-Realm","H",buyer.request,rid); drain()
assert(row(buyer).total==35000)
print("PASS previously unreachable seller discovered by one-hop referral, confirmed directly")
assert(first:requestBooking(row(first))); assert(buyer:requestBooking(row(buyer))); drain()
local bookings={}
for _,o in pairs(seller.orders) do bookings[#bookings+1]=o end
assert(#bookings==2 and seller:accept(bookings[1])); drain()
assert(not seller:accept(bookings[2]) and #invites==1)
assert(not seller:accept(bookings[1]))
local accepted=peers[bookings[1].owner]
local _,order=next(accepted.orders)
assert(order.state=="accepted" and order.missing[12]==2)
accepted:finish(order); drain()
assert(seller:accept(bookings[2])); drain()
print("PASS booking, duplicate accept, competing reservations, release and invite")
buyer:ask(row(buyer),false); drain()
assert(not row(buyer).total and row(buyer).note)
seller.openUntil=0; now=now+100; buyer:prune()
local before=M.count(seller.quotes)
seller:receive("Buyer-Realm","A\tbad\t100\tx\t12:3",false)
assert(M.count(seller.quotes)==before)
now=now+90000; first:prune()
assert(not next(first.db.leads))
print("PASS insufficient materials, closed shop, expiry")
local ranked={{kind="live",name="B",owner="B",zone="Home",total=20},
    {kind="live",name="A",owner="A",zone="Away",total=10},{kind="lead",name="C",owner="C"}}
M.sort(ranked,"Home",false); assert(ranked[1].name=="B")
M.sort(ranked,"Home",true); assert(ranked[1].name=="A")
for _,bad in ipairs({"1:2,1:3","1:-1","0:1","1:10000","1:3,","x"}) do assert(not M.unpack(bad)) end
for _,bad in ipairs({"","O","Q\tbad","P\ta\tb\tc\td\t-1\tx",string.rep("q",251)}) do
    buyer:receive("Peer",bad,false)
end
print("PASS price and zone ranking, malformed packets")

now=now+120
seller.db.recipes[41599]={name="Frostweave Bag",profession=197,mats={}}
assert(seller:open()); assert(first:search("tailor")); drain()
assert(first.rows["Mira-Realm/41599"].total==seller.db.fee)
assert(not first.rows["Mira-Realm/100"])
print("PASS profession query returns a quoted tailoring recipe")
