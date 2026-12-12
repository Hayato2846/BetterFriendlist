local _, BFL = ...
local view = BFL:GetModule("TableView")
assert(view and type(view.Initialize) == "function" and type(view.Configure) == "function", "Missing Table view renderer")
BFL.TableViewReady = true
