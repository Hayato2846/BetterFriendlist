-- lua tools/BFL-CopyDialogSmoke.lua <repo>
-- Production private-dialog lifecycle, copy actions and pooled-native isolation.
local root,checks=arg[1] or ".",0
local function check(v,m) checks=checks+1;assert(v,m) end
local modules,profile={}, {useThemedDialogs=true}
local BFL={L={SETTINGS_CENTER_SUPPORT_COPY_LINKS="Copy Links"}}
function BFL:RegisterModule(n,m) modules[n]=m;return m end
function BFL:GetModule(n) return modules[n] end
function BFL:GetEffectiveTheme() return "dark" end
function BFL:UsesDarkSkinTheme() return true end
BFL.WindowGeometry={GetRatio=function() return 1 end}
modules.DB={Get=function(_,key,default) if profile[key]==nil then return default end;return profile[key] end}
modules.SkinEngine={IsActive=function() return true end}
for _,name in ipairs({"SkinFrame","SkinButton","SkinEditBox"}) do modules.SkinEngine[name]=function(_,w) w.skinned=true end end
local env=setmetatable({BFL=BFL,StaticPopupDialogs={},UISpecialFrames={},CLOSE="Close",CANCEL="Cancel"},{__index=_G})
env._G=env
env.tinsert=table.insert
env.unpack=table.unpack
local controlDown=false;env.IsControlKeyDown=function() return controlDown end
local function frame(parent)
 local w={parent=parent,children={},shown=true,enabled=true,width=380,height=188,level=10,scripts={},points={},text=""}
 if parent then parent.children[#parent.children+1]=w end
 function w:GetParent() return self.parent end
 function w:SetParent(p) self.parent=p end
 function w:GetChildren() return table.unpack(self.children) end
 function w:SetSize(x,y) self.width,self.height=x,y end
 function w:SetWidth(x) self.width=x end
 function w:SetHeight(y) self.height=y end
 function w:GetWidth() return self.width end
 function w:GetHeight() return self.height end
 function w:GetFrameLevel() return self.level end
 function w:SetFrameLevel(v) self.level=v end
 function w:GetFrameStrata() return self.strata or "DIALOG" end
 function w:SetFrameStrata(v) self.strata=v end
 function w:SetScript(event,fn) self.scripts[event]=fn end
 function w:HookScript(event,fn)
  local original=self.scripts[event]
  self.scripts[event]=function(...)
   if original then original(...) end
   fn(...)
  end
 end
 function w:SetPoint(...) self.points[#self.points+1]={...} end
 function w:ClearAllPoints() self.points={} end
 function w:Hide() local old=self.shown;self.shown=false;if old and self.scripts.OnHide then self.scripts.OnHide(self) end end
 function w:Show() self.shown=true end
 function w:SetShown(v) if v then self:Show() else self:Hide() end end
 function w:IsShown() return self.shown end
 function w:IsVisible() return self.shown end
 function w:Enable() self.enabled=true end
 function w:SetEnabled(value) self.enabled=value end
 function w:Click() if self.enabled and self.scripts.OnClick then self.scripts.OnClick(self) end end
 function w:IsEnabled() return self.enabled end
 function w:SetText(v) self.text=v;if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self,false) end end
 function w:GetText() return self.text end
 function w:GetStringWidth() return #self.text*7 end
 function w:GetStringHeight() return 14 end
 function w:GetFontString() self.font=self.font or frame();return self.font end
 function w:SetFocus() self.focused=true end
 function w:ClearFocus() self.focused=false end
 function w:HighlightText() self.selected=true end
 function w:SetNumeric(v) self.numeric=v end
 function w:SetMaxLetters(v) self.maxLetters=v end
 function w:SetTextInsets(left,right) self.textInsets={left,right} end
 function w:CreateFontString() return frame(self) end
 function w:CreateTexture() return frame(self) end
 function w:SetScrollChild(child) self.scrollChild=child end
 function w:GetVerticalScroll() return self.scroll or 0 end
 function w:SetVerticalScroll(offset)
  self.scroll=offset
  if self.scripts.OnVerticalScroll then self.scripts.OnVerticalScroll(self,offset) end
 end
 for _,name in ipairs({"SetToplevel","SetClampedToScreen","EnableMouse","SetMovable","RegisterForDrag","SetWordWrap","SetMaxLines","SetAutoFocus","Raise","SetBackdrop","EnableMouseWheel","SetJustifyH","SetJustifyV","SetAllPoints","SetColorTexture","SetBlendMode","SetScale"}) do w[name]=function() end end
 return w
end
local parent=frame();parent.width,parent.height=1600,900;env.UIParent=parent
function env.CreateFrame(_,name,owner) local w=frame(owner);if name then env[name]=w end;return w end
local native=frame(parent);native.EditBox=frame(native)
native:SetScript("OnHide", function(w)
 local spec = env.StaticPopupDialogs[w.which]
 if spec.OnHide then spec.OnHide(w, w.data) end
 if w.insertedFrame then
  w.insertedFrame:Hide()
  w.insertedFrame = nil
 end
 w.EditBox:SetText("")
end)
native.button1 = frame(native)
native.button1:SetScript("OnClick", function()
 local spec = env.StaticPopupDialogs[native.which]
 if not (spec.OnAccept and spec.OnAccept(native, native.data)) then native:Hide() end
end)
function env.StaticPopup_Show(which, _, _, data, insertedFrame)
 native.which, native.data, native.insertedFrame = which, data, insertedFrame
 if insertedFrame then insertedFrame:SetParent(native); insertedFrame:Show() end
 native:Show()
 env.StaticPopupDialogs[which].OnShow(native, data)
 return native
end
assert(loadfile(root.."/BetterFriendlist_Interactions/Modules/Dialogs.lua","t",env))("BetterFriendlist",BFL)
local dialogs=modules.Dialogs
for _,value in ipairs({"https://discord.gg/example","https://github.com/owner/project/issues","https://ko-fi.com/example","Friend-Realm"}) do
 local w=dialogs:ShowCopy(value,"Copy",350)
 check(w~=native and w.skinned and w.EditBox.skinned and w.button1.skinned,"copy action skips the private themed dialog")
 check(w.EditBox:GetText()==value and w.EditBox.selected and w.EditBox.focused,"copy value is not selected and focused")
 check(not w.button2:IsShown() and w.button1.points[1][1]=="BOTTOM","copy dialog does not have a single centered Close button")
 check(w.EditBox:GetWidth()==350 and w:GetWidth()>=398,"copy input clips beyond its dialog")
 w.EditBox.scripts.OnEscapePressed();check(not w:IsShown(),"Escape does not close copy dialog")
 dialogs:ShowCopy(value,"Copy",350);controlDown=true;w.EditBox.scripts.OnKeyUp(w.EditBox,"C");check(not w:IsShown(),"Ctrl-C does not close the private copy dialog")
end
env.StaticPopupDialogs.BETTER_FRIENDLIST_CREATE_GROUP={text="Create Group",button1="Create",button2="Cancel"}
local group=dialogs:ShowInput("BETTER_FRIENDLIST_CREATE_GROUP")
check(group.button2:IsShown() and group.button1.points[1][1]=="BOTTOMRIGHT","copy-only layout leaked into Create Group")
group.EditBox.scripts.OnKeyUp(group.EditBox,"C")
check(group:IsShown(),"copy-only key handling leaked into a normal input dialog")
check(group.EditBox:GetText()=="" and group.EditBox.numeric==false and group.EditBox.maxLetters==0,"copy text/input restrictions leaked into Create Group")
group:Hide();profile.useThemedDialogs=false
local result=dialogs:ShowCopy("Copied Name","Copy",300)
check(result==native and native.EditBox:GetText()=="Copied Name","native-dialog preference is ignored for copy workflows")
check(native.EditBox.scripts.OnKeyUp==nil,"a copy handler was installed on a shared native edit box")
check(not native.skinned and not native.EditBox.skinned,"a shared native popup was skinned by BFL")
native:Hide()
check(native.data.value == nil and native.EditBox:GetText() == "", "the closed native slot retains no copy payload")

-- Clients without the read-only methods exercised both dialogs above.
-- Emulate 12.2 on the same pooled edit boxes and verify their next users.
do
 local function addReadOnly(box)
  function box:SetReadOnly(value) self.readOnly = value end
  function box:IsReadOnly() return self.readOnly == true end
 end
 local box = dialogs.inputDialog.EditBox
 addReadOnly(box)
 addReadOnly(native.EditBox)
 profile.useThemedDialogs = true
 box.focused, box.selected = false, false
 local private = dialogs:ShowCopy("Player#1234", "Copy BattleTag")
 check(box:IsReadOnly(), "private copy field is writable on 12.2")
 check(box.focused and box.selected and box:GetText() == "Player#1234", "read-only BattleTag is not ready to copy")
 local first = private.data
 dialogs:ShowCopy("another value", "Copy")
 check(first.value == nil and box:IsReadOnly() and box:GetText() == "another value", "reopening leaked the previous copy")
 controlDown = true
 box.scripts.OnKeyUp(box, "C")
 check(not private:IsShown() and not box:IsReadOnly(), "Ctrl-C did not release the private read-only field")
 dialogs:ShowCopy("link", "Copy")
 dialogs:ShowInput("BETTER_FRIENDLIST_CREATE_GROUP")
 check(private:IsShown() and not box:IsReadOnly() and box:GetText() == "", "group input inherited the copy lock")
 private:Hide()
 profile.useThemedDialogs = false
 box = native.EditBox
 box.focused, box.selected = false, false
 dialogs:ShowCopy("Shared time", "Copy")
 check(box:IsReadOnly() and box.focused and box.selected and box:GetText() == "Shared time", "native copy is not read-only and selected")
 check(box.scripts.OnKeyUp == nil, "copy modified native key handling")
 env.StaticPopupDialogs.BFL_COPY_TEXT.EditBoxOnEscapePressed(box)
 check(not box:IsReadOnly() and native.data.value == nil, "Escape leaked the copy lock into the native pool")
 box:SetReadOnly(true)
 dialogs:ShowCopy("link", "Copy")
 native.button1:Click()
 check(box:IsReadOnly(), "closing a copy cleared another owner's read-only state")
 box:SetReadOnly(false)
 box.IsReadOnly = nil
 dialogs:ShowCopy("link", "Copy")
 check(box.readOnly, "setter-only client skipped read-only mode")
 native:Hide()
 check(not box.readOnly, "setter-only client leaked read-only mode")
end
-- The friend-menu tag entry must use the same private/native preference.
local file=assert(io.open(root.."/Modules/FriendTags.lua","rb"));local source=file:read("*a"):gsub("\r\n","\n");file:close()
local first=assert(source:find("function FriendTags:ShowCustomTagDialog(",1,true))
local last=assert(source:find("\nfunction ",first+1,true))
local tags={};env.FriendTags=tags
env.StaticPopupDialogs.BFL_FRIEND_TAGS_CREATE_CUSTOM_TAG={text="Tag for %s",button1="Create",button2="Cancel",OnShow=function(w) w.EditBox:SetText("") end}
assert(load(source:sub(first,last-1),"friend-menu tag dialog","t",env))()
profile.useThemedDialogs=true
local friend={id="isolated-friend"}
tags:ShowCustomTagDialog(friend,"Example",function() end)
check(dialogs.inputDialog:IsShown() and dialogs.inputDialog.data.friend==friend,"friend-menu custom tag still bypasses BFL dialogs")
check(dialogs.inputDialog.button2:IsShown() and dialogs.inputDialog.EditBox:GetText()=="","copy layout/value leaked into friend-menu tag creation")
dialogs.inputDialog:Hide();profile.useThemedDialogs=false
tags:ShowCustomTagDialog(friend,"Example",function() end)
check(native.which=="BFL_FRIEND_TAGS_CREATE_CUSTOM_TAG","native preference is ignored by friend-menu tag creation")
-- Real clock model, profiles and editor. Only Blizzard widgets and the local clock are stubbed.
local function loadProduction(path, namespace)
	return assert(loadfile(root .. "/" .. path, "t", env))("BetterFriendlist", namespace or BFL)
end
native:Hide()
profile.useThemedDialogs = true
profile.friendTimeOffsets = { sample = 330 }
function modules.DB:Set(key, value) profile[key] = value end
function BFL:IsSecret(value) return value == "secret" end
env.BFL_LOCALE_ENUS = BFL.L
function BFL:RegisterLocale(_, build) build() end
loadProduction("Locales/enUS.lua")
local dbFile = assert(io.open(root .. "/Modules/Database.lua", "r"))
local dbSource = dbFile:read("*a")
dbFile:close()
env.DB = modules.DB
local validatorStart = assert(dbSource:find("function DB:IsValidFriendTimeEntry", 1, true))
local validators = dbSource:sub(validatorStart)
assert(load(validators, "production friend time migration", "t", env))()
modules.DB:ApplyFriendTimeMigration(profile)
check(profile.friendTimeOffsets == nil and profile.friendTimeZones.sample.minutes == 330, "The old UTC offset is migrated exactly once")
local loads, zoneData = 0
env.BetterFriendlist = BFL
loadProduction("Modules/Interactions.lua")
function BFL:LoadOnDemandAddOn(addon)
	check(addon == "BetterFriendlist_Interactions", "Unexpected on-demand addon")
	loads = loads + 1
	local namespace = {}
	loadProduction("BetterFriendlist_Interactions/Namespace.lua", namespace)
	loadProduction("BetterFriendlist_Interactions/Data/TimeZones.lua", namespace)
	zoneData = rawget(namespace, "timeZoneData")
	loadProduction("BetterFriendlist_Interactions/Modules/TimeZones.lua", namespace)
	check(zoneData and not self.timeZoneData and not namespace.timeZoneData, "The zone payload stays private")
	self.InteractionsReady = true
	return true
end
modules.Settings = { UpdateLegacySettingsScrollbar = function() end }
modules.LegacySettingsStyle = {
	GetWindowStyle = function() return "blizzard" end,
	SkinAuxiliaryWindow = function(_, window) window.settingsChrome = true end,
	RefreshWindowBackground = function() end,
	SkinActions = function() end,
	CreateRule = function(_, parent) return frame(parent) end,
	ApplyModernSettingSelection = function() return false end,
}
modules.DarkTheme = { SkinSettingsControl = function() end }
function BFL.SetDropdownText(dropdown, value) dropdown:SetText(value) end
BFL.SettingsComponents = {
	CreateButton = function(_, parent, label, action)
		local button = frame(parent)
		button:SetText(label)
		button:SetScript("OnClick", action)
		return button
	end,
	CreateDropdown = function(_, parent, _, _, _, select)
		local holder = frame(parent)
		holder.DropDown = frame(holder)
		holder.DropDown.Select = select
		return holder
	end,
}
local now = 1783857600
local localOffset = 60
env.GetServerTime = function() return now end
env.date = function(format, timestamp)
	if format == "*t" then return os.date("!*t", timestamp + localOffset * 60) end
	return os.date(format, timestamp)
end
local ticker
env.C_Timer = { NewTicker = function(_, callback)
	ticker = { Tick = callback, Cancel = function(self) self.cancelled = true end }
	return ticker
end }
env.SAVE, env.ACCEPT = "Save", "OK"
loadProduction("Modules/FriendLocalTime.lua")
loadProduction("BetterFriendlist_Interactions/Modules/FriendTimeEditor.lua")
local clock, L = modules.FriendLocalTime, BFL.L
check(not clock:IsEnabled() and clock:GetTooltipText("sample") == nil, "The clock is hidden by default")
check(dialogs:ShowFriendLocalTime("sample") == nil and not ticker and loads == 0, "Disabled clocks load no UI or zone data")
clock:SetEnabled(true)
local editor = dialogs:ShowFriendLocalTime("sample", "Masked")
check(editor.contactTitle:GetText() == L.MENU_FRIEND_LOCAL_TIME .. " · Masked", "Clock title uses the provided display label")
check(editor.manualInput:GetText() == "+05:30" and editor.state.mode == "offset", "Migrated entries reopen as fixed offsets")
check(editor.settingsChrome and editor.state.view == "manual" and loads == 0,
	"Fixed offsets use the Settings editor without loading zone data")
editor.manualMode.DropDown.Select("difference")
check(editor.manualInput:GetText() == "+04:30", "Relative mode starts with the actual current difference")
editor.manualInput:SetText("-03:45")
check(editor.friendTime:GetText() == "09:15", "The live preview uses a draft")
check(clock:GetEntry("sample").minutes == 330, "Editing a draft cannot change its saved value")
now = now + 60
ticker.Tick()
check(editor.friendTime:GetText() == "09:16", "The preview stays current")
editor.manualInput:SetText("+02:99")
check(not editor.save:IsEnabled() and editor.manualError:GetText() ~= "", "Invalid input disables Save and explains the error")
editor.manualInput:SetText("-03:45")
editor.save:Click()
check(not editor:IsShown() and ticker.cancelled and clock:GetEntry("sample").minutes == -165, "Save applies the relative difference once")
check(clock:GetEntry("sample").mode == "difference", "The chosen input mode survives Save")
localOffset = 120
check(clock:GetTooltipText("sample") == L.FRIEND_LOCAL_TIME_TOOLTIP:format("09:16"),
	"Moving the local clock does not move a saved fixed clock, whose tooltip shows only the time")
dialogs:ShowFriendLocalTime("sample")
check(editor.manualInput:GetText() == "-04:45", "A stored relative entry is presented against the current local clock")
editor.manualInput:SetText("")
check(not editor.save:IsEnabled(), "Clearing the field does not silently remove a saved clock")
editor.manualInput.scripts.OnEscapePressed()
check(not editor:IsShown() and ticker.cancelled and clock:GetEntry("sample").minutes == -165, "Escape discards the draft")
check(loads == 0, "Editing and reading fixed clocks does not load IANA data")

check(clock:GetTimeZones() == modules.TimeZones and loads == 1, "The clock resolves the Interactions provider on demand")
check(clock:ParseTimestamp("2026-07-12T12:00:00+05:45").minutes == 345 and clock:GetTooltipText("sample")
	and not zoneData.ids and zoneData.packedRules, "Interactions and fixed clocks leave IANA tables packed")
dialogs:ShowFriendLocalTime("another")
check(loads == 1 and editor.state.view == "city" and zoneData.ids and not zoneData.packedRules,
	"A new entry opens the city browser and expands the IANA tables once")
check(type(zoneData.rules[zoneData.ids["Pacific/Auckland"]]) == "string", "Unused city rules stay encoded")
local allCities = #editor.state.results
check(allCities > 300 and editor.resultCount:GetText() == L.FRIEND_TIME_ALL_CITIES:format(allCities),
	"The initial view exposes the complete city catalogue")
check(editor.scroll.BFL_SettingsContentHeight > editor.scroll:GetHeight() and not editor.scripts.OnMouseWheel,
	"Only the list viewport scrolls")
check(editor.search.textInsets[1] == 16 and editor.search.textInsets[2] == 20,
	"Search text clears the magnifier and reset icons like the Settings search")
editor.scroll:SetVerticalScroll((allCities - 6) * 36)
check(editor.rows[6].zoneID == editor.state.results[allCities] and not editor.state.cursor
	and not editor.save:IsEnabled() and editor.friendTime:GetText() == "—", "Full-range scrolling does not select a city or change either clock")
editor.search:SetText("zzzzzz")
check(editor.empty:IsShown() and editor.scroll:GetVerticalScroll() == 0 and not editor.rows[1]:IsShown(), "Empty results do not leave old rows")
check(not editor.timeHeading:IsShown() and editor.empty:GetText() == L.FRIEND_TIME_NO_RESULTS, "The empty state offers another search or manual entry")
editor.search:SetText("New York")
check(editor.rows[1].zoneID == "America/New_York" and not editor.save:IsEnabled(), "Searching needs an explicit city choice")
check(editor.timeHeading:IsShown() and editor.rows[1].time:GetText() == "08:01", "Search results show each city's current local time")
editor.search.scripts.OnArrowPressed(editor.search, "DOWN")
check(editor.rows[1].focused:IsShown() and not editor.save:IsEnabled(), "Keyboard focus is separate from selecting a city")
editor.search.scripts.OnEnterPressed()
check(editor.state.draft.id == "America/New_York" and editor:IsShown() and editor.rows[1].selected:IsShown(),
	"Enter selects a city without saving")
check(editor.detail:GetText() == L.FRIEND_TIME_ZONE_DETAIL:format("New York"),
	"The preview explains automatic clock changes for the selected city")
editor.openManual:Click()
editor.manualPaste:Click()
editor.timestampInput:SetText("2026-07-12T12:00:00+05:45")
check(editor.state.draft.minutes == 345, "A pasted fixed offset previews correctly")
editor.back:Click()
check(editor.manualInput:GetText() == "" and not editor.save:IsEnabled(), "Back leaves the blank manual draft unchanged")
editor.manualInput:SetText("+05:45")
editor.backToCities:Click()
check(editor.state.draft.id == "America/New_York" and editor.search:GetText() == "New York",
	"Returning from manual entry restores the city draft and filter")
editor.copy:Click()
local copy = dialogs.inputDialog
check(copy.EditBox.selected and copy.EditBox:GetText():find("[America/New_York]", 1, true), "Copy uses the standard BFL copy dialog")
copy:Hide()
check(clock:GetEntry("another") == nil, "Copying a draft does not save it")
editor.save:Click()
check(clock:GetEntry("another").id == "America/New_York" and ticker.cancelled, "A named time zone saves its identifier")
check(clock:GetTooltipText("another") == L.FRIEND_LOCAL_TIME_TOOLTIP:format("08:01"),
	"The named-city tooltip shows only the local time")
local beforeMidnightCheck = now
now = now + 43200
check(clock:GetTooltipText("another") == L.FRIEND_LOCAL_TIME_TOOLTIP:format("20:01 (" .. L.FRIEND_TIME_YESTERDAY .. ")"),
	"The short tooltip keeps the relevant local date difference")
now = beforeMidnightCheck
BFL.StreamerMode = { IsActive = function() return true end }
check(clock:GetTooltipText("another") == nil, "Streamer Mode suppresses the local time and zone")
BFL.StreamerMode = nil

profile.useThemedDialogs = false
check(dialogs:ShowFriendLocalTime("another") == editor and not native:IsShown(), "The Settings editor is independent of native popups")
editor.openTimestamp:Click()
editor.timestampInput:SetText("2026-07-12T12:00:00+00:00[Europe/Berlin]")
check(editor.useZone:IsShown() and editor.useOffset:IsShown() and not editor.save:IsEnabled(),
	"A mismatched timestamp offers two explicit resolutions and cannot be saved directly")
editor.useZone:Click()
check(editor.state.draft.id == "Europe/Berlin" and editor.save:IsEnabled(), "Choosing the named zone resolves the import")
editor.save:Click()
check(clock:GetEntry("another").id == "Europe/Berlin" and ticker.cancelled, "Saving applies the chosen resolution")
dialogs:ShowFriendLocalTime("another")
editor.remove:Click()
dialogs:ShowFriendLocalTime("sample", "Another")
check(editor.state.key == "another" and editor.state.remove, "Switching contacts cannot silently discard the pending removal")
check(clock:GetEntry("another").id == "Europe/Berlin" and editor.save:IsEnabled() and not editor.copy:IsShown(),
	"Remove changes the draft and keeps the saved value until Save")
editor.remove:Click()
check(editor.state.draft.id == "Europe/Berlin", "Undo restores the local-time draft")
editor.remove:Click()
editor.save:Click()
check(clock:GetEntry("another") == nil and ticker.cancelled and not editor:IsShown(), "Save clears only the selected friend's local time")
check(clock:GetEntry("sample").minutes == -165, "Removing a zone does not change another friend")
dialogs:ShowFriendLocalTime("sample")
local hiddenClockTooltip
function BFL:HideFriendClockTooltip() hiddenClockTooltip = true end
clock:SetEnabled(false)
check(not editor:IsShown() and ticker.cancelled and hiddenClockTooltip, "Turning the clock off closes the editor and hides the tooltip")
check(clock:GetEntry("sample").minutes == -165, "Turning the clock off keeps saved entries")


local zones = assert(modules.TimeZones)
local function Offset(id, timestamp) return zones:GetOffset(id, timestamp) end
check(zones.version == "2026f", "The bundled IANA release is pinned")
check(zones:ResolveID("US/Eastern") == "America/New_York", "An IANA link resolves to its canonical ID")
check(zones:Search("Munich")[1] == "Europe/Berlin" and zones:Search("New York")[1] == "America/New_York",
	"Common city spellings and full IANA names are discoverable")
check(zones:Search("Ciudad de México")[1] == "America/Mexico_City" and zones:Search("臺北")[1] == "Asia/Taipei"
	and zones:Search("нью-йорк")[1] == "America/New_York", "Localized city spellings resolve correctly")
local australianCities, australianNames = zones:Search("Canber")
check(australianCities[1] == "Australia/Sydney" and australianNames[australianCities[1]] == "Canberra",
	"A city alias is presented as a city name without internal path syntax")
local _, badDate = clock:ParseTimestamp("2026-02-29T13:00:00+00:00[Europe/Berlin]")
check(badDate == "invalid", "An invalid calendar date is rejected")
local _, noOffset = clock:ParseTimestamp("2026-07-12T12:00:00-00:00")
check(noOffset == "missingOffset", "Unknown local offset requires an explicit fixed offset or zone")
local _, outsideRange = clock:ParseTimestamp("2026-07-12T12:00:00+16:00")
check(outsideRange == "offsetRange", "An explicit offset outside the clock range is distinguished from a missing offset")
check(clock:ParseTimestamp("2026-07-12T12:00:00Z[Europe/London]").id == "Europe/London", "Z with IANA annotation preserves the zone")
check(clock:ParseTimestamp("2026-07-12T12:00:00+05:45").minutes == 345, "An RFC 3339 timestamp adopts its explicit quarter-hour offset")
check(clock:ParseTimestamp("2026-07-12T12:00:00+02:00[Europe/Berlin][u-ca=gregory]").id == "Europe/Berlin",
	"An elective annotation does not suppress the IANA zone")
local _, required = clock:ParseTimestamp("2026-07-12T12:00:00+02:00[Europe/Berlin][!x-unhandled=alpha]")
check(required == "unsupported", "An unsupported critical annotation is rejected")
local _, conflict, choices = clock:ParseTimestamp("2026-07-12T12:00:00+00:00[!Europe/Berlin]")
check(conflict == "conflict" and choices.expected == 120 and choices.fixed.minutes == 0, "RFC conflict is evaluated at the pasted instant")
local _, historical, history = clock:ParseTimestamp("1999-06-01T12:00:00+02:00[Europe/Berlin]")
check(historical == "outsideZoneData" and history.zone.id == "Europe/Berlin", "A historical gap requires an explicit choice")

-- Published UTC transition instants for 2026, checked on both sides.
check(Offset("America/New_York", 1772953199) == -300 and Offset("America/New_York", 1772953200) == -240, "New York's spring transition is exact")
check(Offset("Europe/Berlin", 1774745999) == 60 and Offset("Europe/Berlin", 1774746000) == 120, "Berlin's spring transition is exact")
local fall = 1793511000
check(clock:FormatTime(fall, Offset("America/New_York", fall)) == "01:30"
	and clock:FormatTime(fall + 3600, Offset("America/New_York", fall + 3600)) == "01:30", "The autumn hour repeats at two different instants")
check(Offset("Asia/Kathmandu", now) == 345 and Offset("Asia/Kolkata", now) == 330
	and Offset("America/St_Johns", now) == -150, "IANA data handles quarter and half-hour offsets")
check(clock:GetOffsetFromDifference("-26:00", 840) == -720 and clock:GetOffsetFromDifference("+26:00", -720) == 840,
	"Relative entry handles opposite ends of the UTC offset range")
check(clock:FormatFriendTime(1783854000, 840, -720):find("%("), "The date line gives a day label")
check(Offset("Europe/Berlin", zones.last) == nil, "Expired rules do not silently extrapolate")
check(Offset("Etc/UTC", zones.first - 1) == nil and Offset("Etc/UTC", zones.first) == 0
	and Offset("Etc/UTC", zones.last - 1) == 0, "A constant rule honors the full half-open data range")
check(loads == 1, "The zone data loads at most once")
io.write(string.format("PASS: copy and clock dialogs, IANA time changes and timestamp import (%d checks)\n", checks))
