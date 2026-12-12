local _, BFL = ...

BFL.FriendTooltipProfileData = {
	-- Warcraft Logs zone IDs differ from Encounter Journal instance IDs.
	archonZoneNames = { [53] = "The Venomous Abyss" },
	-- Archon specialization tokens mapped to Blizzard specialization IDs for names and icons.
	archonSpecIDs = {
		["Warrior-Arms"] = 71, ["Warrior-Fury"] = 72, ["Warrior-Protection"] = 73,
		["Paladin-Holy"] = 65, ["Paladin-Protection"] = 66, ["Paladin-Retribution"] = 70,
		["Hunter-BeastMastery"] = 253, ["Hunter-Marksmanship"] = 254, ["Hunter-Survival"] = 255,
		["Rogue-Assassination"] = 259, ["Rogue-Outlaw"] = 260, ["Rogue-Subtlety"] = 261,
		["Priest-Discipline"] = 256, ["Priest-Holy"] = 257, ["Priest-Shadow"] = 258,
		["DeathKnight-Blood"] = 250, ["DeathKnight-Frost"] = 251, ["DeathKnight-Unholy"] = 252,
		["Shaman-Elemental"] = 262, ["Shaman-Enhancement"] = 263, ["Shaman-Restoration"] = 264,
		["Mage-Arcane"] = 62, ["Mage-Fire"] = 63, ["Mage-Frost"] = 64,
		["Warlock-Affliction"] = 265, ["Warlock-Demonology"] = 266, ["Warlock-Destruction"] = 267,
		["Monk-Brewmaster"] = 268, ["Monk-Mistweaver"] = 270, ["Monk-Windwalker"] = 269,
		["Druid-Balance"] = 102, ["Druid-Feral"] = 103, ["Druid-Guardian"] = 104, ["Druid-Restoration"] = 105,
		["DemonHunter-Havoc"] = 577, ["DemonHunter-Vengeance"] = 581, ["DemonHunter-Devourer"] = 1480,
		["Evoker-Devastation"] = 1467, ["Evoker-Preservation"] = 1468, ["Evoker-Augmentation"] = 1473,
	},
}
