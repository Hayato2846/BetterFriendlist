local _, BFL = ...
local FontManager = BFL.FontManager
local WhoFrame = BFL:GetModule("WhoFrame")
local bindings = BFL.DeferredViewsSources.WhoFrame()
BFL.DeferredViewsSources.WhoFrame = nil

local CountSelectedWhoFilters = bindings.CountSelectedWhoFilters
local DecodeWhoQueryValue = bindings.DecodeWhoQueryValue
local GetAccentColor = bindings.GetAccentColor
local GetWhoQueryFieldMap = bindings.GetWhoQueryFieldMap
local IsModernDropdown = bindings.IsModernDropdown
local SetModernBFLIconColor = bindings.SetModernBFLIconColor
local TokenizeWhoQuery = bindings.TokenizeWhoQuery

local WHO_RACES_ALLIANCE = {
	"Human",
	"Dwarf",
	"Night Elf",
	"Gnome",
	"Draenei",
	"Worgen",
}

local WHO_RACES_HORDE = {
	"Orc",
	"Undead",
	"Tauren",
	"Troll",
	"Blood Elf",
	"Goblin",
}

local WHO_RACES_NEUTRAL = {
	"Pandaren",
}

-- Allied races (Retail only)
local WHO_RACES_ALLIANCE_RETAIL = {
	"Void Elf",
	"Lightforged Draenei",
	"Dark Iron Dwarf",
	"Kul Tiran",
	"Mechagnome",
}

local WHO_RACES_HORDE_RETAIL = {
	"Nightborne",
	"Highmountain Tauren",
	"Mag'har Orc",
	"Zandalari Troll",
	"Vulpera",
}

local WHO_RACES_NEUTRAL_RETAIL = {
	"Dracthyr",
	"Earthen",
	"Haranir",
}

-- ========================================
-- CLASS-RACE COMPATIBILITY TABLES
-- ========================================
-- Source: https://warcraft.wiki.gg/wiki/Class (Race-Class table)
-- Last updated: 2026-02-21 for Midnight 12.0+ / The War Within 11.0+

-- Retail (The War Within 11.0+ / Midnight 12.0+)
local CLASS_RACE_COMPATIBILITY_RETAIL = {
	["Warrior"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome",
		"Draenei",
		"Worgen",
		"Pandaren",
		"Orc",
		"Undead",
		"Tauren",
		"Troll",
		"Blood Elf",
		"Goblin",
		"Void Elf",
		"Lightforged Draenei",
		"Dark Iron Dwarf",
		"Kul Tiran",
		"Mechagnome",
		"Nightborne",
		"Highmountain Tauren",
		"Mag'har Orc",
		"Zandalari Troll",
		"Vulpera",
		"Dracthyr",
		"Earthen",
		"Haranir",
	},
	["Paladin"] = {
		"Human",
		"Dwarf",
		"Draenei",
		"Blood Elf",
		"Tauren",
		"Lightforged Draenei",
		"Dark Iron Dwarf",
		"Zandalari Troll",
		"Earthen",
	},
	["Hunter"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome",
		"Draenei",
		"Worgen",
		"Pandaren",
		"Orc",
		"Undead",
		"Tauren",
		"Troll",
		"Blood Elf",
		"Goblin",
		"Void Elf",
		"Lightforged Draenei",
		"Dark Iron Dwarf",
		"Kul Tiran",
		"Mechagnome",
		"Nightborne",
		"Highmountain Tauren",
		"Mag'har Orc",
		"Zandalari Troll",
		"Vulpera",
		"Dracthyr",
		"Earthen",
		"Haranir",
	},
	["Rogue"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome",
		"Draenei",
		"Worgen",
		"Pandaren",
		"Orc",
		"Undead",
		"Tauren",
		"Troll",
		"Blood Elf",
		"Goblin",
		"Void Elf",
		"Lightforged Draenei",
		"Dark Iron Dwarf",
		"Kul Tiran",
		"Mechagnome",
		"Nightborne",
		"Highmountain Tauren",
		"Mag'har Orc",
		"Zandalari Troll",
		"Vulpera",
		"Dracthyr",
		"Earthen",
		"Haranir",
	},
	["Priest"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome",
		"Draenei",
		"Worgen",
		"Pandaren",
		"Orc",
		"Undead",
		"Tauren",
		"Troll",
		"Blood Elf",
		"Goblin",
		"Void Elf",
		"Lightforged Draenei",
		"Dark Iron Dwarf",
		"Kul Tiran",
		"Mechagnome",
		"Nightborne",
		"Highmountain Tauren",
		"Mag'har Orc",
		"Zandalari Troll",
		"Vulpera",
		"Dracthyr",
		"Earthen",
		"Haranir",
	},
	["Death Knight"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome",
		"Draenei",
		"Worgen",
		"Pandaren",
		"Orc",
		"Undead",
		"Tauren",
		"Troll",
		"Blood Elf",
		"Goblin",
		"Void Elf",
		"Lightforged Draenei",
		"Dark Iron Dwarf",
		"Kul Tiran",
		"Mechagnome",
		"Nightborne",
		"Highmountain Tauren",
		"Mag'har Orc",
		"Zandalari Troll",
		"Vulpera",
	},
	["Shaman"] = {
		"Dwarf",
		"Draenei",
		"Pandaren",
		"Orc",
		"Tauren",
		"Troll",
		"Goblin",
		"Dark Iron Dwarf",
		"Kul Tiran",
		"Highmountain Tauren",
		"Mag'har Orc",
		"Zandalari Troll",
		"Vulpera",
		"Earthen",
		"Haranir",
	},
	["Mage"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome",
		"Draenei",
		"Worgen",
		"Pandaren",
		"Orc",
		"Undead",
		"Tauren",
		"Troll",
		"Blood Elf",
		"Goblin",
		"Void Elf",
		"Lightforged Draenei",
		"Dark Iron Dwarf",
		"Kul Tiran",
		"Mechagnome",
		"Nightborne",
		"Highmountain Tauren",
		"Mag'har Orc",
		"Zandalari Troll",
		"Vulpera",
		"Dracthyr",
		"Earthen",
		"Haranir",
	},
	["Warlock"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome",
		"Draenei",
		"Worgen",
		"Pandaren",
		"Orc",
		"Undead",
		"Tauren",
		"Troll",
		"Blood Elf",
		"Goblin",
		"Void Elf",
		"Lightforged Draenei",
		"Dark Iron Dwarf",
		"Kul Tiran",
		"Mechagnome",
		"Nightborne",
		"Highmountain Tauren",
		"Mag'har Orc",
		"Zandalari Troll",
		"Vulpera",
		"Dracthyr",
		"Earthen",
		"Haranir",
	},
	["Monk"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome",
		"Draenei",
		"Worgen",
		"Pandaren",
		"Orc",
		"Undead",
		"Tauren",
		"Troll",
		"Blood Elf",
		"Goblin",
		"Void Elf",
		"Lightforged Draenei",
		"Dark Iron Dwarf",
		"Kul Tiran",
		"Mechagnome",
		"Nightborne",
		"Highmountain Tauren",
		"Mag'har Orc",
		"Zandalari Troll",
		"Vulpera",
		"Earthen",
		"Haranir",
	},
	["Druid"] = {
		"Night Elf",
		"Worgen",
		"Tauren",
		"Troll",
		"Kul Tiran",
		"Highmountain Tauren",
		"Zandalari Troll",
		"Haranir",
	},
	["Demon Hunter"] = {
		"Night Elf",
		"Blood Elf",
		"Void Elf", -- Added in Midnight
	},
	["Evoker"] = {
		"Dracthyr",
	},
}

-- Mists of Pandaria Classic 5.x (Monk added, Pandaren added, many new combos)
local CLASS_RACE_COMPATIBILITY_MOP = {
	["Warrior"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome",
		"Draenei",
		"Worgen",
		"Orc",
		"Undead",
		"Tauren",
		"Troll",
		"Blood Elf",
		"Goblin",
		"Pandaren",
	},
	["Paladin"] = {
		"Human",
		"Dwarf",
		"Draenei",
		"Blood Elf",
		"Tauren", -- Tauren added in Cata 4.0
	},
	["Hunter"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Draenei",
		"Worgen",
		"Orc",
		"Undead",
		"Tauren",
		"Troll",
		"Blood Elf",
		"Goblin",
		"Pandaren",
	},
	["Rogue"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome",
		"Worgen",
		"Orc",
		"Undead",
		"Troll",
		"Blood Elf",
		"Goblin",
		"Pandaren",
	},
	["Priest"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome", -- NEW in Cata 4.0
		"Draenei",
		"Worgen",
		"Undead",
		"Tauren", -- NEW in Cata 4.0
		"Troll",
		"Blood Elf",
		"Goblin",
		"Pandaren",
	},
	["Death Knight"] = { -- Added in WotLK 3.0, Pandaren DK added in Shadowlands 9.0
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome",
		"Draenei",
		"Worgen",
		"Orc",
		"Undead",
		"Tauren",
		"Troll",
		"Blood Elf",
		"Goblin",
	},
	["Shaman"] = {
		"Dwarf",
		"Draenei", -- Dwarf added in Cata 4.0
		"Orc",
		"Tauren",
		"Troll",
		"Goblin",
		"Pandaren",
	},
	["Mage"] = {
		"Human",
		"Dwarf", -- NEW in Cata 4.0
		"Night Elf", -- NEW in Cata 4.0
		"Gnome",
		"Draenei",
		"Worgen",
		"Orc", -- NEW in Cata 4.0
		"Undead",
		"Troll",
		"Blood Elf",
		"Goblin",
		"Pandaren",
	},
	["Warlock"] = {
		"Human",
		"Dwarf", -- NEW in Cata 4.0
		"Gnome",
		"Worgen",
		"Orc",
		"Undead",
		"Troll", -- NEW in Cata 4.0
		"Blood Elf",
		"Goblin",
	},
	["Monk"] = { -- NEW in MoP 5.0
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome",
		"Draenei",
		"Orc",
		"Undead",
		"Tauren",
		"Troll",
		"Blood Elf",
		"Pandaren",
	},
	["Druid"] = {
		"Night Elf",
		"Worgen",
		"Tauren",
		"Troll", -- Troll added in Cata 4.0
	},
}

-- Cataclysm Classic 4.x (Goblin/Worgen added, many new combos)
local CLASS_RACE_COMPATIBILITY_CATA = {
	["Warrior"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome",
		"Draenei",
		"Worgen",
		"Orc",
		"Undead",
		"Tauren",
		"Troll",
		"Blood Elf",
		"Goblin",
	},
	["Paladin"] = {
		"Human",
		"Dwarf",
		"Draenei",
		"Blood Elf",
		"Tauren", -- NEW in Cata 4.0
	},
	["Hunter"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Draenei",
		"Worgen",
		"Orc",
		"Undead",
		"Tauren",
		"Troll",
		"Blood Elf",
		"Goblin",
	},
	["Rogue"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome",
		"Worgen",
		"Orc",
		"Undead",
		"Troll",
		"Blood Elf",
		"Goblin",
	},
	["Priest"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome", -- NEW in Cata 4.0
		"Draenei",
		"Worgen",
		"Undead",
		"Tauren", -- NEW in Cata 4.0
		"Troll",
		"Blood Elf",
		"Goblin",
	},
	["Death Knight"] = { -- All races (added in WotLK)
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome",
		"Draenei",
		"Worgen",
		"Orc",
		"Undead",
		"Tauren",
		"Troll",
		"Blood Elf",
		"Goblin",
	},
	["Shaman"] = {
		"Dwarf",
		"Draenei", -- Dwarf NEW in Cata 4.0
		"Orc",
		"Tauren",
		"Troll",
		"Goblin",
	},
	["Mage"] = {
		"Human",
		"Dwarf", -- NEW in Cata 4.0
		"Night Elf", -- NEW in Cata 4.0
		"Gnome",
		"Draenei",
		"Worgen",
		"Orc", -- NEW in Cata 4.0
		"Undead",
		"Troll",
		"Blood Elf",
		"Goblin",
	},
	["Warlock"] = {
		"Human",
		"Dwarf", -- NEW in Cata 4.0
		"Gnome",
		"Worgen",
		"Orc",
		"Undead",
		"Troll", -- NEW in Cata 4.0
		"Blood Elf",
		"Goblin",
	},
	["Druid"] = {
		"Night Elf",
		"Worgen",
		"Tauren",
		"Troll", -- Troll NEW in Cata 4.0
	},
}

-- Classic Era (Vanilla 1.12 / Anniversary) - Original 8 classes only
local CLASS_RACE_COMPATIBILITY_CLASSIC = {
	["Warrior"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome",
		"Orc",
		"Undead",
		"Tauren",
		"Troll",
	},
	["Paladin"] = {
		"Human",
		"Dwarf", -- Alliance only originally
	},
	["Hunter"] = {
		"Dwarf",
		"Night Elf",
		"Orc",
		"Tauren",
		"Troll",
	},
	["Rogue"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Gnome",
		"Orc",
		"Undead",
		"Troll",
	},
	["Priest"] = {
		"Human",
		"Dwarf",
		"Night Elf",
		"Undead",
		"Troll",
	},
	["Shaman"] = {
		"Orc",
		"Tauren",
		"Troll", -- Horde only originally
	},
	["Mage"] = {
		"Human",
		"Gnome",
		"Undead",
		"Troll",
	},
	["Warlock"] = {
		"Human",
		"Gnome",
		"Orc",
		"Undead",
	},
	["Druid"] = {
		"Night Elf",
		"Tauren",
	},
}

-- Select the appropriate compatibility table based on WoW version
local CLASS_RACE_COMPATIBILITY
if BFL.IsClassicEra then
	CLASS_RACE_COMPATIBILITY = CLASS_RACE_COMPATIBILITY_CLASSIC
elseif BFL.IsTBCClassic or BFL.IsWrathClassic then
	CLASS_RACE_COMPATIBILITY = CLASS_RACE_COMPATIBILITY_CLASSIC
	local additions = {
		Draenei = { "Warrior", "Paladin", "Hunter", "Priest", "Shaman", "Mage" },
		["Blood Elf"] = { "Paladin", "Hunter", "Rogue", "Priest", "Mage", "Warlock" },
	}
	for race, classes in pairs(additions) do
		for _, class in ipairs(classes) do table.insert(CLASS_RACE_COMPATIBILITY[class], race) end
	end
	if BFL.IsWrathClassic then
		CLASS_RACE_COMPATIBILITY["Death Knight"] = {
			"Human", "Dwarf", "Night Elf", "Gnome", "Draenei", "Orc", "Undead", "Tauren", "Troll", "Blood Elf",
		}
	end
elseif BFL.IsCataClassic then
	CLASS_RACE_COMPATIBILITY = CLASS_RACE_COMPATIBILITY_CATA
elseif BFL.IsMoPClassic then
	CLASS_RACE_COMPATIBILITY = CLASS_RACE_COMPATIBILITY_MOP
else
	-- Mainline
	CLASS_RACE_COMPATIBILITY = CLASS_RACE_COMPATIBILITY_RETAIL
end

-- Helper: Check if a race-class combination is valid
local function IsRaceClassCompatible(raceName, className)
	if not raceName or raceName == "" or not className or className == "" then
		return true -- No selection = all valid
	end

	local compatibleRaces = CLASS_RACE_COMPATIBILITY[className]
	if not compatibleRaces then
		return true -- Unknown class = allow all
	end

	for _, race in ipairs(compatibleRaces) do
		if race == raceName then
			return true
		end
	end

	return false
end

-- Helper: Get races compatible with a class
local raceNames = {
	["Human"] = 1, ["Orc"] = 2, ["Dwarf"] = 3, ["Night Elf"] = 4, ["Undead"] = 5, ["Tauren"] = 6,
	["Gnome"] = 7, ["Troll"] = 8, ["Goblin"] = 9, ["Blood Elf"] = 10, ["Draenei"] = 11, ["Worgen"] = 22,
	["Pandaren"] = 24, ["Nightborne"] = 27, ["Highmountain Tauren"] = 28, ["Void Elf"] = 29,
	["Lightforged Draenei"] = 30, ["Zandalari Troll"] = 31, ["Kul Tiran"] = 32, ["Dark Iron Dwarf"] = 34,
	["Vulpera"] = 35, ["Mag'har Orc"] = 36, ["Mechagnome"] = 37, ["Dracthyr"] = 52, ["Earthen"] = 84,
}
local localizedRaces = {}
local function LocalRaceName(race)
	if not localizedRaces[race] then
		local id = raceNames[race]
		local info = id and C_CreatureInfo and C_CreatureInfo.GetRaceInfo and C_CreatureInfo.GetRaceInfo(id)
		localizedRaces[race] = info and info.raceName or race
	end
	return localizedRaces[race]
end

local function GetCompatibleRacesForClass(className)
	if not className or className == "" then
		return nil -- All races
	end
	for class, races in pairs(CLASS_RACE_COMPATIBILITY) do
		local token = class:upper():gsub(" ", "")
		if className == class or (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[token] == className) then
			return races
		end
	end
end

-- Helper: Get classes compatible with a race
local function GetCompatibleClassesForRace(raceName)
	if not raceName or raceName == "" then
		return nil -- All classes
	end

	-- Collect English class names that support this race
	local compatibleTokens = {}
	for className, races in pairs(CLASS_RACE_COMPATIBILITY) do
		for _, race in ipairs(races) do
			if race == raceName or LocalRaceName(race) == raceName then
				-- Convert the English class name to its token.
				local token = className:upper():gsub(" ", "")
				compatibleTokens[token] = true
				break
			end
		end
	end

	-- Convert tokens to localized class names for dropdown matching
	local compatibleClasses = {}
	if LOCALIZED_CLASS_NAMES_MALE then
		for token, localName in pairs(LOCALIZED_CLASS_NAMES_MALE) do
			if compatibleTokens[token] then
				table.insert(compatibleClasses, localName)
			end
		end
	end

	-- Free-text queries and new races can have no mapping. Leave all classes available.
	return #compatibleClasses > 0 and compatibleClasses or nil
end

-- Helper: Check if a race exists in the current CLASS_RACE_COMPATIBILITY table
local function IsRaceAvailableInFlavor(raceName)
	for _, races in pairs(CLASS_RACE_COMPATIBILITY) do
		for _, race in ipairs(races) do
			if race == raceName then
				return true
			end
		end
	end
	return false
end

-- Create the Search Builder UI (trigger button + flyout panel)
function WhoFrame:CreateSearchBuilder(whoFrame)
	local L = BFL.L or {}
	local editBox = whoFrame.EditBox
	if not editBox then
		return
	end

	-- DO NOT modify EditBox anchors. Place the toggle button inside the EditBox,
	-- overlaying the right-side padding area (left of the clear "X" button).
	local toggleBtn = CreateFrame("Button", nil, editBox)
	toggleBtn.BFL_DarkNoButtonChrome = true
	toggleBtn:SetSize(16, 16)
	toggleBtn:SetPoint("RIGHT", editBox, "RIGHT", -20, 0) -- left of the clear button
	toggleBtn:SetFrameLevel(editBox:GetFrameLevel() + 5)

	local icon = toggleBtn:CreateTexture(nil, "ARTWORK")
	icon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\sliders")
	icon:SetSize(14, 14)
	icon:SetPoint("CENTER")
	SetModernBFLIconColor(icon, 0.7, 0.7, 0.7, 1)
	toggleBtn.icon = icon
	local searches = BFL:GetModule("WhoSearches")
	if searches then searches:AttachButton(editBox, toggleBtn) end

	toggleBtn:SetScript("OnEnter", function(self)
		SetModernBFLIconColor(self.icon, 1, 1, 1, 1)
		BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
		BFL_Tooltip:AddLine(L.WHO_BUILDER_TOOLTIP or "Open Search Builder")
		BFL_Tooltip:Show()
	end)
	toggleBtn:SetScript("OnLeave", function(self)
		if not WhoFrame.builderFlyout or not WhoFrame.builderFlyout:IsShown() then
			SetModernBFLIconColor(self.icon, 0.7, 0.7, 0.7, 1)
		end
		BFL_Tooltip:Hide()
	end)

	-- Create the flyout panel (match ListInset width)
	local flyout = CreateFrame("Frame", nil, whoFrame, "BackdropTemplate")
	flyout:SetPoint("BOTTOMLEFT", whoFrame.ListInset, "BOTTOMLEFT", 0, 60)
	flyout:SetPoint("BOTTOMRIGHT", whoFrame.ListInset, "BOTTOMRIGHT", 0, 60)
	flyout:SetHeight(235)
	flyout:SetFrameLevel(editBox:GetFrameLevel() + 10)
	flyout:SetBackdrop({
		bgFile = "Interface\\BUTTONS\\WHITE8X8",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true,
		tileSize = 16,
		edgeSize = 16,
		insets = { left = 4, right = 4, top = 4, bottom = 4 },
	})
	flyout:SetBackdropColor(0.08, 0.08, 0.08, 1)
	flyout:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)
	flyout:Hide()
	flyout:EnableMouse(true) -- Block clicks from passing through

	-- EditBoxes handle Enter/Escape locally; the panel itself must not consume global input.
	flyout:EnableKeyboard(false)

	-- Title bar
	local title = flyout:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	FontManager:ApplyDefaultSlugToFontString(title)
	title:SetPoint("TOPLEFT", flyout, "TOPLEFT", 10, -8)
	title:SetText(L.WHO_BUILDER_TITLE or "Search Builder")

	-- Close button
	local closeBtn = CreateFrame("Button", nil, flyout, "UIPanelCloseButton")
	closeBtn:SetSize(20, 20)
	closeBtn:SetPoint("TOPRIGHT", flyout, "TOPRIGHT", -4, -4)
	closeBtn:SetScript("OnClick", function()
		WhoFrame:ToggleSearchBuilder(false)
	end)

	-- Store title/close references for dock mode switching
	self.builderTitle = title
	self.builderCloseBtn = closeBtn

	-- Build content
	self.builder = {}
	local yOffset = -28
	local labelWidth = 55
	local rowHeight = 24
	local padding = 10
	local fieldGap = 6
	local dropdownHeight = 20
	local builderDropdowns = {}
	self.builder.dropdowns = builderDropdowns
	self.builder.fieldRows = {}

	local function GetBuilderFieldWidth()
		local parentWidth = flyout.GetWidth and flyout:GetWidth() or 0
		if parentWidth and parentWidth > 1 then
			return math.max(140, parentWidth - (padding * 2) - labelWidth - fieldGap)
		end
		return 180
	end

	local function SetBuilderDropdownWidth(dropdown)
		if not dropdown then
			return
		end

		if self:IsModernSearchBuilderEmbedded() and dropdown.BFL_ModernBuilderY then
			local modernPadding = 12
			-- SearchBoxTemplate has an 8 px visual left inset around its outer
			-- frame. Match that visible edge so the native dropdown chrome and
			-- the search fields form one clean column.
			local modernFieldLeft = modernPadding + 62 + 7 - 8
			dropdown:ClearAllPoints()
			dropdown:SetPoint(
				"TOPLEFT",
				flyout,
				"TOPLEFT",
				modernFieldLeft,
				dropdown.BFL_ModernBuilderY + 3
			)
			dropdown:SetPoint(
				"TOPRIGHT",
				flyout,
				"TOPRIGHT",
				-modernPadding,
				dropdown.BFL_ModernBuilderY + 3
			)
			return
		end

		local width = GetBuilderFieldWidth()
		local isModernDropdown = IsModernDropdown(dropdown)
		if isModernDropdown and dropdown.SetWidth then
			dropdown:SetWidth(width)
		elseif BFL.SetDropdownWidth then
			BFL.SetDropdownWidth(dropdown, width)
		end
	end

	local function RegisterBuilderDropdown(dropdown)
		if not dropdown then
			return
		end

		builderDropdowns[#builderDropdowns + 1] = dropdown
		if dropdown.SetHeight then
			dropdown:SetHeight(dropdownHeight)
		end
		SetBuilderDropdownWidth(dropdown)
	end

	local function RefreshBuilderDropdowns()
		for _, dropdown in ipairs(builderDropdowns) do
			SetBuilderDropdownWidth(dropdown)
		end
	end

	flyout:HookScript("OnShow", RefreshBuilderDropdowns)
	flyout:HookScript("OnSizeChanged", RefreshBuilderDropdowns)

	-- Helper: Create a labeled row with an EditBox
	local function CreateInputRow(parent, labelText, placeholderText, yPos)
		local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		FontManager:ApplyDefaultSlugToFontString(label)
		label:SetPoint("TOPLEFT", parent, "TOPLEFT", padding, yPos)
		label:SetWidth(labelWidth)
		label:SetJustifyH("LEFT")
		label:SetText(labelText)

		local inputTemplate = self:IsModernSearchBuilderEmbedded() and BFL.IsRetail
			and "SearchBoxTemplate" or "InputBoxTemplate"
		local input = CreateFrame("EditBox", nil, parent, inputTemplate)
		input:SetPoint("LEFT", label, "RIGHT", fieldGap, 0)
		input:SetPoint("RIGHT", parent, "RIGHT", -padding, 0)
		input:SetHeight(20)
		input:SetAutoFocus(false)
		input:SetFontObject("GameFontHighlight")
		FontManager:ApplyDefaultSlugToFontString(input)
		if input.Instructions then
			input.Instructions:SetText(placeholderText)
			input.Instructions:SetFontObject("BetterFriendlistFontDisableSmall")
			input.Instructions:SetJustifyH("LEFT")
			input.Instructions:SetMaxLines(1)
		end
		input:HookScript("OnTextChanged", function()
			WhoFrame:UpdateBuilderPreview()
		end)
		input:SetScript("OnEnterPressed", function(self)
			WhoFrame:ExecuteBuilderSearch()
			self:ClearFocus()
		end)
		input:SetScript("OnEscapePressed", function(self)
			self:ClearFocus()
			if not WhoFrame.builderDocked then
				WhoFrame:ToggleSearchBuilder(false)
			end
		end)
		-- Tab navigation handled by WoW default EditBox behavior
		self.builder.fieldRows[#self.builder.fieldRows + 1] = {
			label = label,
			input = input,
			y = yPos,
		}
		return input
	end

	-- Row 1: Forever may expose a first name plus surname as the unique name.
	self.builder.nameInput = CreateInputRow(
		flyout,
		(L.WHO_BUILDER_NAME or "Name") .. ":",
		L.WHO_BUILDER_NAME_PLACEHOLDER or "Search for character name",
		yOffset
	)
	self.builder.nameInput:SetMaxLetters(
		BFL.AreRegionalUniqueNamesEnabled and BFL.AreRegionalUniqueNamesEnabled() and 25 or 12
	)
	yOffset = yOffset - rowHeight

	-- Row 2: Guild
	self.builder.guildInput = CreateInputRow(
		flyout,
		(L.WHO_BUILDER_GUILD or "Guild") .. ":",
		L.WHO_BUILDER_GUILD_PLACEHOLDER or "Search for guild name",
		yOffset
	)
	yOffset = yOffset - rowHeight

	-- Row 3: Zone
	self.builder.zoneInput = CreateInputRow(
		flyout,
		(L.WHO_BUILDER_ZONE or "Zone") .. ":",
		L.WHO_BUILDER_ZONE_PLACEHOLDER or "Search for zone",
		yOffset
	)
	yOffset = yOffset - rowHeight

	-- Row 4: Class dropdown
	local classLabel = flyout:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	FontManager:ApplyDefaultSlugToFontString(classLabel)
	classLabel:SetPoint("TOPLEFT", flyout, "TOPLEFT", padding, yOffset)
	classLabel:SetWidth(labelWidth)
	classLabel:SetJustifyH("LEFT")
	classLabel:SetText((L.WHO_BUILDER_CLASS or "Class") .. ":")

	self.builder.selectedClass = "" -- "" = All
	self.builder.selectedRace = "" -- "" = All (pre-declare for cross-reference)
	self.builder.selectedClasses = {}
	self.builder.selectedRaces = {}
	self.builder.selectedMapIDs = {}

	local useModernBuilderDropdowns = BFL.CanCreateModernDropdown and BFL.CanCreateModernDropdown()

	local classDropdown = BFL.CreateDropdown(flyout, nil, 140, useModernBuilderDropdowns)
	if IsModernDropdown(classDropdown) then
		classDropdown:SetPoint("LEFT", classLabel, "RIGHT", fieldGap, 0)
	else
		classDropdown:SetPoint("LEFT", classLabel, "RIGHT", -14, -2)
	end
	RegisterBuilderDropdown(classDropdown)
	classDropdown.BFL_ModernBuilderLabel = classLabel
	classDropdown.BFL_ModernBuilderY = yOffset
	self.builder.classDropdown = classDropdown

	-- Forward declaration (RebuildRaceDropdown is defined after RebuildClassDropdown)
	local RebuildRaceDropdown

	-- Function to build/rebuild class dropdown with optional race filter
	local function RebuildClassDropdown()
		local classLabels = { L.WHO_BUILDER_ALL_CLASSES or "All Classes" }
		local classValues = { "" }

		-- Collect classes first (excluding "All Classes")
		local tempClasses = {}
		local structuredClassFilters = self:HasStructuredWhoFilters() and self:GetWhoClassFilters() or nil
		local useStructuredClasses = type(structuredClassFilters) == "table" and #structuredClassFilters > 0
		if useStructuredClasses then
			for _, classFilter in ipairs(structuredClassFilters) do
				tempClasses[#tempClasses + 1] = classFilter.name
			end
		elseif CLASS_SORT_ORDER then
			local compatibleClasses = GetCompatibleClassesForRace(self.builder.selectedRace)
			for _, classToken in ipairs(CLASS_SORT_ORDER) do
				local localName = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classToken]
				if localName then
					-- Only add if compatible with selected race (or no race selected)
					if not compatibleClasses or tContains(compatibleClasses, localName) then
						table.insert(tempClasses, localName)
					end
				end
			end
		end

		-- Sort alphabetically
		table.sort(tempClasses)

		-- Add sorted classes to dropdown lists
		for _, className in ipairs(tempClasses) do
			table.insert(classLabels, className)
			table.insert(classValues, className)
		end

		if useStructuredClasses then
			table.remove(classLabels, 1)
			table.remove(classValues, 1)
			BFL.InitializeMultiSelectDropdown(classDropdown, {
				labels = classLabels,
				values = classValues,
			}, function(value)
				return self.builder.selectedClasses[value] == true
			end, function(value, checked)
				self.builder.selectedClasses[value] = checked and true or nil
				local count, single = CountSelectedWhoFilters(self.builder.selectedClasses)
				self.builder.selectedClass = count == 1 and single or ""
				self:UpdateBuilderPreview()
			end, function()
				local count, single = CountSelectedWhoFilters(self.builder.selectedClasses)
				if count == 0 then return L.WHO_BUILDER_ALL_CLASSES or "All Classes" end
				if count == 1 then return single end
				return (CLASS or L.WHO_BUILDER_CLASS or "Class") .. " (" .. count .. ")"
			end, 300)
		else
			BFL.InitializeDropdown(classDropdown, {
				labels = classLabels,
				values = classValues,
			}, function(value)
				return self.builder.selectedClass == value
			end, function(value)
				self.builder.selectedClass = value
				RebuildRaceDropdown()
				self:UpdateBuilderPreview()
			end, 300)
		end
	end

	self.builder.RebuildClassDropdown = RebuildClassDropdown
	yOffset = yOffset - (rowHeight + 2)

	-- Row 5: Race dropdown
	local raceLabel = flyout:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	FontManager:ApplyDefaultSlugToFontString(raceLabel)
	raceLabel:SetPoint("TOPLEFT", flyout, "TOPLEFT", padding, yOffset)
	raceLabel:SetWidth(labelWidth)
	raceLabel:SetJustifyH("LEFT")
	raceLabel:SetText((L.WHO_BUILDER_RACE or "Race") .. ":")

	local raceDropdown = BFL.CreateDropdown(flyout, nil, 140, useModernBuilderDropdowns)
	if IsModernDropdown(raceDropdown) then
		raceDropdown:SetPoint("LEFT", raceLabel, "RIGHT", fieldGap, 0)
	else
		raceDropdown:SetPoint("LEFT", raceLabel, "RIGHT", -14, -2)
	end
	RegisterBuilderDropdown(raceDropdown)
	raceDropdown.BFL_ModernBuilderLabel = raceLabel
	raceDropdown.BFL_ModernBuilderY = yOffset
	self.builder.raceDropdown = raceDropdown

	-- Function to build/rebuild race dropdown with optional class filter
	RebuildRaceDropdown = function()
		local raceLabels = { L.WHO_BUILDER_ALL_RACES or "All Races" }
		local raceValues = { "" }

		-- Collect races first (excluding "All Races")
		local tempRaces = {}

		local structuredRaceFilters = self:HasStructuredWhoFilters() and self:GetWhoRaceFilters() or nil
		local useStructuredRaces = type(structuredRaceFilters) == "table" and #structuredRaceFilters > 0
		if useStructuredRaces then
			for _, raceFilter in ipairs(structuredRaceFilters) do
				tempRaces[#tempRaces + 1] = raceFilter.name
			end
		else
			local compatibleRaces = GetCompatibleRacesForClass(self.builder.selectedClass)
			local faction = UnitFactionGroup("player")
			local function AddLegacyRace(raceName)
				if not IsRaceAvailableInFlavor(raceName) then
					return
				end
				if not compatibleRaces or tContains(compatibleRaces, raceName) then
					tempRaces[#tempRaces + 1] = LocalRaceName(raceName)
				end
			end

			local factionRaces = (faction == "Alliance") and WHO_RACES_ALLIANCE or WHO_RACES_HORDE
			for _, raceName in ipairs(factionRaces) do AddLegacyRace(raceName) end
			if not BFL.IsClassic then
				local retailFactionRaces = (faction == "Alliance") and WHO_RACES_ALLIANCE_RETAIL or WHO_RACES_HORDE_RETAIL
				for _, raceName in ipairs(retailFactionRaces) do AddLegacyRace(raceName) end
			end
			for _, raceName in ipairs(WHO_RACES_NEUTRAL) do AddLegacyRace(raceName) end
			if not BFL.IsClassic then
				for _, raceName in ipairs(WHO_RACES_NEUTRAL_RETAIL) do AddLegacyRace(raceName) end
			end
		end

		-- Sort alphabetically
		table.sort(tempRaces)

		-- Add sorted races to dropdown lists
		for _, raceName in ipairs(tempRaces) do
			table.insert(raceLabels, raceName)
			table.insert(raceValues, raceName)
		end

		if useStructuredRaces then
			table.remove(raceLabels, 1)
			table.remove(raceValues, 1)
			BFL.InitializeMultiSelectDropdown(raceDropdown, {
				labels = raceLabels,
				values = raceValues,
			}, function(value)
				return self.builder.selectedRaces[value] == true
			end, function(value, checked)
				self.builder.selectedRaces[value] = checked and true or nil
				local count, single = CountSelectedWhoFilters(self.builder.selectedRaces)
				self.builder.selectedRace = count == 1 and single or ""
				self:UpdateBuilderPreview()
			end, function()
				local count, single = CountSelectedWhoFilters(self.builder.selectedRaces)
				if count == 0 then return L.WHO_BUILDER_ALL_RACES or "All Races" end
				if count == 1 then return single end
				return (RACE or L.WHO_BUILDER_RACE or "Race") .. " (" .. count .. ")"
			end, 300)
		else
			BFL.InitializeDropdown(raceDropdown, {
				labels = raceLabels,
				values = raceValues,
			}, function(value)
				return self.builder.selectedRace == value
			end, function(value)
				self.builder.selectedRace = value
				RebuildClassDropdown()
				self:UpdateBuilderPreview()
			end, 300)
		end
	end

	self.builder.RebuildRaceDropdown = RebuildRaceDropdown

	-- Initial build
	RebuildClassDropdown()
	RebuildRaceDropdown()
	yOffset = yOffset - (rowHeight + 2)

	-- Row 6: Level range
	local levelLabel = flyout:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	FontManager:ApplyDefaultSlugToFontString(levelLabel)
	levelLabel:SetPoint("TOPLEFT", flyout, "TOPLEFT", padding, yOffset)
	levelLabel:SetWidth(labelWidth)
	levelLabel:SetJustifyH("LEFT")
	levelLabel:SetText((L.WHO_BUILDER_LEVEL or "Level") .. ":")

	local levelMin = CreateFrame("EditBox", nil, flyout, "InputBoxTemplate")
	levelMin:SetPoint("LEFT", levelLabel, "RIGHT", fieldGap, 0)
	levelMin:SetSize(40, 18)
	levelMin:SetAutoFocus(false)
	levelMin:SetFontObject("GameFontHighlight")
	FontManager:ApplyDefaultSlugToFontString(levelMin)
	levelMin:SetNumeric(true)
	levelMin:SetMaxLetters(3)
	levelMin:SetScript("OnTextChanged", function(self)
		-- Cap level to max player level
		local text = self:GetText()
		if text ~= "" then
			local value = tonumber(text)
			if value then
				local maxLevel = BFL.GetMaxLevel()
				if value > maxLevel then
					self:SetText(tostring(maxLevel))
				elseif value < 1 then
					self:SetText("1")
				end
			end
		end
		WhoFrame:UpdateBuilderPreview()
	end)
	levelMin:SetScript("OnEnterPressed", function(self)
		WhoFrame:ExecuteBuilderSearch()
		self:ClearFocus()
	end)
	levelMin:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
		if not WhoFrame.builderDocked then
			WhoFrame:ToggleSearchBuilder(false)
		end
	end)
	self.builder.levelMin = levelMin

	local levelMax = CreateFrame("EditBox", nil, flyout, "InputBoxTemplate")
	levelMax:SetPoint("LEFT", levelMin, "RIGHT", 50, 0)

	local toLabel = flyout:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	FontManager:ApplyDefaultSlugToFontString(toLabel)
	toLabel:SetPoint("LEFT", levelMin, "RIGHT", 0, 0)
	toLabel:SetPoint("RIGHT", levelMax, "LEFT", 0, 0)
	toLabel:SetJustifyH("CENTER")
	toLabel:SetText(L.WHO_BUILDER_LEVEL_TO or "to")
	levelMax:SetSize(40, 18)
	levelMax:SetAutoFocus(false)
	levelMax:SetFontObject("GameFontHighlight")
	FontManager:ApplyDefaultSlugToFontString(levelMax)
	levelMax:SetNumeric(true)
	levelMax:SetMaxLetters(3)
	levelMax:SetScript("OnTextChanged", function(self)
		-- Cap level to max player level
		local text = self:GetText()
		if text ~= "" then
			local value = tonumber(text)
			if value then
				local maxLevel = BFL.GetMaxLevel()
				if value > maxLevel then
					self:SetText(tostring(maxLevel))
				elseif value < 1 then
					self:SetText("1")
				end
			end
		end
		WhoFrame:UpdateBuilderPreview()
	end)
	levelMax:SetScript("OnEnterPressed", function(self)
		WhoFrame:ExecuteBuilderSearch()
		self:ClearFocus()
	end)
	levelMax:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
		if not WhoFrame.builderDocked then
			WhoFrame:ToggleSearchBuilder(false)
		end
	end)
	self.builder.levelMax = levelMax
	self.builder.levelLabel = levelLabel
	self.builder.levelToLabel = toLabel
	self.builder.levelRowY = yOffset
	yOffset = yOffset - rowHeight

	-- Separator line
	local sep = flyout:CreateTexture(nil, "ARTWORK")
	sep:SetColorTexture(0.4, 0.4, 0.4, 0.5)
	sep:SetHeight(1)
	sep:SetPoint("TOPLEFT", flyout, "TOPLEFT", padding, yOffset - 2)
	sep:SetPoint("TOPRIGHT", flyout, "TOPRIGHT", -padding, yOffset - 2)
	self.builder.separator = sep
	yOffset = yOffset - 6

	-- Buttons row (anchored flush to bottom)
	local buttonTemplate = self:IsModernSearchBuilderEmbedded() and BFL.IsRetail
		and "SharedButtonTemplate" or "UIPanelButtonTemplate"
	local searchBtn = CreateFrame("Button", nil, flyout, buttonTemplate)
	searchBtn:SetSize(80, 22)
	searchBtn:SetPoint("BOTTOMRIGHT", flyout, "BOTTOM", -2, 6)
	searchBtn:SetText(L.WHO_BUILDER_SEARCH or "Search")
	searchBtn:SetNormalFontObject("BetterFriendlistFontNormalSmall")
	searchBtn:SetHighlightFontObject("BetterFriendlistFontHighlightSmall")
	searchBtn:SetDisabledFontObject("BetterFriendlistFontDisableSmall")
	FontManager:ApplyDefaultSlugToButton(searchBtn)
	searchBtn:SetScript("OnClick", function()
		WhoFrame:ExecuteBuilderSearch()
	end)
	self.builder.searchBtn = searchBtn

	local resetBtn = CreateFrame("Button", nil, flyout, buttonTemplate)
	resetBtn:SetSize(80, 22)
	resetBtn:SetPoint("BOTTOMLEFT", flyout, "BOTTOM", 2, 6)
	resetBtn:SetText(L.WHO_BUILDER_RESET or "Reset")
	resetBtn:SetNormalFontObject("BetterFriendlistFontNormalSmall")
	resetBtn:SetHighlightFontObject("BetterFriendlistFontHighlightSmall")
	resetBtn:SetDisabledFontObject("BetterFriendlistFontDisableSmall")
	FontManager:ApplyDefaultSlugToButton(resetBtn)
	resetBtn:SetScript("OnClick", function()
		WhoFrame:ResetBuilder()
	end)
	self.builder.resetBtn = resetBtn

	-- Preview row (between separator and buttons, using TOPLEFT for proper multi-line alignment)
	local previewLabel = flyout:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	FontManager:ApplyDefaultSlugToFontString(previewLabel)
	previewLabel:SetPoint("TOPLEFT", sep, "BOTTOMLEFT", 0, -4)
	previewLabel:SetText(L.WHO_BUILDER_PREVIEW or "Preview:")
	previewLabel:SetTextColor(0.6, 0.6, 0.6)
	previewLabel:SetJustifyV("TOP")

	local previewText = flyout:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	FontManager:ApplyDefaultSlugToFontString(previewText)
	previewText:SetPoint("TOPLEFT", previewLabel, "TOPRIGHT", 4, 0)
	previewText:SetPoint("RIGHT", flyout, "RIGHT", -6, 0)
	previewText:SetJustifyH("LEFT")
	previewText:SetJustifyV("TOP")
	previewText:SetTextColor(GetAccentColor(1, 0.82, 0, 1))
	previewText:SetWordWrap(true)
	previewText:SetText(L.WHO_BUILDER_PREVIEW_EMPTY or "Fill in fields to build a search")
	self.builder.previewText = previewText
	self.builder.previewLabel = previewLabel

	-- Dock toggle button (next to close button in title bar)
	local dockBtn = CreateFrame("Button", nil, flyout)
	dockBtn.BFL_DarkNoButtonChrome = true
	dockBtn:SetSize(16, 16)
	dockBtn:SetPoint("RIGHT", closeBtn, "LEFT", -2, 0)
	dockBtn:SetFrameLevel(flyout:GetFrameLevel() + 2)

	local dockIcon = dockBtn:CreateTexture(nil, "ARTWORK")
	dockIcon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\maximize-2")
	dockIcon:SetSize(12, 12)
	dockIcon:SetPoint("CENTER")
	SetModernBFLIconColor(dockIcon, 0.7, 0.7, 0.7, 1)
	dockBtn.icon = dockIcon

	dockBtn:SetScript("OnEnter", function(self)
		SetModernBFLIconColor(self.icon, 1, 1, 1, 1)
		BFL_Tooltip:SetOwner(self, "ANCHOR_RIGHT")
		if WhoFrame.builderDocked then
			BFL_Tooltip:AddLine(L.WHO_BUILDER_UNDOCK_TOOLTIP or "Undock Search Builder")
		else
			BFL_Tooltip:AddLine(L.WHO_BUILDER_DOCK_TOOLTIP or "Dock Search Builder")
		end
		BFL_Tooltip:Show()
	end)
	dockBtn:SetScript("OnLeave", function(self)
		SetModernBFLIconColor(self.icon, 0.7, 0.7, 0.7, 1)
		BFL_Tooltip:Hide()
	end)
	dockBtn:SetScript("OnClick", function()
		WhoFrame:SetBuilderDocked(not WhoFrame.builderDocked)
	end)
	self.builderDockBtn = dockBtn

	-- Store references
	self.builderFlyout = flyout
	self.builderToggle = toggleBtn
	self:WatchCooldownButton(self.builder.searchBtn)

	-- Toggle button click
	toggleBtn:SetScript("OnClick", function()
		WhoFrame:ToggleSearchBuilder(not flyout:IsShown())
	end)

	-- Store whoFrame reference for re-anchoring
	self.builderWhoFrame = whoFrame
	self.builderStyle = self:IsModernSearchBuilderEmbedded() and "modern" or "legacy"
end

-- Create the ButtonFrameTemplate container for docked mode (lazy, one-time)
function WhoFrame:GetOrCreateDockedContainer()
	if self.builderDockedContainer then
		return self.builderDockedContainer
	end

	local L = BFL.L or {}
	local template = BFL.IsClassic and "BasicFrameTemplateWithInset" or "ButtonFrameTemplate"
	local container = CreateFrame("Frame", "BetterFriendlistSearchBuilderFrame", BetterFriendsFrame, template)
	container:SetSize(240, 240)
	container:EnableMouse(true)
	container:SetMovable(false)
	container:Hide()

	if not BFL.IsClassic then
		-- Retail: hide portrait from ButtonFrameTemplate
		if container.portrait then
			container.portrait:Hide()
		end
		if container.PortraitContainer then
			container.PortraitContainer:Hide()
		end
		if ButtonFrameTemplate_HidePortrait then
			ButtonFrameTemplate_HidePortrait(container)
		end
		if ButtonFrameTemplate_HideAttic then
			ButtonFrameTemplate_HideAttic(container)
		end
	end

	-- Set title
	if container.TitleText and container.TitleText.SetText then
		container.TitleText:SetText(L.WHO_BUILDER_TITLE or "Search Builder")
	elseif container.TitleContainer and container.TitleContainer.TitleText then
		container.TitleContainer.TitleText:SetText(L.WHO_BUILDER_TITLE or "Search Builder")
	end

	-- Hide default Inset (we use the flyout content directly)
	if container.Inset then
		container.Inset:Hide()
	end
	if container.InsetRight then
		container.InsetRight:Hide()
	end

	-- Override close button to toggle builder
	if container.CloseButton then
		container.CloseButton.BFL_DarkNoButtonChrome = true
		container.CloseButton:SetScript("OnClick", function()
			WhoFrame:ToggleSearchBuilder(false)
		end)
	end

	self.builderDockedContainer = container
	return container
end

-- Set the Search Builder to docked or flyout mode
function WhoFrame:SetBuilderDocked(docked)
	local flyout = self.builderFlyout
	local whoFrame = self.builderWhoFrame
	if not flyout or not whoFrame then
		return
	end
	if docked and self:IsModernSearchBuilderEmbedded() then
		docked = false
	end

	local DB = BFL:GetModule("DB")
	self.builderDocked = docked
	DB:Set("whoSearchBuilderDocked", docked)

	flyout:ClearAllPoints()

	if docked then
		-- Create (or get) the ButtonFrameTemplate container
		local container = self:GetOrCreateDockedContainer()
		container:ClearAllPoints()
		container:SetPoint("BOTTOMLEFT", BetterFriendsFrame, "BOTTOMRIGHT", 2, 0)
		container:SetFrameStrata("HIGH")

		-- Reparent flyout into the container and fill it
		flyout:SetParent(container)
		flyout:ClearAllPoints()
		flyout:SetPoint("TOPLEFT", container, "TOPLEFT", 4, -22)
		flyout:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -4, 4)

		-- Hide flyout's own backdrop, title bar, and close button (container provides these)
		flyout:SetBackdrop(nil)
		if self.builderTitle then
			self.builderTitle:Hide()
		end
		if self.builderCloseBtn then
			self.builderCloseBtn:Hide()
		end

		-- Move dock button to the container's title bar
		if self.builderDockBtn then
			self.builderDockBtn:SetParent(container)
			self.builderDockBtn:ClearAllPoints()
			if container.CloseButton then
				self.builderDockBtn:SetPoint("RIGHT", container.CloseButton, "LEFT", -2, 0)
				self.builderDockBtn:SetFrameStrata(BFL.GetSafeFrameStrata(container.CloseButton))
				self.builderDockBtn:SetFrameLevel(container.CloseButton:GetFrameLevel())
			else
				self.builderDockBtn:SetPoint("TOPRIGHT", container, "TOPRIGHT", -28, -4)
				self.builderDockBtn:SetFrameLevel(container:GetFrameLevel() + 10)
			end
		end

		-- Show the container if the builder flyout is currently visible
		if flyout:IsShown() then
			container:Show()
		end

		-- Hide preview (live EditBox replaces it)
		if self.builder.previewLabel then
			self.builder.previewLabel:Hide()
		end
		if self.builder.previewText then
			self.builder.previewText:Hide()
		end

		-- Update dock button icon to "minimize" (undock)
		if self.builderDockBtn then
			self.builderDockBtn.icon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\minimize-2")
		end
	else
		-- Hide the docked container
		if self.builderDockedContainer then
			self.builderDockedContainer:Hide()
		end

		-- Undock: restore original flyout position inside WhoFrame
		flyout:SetParent(whoFrame)
		flyout:ClearAllPoints()
		flyout:SetFrameStrata(BFL.GetSafeFrameStrata(whoFrame))
		local editBox = whoFrame.EditBox
		if editBox then
			flyout:SetFrameLevel(editBox:GetFrameLevel() + 10)
		end
		flyout:SetPoint("BOTTOMLEFT", whoFrame.ListInset, "BOTTOMLEFT", 0, 60)
		flyout:SetPoint("BOTTOMRIGHT", whoFrame.ListInset, "BOTTOMRIGHT", 0, 60)
		flyout:SetHeight(235)

		-- Restore flyout's own backdrop, title bar, and close button
		flyout:SetBackdrop({
			bgFile = "Interface\\BUTTONS\\WHITE8X8",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true,
			tileSize = 16,
			edgeSize = 16,
			insets = { left = 4, right = 4, top = 4, bottom = 4 },
		})
		flyout:SetBackdropColor(0.08, 0.08, 0.08, 1)
		flyout:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)
		if self.builderTitle then
			self.builderTitle:Show()
		end
		if self.builderCloseBtn then
			self.builderCloseBtn:Show()
		end

		-- Move dock button back to flyout title bar
		if self.builderDockBtn and self.builderCloseBtn then
			self.builderDockBtn:SetParent(flyout)
			self.builderDockBtn:ClearAllPoints()
			self.builderDockBtn:SetPoint("RIGHT", self.builderCloseBtn, "LEFT", -2, 0)
			self.builderDockBtn:SetFrameLevel(flyout:GetFrameLevel() + 2)
		end

		-- Show preview again
		if self.builder.previewLabel then
			self.builder.previewLabel:Show()
		end
		if self.builder.previewText then
			self.builder.previewText:Show()
		end

		-- Update dock button icon to "maximize" (dock)
		if self.builderDockBtn then
			self.builderDockBtn.icon:SetTexture("Interface\\AddOns\\BetterFriendlist\\Icons\\maximize-2")
		end
	end

	-- Sync current state
	self:UpdateBuilderPreview()
end

-- Toggle the Search Builder flyout open/closed
function WhoFrame:ToggleSearchBuilder(show)
	if not self:EnsureSearchBuilderForCurrentStyle() or not self.builderFlyout then
		return
	end

	if show then
		local whoFrame = self.builderWhoFrame or (BetterFriendsFrame and BetterFriendsFrame.WhoFrame)
		local query = whoFrame and whoFrame.EditBox and whoFrame.EditBox:GetText() or ""
		if query ~= self.lastBuilderDisplayQuery then
			self:ApplyQueryToBuilder(query)
		end
		-- In docked mode, also show the container
		if self.builderDocked and self.builderDockedContainer then
			self.builderDockedContainer:Show()
		end
		self.builderFlyout:Show()
		SetModernBFLIconColor(self.builderToggle.icon, 1, 1, 1, 1)
		self:UpdateBuilderPreview()
	else
		self.builderFlyout:Hide()
		-- In docked mode, also hide the container
		if self.builderDocked and self.builderDockedContainer then
			self.builderDockedContainer:Hide()
		end
		SetModernBFLIconColor(self.builderToggle.icon, 0.7, 0.7, 0.7, 1)
		-- Clear focus from all builder inputs
		if self.builder then
			if self.builder.nameInput then
				self.builder.nameInput:ClearFocus()
			end
			if self.builder.guildInput then
				self.builder.guildInput:ClearFocus()
			end
			if self.builder.zoneInput then
				self.builder.zoneInput:ClearFocus()
			end
			if self.builder.levelMin then
				self.builder.levelMin:ClearFocus()
			end
			if self.builder.levelMax then
				self.builder.levelMax:ClearFocus()
			end
		end
	end
	if self:ApplyModernSearchBuilderLayout() then
		local FriendsUI = BFL:GetModule("FriendsUI")
		if FriendsUI and FriendsUI.ApplyModernDirectoryGeometry then
			FriendsUI:ApplyModernDirectoryGeometry("who")
			FriendsUI:ApplyModernScrollBarGeometry()
		end
	end
end

function WhoFrame:RefreshAccentColors()
	if self.builderToggle and self.builderToggle.icon then
		if self.builderFlyout and self.builderFlyout:IsShown() then
			SetModernBFLIconColor(self.builderToggle.icon, 1, 1, 1, 1)
		else
			SetModernBFLIconColor(self.builderToggle.icon, 0.7, 0.7, 0.7, 1)
		end
	end
	if self.builderDockBtn and self.builderDockBtn.icon then
		SetModernBFLIconColor(self.builderDockBtn.icon, 0.7, 0.7, 0.7, 1)
	end
	if self.builder and self.builder.previewText and not self.builderDocked then
		local query = self:ComposeBuilderQuery()
		if query ~= "" then
			self.builder.previewText:SetTextColor(GetAccentColor(1, 0.82, 0, 1))
		end
	end
end

-- Parse the search syntax accepted by Blizzard's Who API. Unknown terms are
-- retained separately so opening the builder never discards a valid free-form
-- part of the current query.
function WhoFrame:ParseWhoQuery(query)
	local parsed = {
		name = "",
		guild = "",
		zone = "",
		class = "",
		race = "",
		levelMin = "",
		levelMax = "",
		extraQuery = "",
	}
	if type(query) ~= "string" or (BFL.IsSecret and BFL:IsSecret(query)) then
		return parsed
	end

	local fieldsByTag = GetWhoQueryFieldMap()
	local seenFields = {}
	local seenLevel = false
	local extraTerms = {}

	for _, token in ipairs(TokenizeWhoQuery(query)) do
		local minLevel, maxLevel = token:match("^(%d+)%-(%d+)$")
		if minLevel and not seenLevel then
			parsed.levelMin = minLevel
			parsed.levelMax = maxLevel
			seenLevel = true
		else
			local exactLevel = token:match("^(%d+)$")
			if exactLevel and not seenLevel then
				parsed.levelMin = exactLevel
				parsed.levelMax = exactLevel
				seenLevel = true
			else
				local rawTag, rawValue = token:match("^([^%-]+)%-(.+)$")
				local field = rawTag and fieldsByTag[rawTag:lower()] or nil
				local value = field and DecodeWhoQueryValue(rawValue) or nil
				if field and value ~= nil and not seenFields[field] then
					parsed[field] = value
					seenFields[field] = true
				else
					extraTerms[#extraTerms + 1] = token
				end
			end
		end
	end

	parsed.extraQuery = table.concat(extraTerms, " ")
	return parsed
end

-- Import the current search into the builder without submitting a new request.
function WhoFrame:ApplyQueryToBuilder(query)
	if not self.builder then
		return false
	end
	if type(query) ~= "string" or (BFL.IsSecret and BFL:IsSecret(query)) then
		return false
	end

	local parsed = self:ParseWhoQuery(query)
	self.builder.importedQuery, self.builder.importedFieldsQuery = nil, nil
	self.applyingBuilderQuery = true
	if self.builder.nameInput then self.builder.nameInput:SetText(parsed.name) end
	if self.builder.guildInput then self.builder.guildInput:SetText(parsed.guild) end
	if self.builder.zoneInput then self.builder.zoneInput:SetText(parsed.zone) end
	if self.builder.levelMin then self.builder.levelMin:SetText(parsed.levelMin) end
	if self.builder.levelMax then self.builder.levelMax:SetText(parsed.levelMax) end
	self.builder.selectedClass = parsed.class
	self.builder.selectedRace = parsed.race
	self.builder.selectedClasses = parsed.class ~= "" and { [parsed.class] = true } or {}
	self.builder.selectedRaces = parsed.race ~= "" and { [parsed.race] = true } or {}
	self.builder.selectedMapIDs = {}
	self.builder.extraQuery = parsed.extraQuery

	if self.builder.RebuildClassDropdown then
		self.builder.RebuildClassDropdown()
	end
	if self.builder.RebuildRaceDropdown then
		self.builder.RebuildRaceDropdown()
	end
	self.applyingBuilderQuery = false
	-- The builder has narrower fields than free-form Who syntax. Preserve the
	-- exact imported text (including long names/unknown terms) until a field edit.
	self.builder.importedFieldsQuery = self:ComposeBuilderQuery()
	self.builder.importedQuery = query
	self:UpdateBuilderPreview()
	return true
end

-- Compose the WHO query string from builder fields
function WhoFrame:ComposeBuilderQuery(options)
	if not self.builder then
		return ""
	end
	options = options or {}

	local parts = {}

	local name = self.builder.nameInput and self.builder.nameInput:GetText() or ""
	if name ~= "" then
		table.insert(parts, 'n-"' .. name .. '"')
	end

	local guild = self.builder.guildInput and self.builder.guildInput:GetText() or ""
	if guild ~= "" then
		table.insert(parts, 'g-"' .. guild .. '"')
	end

	local zone = self.builder.zoneInput and self.builder.zoneInput:GetText() or ""
	if zone ~= "" then
		table.insert(parts, 'z-"' .. zone .. '"')
	end

	local class = self.builder.selectedClass or ""
	if class ~= "" and not options.omitClass then
		table.insert(parts, 'c-"' .. class .. '"')
	end

	local race = self.builder.selectedRace or ""
	if race ~= "" and not options.omitRace then
		table.insert(parts, 'r-"' .. race .. '"')
	end

	local minLvl = self.builder.levelMin and self.builder.levelMin:GetText() or ""
	local maxLvl = self.builder.levelMax and self.builder.levelMax:GetText() or ""
	if minLvl ~= "" and maxLvl ~= "" then
		table.insert(parts, minLvl .. "-" .. maxLvl)
	elseif minLvl ~= "" then
		table.insert(parts, minLvl .. "-" .. minLvl)
	elseif maxLvl ~= "" then
		table.insert(parts, "1-" .. maxLvl)
	end

	local extraQuery = self.builder.extraQuery or ""
	if extraQuery ~= "" then
		table.insert(parts, extraQuery)
	end

	local query = table.concat(parts, " ")
	if not options.omitClass and not options.omitRace and self.builder.importedQuery then
		if query == self.builder.importedFieldsQuery then
			return self.builder.importedQuery
		end
		self.builder.importedQuery, self.builder.importedFieldsQuery = nil, nil
	end
	return query
end

function WhoFrame:BuildBuilderRequest()
	if not self.builder then
		return "", nil
	end
	local filters, classCovered, raceCovered = self:BuildStructuredWhoFilters(
		next(self.builder.selectedClasses or {}) and self.builder.selectedClasses or self.builder.selectedClass,
		next(self.builder.selectedRaces or {}) and self.builder.selectedRaces or self.builder.selectedRace,
		self.builder.selectedMapIDs
	)
	if not filters then
		return self:ComposeBuilderQuery(), nil
	end
	return self:ComposeBuilderQuery({
		omitClass = classCovered,
		omitRace = raceCovered,
	}), filters
end

function WhoFrame:ResolveBuilderDispatchRequest(editBox, query, filters)
	local useForeverPath = self._testForeverBuilderDispatch
	if useForeverPath == nil then
		useForeverPath = BFL.IsForever == true
	end
	if useForeverPath and editBox and type(editBox.GetText) == "function" then
		return editBox:GetText(), nil
	end
	return query, filters
end

-- Update the live preview text (or live-update EditBox in docked mode)
function WhoFrame:UpdateBuilderPreview()
	if not self.builder or self.applyingBuilderQuery then
		return
	end

	local query = self:ComposeBuilderQuery()
	local L = BFL.L or {}

	-- In docked mode, write directly to the WHO EditBox
	if self.builderDocked then
		local editBox = BetterFriendsFrame and BetterFriendsFrame.WhoFrame and BetterFriendsFrame.WhoFrame.EditBox
		if editBox then
			editBox:SetText(query)
		end
		return
	end

	-- Flyout mode: update preview text
	if not self.builder.previewText then
		return
	end
	local summaries = {}
	local classCount = CountSelectedWhoFilters(self.builder.selectedClasses)
	local raceCount = CountSelectedWhoFilters(self.builder.selectedRaces)
	if classCount > 1 then
		summaries[#summaries + 1] = (CLASS or L.WHO_BUILDER_CLASS or "Class") .. " (" .. classCount .. ")"
	end
	if raceCount > 1 then
		summaries[#summaries + 1] = (RACE or L.WHO_BUILDER_RACE or "Race") .. " (" .. raceCount .. ")"
	end
	local previewQuery = query
	if #summaries > 0 then
		previewQuery = previewQuery ~= "" and (previewQuery .. "  |  " .. table.concat(summaries, ", "))
			or table.concat(summaries, ", ")
	end

	if previewQuery == "" then
		self.builder.previewText:SetText(L.WHO_BUILDER_PREVIEW_EMPTY or "Fill in fields to build a search")
		self.builder.previewText:SetTextColor(0.5, 0.5, 0.5)
	else
		self.builder.previewText:SetText(previewQuery)
		self.builder.previewText:SetTextColor(GetAccentColor(1, 0.82, 0, 1))
	end
end

-- Execute the builder search
function WhoFrame:ExecuteBuilderSearch()
	-- Don't close the builder or search during cooldown
	if self:IsOnCooldown() then
		self:RefreshCooldownButtons()
		return
	end

	local displayQuery = self:ComposeBuilderQuery()
	local query, filters = self:BuildBuilderRequest()
	if displayQuery == "" and not filters then
		return
	end

	-- Set in EditBox for visibility
	local editBox = BetterFriendsFrame and BetterFriendsFrame.WhoFrame and BetterFriendsFrame.WhoFrame.EditBox
	if editBox then
		-- Keep the readable query in the edit box even when class/race tags are
		-- transmitted as structured IDs.
		editBox:SetText(displayQuery)
		-- Forever's restricted SendWho accepts the same widget-sourced value used
		-- by BFL's working Refresh button. Re-read it instead of forwarding the
		-- addon's locally composed string directly.
	end
	query, filters = self:ResolveBuilderDispatchRequest(editBox, query, filters)
	self.lastBuilderDisplayQuery = displayQuery

	-- Dispatch before clearing focus or hiding the builder. Restricted Who
	-- requests must remain inside the original button/Enter hardware event.
	local sent = self:SendWhoRequest(query, nil, filters)
	if editBox then
		editBox:ClearFocus()
	end
	if not self.builderDocked then
		self:ToggleSearchBuilder(false)
	end
	return sent
end

-- Reset all builder fields
function WhoFrame:ResetBuilder()
	if not self.builder then
		return
	end

	if self.builder.nameInput then
		self.builder.nameInput:SetText("")
	end
	if self.builder.guildInput then
		self.builder.guildInput:SetText("")
	end
	if self.builder.zoneInput then
		self.builder.zoneInput:SetText("")
	end
	if self.builder.levelMin then
		self.builder.levelMin:SetText("")
	end
	if self.builder.levelMax then
		self.builder.levelMax:SetText("")
	end

	self.builder.selectedClass = ""
	self.builder.selectedRace = ""
	self.builder.selectedClasses = {}
	self.builder.selectedRaces = {}
	self.builder.selectedMapIDs = {}
	self.lastBuilderDisplayQuery = nil
	self.builder.extraQuery = ""

	-- Rebuild dropdowns to show full lists (no filtering)
	if self.builder.RebuildClassDropdown then
		self.builder.RebuildClassDropdown()
	end
	if self.builder.RebuildRaceDropdown then
		self.builder.RebuildRaceDropdown()
	end

	-- In docked mode, also clear the WHO EditBox
	if self.builderDocked then
		local editBox = BetterFriendsFrame and BetterFriendsFrame.WhoFrame and BetterFriendsFrame.WhoFrame.EditBox
		if editBox then
			editBox:SetText("")
		end
	end

	self:UpdateBuilderPreview()
end

-- ========================================
