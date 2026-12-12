local _, BFL = ...
local view = BFL:GetModule("QuickJoin")
assert(view and type(view.InitializeRetailScrollBox) == "function" and view.ApplyFriendsUIStyle,
	"Missing QuickJoin view renderer")
BFL.SocialViewsReady.QuickJoinFrame = true
