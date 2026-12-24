-- Differential and lifecycle checks for the incremental update in the presence of custom rules.
local file=assert(io.open("tools/stress/regression.lua"))
local source=file:read("a")
file:close()
local fixture,groups,output=assert(load(source.."\nreturn fixture,groups,output","@regression","t",
	setmetatable({arg={"fixture"}},{__index=_G})))()
local id="custom_filter_7"
local function context(n,f)
	local t,c,l,advance,scan=fixture(n,f)
	local g=groups(t,c,l,scan)
	local b=c.BFL
	local db,reg=b:GetModule("DB"),b:GetModule("FilterSortRegistry")
	c.env.BetterFriendlistDB.enableBetaFeatures=true
	c.env.BetterFriendlistDB.groupStates={}
	c.env.GetGuildInfo=function() return nil end
	c.env.unpack=table.unpack
	db:Set("enableBetaFeatures",true)
	db.GetNameFormatString=function() return "%name% (%note%)" end
	local uid=l.bnetFriendsByIndex[2].uid
	function db:GetNickname(key) return key==uid and "Pilot" or "" end
	g.groups.one.collapsed=false
	assert(loadfile("BetterFriendlist_Settings/Modules/FilterSortEditor.lua","t",c.env))("BetterFriendlist",b)
	local saved=reg:EnsureDB()
	local ast={type="group",op="AND",children={{type="condition",field="note",op="contains",value="needle"}}}
	saved.customQuickFilters[id]={id=id,name="Note",ast=ast,smartGroup=true,icon=reg:GetQuickFilterIcon("online")}
	table.insert(saved.quickFilterOrder,id)
	reg:InvalidateCaches()
	b.SettingsVersion=(b.SettingsVersion or 1)+1
	scan()
	t.reads=0
	return t,c,l,advance,scan,reg
end

local function check(n,f)
	local t,c,l,advance,scan,reg=context(n,f)
	local u,d,h,wait,rebuild,reference=context(n,f)
	for i,note in ipairs({"needle","X","needle",""}) do
		if i>=3 then l.filterMode=id;h.filterMode=id end
		t.accounts[2].note=note
		u.accounts[2].note=note
		t.reads=0
		c.events.BN_FRIEND_INFO_CHANGED(2)
		advance(.12)
		assert(t.reads<n,"did not exercise incremental update")
		rebuild()
		assert(output(c,l)==output(d,h),"projection")
		local count=reg:CountQuickFilterMatches(id)
		assert(count==reference:CountQuickFilterMatches(id) and count==i%2,"count "..tostring(count))
		local manual,smart=0,0
		for _,row in ipairs(c.rows()) do
			if row.friend and row.friend.index==2 then
				if row.groupId=="smart:"..id then smart=smart+1 else manual=manual+1 end
			end
		end
		assert(smart==i%2 and manual==(i==4 and 0 or 2),manual.." "..smart)
	end
	local raw=c.BFL.IsSecret
	function c.BFL:IsSecret(x) return x=="unreadable" or raw(self,x) end
	t.accounts[2].note="unreadable"
	assert(not l:TryRefreshFriendNote(2))
	t.accounts[2].note="ordinary"
	c.BFL.StreamerMode={IsActive=function() return true end}
	assert(not l:TryRefreshFriendNote(2))
	c.BFL.StreamerMode={maskRealID=true,IsActive=function() return false end}
	assert(not l:TryRefreshFriendNote(2))
	c.BFL.StreamerMode=nil
	t.reads=0
	c.events.BN_FRIEND_INFO_CHANGED(2)
	c.events.BN_FRIEND_INFO_CHANGED(3)
	advance(1)
	assert(t.reads>=n and l.bnetFriendsByIndex[2].note=="ordinary")
	t.close();advance(16)
	assert(#l.friendsList==0 and #l:GetFriendsForBackground()==n and not l.rosterReserveTimer)
	local reads=t.reads
	advance(60)
	assert(reads==t.reads)
	t.open()
	assert(#l.friendsList==n and t.reads>=reads+n)
	io.write("OK ",f," ",n," differential, privacy, idle\n")
end

for _,flavor in ipairs({"retail","classic","forever"}) do
	for _,count in ipairs({50,600,601}) do check(count,flavor) end
end
