-- Run from the checkout root with Lua 5.4. No client calls.
local mode=arg[1] or "all"
local setup,roster,scheduler=assert(loadfile("tools/BFL-PerformanceSmoke.lua","t",
	setmetatable({arg={[0]="tools/",[1]=arg[2] or ".",fixture=true}},{__index=_G})))()
local function fixture(count, flavor)
	local accounts,online=roster(flavor,count)
	local state={reads=0,accounts=accounts}
	local classic=flavor=="classic"
	local c=setup(accounts,{closedAtStartup=true,modern=not classic,classic=classic,configure=function(b,e)
		b.IsForever=flavor=="forever"
		e.WOW_PROJECT_ID=b.IsForever and 18 or classic and 2 or 1
		e.RegionalUniqueNamesEnabled=function() return b.IsForever end
		e.BNConnected=function() return true end
		e.BNGetNumFriends=function() return #accounts,online,0 end
		e.C_BattleNet.GetFriendAccountInfo=function(i)
			state.reads=state.reads+1
			if i~=state.missing then return accounts[i] end
		end
	end})
	local l=c.list
	if not classic then
		local box=l.scrollBox
		l.scrollView=box
		function box:GetDerivedScrollOffset() return 0 end
		function box:Flush() self:SetDataProvider(nil) end
		function box:ForEachFrame() end
		function box:ScrollToOffset() end
	end
	local advance=scheduler(c)
	c.BFL:LoadDeferredViews()
	function state.open() c.setShown(true);c.hooks.OnShow();advance(0) end
	function state.close() c.setShown(false);c.hooks.OnHide() end
	local function scan() l:UpdateFriendsList();advance(0) end
	state.open()
	assert(#l.friendsList==count)
	state.reads=0
	return state,c,l,advance,scan
end

local function retry(n,f)
	local t,c,l,advance,scan=fixture(n,f)
	local function gap()
		t.missing=2
		scan()
		assert(#l.friendsList==n and l.scheduledRefreshTimer)
		t.missing=nil
		t.reads=0
	end
	gap()
	advance(.25)
	assert(t.reads==n and not l.bnetRosterIncomplete)
	gap()
	scan()
	advance(1)
	io.write(f," ",n," recovery ",t.reads,"\n")
	assert(t.reads==n,"duplicate retry "..t.reads)
	gap()
	l:ScheduleRefresh("search",.05)
	scan()
	assert(l.scheduledRefreshTimer,"coalesced work lost")
	advance(1)
	assert(t.reads==2*n)
	gap()
	t.missing=2;advance(.25)
	assert(l.scheduledRefreshTimer and #l.friendsList==n)
	t.missing=nil;advance(.25)
	assert(l.bnetIncompleteRetryAttempts==0)
	gap()
	t.close();advance(.3);t.open()
	assert(#l.friendsList==n and t.reads>=n)
	gap()
	scan()
	t.accounts[2].note="after publication"
	c.events.BN_FRIEND_INFO_CHANGED(2)
	advance(1)
	assert(l.bnetFriendsByIndex[2].rawNote=="after publication")
end
-- Compare the visible roster and background consumers after every note edit
-- with an independent fixture that always performs a full scan.
local function output(c,l)
	local out={}
	local function add(...)
		for i=1,select("#",...) do out[#out+1]=tostring((select(i,...))) end
	end
	for _,f in ipairs(l.friendsList) do
		add(f.uid,f.bnetAccountID,f.index,f.note,f.rawNote,f.displayName,f.connected,f.isFavorite,
			f.friendLevel,f.totalGameAccounts,f.characterName,f.realmName,f.inviteRestriction,f._sort_displayName,
			f._sort_name,f._sort_primaryNumeric,f._sort_secondaryNumeric,f.customMessage,f.isAFK,f.isDND)
		assert(l.bnetFriendsByIndex[f.index]==f)
	end
	for _,r in ipairs(c.rows()) do
		add(r.groupId,r.buttonType,r.count,r.onlineCount,r.friend and r.friend.uid,r.friend and r.friend.note)
	end
	for _,f in ipairs(l:GetFriendsForBackground()) do add(f.uid,f.note) end
	return table.concat(out,"|")
end

local function notes(n,f)
	local t,c,l,advance,scan=fixture(n,f)
	local u,d,h,wait,rebuild=fixture(n,f)
	local function both(i,note)
		t.accounts[i].note=note
		u.accounts[i].note=note
		c.events.BN_FRIEND_INFO_CHANGED(i)
	end
	local function compare(label)
		advance(1)
		rebuild()
		assert(output(c,l)==output(d,h),label)
	end
	local function edit(i,note)
		local prior=t.reads
		both(i,note)
		compare(note)
		return t.reads-prior
	end
	local reads=edit(2,"First")
	io.write(f," ",n," note ",reads,"\n")
	if mode~="reference" then assert(reads<n,"rescanned ordinary note") end
	l:SetSearchText("needle",true);h:SetSearchText("needle",true)
	edit(2,"needle")
	edit(2,"removed")
	edit(2,"")
	l:SetSearchText("",true);h:SetSearchText("",true)
	assert(edit(1,"Title")>=n)
	both(2,"Burst");both(3,"Burst2");compare("two changes")
	both(2,"Old index")
	for _,a in ipairs({t.accounts,u.accounts}) do a[2],a[4]=a[4],a[2] end
	compare("reorder")
	both(2,"Mixed")
	for _,a in ipairs({t.accounts,u.accounts}) do a[2].isAFK=true end
	compare("mixed")
	both(2,"Generic")
	for _,a in ipairs({t.accounts,u.accounts}) do a[4].note="also changed" end
	l:OnFriendListUpdate()
	compare("generic")
	both(2,"hidden");t.close();advance(1);t.open();compare("reopen")
	both(2,"pending")
	t.missing=2;advance(.15)
	t.missing=nil;compare("missing")
	both(2,"added")
	for _,a in ipairs({t.accounts,u.accounts}) do a[n+1]=roster(f,n+1)[n+1] end
	compare("addition")
	both(2,"removed again")
	for _,a in ipairs({t.accounts,u.accounts}) do a[n+1]=nil end
	compare("removal")
end

local function intl(c)
	local root=arg[2] or "."
	local core=assert(io.open(root.."/Core.lua"))
	local src=core:read("a"):gsub("\r\n","\n")
	core:close()
	c.execute(assert(src:match("(local ACCENT_MAP = .-function BFL:StripAccents.-\n\tend)\nend")),"accents")
	assert(loadfile(root.."/Utils/IntlCompat.lua","t",c.env))("BetterFriendlist",c.BFL)
end

local function query(n,f)
	local t,c,l,advance,scan=fixture(n,f)
	intl(c)
	t.accounts[2].note="Élodie世界"
	scan()
	local friend=l.bnetFriendsByIndex[2]
	local b=c.BFL
	local strip,count=b.StripAccents,0
	function b:StripAccents(text) count=count+1;return strip(self,text) end
	for _,s in ipairs({"elodie","Élo","世界","absent"}) do
		l:SetSearchText(s,true)
		local match=l:PassesFilters(friend)
		assert(match==(s~="absent"))
		count=0
		assert(l:PassesFilters(friend)==match)
		assert(count==0,"repeated normalization "..count)
	end
	local locale=b.ConfiguredLocale
	b.ConfiguredLocale="frFR"
	l:PassesFilters(friend)
	assert(l._normalizedSearchLocale=="frFR")
	b.ConfiguredLocale=locale
	local raw=b.IsSecret
	function b:IsSecret(value) return value=="blocked" or raw(self,value) end
	assert(not b.IntlCompat.Contains("blocked","block",true))
	assert(not b.IntlCompat.Contains("|Kmask","mask",true))
end

local function sorting(n,f)
	local t,c,l,advance,scan=fixture(n,f)
	local reg=c.BFL:GetModule("FilterSortRegistry")
	local nick={}
	local choices={"","Same","Same","Raider","東京","ää","|Khidden","Abc"}
	for i,friend in ipairs(l.friendsList) do
		nick[friend.uid]=choices[i%#choices+1]
		friend.isFavorite=i%3==0
	end
	function c.BFL.modules.DB:GetNickname(uid) return nick[uid] end
	for _,stream in ipairs({true,false}) do
		c.BFL.StreamerMode={IsActive=function() return stream end}
		for _,third in ipairs({"none","level","realm"}) do
			local fast=reg:CreateSortPlan("nickname","status",false,third)
			local slow=reg:CreateSortPlan("nickname","status",false,third)
			assert(fast.simpleNickname,"no optimized plan")
			slow.simpleNickname=nil
			local function compare(a,b)
				local x=reg:CompareFriendsWithSortPlan(a,b,fast)
				assert(x==reg:CompareFriendsWithSortPlan(a,b,slow))
				return x
			end
			local copy={table.unpack(l.friendsList)}
			table.sort(copy,compare)
			for i=2,#copy do assert(not compare(copy[i],copy[i-1])) end
		end
	end
end

local function groups(t,c,l,scan)
	local root=arg[2] or "."
	local core=assert(io.open(root.."/Core.lua"))
	local src=core:read("a")
	core:close()
	c.execute(assert(src:match("(function BFL:ForceRefreshFriendsList.-)%-%- Register initial events")),"refresh")
	assert(loadfile(root.."/Modules/Groups.lua","t",c.env))("BetterFriendlist",c.BFL)
	local g=c.BFL:GetModule("Groups")
	local db=c.BFL:GetModule("DB")
	db:Set("groupOrder",{})
	db:Set("accordionGroups",true)
	c.BFL.SettingsVersion=(c.BFL.SettingsVersion or 1)+1
	g.groups={one={id="one",name="One",order=1,collapsed=true},two={id="two",name="Two",order=2,collapsed=false}}
	local ids={"one","two"}
	function db:GetFriendGroups() return ids end
	function db:SetGroupState(id,closed) assert(g.groups[id].collapsed==closed) end
	scan()
	t.reads=0
	return g
end

local function accordion(n,f)
	local t,c,l,advance,scan=fixture(n,f)
	local g=groups(t,c,l,scan)
	local u,d,h,wait,rebuild=fixture(n,f)
	groups(u,d,h,rebuild)
	function d.BFL:ForceRefreshFriendsList() rebuild() end
	local function toggle(id)
		t.reads=0
		l:ToggleGroup(id);advance(0)
		h:ToggleGroup(id);wait(0)
		assert(output(c,l)==output(d,h) and #c.rows()>=n,id)
	end
	toggle("one")
	io.write(f," ",n," accordion ",t.reads,"\n")
	assert(g.groups.two.collapsed and not g.groups.one.collapsed)
	assert(t.reads==0,"display-only toggle scanned")
	advance(16);toggle("two");assert(t.reads>=n)
	c.BFL.SettingsVersion=(c.BFL.SettingsVersion or 1)+1
	toggle("one");assert(t.reads>=n)
	l:InvalidateReopenRoster()
	toggle("two");assert(t.reads>=n)
end

local function search(l,advance)
	for i=1,10 do l:SetSearchText(("Friend0001"):sub(1,i)) end
	advance(.06)
end

local function debounce(n,f)
	local t,c,l,advance,scan=fixture(n,f)
	groups(t,c,l,scan)
	local paints=c.paints()
	local renders,render=0,l.RenderDisplay
	function l:RenderDisplay(...) renders=renders+1;return render(self,...) end
	local checks=0
	local passes=l.PassesFilters
	function l:PassesFilters(...)
		checks=checks+1
		return passes(self,...)
	end
	search(l,advance)
	io.write(f," ",n," debounce ",checks," ",c.paints()-paints," ",t.reads,"\n")
	assert(checks==n and renders==1 and t.reads==0)
end

-- Timed blocks use identical prepared contacts, independent of the oracle above.
local function measure(package,n,flavor)
	local t,c,l,advance,scan=fixture(n,flavor)
	local db=c.BFL:GetModule("DB")
	local names={}
	for i,friend in ipairs(l.friendsList) do names[friend.uid]=i%4==0 and "Raider"..i or "" end
	local nick=0
	function db:GetNickname(uid) nick=nick+1;return names[uid] end
	local layout,renders=0,0
	local extent,render=l.UpdateScrollBoxExtent,l.RenderDisplay
	function l:UpdateScrollBoxExtent(...) layout=layout+1;return extent(self,...) end
	function l:RenderDisplay(...) renders=renders+1;return render(self,...) end
	local function bench(label,run,prepare)
		for i=1,7 do
			if prepare then prepare(i) end
			collectgarbage("collect")
			nick,t.reads,layout,renders=0,0,0,0
			local paints,mem=c.paints(),collectgarbage("count")
			local start=os.clock()
			run(i)
			local ms=(os.clock()-start)*1000
			local delta=collectgarbage("count")-mem
			assert(#l.friendsList==n)
			if i>2 then
				io.write(table.concat({label,flavor,n,i-2,ms,t.reads,layout,renders,c.paints()-paints,nick,delta},"\t"),"\n")
			end
		end
	end
	if package=="B1" then
		bench("recovery",function() scan();advance(1) end,function()
			t.missing=2;scan();t.missing=nil
			assert(l.scheduledRefreshTimer)
		end)
	elseif package=="B2" then
		for _,index in ipairs({2,1}) do
			scan()
			bench(index==2 and "note" or "title",function()
				c.events.BN_FRIEND_INFO_CHANGED(index);advance(.12)
				assert(l.bnetFriendsByIndex[index].rawNote==t.accounts[index].note)
			end,function(i) t.accounts[index].note="change"..i end)
		end
	elseif package=="C1" then
		groups(t,c,l,scan)
		bench("accordion",function(i) l:ToggleGroup(i%2==1 and "one" or "two");advance(0) end)
	elseif package=="C2" then
		intl(c)
		groups(t,c,l,scan)
		bench("debounce",function() search(l,advance) end)
		bench("ten",function()
			for _,s in ipairs({"f","fr","fri","frie","frien","friend","raidtag","raider","世界","absent_xx"}) do
				l:SetSearchText(s,true);l:RenderDisplay();advance(0)
			end
		end)
	elseif package=="C3" then
		local reg=c.BFL:GetModule("FilterSortRegistry")
		local function find(fn,needle)
			for i=1,100 do
				local k,v=debug.getupvalue(fn,i)
				if not k then break end
				if k==needle then return v end
			end
			error(needle)
		end
		local chain=find(reg.CompareFriendsWithSortPlan,"CompareChain")
		local value=find(find(chain,"CompareSortStep"),"GetSortValue")
		local key=find(value,"GetLocationOrNicknameSortKey")
		bench("keys",function()
			for j=1,10 do
				local plan={}
				for _,friend in ipairs(l.friendsList) do key(friend,"nickname",plan) end
			end
		end)
		bench("switch",function()
			db:Set("primarySort","nickname");l.sortMode="nickname";scan()
		end,function() db:Set("primarySort","name");l.sortMode="name";scan() end)
		bench("sort",function() l:ApplySort() end)
	elseif package=="all" then
		bench("full",scan)
		bench("warm",function() t.close();advance(.1);t.open() end)
		bench("quiet",function() c.events.BN_FRIEND_INFO_CHANGED(2);advance(.1) end)
		bench("closed",function() t.close();advance(16);t.open() end)
	end
end

if mode=="measure" then
	measure(arg[3],tonumber(arg[4]),arg[5])
	return
end

for _,flavor in ipairs({"retail","classic","forever"}) do
	for _,count in ipairs({50,600}) do
		if mode=="all" or mode=="query" then query(count,flavor) end
		if mode=="all" or mode=="sort" then sorting(count,flavor) end
		if mode=="all" or mode=="search" then debounce(count,flavor) end
		if mode=="all" or mode=="groups" then accordion(count,flavor) end
		if mode=="all" or mode=="retry" then retry(count,flavor) end
		if mode=="all" or mode=="notes" or mode=="reference" then notes(count,flavor) end
	end
end
