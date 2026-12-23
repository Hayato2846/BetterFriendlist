-- Gethe exports and Classic/Forever use Interface/AddOns. BigWigs Retail
-- exports use AddOns at the repository root. Resolve once per source tree.
local root = assert(..., "WoW UI source root required")
for _, prefix in ipairs({ "/Interface/AddOns", "/AddOns" }) do
	local path = root .. prefix
	local file = io.open(path .. "/Blizzard_SharedXML/SharedTooltipTemplates.lua", "rb")
	if file then
		file:close()
		return path
	end
end
error("Cannot locate Blizzard_SharedXML under " .. root)
