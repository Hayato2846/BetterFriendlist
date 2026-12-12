local _, BFL = ...
local view = BFL:GetModule("RaidFrame")
assert(view and type(view.UpdateMemberButton) == "function" and view.layoutRenderer and view.InitializeMemberButtons,
	"Missing RaidFrame view renderer")
BFL.SocialViewsReady.RaidFrame = true
