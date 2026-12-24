-- Offline only. Called by bfl_stress.py with synthetic data.
local flavor, n, pct, wow, cycles = arg[1], tonumber(arg[2]), tonumber(arg[3]), tonumber(arg[4]), tonumber(arg[5])
assert(n>=0 and n<=601 and pct>=0 and pct<=100 and (n==0 or n>=4))
assert(flavor=="classic" or flavor=="retail" or flavor=="forever")
local classic = flavor=="classic"
local setup, roster, scheduler, gc = assert(loadfile("tools/BFL-PerformanceSmoke.lua","t",
	setmetatable({arg={[0]="tools/",[1]=".",fixture=true}}, {__index=_G})))()
local accounts = roster(flavor,n)
local online, fav, chars, games = math.floor(n*pct/100+.5),0,{},{}
for i,a in ipairs(accounts) do
	local g = a.gameAccountInfo
	g.isOnline = i<=online
	if i%7==0 then g.clientProgram="Pro" end
	if i%9==0 then g.wowProjectID=2 end
	if i%13==0 then a.accountName="Élodie世界Überlang"..i end
	a.isFavorite=i<=n//10
	if a.isFavorite then fav=fav+1 end
	a.note=i%6==0 and string.rep("Друзья猫 ",18) or "Raid "..i
	games[i]=g.isOnline and {g} or {}
	if g.isOnline and i%3==0 then
		local second={}
		for k,v in pairs(g) do second[k]=v end
		second.gameAccountID,second.characterName,second.clientProgram=2000+i,"Alt"..i,"WoW"
		games[i][2]=second
	end
end
for i=1,wow do chars[i]={name="Local"..i,connected=i%2==0,area="Home",className="Mage",level=70,guid="Player-1-W"..i} end
local reads, extra, charReads, timers, sorts, filters, renders, refresh = 0,0,0,0,0,0,0,0
local missing
local nickReads=0

local opts={closedAtStartup=true,modern=not classic,classic=classic}
function opts.configure(b,e)
	b.modules.DB.GetPreferredGameAccount=function() end
	b.IsForever=flavor=="forever"
	e.WOW_PROJECT_ID=b.IsForever and 18 or classic and 2 or 1
	e.RegionalUniqueNamesEnabled=function() return b.IsForever end
	e.BNConnected=function() return true end
	e.BNGetNumFriends=function() return n,online,fav end
	e.C_BattleNet.GetFriendAccountInfo=function(i)
		reads=reads+1
		if i~=missing then
			return accounts[i]
		end
	end
	e.C_BattleNet.GetFriendNumGameAccounts=function(i) return #games[i] end
	e.C_BattleNet.GetFriendGameAccountInfo=function(i,j) extra=extra+1;return games[i][j] end
	e.C_FriendList.GetNumFriends=function() return wow end
	e.C_FriendList.GetFriendInfoByIndex=function(i) charReads=charReads+1;return chars[i] end
	e.BetterFriendlistDB.enableBetaFeatures=true
	e.BetterFriendlistDB.groupStates={}
	e.GetGuildInfo=function() return nil end
	e.unpack=table.unpack
	for k,fn in pairs(e.C_Timer) do e.C_Timer[k]=function(...) timers=timers+1;return fn(...) end end
end
local c,l,b,advance
local function counters()
	return {reads,extra,charReads,timers,sorts,filters,renders,refresh,c and c.paints() or 0}
end
local function measure(label,fn)
	local before=counters()
	local start=os.clock()
	fn()
	local ms=(os.clock()-start)*1000
	local after=counters()
	for i,v in ipairs(before) do after[i]=after[i]-v end
	io.write(label,"\t",("%.4f"):format(ms),"\t",table.concat(after,"\t"),"\t",#c.timers,"\n")
end
local base=gc()
local function heap(label)
	local before=collectgarbage("count")
	io.write("heap\t",label,"\t",before-base,"\t",gc()-base,"\n")
end
measure("setup",function()
	c=setup(accounts,opts)
	l,b,advance=c.list,c.BFL,scheduler(c)
	if not classic then
		l.nameMeasure=setmetatable({GetStringHeight=function() return 14 end, GetHeight=function() return 14 end},{__index=function() return function() end end})
		local box=l.scrollBox
		l.scrollView=box
		function box:GetDerivedScrollOffset() return 0 end
		function box:Flush() self:SetDataProvider(nil) end
		function box:ForEachFrame() end
		function box:ScrollToOffset() end
		local create=c.env.CreateDataProvider
		c.env.CreateDataProvider=function()
			local p=create()
			function p:GetSize() return #self.rows end
			return p
		end
	end
	l:UpdateFriendsList()
	advance(0)
end)
assert(reads==0 and c.paints()==0)
heap("startup")
local function wrap(key,inc)
	local fn=assert(l[key],key)
	l[key]=function(...) inc();return fn(...) end
end
wrap("ApplySort",function() sorts=sorts+1 end)
wrap("PassesFilters",function() filters=filters+1 end)
wrap("RenderDisplay",function() renders=renders+1 end)
wrap("UpdateFriendsList",function() refresh=refresh+1 end)
local function open()
	c.setShown(true);c.hooks.OnShow();advance(0)
end
local function close()
	c.setShown(false);c.hooks.OnHide()
end
local function check()
	assert(not l.chunkedFriendsListUpdate and #l.friendsList==n+wow,"size "..#l.friendsList.." vs "..(n+wow))
	local seen={}
	for _,f in ipairs(l.friendsList) do assert(f.uid and not seen[f.uid],"duplicate "..tostring(f.uid));seen[f.uid]=true end
	for i=1,n do assert(l.bnetFriendsByIndex[i].bnetAccountID==100+i) end
end
measure("first",function() b:LoadDeferredViews();open() end)
check()
assert(reads==n and charReads==wow)
heap("open")
measure("unchanged",function() l:UpdateFriendsList();advance(0) end)
check()
close();advance(1)
local lastReads=reads
measure("warm",open)
assert(reads==lastReads,"unexpected warm reads "..(reads-lastReads))
check()
heap("warm")
close();advance(16)
heap("idle")
measure("expired",open)
check()
io.write("batch\t",l:GetChunkedFriendsListUpdateMaxBatchSize(n),"\n")
if n==0 then return end
local function loadModule(path)
	assert(loadfile(path,"t",c.env))("BetterFriendlist",b)
end
loadModule("BetterFriendlist_Settings/Modules/FilterSortEditor.lua")
loadModule("Modules/Groups.lua")
local reg,db,groups=b:GetModule("FilterSortRegistry"),b:GetModule("DB"),b:GetModule("Groups")
db:Set("enableBetaFeatures",true)
db:Set("groupOrder",{})
groups.groups={}
local ids={"g1","g2","g3"}
for i,id in ipairs(ids) do groups.groups[id]={id=id,name=id,order=i} end
local membership, nick, tags={},{},{}
for i,f in ipairs(l.friendsList) do
	membership[f.uid]=i%2==0 and ids or {"g1"}
	if i%4==0 then nick[f.uid]="Raider"..i end
	if i%3==0 then tags[f.uid]={"raid"} end
end
function db:GetFriendGroups(uid) return membership[uid] end
function db:GetNickname(uid) nickReads=nickReads+1;return nick[uid] or "" end
b.modules.FriendTags={ReleaseIdlePresentationCaches=function() end,GetSetting=function(_,k,d) return d end,GetDynamicGroups=function() return {},{} end,CanDisplayTags=function(_,s) return s=="search" end,
	GetSearchText=function(_,f) return tags[f.uid] and "raidtag" or "" end,
	GetTagIdsForFriend=function(_,f) return tags[f.uid] or {} end}
local function cond(field,value) return {type="condition",field=field,op="is",value=value} end
local ast={type="group",op="AND",children={cond("online",true),
	{type="group",op="OR",children={cond("afk",false),cond("dnd",false)}}}}
local saved=reg:EnsureDB()
local id="custom_filter_7"
saved.customQuickFilters[id]={id=id,name="Stress",ast=ast,smartGroup=true,icon=reg:GetQuickFilterIcon("online")}
table.insert(saved.quickFilterOrder,id)
reg:InvalidateCaches()
local function render() l:RenderDisplay(true);advance(0) end
local function rows()
	local count,smart=0,0
	for _,r in ipairs(c.rows()) do
		if r.friend then
			if r.groupId=="smart:"..id then smart=smart+1 else count=count+1 end
		end
	end
	return count,smart
end
local expected=0
for _,f in ipairs(l.friendsList) do if f.connected and (not f.afk or not f.dnd) then expected=expected+1 end end
measure("groups",render)
local members,smart=rows()
assert(members==n+wow+2*((n+wow)//2) and smart==expected,("groups %d smart %d expected %d"):format(members,smart,expected))
local original=membership[l.friendsList[1].uid]
measure("reassign",function()
	membership[l.friendsList[1].uid]={"g2"}
	b.SettingsVersion=(b.SettingsVersion or 1)+1
	render()
end)
local assigned=false
for _,r in ipairs(c.rows()) do
	if r.friend==l.friendsList[1] and r.groupId=="g2" then assigned=true end
end
assert(assigned)
membership[l.friendsList[1].uid]=original
b.SettingsVersion=b.SettingsVersion+1
render()
measure("draft",function()
	local hits,total=reg:CountQuickFilterDraft(ast)
	assert(hits==expected and total==n+wow,"draft "..tostring(hits).." vs "..expected)
end)
for _,entry in ipairs(reg:GetSorters(true)) do
	l.sortMode=entry.id
	db:Set("primarySort",entry.id)
	measure("switch_"..entry.id,function() l:UpdateFriendsList();advance(0) end)
	assert(l.sortMode==entry.id)
	nickReads=0
	measure("sort_"..entry.id,function() l:ApplySort() end)
	if entry.id=="nickname" then assert(nickReads<=n+wow,"uncached nicknames") end
	check()
	local plan=reg:CreateSortPlan(entry.id,l.secondarySort,false,"none")
	for i=2,#l.friendsList do
		local a,z=l.friendsList[i-1],l.friendsList[i]
		if entry.id=="nickname" or entry.id=="ruleset" then
			assert(not reg:CompareFriendsWithSortPlan(z,a,plan),"order "..entry.id)
		else
			local key=({name="_sort_name",zone="_sort_zoneName",guild="_sort_guildName",class="_sort_className",realm="_sort_realmName"})[entry.id]
			assert(a._sort_primaryNumeric<=z._sort_primaryNumeric,entry.id)
			if key and a._sort_primaryNumeric==z._sort_primaryNumeric then assert(a[key]<=z[key],key) end
		end
	end
end
l.sortMode="status"
db:Set("primarySort","status")
l:UpdateFriendsList();advance(0)
for _,entry in ipairs(reg:GetQuickFilters(true)) do
	local hits
	measure("filter_"..entry.id,function() hits=reg:CountQuickFilterMatches(entry.id) end)
	if entry.id==id then assert(hits==expected) end
	if entry.id=="all" then assert(hits==n+wow) end
	if entry.id=="online" then assert(hits==expected) end
	if entry.id=="offline" then assert(hits==n+wow-expected) end
end
measure("smart_only",function()
	l.filterMode=id
	render()
end)
local _,hits=rows()
assert(hits==expected,"smart count "..hits.." expected "..expected)
l.filterMode="all"
local function search(s) l:SetSearchText(s,true);render() end
measure("typing",function()
	for _,s in ipairs({"f","fr","fri","frie","frien","friend","raidtag","raider","世界","absent_xx"}) do search(s) end
end)
assert(rows()==0)
search("raidtag");assert(rows()>0,"tag")
search("raider");assert(rows()>0,"nickname")
search("")
function db:SetGroupState(key,value) c.env.BetterFriendlistDB.groupStates[key]=value end
local function collapse(value)
	for _,g in pairs(groups.groups) do assert(groups:SetCollapsed(g.id,value,true)) end
	c.env.BetterFriendlistDB.groupStates["smart:"..id]=value
	b.SettingsVersion=(b.SettingsVersion or 1)+1
	reg:InvalidateCaches()
	render()
end
measure("collapse",function() collapse(true) end)
assert(rows()==0)
measure("expand",function() collapse(false) end)
assert(rows()==members)
measure("single",function()
	accounts[1].note="Single"
	c.events.BN_FRIEND_INFO_CHANGED(1);advance(1)
end)
assert(l.bnetFriendsByIndex[1].rawNote=="Single")
local transitions={}
for i=1,math.min(100,n) do
	local g={}
	for k,v in pairs(accounts[i].gameAccountInfo) do g[k]=v end
	transitions[i]=g
end
measure("status",function()
	for i,g in ipairs(transitions) do
		accounts[i].gameAccountInfo=g
		online=online+(g.isOnline and -1 or 1)
		g.isOnline=not g.isOnline
		games[i]=g.isOnline and {g} or {}
		c.events.BN_FRIEND_INFO_CHANGED(i)
	end
	advance(2)
end)
check()
for i=1,math.min(100,n) do assert(l.bnetFriendsByIndex[i].connected==accounts[i].gameAccountInfo.isOnline,"status "..i) end
local function burst()
	for i=1,math.min(100,n) do
		-- AFK and note burst
		accounts[i].isAFK=not accounts[i].isAFK
		accounts[i].note="Wave"..i
		c.events.BN_FRIEND_INFO_CHANGED(i)
	end
	advance(2)
end
measure("burst",burst)
check()
assert(l.bnetFriendsByIndex[1].rawNote=="Wave1","event lost")
close();advance(16)
measure("closed",function()
	accounts[1].note="Final"
	c.events.BN_FRIEND_INFO_CHANGED(1);advance(2)
end)
measure("changed",open)
check()
assert(l.bnetFriendsByIndex[1].rawNote=="Final")
missing=1
measure("partial",function() l:UpdateFriendsList();advance(0) end)
assert(l.bnetRosterIncomplete or #l.friendsList==n+wow)
missing=nil
measure("retry",function() advance(1) end)
assert(l.bnetIncompleteRetryAttempts==0,"no retry")
check()
missing=1
l:UpdateFriendsList();advance(0)
missing=nil
measure("recovery",function() l:UpdateFriendsList();advance(1) end)
check()
assert(not l.bnetRosterIncomplete)
local prior=reads
measure("quiet_event",function() c.events.BN_FRIEND_INFO_CHANGED(2);advance(1) end)
assert(reads-prior<=2,"unchanged reads "..(reads-prior))
close();advance(.1)
prior=reads
measure("quiet_reopen",open)
assert(reads==prior)
check()
for i=1,cycles do
	measure("cycle"..(i%5),function()
		local k=i%5
		if k==1 then search("friend")
		elseif k==2 then search("")
		elseif k==3 then collapse(true);collapse(false)
		elseif k==4 then close();advance(.1);open()
		else accounts[1].note="Cycle"..i;c.events.BN_FRIEND_INFO_CHANGED(1);advance(1) end
	end)
	check()
	if i%5==0 then assert(l.bnetFriendsByIndex[1].rawNote=="Cycle"..i);assert(rows()==members) end
	if i%100==0 then
		close();advance(16);heap("idle"..i);open();check()
	end
end
