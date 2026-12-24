-- Injected only by the explicit simulator stress option. Use preview records as templates.
local function StressRoster()
	local list, db = BFL:GetModule("FriendsList"), BFL:GetModule("DB")
	local groups = BFL:GetModule("Groups")
	local src = {}
	for _, f in ipairs(list.friendsList) do
		if f.type == "bnet" and f.connected and f.gameAccountInfo then src[#src+1] = f end
	end
	assert(#src > 0, "missing preview seed")
	local friends, membership = {}, {}
	for j = 1, 3 do
		local id = "load"..j
		groups.groups[id] = {id=id, name="Raid "..j, order=j+10, collapsed=false, color={r=.6,g=.8,b=1}}
	end
	for i = 1, stressCount do
		local f = CopyTable(src[i % #src+1])
		local name = (i%2 == 0 and "ÉlodieÜberlang世界" or "Benchmark")..("%04d"):format(i)
		f.name, f.accountName, f.battleTag, f.note = name, name, name.."#1234", string.rep("Ä猫 ",32)
		f.bnetAccountID, f.index, f.uid = 70000+i, i, "bnet_"..(70000+i)
		f.connected, f.isFavorite = i%4 ~= 0, i%25 == 0
		f.gameAccountInfo.isOnline = f.connected
		f.gameAccountInfo.characterName = name
		if f.accountInfo then
			f.accountInfo.accountName, f.accountInfo.battleTag = name, f.battleTag
			f.accountInfo.bnetAccountID, f.accountInfo.gameAccountInfo = f.bnetAccountID, f.gameAccountInfo
		end
		f._previewBaseConnected = f.connected
		friends[i] = f
		membership[f.uid] = i%2 == 0 and {"load1","load2","load3"} or {"load1"}
	end
	db.GetFriendGroups = function(_,uid) return membership[uid] or {} end
	db:Set("highestGroupOnly",false)
	preview.mockData.friends = friends
	preview.mockFriendsRevision = preview.mockFriendsRevision+1
	list:PublishMockRoster(friends)
	BFL.FriendsListVersion = (BFL.FriendsListVersion or 0)+1
	list:RenderDisplay(true)
	frame:SetScale(stressScale)
end
StressRoster()