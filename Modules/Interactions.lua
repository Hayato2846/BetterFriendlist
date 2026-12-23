local _, BFL = ...

local addon = "BetterFriendlist_Interactions"

function BFL:LoadInteractions(notify)
	if self.InteractionsReady then return true end
	local loaded, reason = self:LoadOnDemandAddOn(addon, notify)
	if not loaded then return false, reason end
	return self.InteractionsReady == true
end

function BFL:AreInteractionsAvailable()
	return self.InteractionsReady or self:IsOnDemandAddOnAvailable(addon)
end

function BFL:GetInteractionModule(name)
	local module = self:GetModule(name)
	if not module and self:LoadInteractions(name == "Dialogs") then
		module = self:GetModule(name)
	end
	return module
end

function BFL.ShowInputDialog(...)
	local dialogs = BFL:GetInteractionModule("Dialogs")
	if dialogs then return dialogs:ShowInput(...) end
end

function BFL.ShowInteractionPopup(...)
	if BFL:LoadInteractions(true) then return StaticPopup_Show(...) end
end

local function DeferredMenuEntry(name, notify)
	local function invoke(self, ...)
		if self:LoadInteractions(notify) and self[name] ~= invoke then
			return self[name](self, ...)
		end
	end
	return invoke
end

BFL.OpenBetterFriendlistContextMenu = DeferredMenuEntry("OpenBetterFriendlistContextMenu", true)
BFL.OpenFriendMenuFallback = DeferredMenuEntry("OpenFriendMenuFallback", true)
if BFL.IsForever then
	BFL.CanInviteGamepadFriend = DeferredMenuEntry("CanInviteGamepadFriend")
	BFL.InviteGamepadFriend = DeferredMenuEntry("InviteGamepadFriend", true)
	BFL.GetGamepadFriendActions = DeferredMenuEntry("GetGamepadFriendActions")
end

function BetterFriendsList_Button_OnEnter(button)
	if not BFL.ShowFriendRowTooltip then BFL:LoadInteractions() end
	if BFL.ShowFriendRowTooltip then return BFL.ShowFriendRowTooltip(button) end
end

function BetterFriendsList_Button_OnLeave(button)
	if BFL.HideFriendRowTooltip then return BFL.HideFriendRowTooltip(button) end
end

function BFL:CanUseModernFriendTooltip()
	local ui = self:GetModule("FriendsUI")
	return ui and ui.IsModernActive and ui:IsModernActive() or false
end

function BFL:UsesModernFriendTooltip()
	local db = self:GetModule("DB")
	return self:CanUseModernFriendTooltip() and not (db and db:Get("useLegacyFriendTooltip", false))
end
