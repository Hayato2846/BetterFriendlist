-- Validate Table's mocked widgets against the generated APIs of both clients.
-- SetPoint/SetAllPoints/SetTexCoord have native overloads not expanded in the
-- generated argument list; keep their validation explicit below.
return function(roots, AddOns)
	local documents, calls, methods = {}, 0, {}
	local families = {
		Frame = { "SimpleObject", "SimpleScriptRegion", "SimpleScriptRegionResizing", "SimpleFrameScriptObject", "SimpleFrame" },
		Texture = { "SimpleObject", "SimpleScriptRegion", "SimpleScriptRegionResizing", "SimpleRegion", "SimpleTextureBase", "SimpleTexture" },
		FontString = { "SimpleObject", "SimpleScriptRegion", "SimpleScriptRegionResizing", "SimpleRegion", "SimpleFontString" },
	}
	for _, kind in ipairs({ "Button", "CheckButton", "EditBox", "EventFrame" }) do
		families[kind] = {}; for _, name in ipairs(families.Frame) do families[kind][#families[kind] + 1] = name end
	end
	families.Button[#families.Button + 1] = "SimpleButton"
	families.CheckButton[#families.CheckButton + 1] = "SimpleButton"
	families.CheckButton[#families.CheckButton + 1] = "SimpleCheckbox"
	families.EditBox[#families.EditBox + 1] = "SimpleEditBox"
	families.C_CreatureInfo = { "CreatureInfo" }
	local proxy; proxy = setmetatable({}, { __index = function() return proxy end })
	for _, root in ipairs(roots) do
		local apis = {}
		local env = setmetatable({ Enum = proxy, APIDocumentation = { AddDocumentationTable = function(_, doc)
			local functions = {}; for _, entry in ipairs(doc.Functions or {}) do functions[entry.Name] = entry end
			apis[doc.Name:gsub("API$", "")] = functions
		end } }, { __index = _G })
		local loaded = {}
		for _, family in pairs(families) do for _, name in ipairs(family) do
			if not loaded[name] then
				local file = name .. (name == "CreatureInfo" and "Documentation.lua" or "APIDocumentation.lua")
				assert(loadfile(AddOns(root) .. "/Blizzard_APIDocumentationGenerated/" .. file, "t", env))()
				loaded[name] = true
			end
		end end
		documents[#documents + 1] = { root = root, apis = apis }
	end
	local points = {}; for _, value in ipairs({ "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }) do points[value] = true end
	local scripts = {}; for _, value in ipairs({ "OnClick", "OnDoubleClick", "OnDragStart", "OnDragStop", "OnEnter", "OnLeave", "OnHide", "OnShow", "OnMouseDown", "OnMouseUp", "OnSizeChanged", "OnUpdate" }) do scripts[value] = true end
	local mouseButtons = {}; for _, value in ipairs({ "LeftButton", "RightButton", "MiddleButton", "Button4", "Button5" }) do
		mouseButtons[value], mouseButtons[value .. "Up"], mouseButtons[value .. "Down"] = true, true, true
	end
	mouseButtons.AnyUp, mouseButtons.AnyDown = true, true
	local function Number(value) return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge end
	local function Frame(value) return type(value) == "table" and (value.kind == "Frame" or value.kind == "Button" or value.kind == "CheckButton" or value.kind == "EditBox" or value.kind == "EventFrame") end
	local function Region(value) return type(value) == "string" or Frame(value) or type(value) == "table" and (value.kind == "Texture" or value.kind == "FontString") end
	local function Value(value, spec)
		if value == nil then return spec.Nilable == true or spec.Default ~= nil end
		local kind = spec.Type
		if kind == "bool" then return type(value) == "boolean" end
		if kind == "luaFunction" or kind == "LuaFunctionReference" then return type(value) == "function" end
		if kind == "ScriptTypeName" then return scripts[value] == true end
		if kind == "FileAsset" or kind == "FontAsset" then return type(value) == "string" or Number(value) end
		if kind == "uiFontHeight" then return Number(value) and value > 0 end
		if kind == "TBFFlags" then return type(value) == "string" end
		if kind == "TextureAsset" then return type(value) == "string" or Number(value) or type(value) == "table" and value.kind == "Texture" end
		if kind == "SimpleFont" then return type(value) == "string" end
		if kind == "SimpleFrame" then return Frame(value) end
		if kind == "ScriptRegion" then return Region(value) end
		if kind == "SimpleTexture" then return type(value) == "table" and value.kind == "Texture" end
		if kind == "cstring" then return type(value) == "string" or type(value) == "number" end -- Lua string coercion.
		if kind == "number" or kind == "uiUnit" or kind == "SingleColorValue" or kind == "uiScale" then return Number(value) end
		if kind == "uint32" or kind == "luaIndex" then return Number(value) and value >= 0 and value % 1 == 0 end
		if kind == "FramePoint" then return points[value] == true end
		if kind == "DrawLayer" then return value == "BACKGROUND" or value == "BORDER" or value == "ARTWORK" or value == "OVERLAY" or value == "HIGHLIGHT" end
		if kind == "BlendMode" then return value == "ADD" or value == "BLEND" or value == "DISABLE" or value == "MOD" or value == "ALPHAKEY" end
		if kind == "JustifyHorizontal" then return value == "LEFT" or value == "CENTER" or value == "RIGHT" end
		if kind == "JustifyVertical" then return value == "TOP" or value == "MIDDLE" or value == "BOTTOM" end
		if kind == "FrameStrata" then return value == "TOOLTIP" end -- The only Table strata assignment.
		if kind == "textureAtlas" then return type(value) == "string" and value ~= "" end
		if kind == "any" then return true end
		error("Unvalidated Table API argument type: " .. tostring(kind))
	end
	local mixins = { SetHorizontal = true, SetPanExtentPercentage = true, SetVisibleExtentPercentage = true, HasScrollableExtent = true, SetScrollPercentage = true, RegisterCallback = true }
	local checker = {}
	function checker:Validate(widget, name, ...)
		local args, count = { ... }, select("#", ...)
		calls = calls + 1; methods[name] = true
		if mixins[name] then
			assert(widget.template == "MinimalScrollBar", name .. " requires the native scrollbar mixin")
			if name == "RegisterCallback" then assert(type(args[1]) == "string" and type(args[2]) == "function" and args[3] ~= nil)
			elseif name == "SetHorizontal" then assert(type(args[1]) == "boolean")
			elseif name == "HasScrollableExtent" then assert(count == 0)
			else assert(Number(args[1]) and args[1] >= 0 and args[1] <= 1, name .. " needs a finite percentage") end
			return
		end
		for _, document in ipairs(documents) do
			local contract
			for _, family in ipairs(assert(families[widget.kind], "Unknown widget kind: " .. tostring(widget.kind))) do
				contract = document.apis[family][name] or contract
			end
			assert(contract, widget.kind .. ":" .. name .. " is not a native method in " .. document.root)
			if name == "SetPoint" then
				assert(points[args[1]], "invalid anchor point")
				assert(count == 1 or count == 3 and Number(args[2]) and Number(args[3]) or count >= 2 and count <= 5 and Region(args[2]) and (count < 3 or points[args[3]]) and (count < 4 or Number(args[4])) and (count < 5 or Number(args[5])), "invalid SetPoint overload")
			elseif name == "SetAllPoints" then
				assert(count == 0 or count <= 2 and Region(args[1]) and (count < 2 or type(args[2]) == "boolean"), "invalid SetAllPoints overload")
			elseif name == "SetTexCoord" then
				assert(count == 4 or count == 8, "SetTexCoord requires four or eight coordinates")
				for _, value in ipairs(args) do assert(Number(value), "invalid texture coordinate") end
			elseif name == "RegisterForClicks" or name == "RegisterForDrag" then
				for _, value in ipairs(args) do assert(mouseButtons[value], "invalid mouse button") end
			else
				local specs = contract.Arguments or {}
				assert(count <= #specs, name .. " has too many arguments")
				for index, spec in ipairs(specs) do
					assert(Value(args[index], spec), widget.kind .. ":" .. name .. " invalid " .. spec.Name .. " (" .. spec.Type .. ") in " .. document.root)
				end
			end
		end
	end
	function checker:Stats()
		local names = {}; for name in pairs(methods) do names[#names + 1] = name end; table.sort(names)
		return calls, #names, table.concat(names, ", ")
	end
	function checker:Uncovered(text)
		local missing = {}
		for name in text:gmatch(":([%w_]+)%s*%(") do
			local native = mixins[name]
			for _, document in ipairs(documents) do for _, api in pairs(document.apis) do native = native or api[name] ~= nil end end
			if native and not methods[name] then missing[name] = true end
		end
		local names = {}; for name in pairs(missing) do names[#names + 1] = name end; table.sort(names)
		return table.concat(names, ", ")
	end
	return checker
end
