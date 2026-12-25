-- Resolve the native AddOns directory for a local or pinned smoke reference.
return function(root)
	for _, path in ipairs({ root .. "/AddOns", root .. "/Interface/AddOns" }) do
		local toc = io.open(path .. "/Blizzard_APIDocumentation/Blizzard_APIDocumentation.toc", "rb")
		if toc then
			toc:close()
			return path
		end
	end
	error("Missing Blizzard AddOns at " .. root, 2)
end
