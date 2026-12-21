local _, BFL = ...
local view = BFL:GetModule("QuickJoin")
if view and type(view.InitializeRetailScrollBox) == "function" and view.ApplyFriendsUIStyle then
	BFL.SocialViewsReady.QuickJoinFrame = true
end
