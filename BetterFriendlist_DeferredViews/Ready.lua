local _, namespace = ...
local BFL = namespace.BFL
local friends = BFL:GetModule("FriendsList")
assert(friends.windowRenderer and friends.InitializeFriendsWindowLayout, "Missing FriendsList renderer")
assert(friends.RenderDisplayRows and friends.CreateElementFactory and friends.BuildSettingsSampleContext,
	"Missing FriendsList presentation")
local DarkTheme = BFL:GetModule("DarkTheme")
local installWindowSkin = BFL.InstallDarkThemeWindow
if installWindowSkin then
	installWindowSkin(DarkTheme)
	BFL.InstallDarkThemeWindow = nil
end
if DarkTheme then
	assert(DarkTheme.SkinMainContentForTabs, "Missing main window skin methods")
end
if BFL.IsMainline then
	local ui = BFL:GetModule("FriendsUI")
	assert(ui.windowRenderer and ui.CreateModernRoot and ui.ApplyModernRootGeometry and ui.InitializeFriendsWindow,
		"Missing FriendsUI renderer")
end
BFL.DeferredViewsReady = true
