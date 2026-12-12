local _, namespace = ...
local BFL = namespace.BFL
local required = {
	WhoFrame = { "CreateSearchBuilder", "ResolveBuilderDispatchRequest", "OnLoad" },
	GuildFrame = { "SetupMemberButton", "UpdateMemberButton", "OnLoad" },
}
for name, methods in pairs(required) do
	local module = BFL:GetModule(name)
	for _, method in ipairs(methods) do
		assert(module and type(module[method]) == "function", "Missing deferred view method: " .. name .. ":" .. method)
	end
end
BFL.DirectoryViewsReady = true
