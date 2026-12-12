local _, namespace = ...
local BFL = _G.BetterFriendlist
namespace.BFL = BFL
setmetatable(namespace, { __index = BFL, __newindex = BFL })
