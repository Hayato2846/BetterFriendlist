local _, namespace = ...
local BFL = namespace.BFL

assert(BFL.NativeMenuActions and BFL.QTip and BFL:GetModule("Dialogs")
	and BFL.ShowFriendRowTooltip and BFL.InstallBrokerTooltip and BFL.InstallGuildBrokerTooltip,
	"Missing BetterFriendlist interaction providers")
local recent = BFL:GetModule("RecentAllies")
assert(not BFL.IsMainline or (recent and recent.OnShow and recent.Refresh), "Missing Recent Allies renderer")
BFL.InteractionsReady = true
