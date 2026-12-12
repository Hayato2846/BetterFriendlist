local _, BFL = ...

local addon = "BetterFriendlist_Interactions"

function BFL:LoadInteractions()
	if self.InteractionsReady then return true end
	local loaded = self:LoadOnDemandAddOn(addon)
	return loaded and self.InteractionsReady == true
end

function BFL:AreInteractionsAvailable()
	return self.InteractionsReady or self:IsOnDemandAddOnAvailable(addon)
end

function BFL:GetInteractionModule(name)
	local module = self:GetModule(name)
	if not module and self:LoadInteractions() then
		module = self:GetModule(name)
	end
	return module
end

function BFL.ShowInputDialog(...)
	local dialogs = BFL:GetInteractionModule("Dialogs")
	if dialogs then return dialogs:ShowInput(...) end
end

function BFL.ShowInteractionPopup(...)
	if BFL:LoadInteractions() then return StaticPopup_Show(...) end
end

local function DeferredMenuEntry(name)
	local function invoke(self, ...)
		if self:LoadInteractions() and self[name] ~= invoke then
			return self[name](self, ...)
		end
	end
	return invoke
end

BFL.OpenBetterFriendlistContextMenu = DeferredMenuEntry("OpenBetterFriendlistContextMenu")
BFL.OpenFriendMenuFallback = DeferredMenuEntry("OpenFriendMenuFallback")
if BFL.IsForever then
	BFL.CanInviteGamepadFriend = DeferredMenuEntry("CanInviteGamepadFriend")
	BFL.InviteGamepadFriend = DeferredMenuEntry("InviteGamepadFriend")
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
