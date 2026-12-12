local _, ns = ...

-- Files here are shared with BetterFriendlist and read its namespace via `...`.
setmetatable(ns, { __index = BetterFriendlist, __newindex = BetterFriendlist })
