local _, namespace = ...
local BrokerUtils = namespace.BFL.BrokerUtils

function BrokerUtils.CollectVisibleColumns(columns, columnOrder, isVisible)
	local orderedColumns = columns
	if columnOrder and #columnOrder > 0 then
		orderedColumns = {}
		for _, key in ipairs(columnOrder) do
			for _, column in ipairs(columns) do
				if column.key == key then
					orderedColumns[#orderedColumns + 1] = column
					break
				end
			end
		end
		for _, column in ipairs(columns) do
			local ordered = false
			for _, existing in ipairs(orderedColumns) do
				if existing.key == column.key then
					ordered = true
					break
				end
			end
			if not ordered then orderedColumns[#orderedColumns + 1] = column end
		end
	end

	local visibleColumns = {}
	for _, column in ipairs(orderedColumns) do
		if isVisible(column) then visibleColumns[#visibleColumns + 1] = column end
	end
	return visibleColumns
end
