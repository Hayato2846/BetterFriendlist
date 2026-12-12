-- Core.lua
-- Main initialization file for BetterFriendlist addon
-- Version 2.8.2 - August 2026
-- Complete replacement for WoW Friends frame with modular architecture

-- Create addon namespace
local ADDON_NAME, BFL = ...

-- Version will be loaded dynamically from TOC file in ADDON_LOADED
BFL.VERSION = "Unknown"

-- Make BFL globally accessible for tooltip and other legacy files
_G.BFL = BFL

--------------------------------------------------------------------------
-- Client-family detection
--------------------------------------------------------------------------
local tocVersion = select(4, GetBuildInfo()) -- Interface number (for example 120105 or 16001)
BFL.TOCVersion = tocVersion

function BFL.ResolveClientFlavor(interfaceVersion, projectID, mainlineProjectID, classicProjectID, camelotProjectID)
	local interfaceNumber = tonumber(interfaceVersion) or 0
	local isExplicitClassic = classicProjectID ~= nil and projectID == classicProjectID
	-- Forever now publishes WOW_PROJECT_CAMELOT rather than WOW_PROJECT_MAINLINE.
	-- It still uses the Mainline UI/API family; retain the 1.60 fallback for older builds.
	local isForever = not isExplicitClassic
		and ((camelotProjectID ~= nil and projectID == camelotProjectID)
			or (interfaceNumber >= 16000 and interfaceNumber < 17000))
	local hasProjectIdentity = projectID ~= nil and mainlineProjectID ~= nil
	local isMainline = isForever or (hasProjectIdentity and projectID == mainlineProjectID)
	if not hasProjectIdentity then
		-- Compatibility fallback for test harnesses and unusually early loading only.
		isMainline = isForever or interfaceNumber >= 100000
	end

	local isClassic = not isMainline and (isExplicitClassic or interfaceNumber < 100000)
	return {
		isMainline = isMainline,
		isClassic = isClassic,
		isForever = isForever,
		isClassicEra = isClassic and interfaceNumber < 20000,
		isTBCClassic = isClassic and interfaceNumber >= 20000 and interfaceNumber < 30000,
		isWrathClassic = isClassic and interfaceNumber >= 30000 and interfaceNumber < 40000,
		isCataClassic = isClassic and interfaceNumber >= 40000 and interfaceNumber < 50000,
		isMoPClassic = isClassic and interfaceNumber >= 50000 and interfaceNumber < 60000,
		isTWW = isMainline and interfaceNumber >= 110200 and interfaceNumber < 120000,
		isMidnight = isMainline and interfaceNumber >= 120000,
	}
end

local clientFlavor = BFL.ResolveClientFlavor(
	tocVersion,
	WOW_PROJECT_ID,
	WOW_PROJECT_MAINLINE,
	WOW_PROJECT_CLASSIC,
	WOW_PROJECT_CAMELOT
)
BFL.IsMainline = clientFlavor.isMainline
BFL.IsClassic = clientFlavor.isClassic
BFL.IsForever = clientFlavor.isForever
BFL.IsClassicEra = clientFlavor.isClassicEra
BFL.IsTBCClassic = clientFlavor.isTBCClassic
BFL.IsWrathClassic = clientFlavor.isWrathClassic
BFL.IsCataClassic = clientFlavor.isCataClassic
BFL.IsMoPClassic = clientFlavor.isMoPClassic
BFL.IsTWW = clientFlavor.isTWW
BFL.IsMidnight = clientFlavor.isMidnight
-- Kept as a compatibility alias for modules and third-party integrations.
BFL.IsRetail = BFL.IsMainline

-- Keep compatibility fallbacks in BFL's namespace. Never create or replace
-- Blizzard-owned FRIENDS_* globals: native Social UI addons can load later and
-- must continue to observe only Blizzard's values.
BFL.FRIENDS_WOW_BACKGROUND_COLOR = _G.FRIENDS_WOW_BACKGROUND_COLOR
	or CreateColor(0.101961, 0.149020, 0.196078, 1)
BFL.FRIENDS_OFFLINE_BACKGROUND_COLOR = _G.FRIENDS_OFFLINE_BACKGROUND_COLOR
	or CreateColor(0.35, 0.35, 0.35, 1)

local function IsSecretValue(value)
	if type(issecretvalue) ~= "function" then
		return false
	end
	local ok, result = pcall(issecretvalue, value)
	return ok and result == true
end

function BFL.ResolveGameRuleState(ruleValue, evaluator, secretEvaluator, fallback)
	if ruleValue == nil or type(evaluator) ~= "function" then
		return fallback == true
	end
	local ok, active = pcall(evaluator, ruleValue)
	if not ok then
		return fallback == true
	end
	local isSecret = secretEvaluator or IsSecretValue
	if type(isSecret) == "function" then
		local secretOK, secret = pcall(isSecret, active)
		if not secretOK or secret == true then
			return fallback == true
		end
	end
	return active == true
end

function BFL:IsGameRuleActive(ruleOrName, fallback)
	local ruleValue = ruleOrName
	if type(ruleOrName) == "string" then
		ruleValue = Enum and Enum.GameRule and Enum.GameRule[ruleOrName]
	end
	local evaluator = C_GameRules and C_GameRules.IsGameRuleActive
	return self.ResolveGameRuleState(ruleValue, evaluator, IsSecretValue, fallback)
end

function BFL:GetGameTypeStandardState()
	local evaluator = C_GameRules and C_GameRules.IsStandard
	if type(evaluator) ~= "function" then
		return nil
	end
	local ok, isStandard = pcall(evaluator)
	if not ok or IsSecretValue(isStandard) then
		return nil
	end
	return isStandard == true
end

function BFL.ResolveNativeWhoInterception(allowBlizzardFriendsFrame, isWhoAllowed)
	return allowBlizzardFriendsFrame ~= true and isWhoAllowed == true
end

function BFL:ShouldInterceptNativeWhoPanel()
	return self.ResolveNativeWhoInterception(self.AllowBlizzardFriendsFrame, self:IsFriendsTabAllowed(2))
end

function BFL:IsFriendsTabAllowed(tabIndex)
	if self:IsGameRuleActive("IngameFriendsListDisabled") then
		return false
	end
	if tabIndex == 2 then
		return not self:IsGameRuleActive("IngameWhoListDisabled")
	elseif tabIndex == 3 then
		return not self:IsGameRuleActive("DisableRaidGroups")
	elseif tabIndex == 4 then
		return not self:IsGameRuleActive("DisableQuickJoin")
			and (not self.GetQuickJoinGroupFinderAccess or self.GetQuickJoinGroupFinderAccess())
	end
	return true
end

local function HasGlobalFunction(name)
	return type(_G[name]) == "function"
end

local function HasNamespaceFunction(namespaceName, functionName)
	local namespace = _G[namespaceName]
	return type(namespace) == "table" and type(namespace[functionName]) == "function"
end

local function DetectUICapabilities()
	return {
		ModernScrollBox = HasGlobalFunction("CreateScrollBoxListLinearView")
			and HasGlobalFunction("CreateDataProvider")
			and HasNamespaceFunction("ScrollUtil", "InitScrollBoxListWithScrollBar"),
		ModernMenu = HasNamespaceFunction("MenuUtil", "CreateContextMenu")
			or HasNamespaceFunction("Menu", "ModifyMenu"),
		RecentAllies = HasNamespaceFunction("C_RecentAllies", "IsSystemEnabled"),
		EditMode = BFL.IsMainline
			and (HasNamespaceFunction("C_EditMode", "GetLayouts") or type(EditModeManagerFrame) == "table"),
		ModernDropdown = type(DropdownButtonMixin) == "table"
			and type(DropdownButtonMixin.SetupMenu) == "function",
		ModernColorPicker = type(ColorPickerFrame) == "table"
			and type(ColorPickerFrame.SetupColorPickerAndShow) == "function",
	}
end

BFL.Capabilities = DetectUICapabilities()

-- Public feature flags prefer real client capabilities where the API is self-contained.
-- ScrollBox remains a validated-default flag because some BFL frames still need
-- frame-level parent/anchor checks before Classic can safely use the modern path.
BFL.HasModernScrollBox = BFL.IsMainline and BFL.Capabilities.ModernScrollBox -- Mainline ScrollBox API
BFL.HasModernMenu = BFL.Capabilities.ModernMenu -- MenuUtil, Menu.ModifyMenu
BFL.HasRecentAllies = BFL.IsMainline and BFL.HasModernScrollBox and BFL.Capabilities.RecentAllies
BFL.HasEditMode = BFL.IsMainline and BFL.Capabilities.EditMode
BFL.HasModernDropdown = BFL.Capabilities.ModernDropdown -- WowStyle1DropdownTemplate
BFL.HasModernColorPicker = true -- ColorPickerFrame:SetupColorPickerAndShow on supported Retail and Classic clients

function BFL:GetCompatibilityDiagnostics()
	local gameRules = {}
	for _, ruleName in ipairs({
		"IngameFriendsListDisabled",
		"IngameWhoListDisabled",
		"DisableQuickJoin",
		"DisableRaidGroups",
		"GuildsDisabled",
	}) do
		gameRules[ruleName] = self:IsGameRuleActive(ruleName)
	end

	local guildRosterData = self.GetModule and self:GetModule("GuildRosterData")
	local preferredPlaySettingsAvailable = guildRosterData
		and guildRosterData.HasPreferredPlaySettingsAPI
		and guildRosterData:HasPreferredPlaySettingsAPI()
		or false
	local whoFrame = self.GetModule and self:GetModule("WhoFrame")
	return {
		interfaceVersion = self.TOCVersion,
		projectID = WOW_PROJECT_ID,
		mainlineProjectID = WOW_PROJECT_MAINLINE,
		isMainline = self.IsMainline == true,
		isClassic = self.IsClassic == true,
		isStandardGameType = self:GetGameTypeStandardState(),
		interceptsNativeWhoPanel = self:ShouldInterceptNativeWhoPanel(),
		gameRules = gameRules,
		capabilities = {
			modernScrollBox = self.HasModernScrollBox == true,
			modernMenu = self.HasModernMenu == true,
			recentAllies = self.HasRecentAllies == true,
			editMode = self.HasEditMode == true,
			guildPreferredPlaySettings = preferredPlaySettingsAvailable == true,
			battleNetBlockAPI = self.CanSetBNetBlocked and self.CanSetBNetBlocked() or false,
			realIDFriendsEnabled = self.AreRealIDFriendsEnabled and self.AreRealIDFriendsEnabled() or false,
			raidListSupported = self.IsRaidListSupported and self.IsRaidListSupported() or false,
			raidListEnabled = self.IsRaidListEnabled and self.IsRaidListEnabled() or false,
			ageVerificationRestrictions = C_SocialRestrictions ~= nil
				and type(C_SocialRestrictions.IsAgeVerificationRestricted) == "function",
			regionalUniqueNames = self.AreRegionalUniqueNamesEnabled
				and self.AreRegionalUniqueNamesEnabled()
				or false,
			structuredWhoFilters = whoFrame
				and whoFrame.HasStructuredWhoFilters
				and whoFrame:HasStructuredWhoFilters()
				or false,
		},
	}
end

BFL.CanUseModernScrollBox = BFL.Capabilities.ModernScrollBox
BFL.CanUseModernMenu = BFL.Capabilities.ModernMenu
BFL.CanUseModernDropdown = BFL.Capabilities.ModernDropdown

local CORE_ATLAS_AVAILABILITY = {}

local function CoreHasAtlas(atlasName)
	if not atlasName or not (C_Texture and type(C_Texture.GetAtlasInfo) == "function") then
		return false
	end
	if CORE_ATLAS_AVAILABILITY[atlasName] ~= nil then
		return CORE_ATLAS_AVAILABILITY[atlasName]
	end
	local ok, info = pcall(C_Texture.GetAtlasInfo, atlasName)
	local available = ok and info ~= nil
	CORE_ATLAS_AVAILABILITY[atlasName] = available
	return available
end

local function CoreTrySetAtlas(texture, atlasName, useAtlasSize)
	if not (texture and texture.SetAtlas and CoreHasAtlas(atlasName)) then
		return false
	end
	local ok = pcall(texture.SetAtlas, texture, atlasName, useAtlasSize)
	return ok == true
end

local function CoreSetClassicTopLeftCornerTexture(texture)
	if not texture then
		return
	end

	if texture.SetTexture then
		texture:SetTexture("Interface\\FrameGeneral\\UI-Frame")
	end
	if texture.SetTexCoord then
		texture:SetTexCoord(0.63281250, 0.88281250, 0.28125000, 0.53125000)
	end
	if texture.SetSize then
		texture:SetSize(33, 33)
	end
end

local function CoreSetPoint(frame, ...)
	if frame and frame.SetPoint then
		frame:SetPoint(...)
	end
end

local function CoreClearPoints(frame)
	if frame and frame.ClearAllPoints then
		frame:ClearAllPoints()
	end
end

local function CoreSetShown(frame, shown)
	if frame and frame.SetShown then
		frame:SetShown(shown)
	elseif frame then
		if shown and frame.Show then
			frame:Show()
		elseif not shown and frame.Hide then
			frame:Hide()
		end
	end
end

local function CoreIsClassicElvUISkinActive()
	if not BFL.IsClassic then
		return false
	end
	if BFL.IsElvUISkinActive then
		return BFL:IsElvUISkinActive() == true
	end
	if BFL.IsThemeActive and BFL:IsThemeActive("elvui") then
		return true
	end

	local DB = BFL.GetModule and BFL:GetModule("DB")
	if DB and DB.Get then
		return DB:Get("theme", "blizzard") == "elvui" or DB:Get("enableElvUISkin", false) == true
	end
	return BetterFriendlistDB
		and (BetterFriendlistDB.theme == "elvui" or BetterFriendlistDB.enableElvUISkin == true)
end

local function CoreHideObjectArtwork(object)
	if not object then
		return
	end
	if object.GetRegions then
		for _, region in ipairs({ object:GetRegions() }) do
			if region and region.SetAlpha then
				region:SetAlpha(0)
			end
			if region and region.Hide then
				region:Hide()
			end
		end
	end
	if object.SetAlpha then
		object:SetAlpha(0)
	end
	CoreSetShown(object, false)
end

local function CoreShowObjectArtwork(object)
	if not object then
		return
	end
	CoreSetShown(object, true)
	if object.SetAlpha then
		object:SetAlpha(1)
	end
	if object.SetVertexColor then
		object:SetVertexColor(1, 1, 1, 1)
	end
end

local function CoreHideClassicElvUIFrameArtifacts(frame)
	if not (BFL.IsClassic and frame) then
		return
	end

	local frameName = frame.GetName and frame:GetName()
	local objects = {
		frame.PortraitFrame,
		frame.TopLeftCorner,
		frame.TopBorder,
		frame.LeftBorder,
		frame.BFL_SimpleModeTopLeftCorner,
		frame.PortraitOverlay,
		frameName and _G[frameName .. "PortraitFrame"],
		frameName and _G[frameName .. "TopLeftCorner"],
		frameName and _G[frameName .. "TopBorder"],
		frameName and _G[frameName .. "LeftBorder"],
		frameName and _G[frameName .. "BFL_SimpleModeTopLeftCorner"],
		_G.BetterFriendsFramePortraitFrame,
		_G.BetterFriendsFrameTopLeftCorner,
		_G.BetterFriendsFrameTopBorder,
		_G.BetterFriendsFrameLeftBorder,
		_G.BetterFriendsFrameBFL_SimpleModeTopLeftCorner,
	}

	for _, object in ipairs(objects) do
		CoreHideObjectArtwork(object)
	end
end

local function CoreUpdateClassicSimpleTopLeftPatch(frame, shown)
	if not (frame and frame.CreateTexture) then
		return
	end

	if shown and CoreIsClassicElvUISkinActive() then
		shown = false
	end

	if not frame.BFL_SimpleModeTopLeftCorner then
		frame.BFL_SimpleModeTopLeftCorner = frame:CreateTexture(nil, "OVERLAY", nil, 2)
	end

	local patch = frame.BFL_SimpleModeTopLeftCorner
	CoreSetClassicTopLeftCornerTexture(patch)
	CoreClearPoints(patch)
	CoreSetPoint(patch, "TOPLEFT", frame, "TOPLEFT", -6, 1)
	if patch.SetAlpha then
		patch:SetAlpha(1)
	end
	if patch.SetVertexColor then
		patch:SetVertexColor(1, 1, 1, 1)
	end
	CoreSetShown(patch, shown)
end

local function CoreApplyClassicButtonFramePortraitLayout(frame, shouldShowPortrait)
	if not (BFL.IsClassic and frame) then
		return false
	end

	local hasButtonFramePieces = frame.TopLeftCorner and frame.TopBorder and frame.LeftBorder and frame.TopRightCorner
	if not hasButtonFramePieces then
		return false
	end
	CoreShowObjectArtwork(frame.TopBorder)
	CoreShowObjectArtwork(frame.LeftBorder)

	local templateFunc = shouldShowPortrait and ButtonFrameTemplate_ShowPortrait or ButtonFrameTemplate_HidePortrait
	if type(templateFunc) == "function" and frame.portrait and frame.PortraitFrame then
		pcall(templateFunc, frame)
	end

	if shouldShowPortrait and frame.PortraitFrame then
		CoreSetShown(frame.PortraitFrame, true)
		CoreSetShown(frame.TopLeftCorner, false)
		CoreUpdateClassicSimpleTopLeftPatch(frame, false)

		CoreClearPoints(frame.TopBorder)
		CoreSetPoint(frame.TopBorder, "TOPLEFT", frame.PortraitFrame, "TOPRIGHT", 0, -10)
		CoreSetPoint(frame.TopBorder, "TOPRIGHT", frame.TopRightCorner, "TOPLEFT", 0, 0)

		CoreClearPoints(frame.LeftBorder)
		CoreSetPoint(frame.LeftBorder, "TOPLEFT", frame.PortraitFrame, "BOTTOMLEFT", 8, 0)
		if frame.BotLeftCorner then
			CoreSetPoint(frame.LeftBorder, "BOTTOMLEFT", frame.BotLeftCorner, "TOPLEFT", 0, 0)
		end
	else
		CoreSetShown(frame.PortraitFrame, false)
		CoreSetShown(frame.TopLeftCorner, true)

		CoreClearPoints(frame.TopLeftCorner)
		CoreSetClassicTopLeftCornerTexture(frame.TopLeftCorner)
		CoreSetPoint(frame.TopLeftCorner, "TOPLEFT", frame, "TOPLEFT", -6, 1)
		if frame.TopLeftCorner.SetAlpha then
			frame.TopLeftCorner:SetAlpha(1)
		end
		if frame.TopLeftCorner.SetVertexColor then
			frame.TopLeftCorner:SetVertexColor(1, 1, 1, 1)
		end
		CoreUpdateClassicSimpleTopLeftPatch(frame, true)

		CoreClearPoints(frame.TopBorder)
		CoreSetPoint(frame.TopBorder, "TOPLEFT", frame.TopLeftCorner, "TOPRIGHT", 0, 0)
		CoreSetPoint(frame.TopBorder, "TOPRIGHT", frame.TopRightCorner, "TOPLEFT", 0, 0)

		CoreClearPoints(frame.LeftBorder)
		CoreSetPoint(frame.LeftBorder, "TOPLEFT", frame.TopLeftCorner, "BOTTOMLEFT", 0, 0)
		if frame.BotLeftCorner then
			CoreSetPoint(frame.LeftBorder, "BOTTOMLEFT", frame.BotLeftCorner, "TOPLEFT", 0, 0)
		end
	end

	if frame.portrait and frame.PortraitButton then
		frame.portrait:SetShown(false)
	end

	return true
end

-- Feature Detection (detect available APIs for optional features)
BFL.UseClassID = false -- 11.2.7+ classID optimization
BFL.HasSecretValues = issecretvalue ~= nil -- 12.0.0+ Secret Values API
BFL.UseNativeCallbacks = false -- 12.0.0+ Frame:RegisterEventCallback

local SOCIAL_BINDING = "TOGGLESOCIAL"
local BFL_SOCIAL_BINDING = "BETTERFRIENDLIST_TOGGLE"
local SOCIAL_BINDING_MIGRATION_VERSION = "2.5.6-social-keybind-v1"
local CLASSIC_GUILD_UI_CVAR = "useClassicGuildUI"

-- Mock Friend Invites System (for testing)
BFL.MockFriendInvites = {
	enabled = false,
	invites = {},
}

-- Detect optional features based on API availability
local function DetectOptionalFeatures()
	-- 11.2.7+ classID support for performance optimization
	if GetClassInfoByID then
		BFL.UseClassID = true
	end

	-- 12.0.0+ Secret Values API
	if issecretvalue then
		BFL.HasSecretValues = true
	end

	-- Print version info (only if debug enabled)
	local versionName = BFL.IsMidnight and "Midnight (12.x)" or (BFL.IsMainline and "Mainline" or "Classic")
	-- BFL:DebugPrint(string.format("|cff00ff00BetterFriendlist:|r TOC %d (%s)", tocVersion, versionName))

	if BFL.UseClassID then
		-- BFL:DebugPrint("|cff00ff00BetterFriendlist:|r Using classID optimization (11.2.7+)")
	end
	if BFL.HasSecretValues then
		-- BFL:DebugPrint("|cff00ff00BetterFriendlist:|r Secret Values API detected (12.0.0+)")
	end
end

local function ShouldForceSeparateClassicGuildWindow()
	return BFL.IsClassicEra or BFL.IsTBCClassic or BFL.IsWrathClassic or BFL.IsCataClassic
end

local function EnsureSeparateClassicGuildWindow()
	if not ShouldForceSeparateClassicGuildWindow() then
		return
	end

	local getCVarBool = (C_CVar and C_CVar.GetCVarBool) or GetCVarBool
	local setCVar = (C_CVar and C_CVar.SetCVar) or SetCVar
	if not (getCVarBool and setCVar) then
		return
	end

	local ok, useClassicGuildUI = pcall(getCVarBool, CLASSIC_GUILD_UI_CVAR)
	if not ok or useClassicGuildUI ~= true then
		return
	end

	local setOk = pcall(setCVar, CLASSIC_GUILD_UI_CVAR, "0")
	if not setOk then
		return
	end

	if FriendsFrame_UpdateGuildTabVisibility then
		pcall(FriendsFrame_UpdateGuildTabVisibility)
	end
	if UpdateMicroButtons then
		pcall(UpdateMicroButtons)
	end
end

-- Module registry
BFL.Modules = {}

-- Event callback registry
BFL.EventCallbacks = {}

--------------------------------------------------------------------------
-- Debug Print System
--------------------------------------------------------------------------
-- All debug prints are gated behind /bfl debug
-- Default: OFF (no debug spam), persists in SavedVariables
--------------------------------------------------------------------------

-- Store debug flag in BFL namespace for instant access
BFL.debugPrintEnabled = false

-- Debug print function (replaces all print() calls except version print)
function BFL:DebugPrint(...)
	-- Use cached flag for instant access (no DB lookup)
	if self.debugPrintEnabled then
		print(...)
	end
end

local function ClampColorComponent(value, fallback)
	value = tonumber(value)
	if value == nil then
		return fallback
	end
	if value < 0 then
		return 0
	end
	if value > 1 then
		return 1
	end
	return value
end

local function ColorComponentToHex(value)
	value = ClampColorComponent(value, 1)
	return math.floor((value * 255) + 0.5)
end

function BFL:GetThemeAccentColor(fallbackR, fallbackG, fallbackB, fallbackA)
	fallbackR = fallbackR ~= nil and fallbackR or 1
	fallbackG = fallbackG ~= nil and fallbackG or 0.82
	fallbackB = fallbackB ~= nil and fallbackB or 0
	fallbackA = fallbackA ~= nil and fallbackA or 1

	if self.UsesDarkSkinTheme and self:UsesDarkSkinTheme() then
		local SkinEngine = self.GetModule and self:GetModule("SkinEngine")
		local color = SkinEngine and SkinEngine.colors and (SkinEngine.colors.gold or SkinEngine.colors.accent)
		if color then
			return ClampColorComponent(color[1], fallbackR),
				ClampColorComponent(color[2], fallbackG),
				ClampColorComponent(color[3], fallbackB),
				ClampColorComponent(fallbackA, color[4] or 1)
		end
	end

	if self.IsThemeActive and self:IsThemeActive("ellesmereui") then
		local EllesmereUISkin = self.GetModule and self:GetModule("EllesmereUISkin")
		if EllesmereUISkin and EllesmereUISkin.GetAccentColor then
			return EllesmereUISkin:GetAccentColor(fallbackR, fallbackG, fallbackB, fallbackA)
		end
	end

	return fallbackR, fallbackG, fallbackB, fallbackA
end

function BFL:GetThemeAccentHex(fallbackHex)
	local theme = self.GetEffectiveTheme and self:GetEffectiveTheme() or "blizzard"
	if theme == "dark" or theme == "custom" or theme == "ellesmereui" or theme == "msuf" then
		local r, g, b = self:GetThemeAccentColor()
		return string.format("%02x%02x%02x", ColorComponentToHex(r), ColorComponentToHex(g), ColorComponentToHex(b))
	end

	return fallbackHex or "ffcc00"
end

function BFL:GetThemeAccentColorCode(fallbackHex)
	return "|cff" .. self:GetThemeAccentHex(fallbackHex)
end

function BFL:GetWelcomeMessage(versionSuffix)
	local text = string.format(self.L.CORE_LOADED, self.VERSION, versionSuffix or "")
	return (text:gsub("|cff00ff00", self:GetThemeAccentColorCode("00ff00")))
end

-- Toggle debug print mode (slash command)
function BFL:ToggleDebugPrint()
	if not BetterFriendlistDB then
		print("|cffff0000BetterFriendlist:|r Database not initialized yet. Try again after login.")
		return
	end

	-- Toggle in DB
	BetterFriendlistDB.debugPrintEnabled = not BetterFriendlistDB.debugPrintEnabled

	-- Update cached flag immediately
	self.debugPrintEnabled = BetterFriendlistDB.debugPrintEnabled

	if self.debugPrintEnabled then
		print("|cff00ff00BetterFriendlist:|r " .. BFL.L.DEBUG_ENABLED)
	else
		print("|cff00ff00BetterFriendlist:|r " .. BFL.L.DEBUG_DISABLED)
	end
end

-- Check if current execution path is restricted (Combat or secure execution)
function BFL:IsActionRestricted()
	if InCombatLockdown() then
		return true
	end
	if C_RestrictedActions and C_RestrictedActions.IsAddOnRestrictionActive and Enum.AddOnRestrictionType then
		for _, restrictionType in pairs(Enum.AddOnRestrictionType) do
			if C_RestrictedActions.IsAddOnRestrictionActive(restrictionType) then
				return true
			end
		end
	end
	return false
end

function BFL:HasGuildRosterBaseAPI()
	return IsInGuild ~= nil
		and GetNumGuildMembers ~= nil
		and self.GuildRoster ~= nil
		and self.GetGuildRosterInfo ~= nil
end

function BFL:GetGuildTabCapability(returnCanShowRoster)
	local clientSupported = self.IsMainline == true
	local gameRuleAllowed = not self:IsGameRuleActive("GuildsDisabled")
	local hasBaseRosterAPI = false
	if clientSupported and gameRuleAllowed then
		local provider = self.GetModule and self:GetModule("GuildRosterData")
		if provider and provider.HasBaseRosterAPI then
			hasBaseRosterAPI = provider:HasBaseRosterAPI() == true
		else
			hasBaseRosterAPI = self:HasGuildRosterBaseAPI()
		end
	end

	local betaEnabled = BetterFriendlistDB and BetterFriendlistDB.enableBetaFeatures == true
	local settingEnabled = BetterFriendlistDB and BetterFriendlistDB.enableGuildTab == true
	if returnCanShowRoster then
		return (clientSupported and gameRuleAllowed and betaEnabled and settingEnabled and hasBaseRosterAPI) == true
	end
	return {
		betaEnabled = betaEnabled,
		settingEnabled = settingEnabled,
		clientSupported = clientSupported,
		gameRuleAllowed = gameRuleAllowed,
		disabledByGameRule = not gameRuleAllowed,
		hasBaseRosterAPI = hasBaseRosterAPI,
		canShowSetting = clientSupported and gameRuleAllowed and hasBaseRosterAPI,
		canShowRoster = clientSupported and gameRuleAllowed and betaEnabled and settingEnabled and hasBaseRosterAPI,
	}
end

function BFL:IsGuildTabEnabled()
	local enabled = self:GetGuildTabCapability(true)
	return enabled
end

function BFL.ShouldDeferBindingGlobalWrite(isForever, globalsReady)
	return isForever == true and globalsReady ~= true
end

function BFL:UpdateBindingGlobals()
	-- Forever loads its protected Group Finder from PLAYER_ENTERING_WORLD. If
	-- Blizzard's keybinding index reads an addon-written BINDING_NAME global in
	-- that same execution chain, the subsequent LFG initialization is tainted.
	-- Publish the display label only after that event has fully unwound.
	if self.ShouldDeferBindingGlobalWrite(self.IsForever, self.foreverBindingGlobalsReady) then
		self.pendingBindingGlobalsUpdate = true
		return false
	end

	local L = self.L or _G.BFL_L
	_G.BINDING_NAME_BETTERFRIENDLIST_TOGGLE = (L and L.KEYBIND_TOGGLE_BETTERFRIENDLIST) or "Toggle BetterFriendlist"
	self.pendingBindingGlobalsUpdate = nil
	return true
end

local function CollectBindingKeys(action)
	if not GetBindingKey then
		return {}
	end

	local keys = { GetBindingKey(action) }
	local result = {}
	for _, key in ipairs(keys) do
		if key and key ~= "" then
			result[#result + 1] = key
		end
	end
	return result
end

local function ContainsKey(keys, targetKey)
	for _, key in ipairs(keys) do
		if key == targetKey then
			return true
		end
	end
	return false
end

local function IsBindingKeyAssignedToAction(key, action)
	if not key then
		return false
	end
	return ContainsKey(CollectBindingKeys(action), key)
end

local function AddUniqueBindingKey(keys, key)
	if key and key ~= "" and not ContainsKey(keys, key) then
		keys[#keys + 1] = key
	end
end

local function ResolveWritableBindingSet(bindingSet, bindingSetEnum, secretValuePredicate)
	if secretValuePredicate then
		local ok, isSecret = pcall(secretValuePredicate, bindingSet)
		if not ok or isSecret then
			return nil
		end
	end

	local accountSet = bindingSetEnum and bindingSetEnum.Account or 1
	local characterSet = bindingSetEnum and bindingSetEnum.Character or 2
	if bindingSet == accountSet or bindingSet == characterSet then
		return bindingSet
	end
	return nil
end

BFL.ResolveWritableBindingSet = ResolveWritableBindingSet

local function GetWritableBindingSet()
	local ok, bindingSet = pcall(GetCurrentBindingSet)
	if not ok then
		return nil
	end
	return ResolveWritableBindingSet(bindingSet, Enum and Enum.BindingSet, issecretvalue)
end

local function IsBetterFriendlistEnabledForCurrentCharacter()
	if not (C_AddOns and C_AddOns.GetAddOnEnableState and Enum and Enum.AddOnEnableState) then
		return true
	end

	local character = UnitGUID and UnitGUID("player") or nil
	local ok, state
	if character then
		ok, state = pcall(C_AddOns.GetAddOnEnableState, ADDON_NAME, character)
	else
		ok, state = pcall(C_AddOns.GetAddOnEnableState, ADDON_NAME)
	end
	if not ok then
		return true
	end
	if type(state) ~= "number" then
		return true
	end

	return state > Enum.AddOnEnableState.None
end

function BFL:RestoreMigratedSocialKeybindsForAddonDisable()
	if IsBetterFriendlistEnabledForCurrentCharacter() then
		return
	end
	if not BetterFriendlistDB then
		return
	end
	if not (GetBindingKey and SetBinding and SaveBindings and GetCurrentBindingSet) then
		return
	end
	local bindingSet = GetWritableBindingSet()
	if not bindingSet then
		return
	end

	local restoreKeys = {}
	local migratedKeys = BetterFriendlistDB.socialKeybindMigratedKeys
	if type(migratedKeys) == "table" then
		for _, key in ipairs(migratedKeys) do
			if IsBindingKeyAssignedToAction(key, BFL_SOCIAL_BINDING) then
				AddUniqueBindingKey(restoreKeys, key)
			end
		end
	end

	if #restoreKeys == 0 then
		for _, key in ipairs(CollectBindingKeys(BFL_SOCIAL_BINDING)) do
			AddUniqueBindingKey(restoreKeys, key)
		end
	end

	if #restoreKeys == 0 then
		BetterFriendlistDB.socialKeybindMigrated = false
		BetterFriendlistDB.socialKeybindMigrationVersion = nil
		BetterFriendlistDB.socialKeybindMigratedKeys = {}
		return
	end

	local restored = false
	local failedKeys = {}
	for _, key in ipairs(restoreKeys) do
		local ok, result = pcall(SetBinding, key, SOCIAL_BINDING)
		if ok and result then
			restored = true
		else
			failedKeys[#failedKeys + 1] = key
		end
	end

	if restored then
		local ok = pcall(SaveBindings, bindingSet)
		if not ok then
			return
		end
	end

	if #failedKeys > 0 then
		BetterFriendlistDB.socialKeybindMigratedKeys = failedKeys
		return
	end

	BetterFriendlistDB.socialKeybindMigrated = false
	BetterFriendlistDB.socialKeybindMigrationVersion = nil
	BetterFriendlistDB.socialKeybindMigratedKeys = {}
end

function BFL:MigrateSocialKeybindToNativeBinding()
	if not self.HasSecretValues then
		return
	end
	if not BetterFriendlistDB then
		return
	end
	if InCombatLockdown() then
		self.pendingSocialKeybindMigration = true
		return
	end
	if not (GetBindingKey and SetBinding and SaveBindings and GetCurrentBindingSet) then
		return
	end
	local bindingSet = GetWritableBindingSet()
	if not bindingSet then
		return
	end

	local socialKeys = CollectBindingKeys(SOCIAL_BINDING)
	local bflKeys = CollectBindingKeys(BFL_SOCIAL_BINDING)

	if BetterFriendlistDB.socialKeybindMigrationVersion == SOCIAL_BINDING_MIGRATION_VERSION then
		local migratedKeys = BetterFriendlistDB.socialKeybindMigratedKeys
		if type(migratedKeys) == "table" and #migratedKeys > 0 then
			return
		end
		if #socialKeys == 0 and #bflKeys > 0 then
			BetterFriendlistDB.socialKeybindMigrated = true
			BetterFriendlistDB.socialKeybindMigratedKeys = bflKeys
		end
		return
	end

	if #socialKeys == 0 then
		local migratedKeys = {}
		for _, key in ipairs(bflKeys) do
			AddUniqueBindingKey(migratedKeys, key)
		end
		BetterFriendlistDB.socialKeybindMigrated = true
		BetterFriendlistDB.socialKeybindMigrationVersion = SOCIAL_BINDING_MIGRATION_VERSION
		BetterFriendlistDB.socialKeybindMigratedKeys = migratedKeys
		return
	end

	local migratedKeys = {}
	for _, key in ipairs(socialKeys) do
		if not ContainsKey(bflKeys, key) and SetBinding(key, BFL_SOCIAL_BINDING) then
			AddUniqueBindingKey(migratedKeys, key)
			AddUniqueBindingKey(bflKeys, key)
		end
	end

	local remainingSocialKeys = CollectBindingKeys(SOCIAL_BINDING)
	if #remainingSocialKeys > 0 then
		return
	end

	if #migratedKeys > 0 then
		local ok = pcall(SaveBindings, bindingSet)
		if not ok then
			return
		end
	end

	BetterFriendlistDB.socialKeybindMigrated = true
	BetterFriendlistDB.socialKeybindMigrationVersion = SOCIAL_BINDING_MIGRATION_VERSION
	BetterFriendlistDB.socialKeybindMigratedKeys = migratedKeys
end

-- Intercept Blizzard's Social keybind before ToggleFriendsFrame runs.
-- This keeps the default FriendsFrame from opening in the background while
-- preserving the user's actual keybinding configuration.
function BFL:InstallSocialKeybindOverride()
	if self.HasSecretValues then
		if self.socialKeybindOwner then
			ClearOverrideBindings(self.socialKeybindOwner)
		end
		self.pendingSocialKeybindOverride = nil
		return
	end
	if self.installingSocialKeybindOverride then
		return
	end
	if InCombatLockdown() then
		self.pendingSocialKeybindOverride = true
		return
	end

	self.installingSocialKeybindOverride = true

	if self.socialKeybindOwner then
		ClearOverrideBindings(self.socialKeybindOwner)
	else
		self.socialKeybindOwner = CreateFrame("Frame")
	end

	if not self.socialKeybindButton then
		self.socialKeybindButton = CreateFrame("Button", "BetterFriendlistSocialKeybindButton", UIParent)
		self.socialKeybindButton:SetSize(1, 1)
		self.socialKeybindButton:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
		self.socialKeybindButton:EnableMouse(false)
		self.socialKeybindButton:Show()
		self.socialKeybindButton:SetScript("OnClick", function()
			if _G.ToggleBetterFriendsFrame then
				_G.ToggleBetterFriendsFrame(1)
			end
		end)
	end

	local keys = CollectBindingKeys(SOCIAL_BINDING)
	for _, key in ipairs(keys) do
		SetOverrideBindingClick(self.socialKeybindOwner, true, key, "BetterFriendlistSocialKeybindButton")
	end

	self.pendingSocialKeybindOverride = nil
	self.installingSocialKeybindOverride = nil
end

local function RunNextFrame(callback)
	if C_Timer and C_Timer.After then
		C_Timer.After(0, callback)
	else
		callback()
	end
end

function BFL.ShouldUseUISpecialFrames(isForever)
	return isForever ~= true
end

local localEscapeHandlerFrames = setmetatable({}, { __mode = "k" })
local pendingLocalEscapeHandlerFrames = setmetatable({}, { __mode = "k" })
local escapePanelSlots = { "left", "center", "right", "doublewide", "fullscreen" }

function BFL:IsManagedFriendsPanel(frame)
	if frame ~= BetterFriendsFrame or not GetUIPanel then return false end
	for _, slot in ipairs(escapePanelSlots) do
		local panel = GetUIPanel(slot)
		if not self:IsSecret(panel) and panel == frame then return true end
	end
	return false
end

function BFL:IsLocalEscapeHandlerRestricted()
	return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

local function HideLocalEscapeFrame(owner)
	if BFL:IsManagedFriendsPanel(owner) then
		HideBetterFriendsFrame()
	else
		owner:Hide()
	end
end

local function TryHideLocalEscapeFrame(owner)
	if not owner:IsShown() then return end
	if BFL:IsLocalEscapeHandlerRestricted() and (not owner.IsProtected or owner:IsProtected()) then
		owner.BFL_LocalEscapeHidePending = true
		return
	end
	HideLocalEscapeFrame(owner)
end

local function CanHandleLocalEscape(owner)
	return owner ~= BetterFriendlistSettingsFrame or owner.BFL_DockDisabled == true
end

local function SetLocalEscapeKeyboardPropagation(owner, propagate)
	if not owner or type(owner.SetPropagateKeyboardInput) ~= "function" then
		return false
	end
	if BFL:IsLocalEscapeHandlerRestricted() then
		if propagate then
			owner.BFL_LocalEscapePropagationPending = true
		end
		return false
	end

	owner:SetPropagateKeyboardInput(propagate)
	if propagate then
		owner.BFL_LocalEscapePropagationPending = nil
	end
	return true
end

local function RestoreLocalEscapeHandlerFrame(owner)
	if not owner then
		return false
	end
	if BFL:IsLocalEscapeHandlerRestricted() then
		owner.BFL_LocalEscapePropagationPending = true
		return false
	end

	if owner.BFL_LocalEscapeHidePending then
		owner.BFL_LocalEscapeHidePending = nil
		if CanHandleLocalEscape(owner) and (type(owner.IsShown) ~= "function" or owner:IsShown()) then
			HideLocalEscapeFrame(owner)
		end
	end

	return SetLocalEscapeKeyboardPropagation(owner, true)
end

function BFL:RestoreLocalEscapeHandlersAfterCombat(targetFrame)
	if self:IsLocalEscapeHandlerRestricted() then
		return false
	end

	if targetFrame then
		return RestoreLocalEscapeHandlerFrame(targetFrame)
	end

	for frame in pairs(pendingLocalEscapeHandlerFrames) do
		pendingLocalEscapeHandlerFrames[frame] = nil
		self:InstallLocalEscapeHandler(frame)
	end
	for frame in pairs(localEscapeHandlerFrames) do
		RestoreLocalEscapeHandlerFrame(frame)
	end
	return true
end

-- Forever initializes its protected Group Finder later in the same
-- PLAYER_ENTERING_WORLD call that closes UISpecialFrames. Reading an addon-owned
-- frame from that global registry taints the remaining bootstrap and blocks
-- C_LFGList.Search. Keep Escape handling local to BFL-owned frames instead.
function BFL:InstallLocalEscapeHandler(frame)
	if not frame then
		return false
	end
	if frame.BFL_LocalEscapeHandlerInstalled then
		return true
	end
	if type(frame.EnableKeyboard) ~= "function"
		or type(frame.SetPropagateKeyboardInput) ~= "function"
		or type(frame.HookScript) ~= "function"
		or type(frame.Hide) ~= "function"
	then
		return false
	end
	if self:IsLocalEscapeHandlerRestricted() then
		pendingLocalEscapeHandlerFrames[frame] = true
		return false
	end

	frame.BFL_LocalEscapeHandlerInstalled = true
	pendingLocalEscapeHandlerFrames[frame] = nil
	localEscapeHandlerFrames[frame] = true
	frame:EnableKeyboard(true)
	SetLocalEscapeKeyboardPropagation(frame, true)
	frame:HookScript("OnShow", function(owner)
		owner.BFL_LocalEscapePanelPending = nil
		owner.BFL_LocalEscapeHidePending = nil
		SetLocalEscapeKeyboardPropagation(owner, true)
	end)
	frame:HookScript("OnKeyDown", function(owner, key)
		if key ~= "ESCAPE" or not CanHandleLocalEscape(owner) then return end
		local managed = BFL:IsManagedFriendsPanel(owner)

		-- Keyboard propagation itself cannot be changed in combat.
		if BFL:IsLocalEscapeHandlerRestricted() then
			if owner ~= BetterFriendsFrame and owner ~= BetterFriendlistSettingsFrame then
				owner.BFL_LocalEscapeHidePending = true
			elseif not managed then
				TryHideLocalEscapeFrame(owner)
			elseif not owner.BFL_LocalEscapePanelPending then
				-- Give the native Escape dispatch the first chance to close a docked panel.
				owner.BFL_LocalEscapePanelPending = true
				RunNextFrame(function()
					if not owner.BFL_LocalEscapePanelPending then return end
					owner.BFL_LocalEscapePanelPending = nil
					TryHideLocalEscapeFrame(owner)
				end)
			end
			return
		end

		if managed then return end
		SetLocalEscapeKeyboardPropagation(owner, false)
		owner:Hide()
		owner.BFL_LocalEscapePropagationPending = true
		RunNextFrame(function()
			RestoreLocalEscapeHandlerFrame(owner)
		end)
	end)
	return true
end

function BFL:AddUniqueUISpecialFrame(frameName)
	if not frameName then
		return
	end
	if not self.ShouldUseUISpecialFrames(self.IsForever) then
		return self:InstallLocalEscapeHandler(_G[frameName])
	end
	if not UISpecialFrames then
		return false
	end

	for _, value in ipairs(UISpecialFrames) do
		if value == frameName then
			return true
		end
	end

	tinsert(UISpecialFrames, frameName)
	return true
end

function BFL:InstallBetterFriendsFrameEscapeHandler()
	if self.betterFriendsFrameEscapeHandlerInstalled or not BetterFriendsFrame then
		return
	end

	if self:AddUniqueUISpecialFrame("BetterFriendsFrame") then
		self.betterFriendsFrameEscapeHandlerInstalled = true
		self.pendingBetterFriendsFrameEscapeHandlerInstall = nil
	else
		self.pendingBetterFriendsFrameEscapeHandlerInstall = true
	end
end

function BFL.ResolveFriendsFrameRedirectTab(
	tabIndex,
	tabIndexIsBFL,
	friendTabFriends,
	friendTabWho,
	friendTabRaid,
	friendTabQuickJoin
)
	local tab = tonumber(tabIndex) or 1
	if tabIndexIsBFL then
		return tab >= 1 and tab <= 4 and tab or 1
	end

	if friendTabFriends and tab == friendTabFriends then
		return 1
	end
	if friendTabWho and tab == friendTabWho then
		return 2
	end
	if friendTabRaid and tab == friendTabRaid then
		return 3
	end
	if friendTabQuickJoin and tab == friendTabQuickJoin then
		return 4
	end

	if tab >= 1 and tab <= 4 then
		return tab
	end

	return 1
end

local function NormalizeFriendsFrameTab(tabIndex)
	return BFL.ResolveFriendsFrameRedirectTab(
		tabIndex,
		false,
		FRIEND_TAB_FRIENDS,
		FRIEND_TAB_WHO,
		FRIEND_TAB_RAID,
		FRIEND_TAB_QUICK_JOIN
	)
end

local function NormalizeFriendsSubPanel(panelIndex)
	local tab = tonumber(panelIndex)
	local blizzardHeader = _G.FriendsTabHeader

	if blizzardHeader then
		if blizzardHeader.friendsTabID and tab == blizzardHeader.friendsTabID then
			return 1
		end
		if blizzardHeader.recentAlliesTabID and tab == blizzardHeader.recentAlliesTabID then
			return 2
		end
		if blizzardHeader.recruitAFriendTabID and tab == blizzardHeader.recruitAFriendTabID then
			return 3
		end
	end

	if tab and tab >= 1 and tab <= 4 then
		return tab
	end

	return 1
end

local function StoreOriginalFriendsFrameFunction(name)
	local original = _G[name]
	if not original then
		return nil
	end

	local key = "Original" .. name
	if not BFL[key] then
		BFL[key] = original
	end

	return BFL[key]
end

function BFL:GetBetterFriendsFrameBottomTab()
	if BetterFriendsFrame and PanelTemplates_GetSelectedTab then
		return PanelTemplates_GetSelectedTab(BetterFriendsFrame) or 1
	end

	return 1
end

function BFL:GetBetterFriendsFrameTopTab()
	if
		BetterFriendsFrame
		and BetterFriendsFrame.FriendsTabHeader
		and PanelTemplates_GetSelectedTab
	then
		return PanelTemplates_GetSelectedTab(BetterFriendsFrame.FriendsTabHeader) or 1
	end

	return 1
end

function BFL:IsBetterFriendsRedirectTargetShown(tabIndex, topTabIndex)
	if not (BetterFriendsFrame and BetterFriendsFrame:IsShown()) then
		return false
	end

	local currentTab = self:GetBetterFriendsFrameBottomTab()
	if currentTab ~= tabIndex then
		return false
	end

	if tabIndex == 1 and topTabIndex then
		return self:GetBetterFriendsFrameTopTab() == topTabIndex
	end

	return true
end

function BFL:HideBetterFriendsFrameForRedirect()
	if not BetterFriendsFrame then
		return
	end

	if BetterFriendsFrame.IgnoreListWindow then
		BetterFriendsFrame.IgnoreListWindow:Hide()
	end

	if _G.HideBetterFriendsFrame then
		_G.HideBetterFriendsFrame()
	else
		BetterFriendsFrame:Hide()
	end
end

function BFL:ApplyBetterFriendsFrameTarget(tabIndex, topTabIndex)
	local frame = BetterFriendsFrame
	if frame and frame.IgnoreListWindow then frame.IgnoreListWindow:Hide() end
	if _G.ShowBetterFriendsFrame then
		_G.ShowBetterFriendsFrame(tabIndex, topTabIndex)
	elseif frame then
		frame:Show()
		if tabIndex == 1 and topTabIndex and _G.BetterFriendsFrame_ShowTab and not self.IsClassic then
			_G.BetterFriendsFrame_ShowTab(topTabIndex)
		end
	end
end

function BFL:ShowBetterFriendsFrameIgnoreList()
	if _G.ShowBetterFriendsFrame then
		if _G.ShowBetterFriendsFrame(1) == false then return end
	elseif BetterFriendsFrame then
		BetterFriendsFrame:Show()
	end
	if BetterFriendsFrame and _G.BetterFriendsFrame_ShowIgnoreList then
		_G.BetterFriendsFrame_ShowIgnoreList()
	end
end

function BFL:HandleFriendsFrameRedirect(action, tabIndex, topTabIndex, tabIndexIsBFL)
	if self.AllowBlizzardFriendsFrame then
		return false
	end
	if self:IsGameRuleActive("IngameFriendsListDisabled") then
		return true
	end

	if FriendsFrame and FriendsFrame:IsShown() then
		self:HideBlizzardFriendsFrameForRedirect()
	end

	if action == "ignore" then
		if
			BetterFriendsFrame
			and BetterFriendsFrame:IsShown()
			and BetterFriendsFrame.IgnoreListWindow
			and BetterFriendsFrame.IgnoreListWindow:IsShown()
		then
			self:HideBetterFriendsFrameForRedirect()
			return true
		end

		self:ShowBetterFriendsFrameIgnoreList()
		return true
	end

	if action == "toggle-any" and BetterFriendsFrame and BetterFriendsFrame:IsShown() then
		self:HideBetterFriendsFrameForRedirect()
		return true
	end

	local targetTab = tabIndexIsBFL
		and self.ResolveFriendsFrameRedirectTab(tabIndex, true)
		or NormalizeFriendsFrameTab(tabIndex)
	local targetTopTab = topTabIndex and NormalizeFriendsSubPanel(topTabIndex) or nil
	if not self:IsFriendsTabAllowed(targetTab) then
		targetTab = 1
		targetTopTab = nil
	end

	if action == "toggle" and self:IsBetterFriendsRedirectTargetShown(targetTab, targetTopTab) then
		self:HideBetterFriendsFrameForRedirect()
		return true
	end

	self:ApplyBetterFriendsFrameTarget(targetTab, targetTopTab)
	return true
end

function BFL:HideBlizzardFriendsFrameForRedirect()
	if not FriendsFrame then
		return true
	end

	if not FriendsFrame:IsShown() then
		FriendsFrame:SetAlpha(1)
		self.pendingBlizzardFriendsFrameHide = nil
		return true
	end

	FriendsFrame:SetAlpha(0)

	if FriendsFrame.IgnoreListWindow then
		FriendsFrame.IgnoreListWindow:Hide()
	end

	if InCombatLockdown() then
		self.pendingBlizzardFriendsFrameHide = true
		return false
	end
	(HideUIPanel or FriendsFrame.Hide)(FriendsFrame) -- Clear its managed UIPanel slot while still shown.

	if FriendsFrame:IsShown() then
		self.pendingBlizzardFriendsFrameHide = true
		return false
	end

	if UpdateUIPanelPositions then
		pcall(UpdateUIPanelPositions, FriendsFrame)
	end

	FriendsFrame:SetAlpha(1)
	self.pendingBlizzardFriendsFrameHide = nil
	return true
end

function BFL:ConsumeFriendsFrameRedirect(defaultAction, defaultTab, defaultTopTab)
	local request = self.pendingFriendsFrameRedirect
	self.pendingFriendsFrameRedirect = nil

	if request then
		return self:HandleFriendsFrameRedirect(request.action, request.tabIndex, request.topTabIndex)
	end

	return self:HandleFriendsFrameRedirect(defaultAction or "toggle", defaultTab or 1, defaultTopTab)
end

function BFL:QueueFriendsFrameRedirect(action, tabIndex, topTabIndex)
	if self.AllowBlizzardFriendsFrame then
		return
	end

	self.pendingFriendsFrameRedirect = {
		action = action,
		tabIndex = tabIndex,
		topTabIndex = topTabIndex,
	}

	if self.friendsFrameRedirectTimerPending then
		return
	end

	self.friendsFrameRedirectTimerPending = true
	RunNextFrame(function()
		BFL.friendsFrameRedirectTimerPending = nil

		if not BFL.pendingFriendsFrameRedirect or BFL.friendsFrameRedirectOnShowPending then
			return
		end

		if FriendsFrame and FriendsFrame:IsShown() then
			BFL:HideBlizzardFriendsFrameForRedirect()
		end

		BFL:ConsumeFriendsFrameRedirect("show", 1)
	end)
end

function BFL:InstallWhoSlashRedirect()
	if self.whoSlashRedirectInstalled then
		return true
	end
	if not self.IsMainline then
		return false
	end

	local commandKey = SLASH_COMMAND and SLASH_COMMAND.WHO or "WHO"
	local original = SlashCmdList and SlashCmdList[commandKey]
	if type(original) ~= "function" then
		return false
	end

	self.OriginalWhoSlashCommand = self.OriginalWhoSlashCommand or original
	SlashCmdList[commandKey] = function(message, ...)
		local originalHandler = BFL.OriginalWhoSlashCommand
		if BFL.AllowBlizzardFriendsFrame then
			return originalHandler(message, ...)
		end
		if Kiosk and type(Kiosk.IsEnabled) == "function" and Kiosk.IsEnabled() then
			return originalHandler(message, ...)
		end

		local whoModule = BFL:GetModule("WhoFrame")
		if not (whoModule and whoModule.IsAvailable and whoModule:IsAvailable()) then
			return originalHandler(message, ...)
		end
		if (BFL.IsSecret and BFL:IsSecret(message)) or (message ~= nil and type(message) ~= "string") then
			return false
		end

		local query = message or ""
		if query == "" and type(_G.WhoFrame_GetDefaultWhoCommand) == "function" then
			local ok, defaultQuery = pcall(_G.WhoFrame_GetDefaultWhoCommand)
			if ok and not (BFL.IsSecret and BFL:IsSecret(defaultQuery)) and type(defaultQuery) == "string" then
				query = defaultQuery
			else
				return false
			end
		end
		whoModule:ShowWhoResults()

		local editBox = BetterFriendsFrame and BetterFriendsFrame.WhoFrame and BetterFriendsFrame.WhoFrame.EditBox
		-- Keep the displayed query paired with its results when the send is
		-- rejected by the cooldown. SendWhoRequest still supplies its feedback.
		if not whoModule:IsOnCooldown() and editBox and type(editBox.SetText) == "function" then
			editBox:SetText(query)
		end

		local origin = Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Chat
		return whoModule:SendWhoRequest(query, origin)
	end

	self.whoSlashRedirectInstalled = true
	return true
end

function BFL:InstallFriendsFrameRedirects()
	if self.friendsFrameRedirectsInstalled then
		return
	end

	if not (FriendsFrame and _G.ToggleFriendsFrame) then
		self.pendingFriendsFrameRedirectInstall = true
		return
	end

	self.friendsFrameRedirectsInstalled = true
	self.pendingFriendsFrameRedirectInstall = nil
	self.AllowBlizzardFriendsFrame = false

	if not self.HasSecretValues and UIPanelWindows and UIPanelWindows["FriendsFrame"] then
		self.OriginalFriendsFrameUIPanelSettings = UIPanelWindows["FriendsFrame"]
		UIPanelWindows["FriendsFrame"] = nil
	end

	local function installRedirect(name, directHandler)
		local original = StoreOriginalFriendsFrameFunction(name)
		if not original then
			return
		end

		_G[name] = function(...)
			if BFL.AllowBlizzardFriendsFrame then
				return original(...)
			end
			return directHandler(...)
		end
	end

	local function directShow(tabIndex, topTabIndex)
		return BFL:HandleFriendsFrameRedirect("show", tabIndex, topTabIndex)
	end

	local function directToggle(tabIndex, topTabIndex)
		return BFL:HandleFriendsFrameRedirect("toggle", tabIndex, topTabIndex)
	end

	installRedirect("ToggleFriendsFrame", function(tabIndex)
		if tabIndex == nil then
			return BFL:HandleFriendsFrameRedirect("toggle-any", 1)
		end
		return directToggle(tabIndex)
	end)
	installRedirect("OpenFriendsFrame", directShow)
	installRedirect("ShowFriends", function()
		return directShow(1)
	end)
	-- Who is an addon-owned destination on every client, including Forever.
	-- This is separate from the native Group Finder's Listing/Browse entrypoints.
	if self:ShouldInterceptNativeWhoPanel() then
		installRedirect("ShowWhoPanel", function()
			local whoModule = BFL:GetModule("WhoFrame")
			if whoModule then return whoModule:ShowWhoResults() end
		end)
	end
	self:InstallWhoSlashRedirect()
	installRedirect("ToggleFriendsSubPanel", function(panelIndex)
		return directToggle(1, NormalizeFriendsSubPanel(panelIndex))
	end)
	installRedirect("ToggleFriendsPanel", function()
		return directToggle(1, 1)
	end)
	installRedirect("ToggleRecentAlliesPanel", function()
		return directToggle(1, 2)
	end)
	installRedirect("ToggleRafPanel", function()
		return directToggle(1, 3)
	end)
	installRedirect("ToggleQuickJoinPanel", function()
		return directToggle(4)
	end)
	installRedirect("ToggleIgnorePanel", function()
		return BFL:HandleFriendsFrameRedirect("ignore")
	end)

	self.ShowBlizzardFriendsFrame = function()
		BFL.AllowBlizzardFriendsFrame = true

		if _G.HideBetterFriendsFrame and BetterFriendsFrame and BetterFriendsFrame:IsShown() then
			_G.HideBetterFriendsFrame()
		end

		local FriendsUI = BFL.FriendsUI or BFL:GetModule("FriendsUI")
		if FriendsUI and FriendsUI.IsSocialUIEnabled and FriendsUI:IsSocialUIEnabled() then
			FriendsUI:OpenBlizzardSocialUI()
		else
			if BFL.OriginalFriendsFrameUIPanelSettings and UIPanelWindows then
				UIPanelWindows["FriendsFrame"] = BFL.OriginalFriendsFrameUIPanelSettings
			end
			if BFL.OriginalOpenFriendsFrame then
				BFL.OriginalOpenFriendsFrame(1)
			elseif BFL.OriginalToggleFriendsFrame then
				BFL.OriginalToggleFriendsFrame(1)
			elseif FriendsFrame then
				FriendsFrame:Show()
			end
		end

		C_Timer.After(0.1, function()
			BFL.AllowBlizzardFriendsFrame = false
			local whoModule = BFL:GetModule("WhoFrame")
			if whoModule and whoModule:UsesPersistentNativeWhoIsolation() then
				whoModule:SuspendNativeWhoListUpdates()
			end
		end)
	end

	if FriendsFrame and FriendsFrame.HookScript then
		FriendsFrame:HookScript("OnShow", function(frame)
			if BFL.AllowBlizzardFriendsFrame or BFL._suppressFriendsFrameRedirect then
				return
			end

			local requestedTab = NormalizeFriendsFrameTab(PanelTemplates_GetSelectedTab(FriendsFrame) or 1)
			local whoModule = BFL:GetModule("WhoFrame")
			local redirectAction = requestedTab == 2
				and whoModule
				and whoModule.nativeWhoRequestGuard
				and "show"
				or "toggle"
			if PanelTemplates_SetTab then
				PanelTemplates_SetTab(FriendsFrame, 1)
			end

			BFL:HideBlizzardFriendsFrameForRedirect()
			BFL.friendsFrameRedirectOnShowPending = true

			RunNextFrame(function()
				BFL.friendsFrameRedirectOnShowPending = nil

				if BFL.AllowBlizzardFriendsFrame or BFL._suppressFriendsFrameRedirect then
					return
				end

				BFL:HideBlizzardFriendsFrameForRedirect()
				-- A native Who result may open FriendsFrame programmatically. Treat
				-- that as an idempotent show, never as a second user toggle that
				-- closes BFL's already-visible Who tab.
				BFL:ConsumeFriendsFrameRedirect(redirectAction, requestedTab)
			end)
		end)
	end
end

-- Update Portrait Visibility based on Simple Mode setting
function BFL:UpdatePortraitVisibility(reason)
	reason = reason or "Unknown"

	-- Need to use raw DB access here or get module
	local DB = self:GetModule("DB")
	if not DB then
		return
	end

	local FriendsUI = self.FriendsUI or self:GetModule("FriendsUI")
	local modern = FriendsUI and FriendsUI.IsModernActive and FriendsUI:IsModernActive()
	local simpleMode = DB:Get("simpleMode", false)
	local shouldShow = not simpleMode
	local shouldShowPortrait = shouldShow and not (self.IsThemeAvatarHidden and self:IsThemeAvatarHidden())
	local isClassicElvUISkinActive = CoreIsClassicElvUISkinActive()

	-- Classic+ElvUI owns this area; never let the Simple Mode Blizzard
	-- ButtonFrame patch draw underneath the ElvUI skin.
	if isClassicElvUISkinActive then
		shouldShowPortrait = false
	end

	local frame = BetterFriendsFrame

	if frame then
		if isClassicElvUISkinActive then
			CoreHideClassicElvUIFrameArtifacts(frame)
		end

		-- Standard Hiding (The Nice Way)
		-- We print what we find here to see if the frames actually exist
		if frame.PortraitContainer then
			frame.PortraitContainer:SetShown(shouldShowPortrait)
		end
		if frame.portrait then
			frame.portrait:SetShown(shouldShowPortrait and not modern)
		end
		if frame.PortraitButton then
			frame.PortraitButton:SetShown(shouldShowPortrait)
		end
		if frame.PortraitIcon then
			frame.PortraitIcon:SetShown(shouldShowPortrait and not modern)
		end
		if frame.PortraitMask then
			frame.PortraitMask:SetShown(shouldShowPortrait and not modern)
		end
		if frame.SetPortraitShown then
			frame:SetPortraitShown(shouldShowPortrait)
		end

		-- Also hide Global Portrait (Usually the Icon)
		local globalPortraitName = frame:GetName() .. "Portrait"
		local globalPortrait = _G[globalPortraitName]
		if globalPortrait then
			globalPortrait:SetShown(shouldShowPortrait and not modern)
		end
		if modern then
			-- Modern keeps its portrait in the Modern root so the Battle.net bar
			-- cannot cover the lower half of the parent-layer texture.
			if frame.PortraitButton then
				frame.PortraitButton:Hide()
			end
			if frame.portrait then
				frame.portrait:Hide()
			end
			if globalPortrait then
				globalPortrait:Hide()
			end
			if frame.PortraitIcon then
				frame.PortraitIcon:Hide()
			end
			if frame.PortraitMask then
				frame.PortraitMask:Hide()
			end
			local modernPortrait = FriendsUI and FriendsUI.root and FriendsUI.root.PortraitOverlay
			if modernPortrait then
				modernPortrait:SetShown(shouldShowPortrait)
			end
		end

		local classicButtonFrameLayoutApplied = false
		if not isClassicElvUISkinActive then
			classicButtonFrameLayoutApplied = CoreApplyClassicButtonFramePortraitLayout(frame, shouldShowPortrait)
		end

		-- DEEP SEARCH (The "Find that Ring" Way)
		-- We scan the frame regions AND immediate children's regions

		local function ProcessRegions(objectToScan, depthName)
			if not objectToScan then
				return
			end

			local objectName = (objectToScan.GetName and objectToScan:GetName()) or "Anonymous"

			local subRegions = { objectToScan:GetRegions() }
			for i, region in ipairs(subRegions) do
				if region:IsObjectType("Texture") then
					local regionName = region:GetName()
					local texture = region:GetTexture()
					local atlas = region:GetAtlas()

					if
						isClassicElvUISkinActive
						and objectToScan == frame
						and regionName
						and (regionName:find("TopBorder") or regionName:find("LeftBorder"))
					then
						region:SetAlpha(0)
						region:Hide()
					end

					-- Strategy 1: SWAP the structural corner (The "Hole" for the portrait)

					local isTargetCorner = false
					local matchReason = "None"

					-- Check Retail Atlas
					if
						atlas
						and (atlas == "UI-Frame-PortraitMetal-CornerTopLeft" or atlas == "UI-Frame-Metal-CornerTopLeft")
					then
						isTargetCorner = true
						matchReason = "Atlas=" .. atlas
					end

					-- Check Classic Texture Path
					if BFL.IsClassic and type(texture) == "string" then
						local texLower = texture:lower()
						if
							(texLower:find("friendsframe") and texLower:find("topleft"))
							or (texLower:find("ui%-friendsframe%-topleft"))
							or (texLower:find("helpframe") and texLower:find("topleft"))
						then -- Added helpframe check to re-detect our own fix
							isTargetCorner = true
							matchReason = "TexturePath=" .. texture
						end
					end

					-- Check Explicit Name (Fix for Shared Texture IDs in Classic)
					if regionName and regionName:find("TopLeftCorner") then
						isTargetCorner = true
						matchReason = "RegionName=" .. regionName
					end

					if isTargetCorner then
						local parentFrame = objectToScan
						local isMainButtonFrameCorner = BFL.IsClassic and classicButtonFrameLayoutApplied and parentFrame == frame

						if isClassicElvUISkinActive then
							region:SetAlpha(0)
							region:Hide()
						elseif isMainButtonFrameCorner then
							if not shouldShowPortrait then
								region:Show()
								region:SetAlpha(1)
								region:SetVertexColor(1, 1, 1, 1)
								CoreSetClassicTopLeftCornerTexture(region)
							end
						elseif shouldShowPortrait then
							-- Restore original portrait corner (Open with hole)
							region:Show() -- Ensure visible
							region:SetAlpha(1)
							region:SetVertexColor(1, 1, 1, 1)

							if parentFrame.SimpleCornerPatch then
								parentFrame.SimpleCornerPatch:Hide()
							end

							if BFL.IsClassic then
								region:SetTexture(374156) -- Original Classic FileID for FriendFrame TopLeft
								region:SetTexCoord(0, 1, 0, 1)
							else
								CoreTrySetAtlas(region, "UI-Frame-PortraitMetal-CornerTopLeft", true)
							end
						else
							-- Swap to standard square corner (Closed hole)

							region:Show()
							region:SetAlpha(1)
							region:SetVertexColor(1, 1, 1, 1)

							local appliedAtlas = CoreTrySetAtlas(region, "UI-Frame-Metal-CornerTopLeft", true)
							if not appliedAtlas and BFL.IsClassic then
								CoreSetClassicTopLeftCornerTexture(region)
							end

							if parentFrame.SimpleCornerPatch then
								parentFrame.SimpleCornerPatch:Hide()
							end
						end
					end

					-- Strategy 2: HIDE the overlay ring (The shiny gold/blue circle)
					local isRingOverlay = false
					local ringMatchReason = "None"

					-- Safety: If it's the corner, it CANNOT be the ring
					if not isTargetCorner then
						-- Check Explicit Name (Primary Fix)
						if regionName and regionName:find("PortraitFrame") then
							isRingOverlay = true
							ringMatchReason = "RegionName=" .. regionName
						end

						-- Check Atlas (Ring Overlays only)
						if
							atlas
							and (
								atlas == "UI-Frame-Portrait"
								or atlas == "UI-Frame-Portrait-Blue"
								or atlas == "player-portrait-frame"
							)
						then
							isRingOverlay = true
							ringMatchReason = "Atlas=" .. atlas
						end

						-- Check Texture Path (Legacy/Classic rings)
						if texture and type(texture) == "string" then
							local texLower = texture:lower()
							if texLower:find("portrait") and not texLower:find("metal") then
								if
									texLower:find("ui%-frame%-portrait") -- Standard
									or texLower:find("ui%-friendsframe%-portrait") -- Classic FriendsFrame
									or texLower:find("portraitring") -- Rare variation
									or texLower:find("player%-portrait") -- Player frame style
								then
									isRingOverlay = true
									ringMatchReason = "TexturePath=" .. texture
								end
							end
						end

						-- Check Texture IDs
						if texture and type(texture) == "number" and (texture == 136453 or texture == 609653) then
							isRingOverlay = true
							ringMatchReason = "FileID=" .. texture
						end

						if isRingOverlay then
							local showRing = shouldShowPortrait and not isClassicElvUISkinActive
							region:SetShown(showRing)
							region:SetAlpha(showRing and 1 or 0)
						end
					end
				end
			end
		end

		-- Scan Frame and Children
		ProcessRegions(frame, "MainFrame")
		if frame.GetChildren then
			local children = { frame:GetChildren() }
			for _, child in ipairs(children) do
				local childName = child.GetName and child:GetName()
				-- Skip Settings Frame
				if childName ~= "BetterFriendlistSettingsFrame" then
					ProcessRegions(child, "Child:" .. (childName or "Anonymous"))
				end
			end
		end

		-- Title Adjustment (Layout Fix)
		if frame.TitleContainer then
			local xOffset = shouldShowPortrait and 58 or 5
			frame.TitleContainer:ClearAllPoints()
			frame.TitleContainer:SetPoint("TOPLEFT", frame, "TOPLEFT", xOffset, -1)
			frame.TitleContainer:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -24, -1)
		end

		-- BNet Frame Width Adjustment (Simple Mode Optimization)
		if frame.FriendsTabHeader and frame.FriendsTabHeader.BattlenetFrame then
			local bnetFrame = frame.FriendsTabHeader.BattlenetFrame
			local baseWidth = 190 -- Default XML width

			if BFL.IsClassic then
				baseWidth = baseWidth - 40
			end

			local extraWidth = shouldShowPortrait and 0 or 45

			-- Further reduce width by 10px for Classic Simple Mode (User Request: Add 20px back from previous -30)
			-- Update: Removed reduction because base is now 55 (matching Classic target)
			if BFL.IsClassic and not shouldShowPortrait then
				extraWidth = extraWidth + 10
			end

			local totalWidth = baseWidth + extraWidth

			-- Check if ElvUI is active - if yes, don't override the width set by ElvUI skin
			if not isClassicElvUISkinActive then
				bnetFrame:SetWidth(totalWidth)
			end

			-- Position Adjustment (Centering)
			-- Check if ElvUI is active - if yes, don't override the position set by ElvUI skin
			if not isClassicElvUISkinActive then
				bnetFrame:ClearAllPoints()
				if BFL.IsClassic and not shouldShowPortrait then
					-- Shift right to center (Default x=10, shifting right by +5 to x=15)
					bnetFrame:SetPoint("TOP", frame.TitleContainer, "TOP", 10, -26)
				else
					-- Restore default XML position
					bnetFrame:SetPoint("TOP", frame.TitleContainer, "TOP", 10, -26)
				end
			end
		end

		-- Search Row & Tab Adjustment (Simple Mode Layout Shift)
		if frame.FriendsTabHeader then
			local header = frame.FriendsTabHeader
			local elementsToHide = {
				-- header.SearchBox, -- Managed by FriendsList module to prevent conflicts
				header.QuickFilterDropdown,
				header.PrimarySortDropdown,
				header.SecondarySortDropdown,
			}

			for i, elem in ipairs(elementsToHide) do
				if elem then
					elem:SetShown(shouldShow)
				end
			end

			-- Move Tabs Upwards to fill the gap
			if header.Tab1 then
				header.Tab1:ClearAllPoints()
				local yOffset = -95 -- Default Retail
				if shouldShow then
					if BFL.IsClassic then
						yOffset = -120
					end
				else
					yOffset = -60
				end

				header.Tab1:SetPoint("TOPLEFT", header, "TOPLEFT", 18, yOffset)
			end

			-- Classic Layout Adjustments
			-- Dropdown positioning for Classic Normal Mode is handled by
			-- FriendsList:UpdateSearchBoxState() (above SearchBox, not beside it)
			-- No override needed here.
		end
	end
end

-- Open Configuration
function BFL:OpenConfig()
	local Settings = self:GetModule("Settings")
	if Settings then
		if _G.BetterFriendlistSettingsFrame and _G.BetterFriendlistSettingsFrame:IsShown() then
			Settings:Hide()
			return
		end

		Settings:Show()
	end
end

-- Register a module
function BFL:RegisterModule(name, module)
	if self.Modules[name] then
		error(string.format("Module '%s' is already registered!", name))
	end
	self.Modules[name] = module
	if self.modulesInitialized then
		self.lateModules = self.lateModules or {}
		table.insert(self.lateModules, module)
	end
	return module
end

-- Get a module
function BFL:GetModule(name)
	return self.Modules[name]
end

BFL.DEVTOOLS_ADDON = "BetterFriendlist_DevTools"
BFL.OPTIONS_ADDON = "BetterFriendlist_Settings"
BFL.BROKERS_ADDON = "BetterFriendlist_Brokers"
BFL.BUILTIN_SKIN_ADDON = "BetterFriendlist_BuiltinSkin"
BFL.ELVUI_ADDON = "BetterFriendlist_ElvUI"
BFL.ELLESMEREUI_ADDON = "BetterFriendlist_EllesmereUI"
BFL.MSUF_ADDON = "BetterFriendlist_MSUF"

-- Third-party skins ship as LoadOnDemand companions so users without the host
-- addon never load them. Hosts are detected rather than declared as TOC
-- dependencies: ElvUI is found by its engine, whatever its folder is called.
local skinCompanions = {
	{
		addon = BFL.ELVUI_ADDON,
		isHostLoaded = function()
			return BFL:IsElvUIAvailable()
		end,
	},
	{
		addon = BFL.ELLESMEREUI_ADDON,
		isHostLoaded = function()
			return type(_G.EllesmereUI) == "table"
		end,
	},
	{
		addon = BFL.MSUF_ADDON,
		isHostLoaded = function()
			return BFL.IsMainline and C_AddOns.IsAddOnLoaded("MSUF_Suite_Skin")
		end,
	},
}

-- Whether a companion is loaded or can still be loaded, without loading it.
function BFL:IsOnDemandAddOnAvailable(name)
	if C_AddOns.IsAddOnLoaded(name) then
		return true
	end
	local loadable, reason = C_AddOns.IsAddOnLoadable(name, nil, true)
	return loadable or reason == "DEMAND_LOADED"
end

-- Load a LoadOnDemand companion and run the lifecycle hooks its modules missed.
function BFL:LoadOnDemandAddOn(name)
	if C_AddOns.IsAddOnLoaded(name) then
		return true
	end
	local loaded, reason = C_AddOns.LoadAddOn(name)
	if not loaded then
		return false, reason
	end
	local modules = self.lateModules
	self.lateModules = nil
	for _, module in ipairs(modules or {}) do
		if module.Initialize then
			module:Initialize()
		end
		if self.playerLoggedIn and module.OnPlayerLogin then
			module:OnPlayerLogin()
		end
	end
	for _, callback in ipairs(self.onDemandLoadCallbacks) do
		callback(name)
	end
	return true
end

-- Skins and compat code hook windows once at startup; windows that load later
-- reach them through this, so those hooks must tolerate running again.
BFL.onDemandLoadCallbacks = {}
function BFL:OnDemandAddOnLoaded(callback)
	table.insert(self.onDemandLoadCallbacks, callback)
end

-- Windows that only open on request ship as LoadOnDemand companions.
BFL.WINDOW_ADDONS = {
	AppearanceOnboarding = "BetterFriendlist_Onboarding",
	FriendTagEditor = "BetterFriendlist_TagEditor",
	HelpFrame = "BetterFriendlist_Help",
	IconSelector = "BetterFriendlist_IconSelector",
	NoteCleanupWizard = "BetterFriendlist_NoteCleanup",
	RaidTools = "BetterFriendlist_RaidTools",
}

-- Loads the window's companion and returns its module, or nil when the companion is disabled.
function BFL:GetWindow(name)
	if not self:LoadOnDemandAddOn(self.WINDOW_ADDONS[name]) then
		return nil
	end
	-- HelpFrame and NoteCleanupWizard predate the module registry and live on BFL.
	return self.Modules[name] or self[name]
end

function BFL:IsWindowAvailable(name)
	return self:IsOnDemandAddOnAvailable(self.WINDOW_ADDONS[name])
end

function BFL.ShowIconSelector(owner, initialIcon, callback, options)
	local selector = BFL:GetWindow("IconSelector")
	if selector then
		return selector:Show(owner, initialIcon, callback, options)
	end
end

-- Each companion is tried once, so a disabled one is not retried on every ADDON_LOADED.
function BFL:LoadSkinCompanions()
	for _, companion in ipairs(skinCompanions) do
		if not companion.attempted and companion.isHostLoaded() then
			companion.attempted = true
			self:LoadOnDemandAddOn(companion.addon)
		end
	end
end

-- 12.0.0+ Secret Values compatibility
-- Check if a value is a "secret" (cannot be inspected, compared, or iterated by tainted code)
-- Returns false on Classic and pre-12.0 clients where issecretvalue does not exist
function BFL:IsSecret(value)
	return IsSecretValue(value)
end

function BFL:IsPendingRaidRosterName(name)
	if self:IsSecret(name) or type(name) ~= "string" or name == "" then
		return true
	end
	local unknownName = UNKNOWN or "Unknown"
	return name == unknownName or name == UNKNOWNOBJECT or name == "Unknown"
end

-- Get a safe (non-secret) account name for string operations.
-- Returns battleTag if accountName is a kString secret, otherwise accountName.
-- Falls back to battleTag or "Unknown" if accountName is nil.
-- NOTE: Must check issecretvalue() BEFORE any boolean test on accountName,
-- because `if secret then` itself throws an error on 12.0.0+ secret values.
function BFL:GetSafeAccountName(accountName, battleTag)
	if self:IsSecret(accountName) then
		return battleTag or "Unknown"
	end
	if accountName then
		return accountName
	end
	return battleTag or "Unknown"
end

-- Safe tostring() that handles kString secret values.
-- Returns "<kString>" if value is secret, otherwise tostring(value).
function BFL:SafeToString(value)
	if self:IsSecret(value) then
		return "<kString>"
	end
	return tostring(value)
end

function BFL:ShowWhisperRestrictionError()
	local reason = self.GetAgeVerificationRestrictionTooltip
		and self.GetAgeVerificationRestrictionTooltip()
	if reason and UIErrorsFrame and UIErrorsFrame.AddExternalErrorMessage then
		UIErrorsFrame:AddExternalErrorMessage(reason)
	end
	return reason
end

function BFL:SecureOpenChat(msg)
	if not msg then return end
	local func = ChatFrameUtil and ChatFrameUtil.OpenChat or ChatFrame_OpenChat
	if not func then return end
	if BFL.HasSecretValues and securecallfunction then
		securecallfunction(func, msg)
	else
		func(msg)
	end
end

-- Secure SetItemRef for 12.0.0+ taint prevention.
function BFL:SecureSetItemRef(link, text, button)
	if not link then return end
	if BFL.HasSecretValues and securecallfunction then
		securecallfunction(SetItemRef, link, text, button)
	else
		SetItemRef(link, text, button)
	end
end

-- Count table entries (for non-sequential tables)
function BFL:TableCount(tbl)
	if not tbl then
		return 0
	end
	local count = 0
	for _ in pairs(tbl) do
		count = count + 1
	end
	return count
end

--------------------------------------------------------------------------
-- Event Callback System
--------------------------------------------------------------------------
-- Allows modules to register callbacks for specific events
-- This decouples event handling from the main UI file
--------------------------------------------------------------------------

-- Core event frame (must be defined before RegisterEventCallback)
local eventFrame = CreateFrame("Frame")

-- Register a callback for an event
-- @param event: The event name (e.g., "FRIENDLIST_UPDATE")
-- @param callback: Function to call when event fires
-- @param priority: Optional priority (lower = called first), default 50
-- @param gate: Optional shared state table; callback only runs while gate.active is true
function BFL:RegisterEventCallback(event, callback, priority, gate)
	priority = priority or 50
	if not self.EventCallbacks[event] then
		local registerEvent = self.Compat and self.Compat.RegisterEvent or eventFrame.RegisterEvent
		local ok, registered = pcall(registerEvent, eventFrame, event)
		if not ok or registered == false then
			return false
		end
		self.EventCallbacks[event] = {}
	end
	table.insert(self.EventCallbacks[event], {
		callback = callback,
		priority = priority,
		gate = gate,
	})
	-- Sort by priority
	table.sort(self.EventCallbacks[event], function(a, b)
		return a.priority < b.priority
	end)
end

-- Fire all callbacks for an event
-- @param event: The event name
-- @param ...: Event arguments
function BFL:FireEventCallbacks(event, ...)
	if not self.EventCallbacks[event] then
		return
	end

	-- Special handling for FRIENDLIST_UPDATE to prevent "script ran too long" errors
	-- This event can fire multiple times rapidly and trigger heavy processing in multiple modules
	if event == "FRIENDLIST_UPDATE" then
		-- Fast path: Until BNet data is fully loaded (battleTags available),
		-- bypass debounce for instant population on login/reload.
		-- Once data is ready, switch to debounced mode for burst protection.
		local FriendsList = self:GetModule("FriendsList")
		-- Record the event before it enters the debounce queue.
		if FriendsList and FriendsList.InvalidateReopenRoster then FriendsList:InvalidateReopenRoster() end
		local bnetReady = FriendsList and FriendsList.bnetDataReady

		if not bnetReady then
			-- Immediate execution for initial data population (login/reload)
			-- Cancel any pending debounce timer from a previous rapid fire
			if self.pendingUpdateTicker then
				self.pendingUpdateTicker:Cancel()
				self.pendingUpdateTicker = nil
			end
			self.pendingWoWFriendAddition = nil
			if self.callbackTicker then
				self.callbackTicker:Cancel()
				self.callbackTicker = nil
			end

			local callbacks = self.EventCallbacks[event]
			if callbacks then
				for _, entry in ipairs(callbacks) do
					if entry and entry.callback and (not entry.gate or entry.gate.active == true) then
						local success, err = pcall(entry.callback)
						if not success then
							BFL:DebugPrint("|cffff0000BFL Error in FRIENDLIST_UPDATE callback:|r " .. tostring(err))
						end
					end
				end
			end
			return
		end

		-- A confirmed addition can wait one frame; status bursts still use the debounce.
		if self.pendingWoWFriendAddition then
			return
		end
		local friendAdded = FriendsList:HasWoWFriendListGrown()
		if self.pendingUpdateTicker then
			self.pendingUpdateTicker:Cancel()
		end

		self.pendingWoWFriendAddition = friendAdded
		self.pendingUpdateTicker = C_Timer.NewTimer(friendAdded and 0 or 0.2, function()
			self.pendingUpdateTicker = nil
			self.pendingWoWFriendAddition = nil

			-- Cancel any previously running callback ticker to prevent double execution
			if self.callbackTicker then
				self.callbackTicker:Cancel()
				self.callbackTicker = nil
			end

			-- Run all callbacks immediately (staggering is unnecessary with only a few callbacks)
			local callbacks = self.EventCallbacks[event]
			if callbacks then
				for _, entry in ipairs(callbacks) do
					if entry and entry.callback and (not entry.gate or entry.gate.active == true) then
						local success, err = pcall(entry.callback)
						if not success then
							BFL:DebugPrint("|cffff0000BFL Error in FRIENDLIST_UPDATE callback:|r " .. tostring(err))
						end
					end
				end
			end
		end)
		return
	end

	for _, entry in ipairs(self.EventCallbacks[event]) do
		if not entry.gate or entry.gate.active == true then
			entry.callback(...)
		end
	end
end

-- Normalize a WoW friend identity. Traditional clients append the realm;
-- regional-unique-name clients preserve the full first-name/surname identity.
-- @param name: Friend name from API (e.g., "Name" or "Name-Realm")
-- @return: Normalized identity (e.g., "Name-Realm" or Forever's full name)
function BFL:NormalizeWoWFriendName(name, playerRealm)
	if self.NormalizePlayerIdentityName then
		return self.NormalizePlayerIdentityName(name, nil, playerRealm)
	end
	if not name or name == "" then
		return nil
	end

	-- If name already contains realm separator, it's already normalized
	if string.find(name, "-") then
		return name
	end

	-- Name has no realm - append current player's realm
	-- Using GetNormalizedRealmName() which returns the connected realm name
	-- Optimization: Allow passing playerRealm to avoid repeated API calls in loops
	local realm = playerRealm or GetNormalizedRealmName()
	if realm and realm ~= "" then
		return name .. "-" .. realm
	end

	-- Fallback: return name as-is if we can't determine realm
	return name
end

-- Get display name for WoW friend (strips realm if it matches player's realm)
-- Database always stores "Name-Realm" format for consistency
-- Display shows "Name" for same realm, "Name-Realm" for different realms
-- @param fullName: The normalized name from database (e.g., "Renzai-Blackhand")
-- @return: Display name ("Renzai" if same realm, "Renzai-Blackhand" if different)
function BFL:GetWoWFriendDisplayName(fullName)
	if not fullName or fullName == "" then
		return fullName
	end
	if self.AreRegionalUniqueNamesEnabled and self.AreRegionalUniqueNamesEnabled() then
		return fullName
	end

	-- Split name and realm
	local name, realm = strsplit("-", fullName, 2)
	if not realm then
		-- No realm separator found, return as-is
		return fullName
	end

	-- Check if realm matches player's realm
	local playerRealm = GetNormalizedRealmName()
	if realm == playerRealm then
		-- Same realm: return name only
		return name
	else
		-- Different realm: return full "Name-Realm"
		return fullName
	end
end

--------------------------------------------------------------------------
-- Accent / Diacritics Normalization (Fuzzy Search)
--------------------------------------------------------------------------
-- Maps accented UTF-8 characters to their ASCII base form.
-- Used for accent-insensitive search so that "Hayato" matches "Hâyato".
-- WoW character names commonly use Latin Extended-A/B and Latin-1 Supplement
-- accented characters. We map each known multi-byte UTF-8 sequence to its
-- base ASCII character. The table is built once at load time.

do
	-- Map of accented character -> base ASCII character
	-- Covers Latin-1 Supplement (U+00C0-U+00FF) and Latin Extended-A (U+0100-U+017F)
	local ACCENT_MAP = {
		-- Uppercase Latin-1 Supplement
		["\195\128"] = "a", -- À
		["\195\129"] = "a", -- Á
		["\195\130"] = "a", -- Â
		["\195\131"] = "a", -- Ã
		["\195\132"] = "a", -- Ä
		["\195\133"] = "a", -- Å
		["\195\134"] = "ae", -- Æ
		["\195\135"] = "c", -- Ç
		["\195\136"] = "e", -- È
		["\195\137"] = "e", -- É
		["\195\138"] = "e", -- Ê
		["\195\139"] = "e", -- Ë
		["\195\140"] = "i", -- Ì
		["\195\141"] = "i", -- Í
		["\195\142"] = "i", -- Î
		["\195\143"] = "i", -- Ï
		["\195\144"] = "d", -- Ð
		["\195\145"] = "n", -- Ñ
		["\195\146"] = "o", -- Ò
		["\195\147"] = "o", -- Ó
		["\195\148"] = "o", -- Ô
		["\195\149"] = "o", -- Õ
		["\195\150"] = "o", -- Ö
		["\195\152"] = "o", -- Ø
		["\195\153"] = "u", -- Ù
		["\195\154"] = "u", -- Ú
		["\195\155"] = "u", -- Û
		["\195\156"] = "u", -- Ü
		["\195\157"] = "y", -- Ý
		["\195\158"] = "th", -- Þ
		["\195\159"] = "ss", -- ß
		-- Lowercase Latin-1 Supplement
		["\195\160"] = "a", -- à
		["\195\161"] = "a", -- á
		["\195\162"] = "a", -- â
		["\195\163"] = "a", -- ã
		["\195\164"] = "a", -- ä
		["\195\165"] = "a", -- å
		["\195\166"] = "ae", -- æ
		["\195\167"] = "c", -- ç
		["\195\168"] = "e", -- è
		["\195\169"] = "e", -- é
		["\195\170"] = "e", -- ê
		["\195\171"] = "e", -- ë
		["\195\172"] = "i", -- ì
		["\195\173"] = "i", -- í
		["\195\174"] = "i", -- î
		["\195\175"] = "i", -- ï
		["\195\176"] = "d", -- ð
		["\195\177"] = "n", -- ñ
		["\195\178"] = "o", -- ò
		["\195\179"] = "o", -- ó
		["\195\180"] = "o", -- ô
		["\195\181"] = "o", -- õ
		["\195\182"] = "o", -- ö
		["\195\184"] = "o", -- ø
		["\195\185"] = "u", -- ù
		["\195\186"] = "u", -- ú
		["\195\187"] = "u", -- û
		["\195\188"] = "u", -- ü
		["\195\189"] = "y", -- ý
		["\195\190"] = "th", -- þ
		["\195\191"] = "y", -- ÿ
		-- Latin Extended-A (U+0100-U+017F) - common in WoW names
		["\196\128"] = "a", -- Ā
		["\196\129"] = "a", -- ā
		["\196\130"] = "a", -- Ă
		["\196\131"] = "a", -- ă
		["\196\132"] = "a", -- Ą
		["\196\133"] = "a", -- ą
		["\196\134"] = "c", -- Ć
		["\196\135"] = "c", -- ć
		["\196\136"] = "c", -- Ĉ
		["\196\137"] = "c", -- ĉ
		["\196\138"] = "c", -- Ċ
		["\196\139"] = "c", -- ċ
		["\196\140"] = "c", -- Č
		["\196\141"] = "c", -- č
		["\196\142"] = "d", -- Ď
		["\196\143"] = "d", -- ď
		["\196\144"] = "d", -- Đ
		["\196\145"] = "d", -- đ
		["\196\146"] = "e", -- Ē
		["\196\147"] = "e", -- ē
		["\196\148"] = "e", -- Ĕ
		["\196\149"] = "e", -- ĕ
		["\196\150"] = "e", -- Ė
		["\196\151"] = "e", -- ė
		["\196\152"] = "e", -- Ę
		["\196\153"] = "e", -- ę
		["\196\154"] = "e", -- Ě
		["\196\155"] = "e", -- ě
		["\196\156"] = "g", -- Ĝ
		["\196\157"] = "g", -- ĝ
		["\196\158"] = "g", -- Ğ
		["\196\159"] = "g", -- ğ
		["\196\160"] = "g", -- Ġ
		["\196\161"] = "g", -- ġ
		["\196\162"] = "g", -- Ģ
		["\196\163"] = "g", -- ģ
		["\196\164"] = "h", -- Ĥ
		["\196\165"] = "h", -- ĥ
		["\196\166"] = "h", -- Ħ
		["\196\167"] = "h", -- ħ
		["\196\168"] = "i", -- Ĩ
		["\196\169"] = "i", -- ĩ
		["\196\170"] = "i", -- Ī
		["\196\171"] = "i", -- ī
		["\196\172"] = "i", -- Ĭ
		["\196\173"] = "i", -- ĭ
		["\196\174"] = "i", -- Į
		["\196\175"] = "i", -- į
		["\196\176"] = "i", -- İ
		["\196\177"] = "i", -- ı
		["\196\180"] = "j", -- Ĵ
		["\196\181"] = "j", -- ĵ
		["\196\182"] = "k", -- Ķ
		["\196\183"] = "k", -- ķ
		["\196\185"] = "l", -- Ĺ
		["\196\186"] = "l", -- ĺ
		["\196\187"] = "l", -- Ļ
		["\196\188"] = "l", -- ļ
		["\196\189"] = "l", -- Ľ
		["\196\190"] = "l", -- ľ
		["\196\191"] = "l", -- Ŀ
		["\197\128"] = "l", -- ŀ
		["\197\129"] = "l", -- Ł
		["\197\130"] = "l", -- ł
		["\197\131"] = "n", -- Ń
		["\197\132"] = "n", -- ń
		["\197\133"] = "n", -- Ņ
		["\197\134"] = "n", -- ņ
		["\197\135"] = "n", -- Ň
		["\197\136"] = "n", -- ň
		["\197\137"] = "n", -- ŉ
		["\197\138"] = "n", -- Ŋ
		["\197\139"] = "n", -- ŋ
		["\197\140"] = "o", -- Ō
		["\197\141"] = "o", -- ō
		["\197\142"] = "o", -- Ŏ
		["\197\143"] = "o", -- ŏ
		["\197\144"] = "o", -- Ő
		["\197\145"] = "o", -- ő
		["\197\146"] = "oe", -- Œ
		["\197\147"] = "oe", -- œ
		["\197\148"] = "r", -- Ŕ
		["\197\149"] = "r", -- ŕ
		["\197\150"] = "r", -- Ŗ
		["\197\151"] = "r", -- ŗ
		["\197\152"] = "r", -- Ř
		["\197\153"] = "r", -- ř
		["\197\154"] = "s", -- Ś
		["\197\155"] = "s", -- ś
		["\197\156"] = "s", -- Ŝ
		["\197\157"] = "s", -- ŝ
		["\197\158"] = "s", -- Ş
		["\197\159"] = "s", -- ş
		["\197\160"] = "s", -- Š
		["\197\161"] = "s", -- š
		["\197\162"] = "t", -- Ţ
		["\197\163"] = "t", -- ţ
		["\197\164"] = "t", -- Ť
		["\197\165"] = "t", -- ť
		["\197\166"] = "t", -- Ŧ
		["\197\167"] = "t", -- ŧ
		["\197\168"] = "u", -- Ũ
		["\197\169"] = "u", -- ũ
		["\197\170"] = "u", -- Ū
		["\197\171"] = "u", -- ū
		["\197\172"] = "u", -- Ŭ
		["\197\173"] = "u", -- ŭ
		["\197\174"] = "u", -- Ů
		["\197\175"] = "u", -- ů
		["\197\176"] = "u", -- Ű
		["\197\177"] = "u", -- ű
		["\197\178"] = "u", -- Ų
		["\197\179"] = "u", -- ų
		["\197\180"] = "w", -- Ŵ
		["\197\181"] = "w", -- ŵ
		["\197\182"] = "y", -- Ŷ
		["\197\183"] = "y", -- ŷ
		["\197\184"] = "y", -- Ÿ
		["\197\185"] = "z", -- Ź
		["\197\186"] = "z", -- ź
		["\197\187"] = "z", -- Ż
		["\197\188"] = "z", -- ż
		["\197\189"] = "z", -- Ž
		["\197\190"] = "z", -- ž
	}

	-- Build a gsub pattern that matches any 2-byte UTF-8 sequence in our map
	-- UTF-8 2-byte: first byte 0xC0-0xDF (\195-\197 for our range), second byte 0x80-0xBF
	local UTF8_ACCENT_PATTERN = "[\195-\197][\128-\191]"

	--- Strip accents/diacritics from a string, returning a plain ASCII-lowercase version.
	-- Both the search term and the target text should be normalized before comparison.
	-- @param text string The input text (may contain accented characters)
	-- @return string The normalized lowercase string with accents replaced by base characters
	function BFL:StripAccents(text)
		if not text or text == "" then
			return text
		end
		-- Replace accented characters with their base form, then lowercase
		local result = text:gsub(UTF8_ACCENT_PATTERN, function(char)
			return ACCENT_MAP[char] or char
		end)
		return result:lower()
	end
end

-- Force immediate refresh of the friends list display
-- This bypasses the normal update throttling and immediately rebuilds and renders the display
-- Can be called from any module to ensure instant visual updates (e.g., after mock data changes)
-- Also clears any pending updates to prevent race conditions with collapse/expand actions
function BFL:ForceRefreshFriendsList(allowRosterReuse)
	local FriendsList = self:GetModule("FriendsList")
	if FriendsList and FriendsList.UpdateFontCache then
		-- Keep font changes available for the deferred render.
		FriendsList:UpdateFontCache()
	end
	if FriendsList and not FriendsList:DeferRosterRefreshForOtherView() then
		local reuseRoster = allowRosterReuse == true and FriendsList:CanReuseRosterOnOpen()
		if not reuseRoster and FriendsList.CancelScheduledRefresh then
			FriendsList:CancelScheduledRefresh()
		end

		if reuseRoster then
			FriendsList:RenderReusedRoster()
		else
			-- A forced refresh supersedes the queued refresh.
			FriendsList:ClearPendingUpdate()
			FriendsList:UpdateFriendsList()
		end
	end

	-- Refresh WhoFrame font cache if loaded
	local WhoFrame = self:GetModule("WhoFrame")
	if WhoFrame then
		WhoFrame:InvalidateFontCache()
		-- If WhoFrame is visible, trigger update
		if BetterFriendsFrame and BetterFriendsFrame.WhoFrame and BetterFriendsFrame.WhoFrame:IsShown() then
			if _G.BetterWhoFrame_Update then
				_G.BetterWhoFrame_Update(true)
			end
		end
	end

	-- Refresh RaidFrame if loaded and visible
	local RaidFrame = self:GetModule("RaidFrame")
	if RaidFrame and BetterFriendsFrame and BetterFriendsFrame.RaidFrame and BetterFriendsFrame.RaidFrame:IsShown() then
		RaidFrame:UpdateGroupLayout()
	end

	-- Refresh QuickFilter Dropdown (if it exists)
	-- This ensures the dropdown icon updates when filter changes externally (e.g. via Broker)
	local QuickFilters = self:GetModule("QuickFilters")
	if
		QuickFilters
		and BetterFriendsFrame
		and BetterFriendsFrame.FriendsTabHeader
		and BetterFriendsFrame.FriendsTabHeader.QuickFilterDropdown
	then
		QuickFilters:RefreshDropdown(BetterFriendsFrame.FriendsTabHeader.QuickFilterDropdown)
	end
end

function BFL:ScheduleFriendsListRefresh(reason, delay, ignoreVisibility)
	local FriendsList = self:GetModule("FriendsList")
	if FriendsList and FriendsList.ScheduleRefresh then
		FriendsList:ScheduleRefresh(reason, delay, ignoreVisibility)
	elseif self.ForceRefreshFriendsList then
		self:ForceRefreshFriendsList()
	end
end

-- Register initial events
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:RegisterEvent("UPDATE_BINDINGS")
pcall(eventFrame.RegisterEvent, eventFrame, "BINDINGS_LOADED")
pcall(eventFrame.RegisterEvent, eventFrame, "ADDONS_UNLOADING")

-- Event handler
eventFrame:SetScript("OnEvent", function(self, event, ...)
	if event == "ADDON_LOADED" then
		local addonName = ...
		if addonName == ADDON_NAME then
			-- Get version dynamically from TOC file
			BFL.VERSION = C_AddOns.GetAddOnMetadata("BetterFriendlist", "Version") or "Unknown"

			-- Link Localization
			BFL.L = _G["BFL_L"]
			BFL:UpdateBindingGlobals()

			-- Initialize database
			local DB = BFL:GetModule("DB")
			if DB then
				DB:Initialize()
			end

			-- Load debug flag from DB
			if BetterFriendlistDB then
				BFL.debugPrintEnabled = BetterFriendlistDB.debugPrintEnabled or false
			end

			-- A release install must also recover a profile last saved in QA preview mode.
			local previewBackup = BetterFriendlistDB and BetterFriendlistDB.previewBackup
			if previewBackup then
				BetterFriendlistDB.groupOrder = previewBackup.groupOrder
				BetterFriendlistDB.friendGroups = previewBackup.friendGroups
				BetterFriendlistDB.previewBackup = nil
			end
			BFL:FinalizeLocales()

			-- Detect optional features (version-specific APIs)
			DetectOptionalFeatures()
			EnsureSeparateClassicGuildWindow()

			-- Hosts that loaded first get their skin before init, so it initializes with the other modules.
			BFL:LoadSkinCompanions()
			BFL:LoadBuiltinSkin()
			if BetterFriendlistDB and (BetterFriendlistDB.brokerEnabled or BetterFriendlistDB.guildBrokerEnabled) then
				BFL:LoadOnDemandAddOn(BFL.BROKERS_ADDON)
			end

			-- Initialize all modules
			for name, module in pairs(BFL.Modules) do
				if name ~= "DB" and module.Initialize then
					module:Initialize()
				end
			end
			BFL.modulesInitialized = true

			-- Best Practice: Register LibSharedMedia callbacks (modern approach)
			-- Ensures fonts update immediately if a new font is registered (e.g. by another addon)
			local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
			if LSM then
				local function OnMediaUpdate(event, mediaType, key)
					if mediaType == LSM.MediaType.FONT then
						if BFL.ForceRefreshFriendsList then
							BFL:ForceRefreshFriendsList()
						end
					end
				end
				LSM.RegisterCallback("BetterFriendlist", "LibSharedMedia_Registered", OnMediaUpdate)
				LSM.RegisterCallback("BetterFriendlist", "LibSharedMedia_SetGlobal", OnMediaUpdate)
			end

			-- Version-aware success message
			local standardGameType = BFL:GetGameTypeStandardState()
			local versionSuffix = (BFL.IsMainline and standardGameType == false and " (WoW Forever)")
				or (BFL.IsMidnight and " (Midnight)")
				or (BFL.IsClassicEra and " (Classic Era)")
				or (BFL.IsMoPClassic and " (MoP Classic)")
				or (BFL.IsCataClassic and " (Cata Classic)")
				or (BFL.IsWrathClassic and " (Wrath Classic)")
				or (BFL.IsTBCClassic and " (TBC Classic)")
				or (BFL.IsMainline and " (Mainline)")
				or ""

			-- Check if welcome message is enabled (default: true)
			local showWelcome = true
			if BetterFriendlistDB and BetterFriendlistDB.showWelcomeMessage ~= nil then
				showWelcome = BetterFriendlistDB.showWelcomeMessage
			end

			if showWelcome then
				DEFAULT_CHAT_FRAME:AddMessage(BFL:GetWelcomeMessage(versionSuffix), 1, 1, 1)
			end

			BFL:InstallFriendsFrameRedirects()
			BFL:InstallBetterFriendsFrameEscapeHandler()
		elseif addonName == "Blizzard_FriendsFrame" then
			EnsureSeparateClassicGuildWindow()
			BFL:InstallFriendsFrameRedirects()
		elseif not addonName:find("BetterFriendlist", 1, true) then
			-- Our own companions are skipped: they load nested inside LoadSkinCompanions.
			BFL:LoadSkinCompanions()
		end
	elseif event == "PLAYER_LOGIN" then
		-- Check for native event callbacks (12.0.0+)
		if eventFrame.RegisterEventCallback then
			BFL.UseNativeCallbacks = true
			-- BFL:DebugPrint("|cff00ff00[BFL]|r Using native Frame:RegisterEventCallback (12.0.0+)")
		end

		EnsureSeparateClassicGuildWindow()
		BFL:InstallSocialKeybindOverride()
		if BFL.bindingsLoaded then
			BFL:MigrateSocialKeybindToNativeBinding()
		end
		BFL:InstallFriendsFrameRedirects()
		BFL:InstallBetterFriendsFrameEscapeHandler()

		-- Late initialization for modules that need PLAYER_LOGIN
		BFL.playerLoggedIn = true
		for name, module in pairs(BFL.Modules) do
			if module.OnPlayerLogin then
				module:OnPlayerLogin()
			end
		end

		-- Trigger a silent FriendsFrame:Show() so addons that defer their hook
		-- registration to FriendsFrame:OnShow (e.g. ArchonTooltip) get initialized.
		-- IMPORTANT: Deferred to next frame so ALL PLAYER_LOGIN handlers finish first.
		-- ArchonTooltip deliberately hooks FriendsTooltip:Show AFTER RaiderIO (so RaiderIO
		-- sets GameTooltip owner first, then ArchonTooltip appends). If we trigger
		-- FriendsFrame:Show() synchronously during PLAYER_LOGIN, ArchonTooltip registers
		-- before RaiderIO (which also initializes during PLAYER_LOGIN), reversing the
		-- intended hook order and causing ArchonTooltip content to be wiped by RaiderIO.
		-- Only do this on pre-secret-value Retail clients. Classic Era/SoD treats
		-- this login-time addon Show as protected and reports ADDON_ACTION_BLOCKED.
		-- Retail tooltip-hook compatibility is the only remaining caller that needs it.
		if FriendsFrame and BFL.IsRetail and not BFL.HasSecretValues then
			C_Timer.After(0, function()
				BFL._suppressFriendsFrameRedirect = true
				FriendsFrame:SetAlpha(0)
				FriendsFrame:Show()
				C_Timer.After(0, function()
					FriendsFrame:Hide()
					FriendsFrame:SetAlpha(1)
					BFL._suppressFriendsFrameRedirect = nil
				end)
			end)
		end
	elseif event == "PLAYER_ENTERING_WORLD" then
		if BFL.IsForever and not BFL.foreverBindingGlobalsReady then
			-- Timers run after all PLAYER_ENTERING_WORLD handlers, including
			-- Forever's protected Group Finder bootstrap.
			C_Timer.After(0, function()
				BFL.foreverBindingGlobalsReady = true
				BFL:UpdateBindingGlobals()
			end)
		end
	elseif event == "PLAYER_REGEN_ENABLED" then
		if BFL.pendingBetterFriendsFrameEscapeHandlerInstall then
			BFL:InstallBetterFriendsFrameEscapeHandler()
		end
		BFL:RestoreLocalEscapeHandlersAfterCombat()
		if BFL.pendingBlizzardFriendsFrameHide then
			BFL:HideBlizzardFriendsFrameForRedirect()
		end
		if BFL.pendingSocialKeybindOverride then
			BFL:InstallSocialKeybindOverride()
		end
		if BFL.pendingSocialKeybindMigration then
			BFL.pendingSocialKeybindMigration = nil
			BFL:MigrateSocialKeybindToNativeBinding()
		end
	elseif event == "UPDATE_BINDINGS" then
		BFL:InstallSocialKeybindOverride()
	elseif event == "BINDINGS_LOADED" then
		BFL.bindingsLoaded = true
		BFL:MigrateSocialKeybindToNativeBinding()
	elseif event == "ADDONS_UNLOADING" then
		BFL:RestoreMigratedSocialKeybindsForAddonDisable()
	end

	-- Fire event callbacks for all events
	BFL:FireEventCallbacks(event, ...)

	-- Update Portrait Visibility on Login
	if event == "PLAYER_LOGIN" then
		-- Hook OnShow to ensure portrait visibility persists despite template resets
		-- ButtonFrameTemplate can reset portrait visibility on show, so we re-apply our rules every time
		if BetterFriendsFrame then
			BetterFriendsFrame:HookScript("OnShow", function()
				BFL:UpdatePortraitVisibility("OnShow")
			end)
		end

		-- Initial update
		BFL:UpdatePortraitVisibility("PLAYER_LOGIN")
	end
end)

-- Expose namespace globally for backward compatibility
_G.BetterFriendlist = BFL

--------------------------------------------------------------------------
-- Shared Helper: GetDragGhost
--------------------------------------------------------------------------
-- Reusable ghost frame for drag operations (friend list, raid frame, settings)
local DragGhost = nil
function BFL:GetDragGhost()
	if not DragGhost then
		DragGhost = CreateFrame("Frame", nil, UIParent)
		DragGhost:SetFrameStrata("TOOLTIP")
		DragGhost:EnableMouse(false) -- Ensure ghost doesn't block mouse events
		DragGhost.bg = DragGhost:CreateTexture(nil, "BACKGROUND")
		DragGhost.bg:SetAllPoints()
		DragGhost.bg:SetColorTexture(0.15, 0.15, 0.15, 0.9)

		-- Color Strip
		DragGhost.stripe = DragGhost:CreateTexture(nil, "ARTWORK")
		DragGhost.stripe:SetPoint("TOPLEFT")
		DragGhost.stripe:SetPoint("BOTTOMLEFT")
		DragGhost.stripe:SetWidth(6)

		DragGhost.text = DragGhost:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormal")
		DragGhost.text:SetPoint("CENTER", 3, 0) -- Slight offset for stripe
	end
	return DragGhost
end

--------------------------------------------------------------------------
-- Slash Commands
--------------------------------------------------------------------------

-- Main slash command handler
SLASH_BETTERFRIENDLIST1 = "/bfl"
SlashCmdList["BETTERFRIENDLIST"] = function(msg)
	msg = msg:lower():trim()

	-- Toggle frame (no parameters)
	if msg == "" then
		if _G.ToggleBetterFriendsFrame then
			_G.ToggleBetterFriendsFrame()
		else
			print("|cffff0000BetterFriendlist:|r Frame not loaded yet")
		end
		return
	end

	-- Debug print toggle
	if msg == "debug" then
		BFL:ToggleDebugPrint()

	elseif BFL.TitleFriendNotes and BFL.TitleFriendNotes:IsSupported() and msg == "titlefriendnotes off" then
		BFL.TitleFriendNotes:SetEnabled(false)
	elseif BFL.TitleFriendNotes and BFL.TitleFriendNotes:IsSupported() and msg == "titlefriendnotes on" then
		BFL.TitleFriendNotes:SetEnabled(true)

	-- Discord Popup
	elseif msg == "discord" then
		local Changelog = BFL:GetModule("Changelog")
		if Changelog then
			Changelog:ShowDiscordPopup()
		else
			print(
				"|cffff0000BetterFriendlist:|r " .. (BFL.L.CORE_CHANGELOG_NOT_LOADED or "Changelog module not loaded")
			)
		end

	-- Legacy commands (from old BetterFriendlist.lua slash handler)
	elseif msg == "show" or msg == "hide" or msg == "toggle" then
		local Settings = BFL:GetModule("Settings")
		local DB = BFL:GetModule("DB")
		if Settings and DB then
			local enabled = msg == "show" or (msg == "toggle" and not DB:Get("showBlizzardOption", false))
			Settings:OnShowBlizzardOptionChanged(enabled, true)
		end

	-- Settings
	elseif msg == "settings" or msg == "config" or msg == "options" then
		local Settings = BFL:GetModule("Settings")
		if Settings then
			Settings:Show()
		else
			print("|cffff0000BetterFriendlist:|r " .. BFL.L.CORE_SETTINGS_NOT_LOADED)
		end
	elseif msg == "settingspreview" or msg == "settingslegacy" or msg == "legacysettings" then
		local Settings = BFL:GetModule("Settings")
		if Settings and Settings.ShowLegacy then
			Settings:ShowLegacy()
		else
			print("|cffff0000BetterFriendlist:|r " .. BFL.L.CORE_SETTINGS_NOT_LOADED)
		end
	elseif msg == "settingshint" then
		local Settings = BFL:GetModule("Settings")
		if Settings then Settings:ResetRedesignHintForReload() end
	elseif msg == "testnewflags" then
		BFL:LoadOnDemandAddOn(BFL.OPTIONS_ADDON)
		local flags = BFL:GetModule("SettingsNewFlags")
		if flags then flags:ResetCurrentReadState() end
	elseif msg:match("^forcemodern") then
		local argument = msg:match("^forcemodern%s*(%S*)") or ""
		local FriendsUI = BFL:GetModule("FriendsUI")
		local function Reply(text)
			if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
				DEFAULT_CHAT_FRAME:AddMessage(text)
			end
		end
		if not BFL.IsRetail then
			Reply("|cffff0000BetterFriendlist:|r " .. BFL.L.CORE_FORCE_MODERN_RETAIL_ONLY)
		elseif not FriendsUI then
			Reply("|cffff0000BetterFriendlist:|r " .. BFL.L.CORE_SETTINGS_NOT_LOADED)
		elseif argument == "on" then
			FriendsUI:SetModernForceEnabled(true)
			Reply("|cff00ff00BetterFriendlist:|r " .. BFL.L.CORE_FORCE_MODERN_ENABLED)
		elseif argument == "off" then
			FriendsUI:SetModernForceEnabled(false)
			Reply("|cff00ff00BetterFriendlist:|r " .. BFL.L.CORE_FORCE_MODERN_DISABLED)
		elseif argument == "status" then
			local enabledText = BFL.L.STATUS_ENABLED or "Enabled"
			local disabledText = BFL.L.STATUS_DISABLED or "Disabled"
			local effectiveStyle = FriendsUI:GetEffectiveStyle() == "modern"
				and BFL.L.SETTINGS_FRIENDS_UI_STYLE_MODERN
				or BFL.L.SETTINGS_FRIENDS_UI_STYLE_LEGACY
			Reply(string.format(
				BFL.L.CORE_FORCE_MODERN_STATUS,
				FriendsUI:IsModernForceEnabled() and enabledText or disabledText,
				FriendsUI:IsSocialUIEnabled() and enabledText or disabledText,
				effectiveStyle
			))
		else
			Reply("|cffffcc00BetterFriendlist:|r " .. BFL.L.CORE_FORCE_MODERN_USAGE)
		end

	-- ==========================================
	-- Preview Mode Commands (for screenshots)
	-- ==========================================
	elseif BFL.IsQABuild and msg:match("^preview") then
		BFL:LoadOnDemandAddOn(BFL.DEVTOOLS_ADDON)
		local PreviewMode = BFL:GetModule("PreviewMode")
		if PreviewMode then
			local fullArgs = msg:match("^preview%s*(.*)") or ""
			PreviewMode:HandleCommand(fullArgs)
		else
			print("|cffff0000BetterFriendlist:|r " .. BFL.L.CORE_PREVIEW_MODE_NOT_LOADED)
		end

	-- ==========================================
	-- Test Suite Commands (for QA/Development)
	-- ==========================================
	elseif BFL.IsQABuild and (msg == "test" or msg:match("^test%s")) then
		BFL:LoadOnDemandAddOn(BFL.DEVTOOLS_ADDON)
		local TestSuite = BFL:GetModule("TestSuite")
		if TestSuite then
			local fullArgs = msg:match("^test%s*(.*)") or ""
			TestSuite:HandleCommand(fullArgs)
		end

	-- Switch locale in QA builds, which load all translations with the test suite.
	elseif msg:match("^locale%s+") then
		local newLocale = msg:match("^locale%s+(%S+)")
		if newLocale and BFL.IsQABuild then
			BFL:SetLocale(newLocale)
		end

	-- Reset Frame Position
	elseif msg == "reset" then
		local FrameSettings = BFL:GetModule("FrameSettings")
		if FrameSettings then
			FrameSettings:ResetDefaults()
		else
			print("|cffff0000BetterFriendlist:|r FrameSettings module not loaded.")
		end

	-- Reset Changelog Version
	elseif msg == "reset_changelog" then
		local Changelog = BFL:GetModule("Changelog")
		if Changelog then
			Changelog:ResetReadState()
			print(
				"|cff00ff00BetterFriendlist:|r "
					.. (BFL.L.CHANGELOG_RESET_SUCCESS or "Changelog version reset successfully.")
			)
		end

	-- Help (or any other unrecognized command)
	elseif msg == "changelog" or msg == "changes" then
		local Settings = BFL:GetModule("Settings")
		if Settings then
			Settings:ShowChangelog()
		else
			print("|cffff0000BetterFriendlist:|r " .. BFL.L.CORE_CHANGELOG_NOT_LOADED)
		end

	-- ==========================================
	-- Debug Trace Command: /bfl trace <name>
	-- Traces a friend through the entire data pipeline to find where they get lost
	-- ==========================================
	elseif msg:match("^trace%s+") then
		local searchName = msg:match("^trace%s+(.+)")
		if not searchName or searchName == "" then
			Reply("|cffff0000BetterFriendlist Trace:|r Usage: /bfl trace <name or battletag>")
			return
		end

		searchName = searchName:lower()
		local P = function(text)
			Reply("|cff00ccff[BetterFriendlist Trace]|r " .. text)
		end

		P("=== TRACING: '" .. searchName .. "' ===")

		-- STEP 1: Check WoW API directly
		P("")
		P("|cffffcc00STEP 1: WoW API Data|r")
		local foundInAPI = false
		local matchedFriend = nil
		local matchedUID = nil

		-- Check BNet friends
		if BNGetNumFriends then
			local numBNet = BNGetNumFriends()
			P("  BNet friends total: " .. tostring(numBNet))
			for i = 1, numBNet do
				local info = C_BattleNet.GetFriendAccountInfo(i)
				if info then
					local nameMatch = (
						info.accountName
						and not BFL:IsSecret(info.accountName)
						and info.accountName:lower():find(searchName, 1, true)
					)
						or (info.battleTag and info.battleTag:lower():find(searchName, 1, true))
						or (
							info.gameAccountInfo
							and info.gameAccountInfo.characterName
							and info.gameAccountInfo.characterName:lower():find(searchName, 1, true)
						)
					if nameMatch then
						foundInAPI = true
						local uid = info.battleTag and ("bnet_" .. info.battleTag)
							or ("bnet_" .. tostring(info.bnetAccountID))
						matchedUID = uid
						P(
							"  |cff00ff00FOUND|r BNet["
								.. i
								.. "]: "
								.. BFL:SafeToString(info.accountName)
								.. " | Tag: "
								.. tostring(info.battleTag)
								.. " | Online: "
								.. tostring(info.gameAccountInfo and info.gameAccountInfo.isOnline)
								.. " | Fav: "
								.. tostring(info.isFavorite)
						)
						P("    UID: " .. uid)
						P("    bnetAccountID: " .. tostring(info.bnetAccountID) .. " (session-only!)")
						if info.gameAccountInfo then
							P(
								"    Game: "
									.. tostring(info.gameAccountInfo.clientProgram)
									.. " | Char: "
									.. tostring(info.gameAccountInfo.characterName)
									.. " | Realm: "
									.. tostring(info.gameAccountInfo.realmName)
							)
						end
					end
				end
			end
		end

		-- Check WoW friends
		local numWoW = C_FriendList.GetNumFriends() or 0
		P("  WoW friends total: " .. tostring(numWoW))
		for i = 1, numWoW do
			local info = C_FriendList.GetFriendInfoByIndex(i)
			if info and info.name and info.name:lower():find(searchName, 1, true) then
				foundInAPI = true
				local normalized = BFL:NormalizeWoWFriendName(info.name)
				local uid = normalized and ("wow_" .. normalized) or nil
				matchedUID = uid
				P(
					"  |cff00ff00FOUND|r WoW["
						.. i
						.. "]: "
						.. tostring(info.name)
						.. " | Online: "
						.. tostring(info.connected)
						.. " | UID: "
						.. tostring(uid)
				)
			end
		end

		if not foundInAPI then
			P("  |cffff0000NOT FOUND in WoW API!|r This friend may not exist or the name doesn't match.")
		end

		-- STEP 2: Check FriendsList module data
		P("")
		P("|cffffcc00STEP 2: FriendsList Module (self.friendsList)|r")
		local FriendsList = BFL:GetModule("FriendsList")
		local foundInModule = false
		if FriendsList and FriendsList.friendsList then
			P("  friendsList count: " .. #FriendsList.friendsList)
			for idx, friend in ipairs(FriendsList.friendsList) do
				local nameMatch = false
				if friend.type == "bnet" then
					nameMatch = (friend.accountName and not BFL:IsSecret(friend.accountName) and friend.accountName:lower():find(searchName, 1, true))
						or (friend.battleTag and friend.battleTag:lower():find(searchName, 1, true))
						or (friend.characterName and friend.characterName:lower():find(searchName, 1, true))
				else
					nameMatch = (friend.name and friend.name:lower():find(searchName, 1, true))
				end
				if nameMatch then
					foundInModule = true
					matchedUID = friend.uid
					P(
						"  |cff00ff00FOUND|r ["
							.. idx
							.. "] type="
							.. tostring(friend.type)
							.. " | uid="
							.. tostring(friend.uid)
							.. " | connected="
							.. tostring(friend.connected)
							.. " | displayName="
							.. tostring(friend.displayName)
					)
				end
			end
			if not foundInModule then
				P("  |cffff0000NOT FOUND in friendsList!|r Friend exists in API but not in module data.")
			end
		else
			P("  |cffff0000FriendsList module not loaded or friendsList is nil!|r")
		end

		-- STEP 3: Check Database group membership
		P("")
		P("|cffffcc00STEP 3: Database (BetterFriendlistDB.friendGroups)|r")
		if matchedUID then
			if BetterFriendlistDB and BetterFriendlistDB.friendGroups then
				local entry = BetterFriendlistDB.friendGroups[matchedUID]
				if entry then
					P("  |cffff8800friendGroups[" .. matchedUID .. "] = {" .. table.concat(entry, ", ") .. "}|r")
					-- Check if these groups actually exist
					local Groups = BFL:GetModule("Groups")
					if Groups then
						local allGroups = Groups:GetAll()
						for _, gid in ipairs(entry) do
							local exists = allGroups[gid] ~= nil
							if exists then
								P(
									"    Group '"
										.. gid
										.. "': |cff00ff00EXISTS|r ("
										.. tostring(allGroups[gid].name)
										.. ")"
								)
							else
								P("    Group '" .. gid .. "': |cffff0000GHOST GROUP - DOES NOT EXIST!|r")
								P("    |cffff0000^^^ THIS IS THE BUG! Friend is assigned to a deleted group!|r")
							end
						end
					end
				else
					P("  |cff00ff00friendGroups[" .. matchedUID .. "] = nil|r (correctly in 'No Group')")
				end
			else
				P("  |cffff0000BetterFriendlistDB.friendGroups is nil!|r")
			end
		else
			P("  Cannot check - no UID resolved.")
			-- Dump ALL friendGroups entries that contain the search name
			if BetterFriendlistDB and BetterFriendlistDB.friendGroups then
				P("  Searching all friendGroups keys for partial match...")
				for uid, groups in pairs(BetterFriendlistDB.friendGroups) do
					if uid:lower():find(searchName, 1, true) then
						P("  |cffff8800FOUND KEY: " .. uid .. " = {" .. table.concat(groups, ", ") .. "}|r")
					end
				end
			end
		end

		-- STEP 4: Check filter state
		P("")
		P("|cffffcc00STEP 4: Current Filter State|r")
		if FriendsList then
			P("  filterMode: " .. tostring(FriendsList.filterMode))
			P("  searchText: '" .. tostring(FriendsList.searchText) .. "'")
			P("  quickFilter (DB): " .. tostring(BetterFriendlistDB and BetterFriendlistDB.quickFilter))

			-- Test PassesFilters on the matched friend
			if foundInModule then
				for _, friend in ipairs(FriendsList.friendsList) do
					local nameMatch = false
					if friend.type == "bnet" then
						nameMatch = (friend.accountName and not BFL:IsSecret(friend.accountName) and friend.accountName:lower():find(searchName, 1, true))
							or (friend.battleTag and friend.battleTag:lower():find(searchName, 1, true))
					else
						nameMatch = (friend.name and friend.name:lower():find(searchName, 1, true))
					end
					if nameMatch then
						local passes = FriendsList:PassesFilters(friend)
						P("  PassesFilters: " .. tostring(passes))
						if not passes then
							P("  |cffff0000^^^ FILTERED OUT! This is why the friend is hidden!|r")
							if FriendsList.filterMode == "online" and not friend.connected then
								P("  |cffff8800Reason: Filter is 'online' but friend is OFFLINE|r")
							end
						end
						break
					end
				end
			end
		end

		-- STEP 5: Check BuildDisplayList output
		P("")
		P("|cffffcc00STEP 5: Display List (BuildDisplayList)|r")
		if FriendsList and FriendsList.cachedDisplayList then
			local foundInDisplay = false
			local totalFriendEntries = 0
			for _, entry in ipairs(FriendsList.cachedDisplayList) do
				if entry.buttonType == 1 then -- BUTTON_TYPE_FRIEND
					totalFriendEntries = totalFriendEntries + 1
					if entry.friend and entry.friend.uid == matchedUID then
						foundInDisplay = true
						P("  |cff00ff00FOUND in display list!|r Group: " .. tostring(entry.groupId))
					end
				end
			end
			P("  Total friend entries in display list: " .. totalFriendEntries)
			if not foundInDisplay then
				P("  |cffff0000NOT in display list!|r")
			end
		else
			P("  |cffff8800No cached display list available.|r")
		end

		-- STEP 6: Check ScrollBox DataProvider
		P("")
		P("|cffffcc00STEP 6: ScrollBox DataProvider|r")
		if FriendsList and FriendsList.scrollBox then
			local provider = FriendsList.scrollBox:GetDataProvider()
			if provider then
				local foundInProvider = false
				local providerCount = 0
				for _, data in provider:Enumerate() do
					if data.buttonType == 1 and data.friend then
						providerCount = providerCount + 1
						if data.friend.uid == matchedUID then
							foundInProvider = true
							P("  |cff00ff00FOUND in DataProvider!|r Group: " .. tostring(data.groupId))
						end
					end
				end
				P("  Total friend entries in DataProvider: " .. providerCount)
				if not foundInProvider then
					P("  |cffff0000NOT in DataProvider!|r")
				end
			else
				P("  |cffff8800No DataProvider set!|r")
			end
		else
			P("  |cffff8800ScrollBox not available.|r")
		end

		-- STEP 7: Check for ghost groups in entire DB
		P("")
		P("|cffffcc00STEP 7: Ghost Group Scan (all friends)|r")
		if BetterFriendlistDB and BetterFriendlistDB.friendGroups then
			local Groups = BFL:GetModule("Groups")
			-- Use Groups.groups (ALL groups including hidden builtins) not GetAll() (which filters)
			local allGroups = Groups and Groups.groups or {}
			local ghostCount = 0
			for uid, groups in pairs(BetterFriendlistDB.friendGroups) do
				if type(groups) == "table" then
					for _, gid in ipairs(groups) do
						if not allGroups[gid] then
							ghostCount = ghostCount + 1
							P(
								"  |cffff0000GHOST:|r "
									.. uid
									.. " → group '"
									.. tostring(gid)
									.. "' (does not exist!)"
							)
						end
					end
				end
			end
			if ghostCount == 0 then
				P("  |cff00ff00No ghost groups found.|r")
			else
				P("  |cffff0000Total ghost entries: " .. ghostCount .. "|r")
				P("  |cffff8800Run /bfl fixghosts to clean up ghost group entries.|r")
			end
		end

		P("")
		P("=== TRACE COMPLETE ===")

	-- ==========================================
	-- Fix Ghost Groups Command: /bfl fixghosts
	-- Removes friendGroups entries pointing to non-existent groups
	-- ==========================================
	elseif msg == "fixghosts" then
		local P = function(text)
			Reply("|cff00ccff[BetterFriendlist Fix]|r " .. text)
		end
		local Groups = BFL:GetModule("Groups")
		-- Use Groups.groups (ALL groups including hidden builtins) not GetAll() (which filters)
		local allGroups = Groups and Groups.groups or {}

		if not BetterFriendlistDB or not BetterFriendlistDB.friendGroups then
			P("|cffff0000No friendGroups data found.|r")
			return
		end

		local fixedCount = 0
		local removedFriends = 0

		for uid, groups in pairs(BetterFriendlistDB.friendGroups) do
			if type(groups) == "table" then
				for i = #groups, 1, -1 do
					if not allGroups[groups[i]] then
						P("Removed ghost group '" .. tostring(groups[i]) .. "' from " .. uid)
						table.remove(groups, i)
						fixedCount = fixedCount + 1
					end
				end
				-- Clean up empty entries
				if #groups == 0 then
					BetterFriendlistDB.friendGroups[uid] = nil
					removedFriends = removedFriends + 1
				end
			end
		end

		if fixedCount > 0 then
			P(
				"|cff00ff00Fixed "
					.. fixedCount
					.. " ghost entries, cleaned "
					.. removedFriends
					.. " empty friend entries.|r"
			)
			P("Refreshing friends list...")
			BFL:ForceRefreshFriendsList()
		else
			P("|cff00ff00No ghost groups found. Database is clean.|r")
		end
	else
		print(string.format(BFL.L.CORE_HELP_TITLE, BFL.VERSION))
		print("")
		print(BFL.L.CORE_HELP_MAIN_COMMANDS)
		print(BFL.L.CORE_HELP_CMD_TOGGLE)
		print(BFL.L.CORE_HELP_CMD_SETTINGS)
		print(BFL.L.CORE_HELP_CMD_HELP)
		print(BFL.L.CORE_HELP_CMD_CHANGELOG)
		print(BFL.L.CORE_HELP_CMD_RESET)
		if BFL.TitleFriendNotes and BFL.TitleFriendNotes:IsSupported() then
			DEFAULT_CHAT_FRAME:AddMessage(BFL.L.CORE_HELP_CMD_TITLE_FRIEND_NOTES)
		end
		-- The internal forceModern command intentionally remains undiscoverable.
		-- It is retained only for targeted development diagnostics and must not
		-- appear in the supported user-command list.
		print("")
		print(BFL.L.CORE_HELP_LINK)
	end
end

function BFL:IsRegionMouseOver(region)
	return region ~= nil and type(region.IsMouseOver) == "function" and region:IsMouseOver() or false
end
