do
	local list = BFL:GetModule("FriendsList")
	local box = assert(list.scrollBox)
	local function settle()
		for _=1,12 do A_Admin.AdvanceTime(.016) end
		assert(#list.friendsList == stressCount, "lost roster "..#list.friendsList)
	end
	settle()
	local friend = list.friendsList[1]
	local old = friend.connected
	for _,value in ipairs({not old,old}) do
		friend.connected,friend._previewBaseConnected,friend.gameAccountInfo.isOnline=value,value,value
		preview.mockFriendsRevision = preview.mockFriendsRevision+1
		list:UpdateFriendsList(true)
		settle()
		assert(friend.connected==value)
	end
	local provider = assert(box:GetDataProvider())
	local n, seen = 0, {}
	for _, row in provider:Enumerate() do
		if row.friend then seen[row.friend.uid] = true; n=n+1 end
	end
	for _,f in ipairs(list.friendsList) do assert(seen[f.uid], "missing "..f.uid.." rows "..n) end
	assert(n >= 2*stressCount, "missing multi-memberships "..n)
	local pool, total, unique = {},0,0
	for _,pct in ipairs({0,.25,.5,.75,1,0,stressScroll}) do
		box:ScrollToElementDataIndex(1+math.floor(pct*(provider:GetSize()-1)))
		settle()
		box:ForEachFrame(function(row)
			total=total+1
			if not pool[row] then unique=unique+1;pool[row]=true end
		end)
	end
	assert(total>0, "no visible frames")
	local mark = CreateFrame("Frame","StressRows"..n.."Visits"..total.."Frames"..unique,frame)
	mark:SetSize(1,1);mark:SetPoint("TOPLEFT");mark:Hide()
end