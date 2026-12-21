local _, BFL = ...
local view = BFL:GetModule("RaidFrame")
if view and type(view.UpdateMemberButton) == "function" and view.layoutRenderer and view.InitializeMemberButtons then
	BFL.SocialViewsReady.RaidFrame = true
end
