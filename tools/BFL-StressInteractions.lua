-- Sandbox-only preview. Never choose a menu item.
do
	local ui,list = BFL:GetModule("FriendsUI"), BFL:GetModule("FriendsList")
	local function settle()
		for _=1,16 do A_Admin.AdvanceTime(.016) end
		assert(#list.friendsList==stressCount)
	end
	for _,section in ipairs({"friend_requests","friends"}) do
		ui:SelectSection(section)
		settle()
		assert(ui:GetSelectedSection()==section, "unavailable section "..section)
	end
	local visits=0
	for _,style in ipairs({"table","legacy","modern"}) do
		assert(ui:SetStyle(style))
		settle()
		assert(ui:GetAppliedStyle()==style)
		local row
		list.scrollBox:ForEachFrame(function(r)
			if not row and r.friendData and r.friendData.type=="bnet" then row=r end
		end)
		assert(row, "row missing "..style)
		for _=1,3 do
			BetterFriendsList_Button_OnEnter(row)
			settle()
			assert(BFL.ShowFriendRowTooltip)
			BetterFriendsList_Button_OnLeave(row)
			visits=visits+1
		end
		if style=="modern" then
			local fallback,called=BFL.OpenFriendMenuFallback,false
			BFL.OpenFriendMenuFallback=function(self,owner,f)
				assert(owner==row and f==row.friendData)
				called=true
				return fallback(self,owner,f)
			end
			BetterFriendsList_Button_OnClick(row,"RightButton")
			settle()
			BFL.OpenFriendMenuFallback=fallback
			assert(called)
		end
	end
	local marker=CreateFrame("Frame","StressTooltips"..visits.."MenuRoute",frame)
	marker:SetSize(1,1);marker:SetPoint("TOPLEFT");marker:Hide()
end