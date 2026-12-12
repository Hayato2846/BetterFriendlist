local _, BFL = ...
local view = BFL:GetModule("RAF")
assert(view and type(view.OnLoad) == "function", "Missing RAF view renderer")
BFL.SocialViewsReady.RecruitAFriendFrame = true
