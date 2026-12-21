local _, BFL = ...
local view = BFL:GetModule("RAF")
if view and type(view.OnLoad) == "function" then
	BFL.SocialViewsReady.RecruitAFriendFrame = true
end
