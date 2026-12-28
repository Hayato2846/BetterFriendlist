-- Layout shared by the live and Settings instances of both broker tooltips.
local _, namespace = ...
local BrokerUtils = namespace.BFL.BrokerUtils

-- The baseline layout reserves 12 points for text and 10 for hints.
function BrokerUtils.GetFooterLineExtra(settings)
	return math.max(0, BrokerUtils.GetBrokerRowIconSize(settings) - 12)
end

function BrokerUtils.AnchorFixedFooter(tooltip, height)
	local footer = tooltip.footerFrame
	if not footer then
		footer = CreateFrame("Frame", nil, tooltip)
		tooltip.footerFrame = footer
		footer:SetPoint("BOTTOMLEFT", tooltip, "BOTTOMLEFT", 0, 0)
		footer:SetPoint("BOTTOMRIGHT", tooltip, "BOTTOMRIGHT", 0, 0)
	end
	local visible = height > 0
	footer:SetHeight(math.max(1, height))
	footer:SetShown(visible)

	local scroll = tooltip.ScrollFrame
	if scroll then
		scroll:ClearAllPoints()
		scroll:SetPoint("TOP", tooltip, "TOP", 0, -10)
		scroll:SetPoint("LEFT", tooltip, "LEFT", 10, 0)
		scroll:SetPoint("RIGHT", tooltip, "RIGHT", -10, 0)
		scroll:SetPoint("BOTTOM", visible and footer or tooltip, visible and "TOP" or "BOTTOM", 0, 0)
	end
end

function BrokerUtils.ShowTooltipBuildError(tooltip, title, errorValue)
	tooltip:Clear()
	tooltip:AddRow():GetCell(1):SetText(title)
	tooltip:AddRow():GetCell(1):SetText(tostring(errorValue))
	tooltip:Show()
end
