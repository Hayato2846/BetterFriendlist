-- lua tools/BFL-SettingsNewFlagsSmoke.lua <repo>
local root,checks=arg[1] or ".",0
local function check(v,m) checks=checks+1;assert(v,m) end
local profile={};local modules={};local BFL={L={},IsMainline=true,Compat={}}
function BFL:RegisterModule(n,m) modules[n]=m;return m end
function BFL:GetModule(n) return modules[n] end
local theme="dark";function BFL:GetEffectiveTheme() return theme end
local db={Get=function(_,k) return profile[k] end,Set=function(_,k,v) profile[k]=v end};modules.DB=db
modules.Changelog={GetNewBadge=function() error("Settings still use an inline badge texture") end}
local env=setmetatable({BFL=BFL},{__index=_G})
assert(loadfile(root.."/BetterFriendlist_Settings/Data/LegacySettingsCatalog.lua","t",env))("BFL",BFL)
assert(loadfile(root.."/BetterFriendlist_Settings/Modules/SettingsNewFlags.lua","t",env))("BFL",BFL)
local flags=modules.SettingsNewFlags
function flags:EnsureListener() end
local function region(parent,kind)
 local r={parent=parent,kind=kind or "Frame",width=174,height=24,level=1,points={},children={},regions={},scripts={},text=""}
 if parent then local list=kind=="FontString" and parent.regions or parent.children;list[#list+1]=r end
 function r:IsObjectType(t) return self.kind==t or t=="Button" and self.kind=="CheckButton" end
 function r:GetChildren() return table.unpack(self.children) end
 function r:GetRegions() return table.unpack(self.regions) end
 function r:GetNumPoints() return #self.points end
 function r:GetPoint(i) return table.unpack(self.points[i]) end
 function r:SetPoint(point,relative,relativePoint,x,y)
  if type(relative)=="number" then x,y=relative,relativePoint;relative,relativePoint=self.parent,point end
  if not relative then relative,relativePoint,x,y=self.parent,point,0,0 end
  local item={point,relative,relativePoint,x or 0,y or 0}
  for i,old in ipairs(self.points) do if old[1]==point then self.points[i]=item;return end end
  self.points[#self.points+1]=item
 end
 function r:ClearAllPoints() self.points={} end
 function r:SetText(v) self.text=v end
 function r:GetText() return self.text end
 function r:SetSize(w,h) self.width,self.height=w,h end
 function r:SetWidth(w) self.width=w;if self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self,w,self.height) end end
 function r:GetWidth() return self.width end
 function r:GetFrameLevel() return self.level end
 function r:SetFrameLevel(v) self.level=v end
 function r:SetShown(v) self.shown=v end
 function r:Show() self.shown=true end
 function r:SetScale(v) self.scale=v end
 function r:EnableMouse(v) self.mouse=v end
 function r:SetClipsChildren(v) self.clipped=v end
 function r:CreateFontString() return region(self,"FontString") end
 function r:GetScript(event) return self.scripts[event] end
 function r:SetScript(event,callback) self.scripts[event]=callback end
 return r
end
env.NEW_CAPS="NEW"
local frameCreations=0
env.CreateFrame=function(_,_,parent,template)
 frameCreations=frameCreations+1
 local frame=region(parent);frame.template=template
 if template=="NewFeatureLabelTemplate" then frame.Label=region(frame,"FontString");frame.Label:SetText(env.NEW_CAPS) end
 return frame
end
assert(loadfile(root.."/Modules/NewFeatureBadge.lua","t",env))("BFL",BFL)
local function label(text,parent) local l=region(parent,"FontString");l.text=text;return l end
local function navigation(text,route)
 local n=region();n.label=label(text,n);n.labelInset=route and 24 or 10;n.route=route;return n
end
local review={route="theme",active=true,guideRowsByFrame={},controlRows={},navButtons={},subButtons={},settings={GetLegacyTabAvailability=function() return true end}}
for i,c in ipairs(BFL.LegacySettingsCatalog.categories) do review.navButtons[i]=navigation(c[2]);BFL.L[c[2]]=c[2] end
for _,p in pairs(BFL.LegacySettingsCatalog.pages) do BFL.L[p[2]]=p[2] end
local function row(key,section)
 local r=region();r.width=600;r.BFL_SettingGuide={{key,"",key}};r.Label=label(key,r)
 r.DropDown=region(r);r.controlWidth=170
 r.DropDown:SetPoint("RIGHT",r,"RIGHT",0,0)
 r.Label:SetPoint("LEFT",r,"LEFT",0,0);r.Label:SetPoint("RIGHT",r,"RIGHT",-190,0)
 r:SetScript("OnSizeChanged",function(self)
  self.DropDown:SetPoint("RIGHT",self,"RIGHT",0,0)
  self.Label:SetPoint("RIGHT",self,"RIGHT",-self.controlWidth-20,0)
 end)
 review.controlRows[#review.controlRows+1]=r
 flags:BindRow(review,r,section);return r
end
local input=row("SETTINGS_BFL_INPUT_DIALOGS");local avatar=row("SETTINGS_THEME_HIDE_AVATAR")
review.subButtons={navigation("","theme"),navigation("","layout")}
flags:RefreshNavigation(review)
check(review.navButtons[4].BFL_NewBadgeShown,"unvisited parent has no New flag")
check(input.BFL_NewBadgeShown,"new setting row has no badge")
check(not profile.settingsNewReadState,"viewing Settings marks options read")
flags:MarkRead("useThemedDialogs",review)
check(not input.BFL_NewBadgeShown and avatar.BFL_NewBadgeShown,"reading one setting reads its neighbour")
check(flags:RouteUnread("theme",review),"subcategory cleared before all settings read")
flags:MarkRead("hideThemeAvatar",review)
check(not flags:RouteUnread("theme",review),"subcategory did not clear immediately")
check(review.navButtons[4].BFL_NewBadgeShown,"parent cleared while another subcategory has unread options")
for id,d in pairs(flags.definitions) do if d.route=="windowFonts" or d.route=="layout" then flags:MarkRead(id,review) end end
check(not review.navButtons[4].BFL_NewBadgeShown,"parent remains after all child flags read")
local before=profile.settingsNewReadState;flags:MarkRead("useThemedDialogs",review)
check(profile.settingsNewReadState==before,"repeated clicks rewrite read state")
profile={};theme="blizzard"
check(not flags:IsAvailable(flags.definitions.hideThemeAvatar,review),"hidden avatar setting creates a badge")
BFL.IsMainline=false
check(not flags:RouteUnread("friendTabs",review),"unsupported Classic option creates a phantom flag")
BFL.IsMainline=true;theme="dark"
review.route="windowFonts"
local font=row("SETTINGS_FONT","SETTINGS_WINDOW_TITLE_FONT")
check(font.BFL_NewSettingIDs[1]=="fontWindowTitle","identical translated Font labels lose their scope")
local action=row("SETTINGS_FONT","SETTINGS_ACTION_BUTTON_FONT")
check(action.BFL_NewSettingIDs[1]=="fontActionButton","window/action font IDs collide")
local x,y=20,20;env.GetCursorPosition=function() return x,y end
function review:GetHoveredGuideRow() return font end
function review:GetGuideSlot() return 1 end
flags:HandleClick(review,"GLOBAL_MOUSE_DOWN","LeftButton");x=40;flags:HandleClick(review,"GLOBAL_MOUSE_UP","LeftButton")
check(flags:IsUnread("fontWindowTitle"),"dragging reads a setting")
x=20;flags:HandleClick(review,"GLOBAL_MOUSE_DOWN","LeftButton");flags:HandleClick(review,"GLOBAL_MOUSE_UP","LeftButton")
check(not flags:IsUnread("fontWindowTitle") and flags:IsUnread("fontActionButton"),"click reads the wrong slot")
check(not profile.changelogReadState,"setting clicks change Changelog read state")
local saved=profile;profile={};check(flags:IsUnread("fontWindowTitle"),"profile change leaks read state")
profile=saved;check(not flags:IsUnread("fontWindowTitle"),"reopening loses read state")
flags.definitions.fontWindowTitle.revision="next"
check(flags:IsUnread("fontWindowTitle"),"a newer setting revision is silently already read")
profile={};review.route="theme"
local padded=row("SETTINGS_BFL_INPUT_DIALOGS")
local function rightOffset(item) for _,point in ipairs(item.points) do if point[1]=="RIGHT" then return point[4] end end end
check(padded.Label:GetText()=="SETTINGS_BFL_INPUT_DIALOGS","badge still prefixes or indents the setting label")
local neighbour=row("SETTINGS_THEME_DROPDOWN")
check(rightOffset(neighbour.DropDown)==rightOffset(padded.DropDown),"badged and ordinary setting controls are misaligned")
check(rightOffset(padded.DropDown)==-50,"control overlaps the trailing badge")
check(not padded.BFL_NewBadge.clipped and padded.BFL_NewBadge.width==44,"compact badge slot cuts off the atlas shadow")
check(padded.BFL_NewBadge.NativeLabel.template=="NewFeatureLabelTemplate","Settings do not use the native New label")
check(padded.BFL_NewBadge.NativeLabel.scale==.8 and padded.BFL_NewBadge.Label:GetText()==env.NEW_CAPS,"native badge changes its scale or localized text")
check(not padded.BFL_NewBadge.mouse and not padded.BFL_NewBadge.NativeLabel.mouse,"new badge blocks setting clicks")
-- Native anchors round coordinates to single precision. A fractional inset must
-- still be applied once when a read-state refresh or screen resize runs again.
local fractional=row("SETTINGS_THEME_DROPDOWN")
fractional.DropDown:SetPoint("RIGHT",fractional,"RIGHT",.1,0)
local nativeGetPoint=fractional.DropDown.GetPoint
function fractional.DropDown:GetPoint(index)
 local point,relative,relativePoint,x,y=nativeGetPoint(self,index)
 return point,relative,relativePoint,string.unpack("f",string.pack("f",x)),y
end
flags:RefreshRow(fractional)
for i=1,8 do flags:RefreshRow(fractional) end
local _,_,_,fractionalX=fractional.DropDown:GetPoint(1)
check(math.abs(fractionalX-(-49.9))<.001,"native anchor rounding accumulates badge padding on clicks")
local sharedBadge=padded.BFL_NewBadge
for _,name in ipairs({"blizzard","dark","custom","elvui","ellesmereui"}) do
 theme=name;flags:RefreshRow(padded)
 check(padded.BFL_NewBadge==sharedBadge and sharedBadge.BFL_DarkManagedSubtree,"theme refresh rebuilds or exposes the native badge to recursive skinning")
end
theme="dark"
local background=region(padded);background:SetPoint("RIGHT",padded,"RIGHT",0,0)
flags:RefreshRow(padded)
check(rightOffset(background)==0,"badge padding shrinks a decorative theme backing")
for i=1,30 do padded:SetWidth(600+i);flags:RefreshRow(padded) end
check(rightOffset(padded.DropDown)==-50,"repeated resize accumulates badge padding")
-- A pooled row rebinds its size handler before the next page layout.
padded:SetScript("OnSizeChanged", function(self)
	self.DropDown:SetPoint("RIGHT", self, "RIGHT", 0, 0)
	self.Label:SetPoint("RIGHT", self, "RIGHT", -self.controlWidth-20, 0)
end)
flags:RefreshRow(padded)
padded.controlWidth=220;padded:SetWidth(700)
check(rightOffset(padded.DropDown)==-50,"rebinding a dropdown lost the badge column")
check(rightOffset(padded.Label)==-290,"a changed control width loses badge padding")
flags:MarkRead("useThemedDialogs",review)
check(rightOffset(padded.DropDown)==-50 and rightOffset(padded.Label)==-290,"reading makes setting controls jump horizontally")
check(not padded.BFL_NewBadge.shown,"reading leaves the trailing badge visible")
check(review.navButtons[4].label.text==BFL.L.SETTINGS_TAB_APPEARANCE,"badge still prefixes the navigation label")
local actionButton=region(nil,"Button");actionButton.BFL_SettingGuide={{"Reset","","RESET"}}
local actionText=label("Reset",actionButton);actionText:SetPoint("RIGHT",actionButton,"RIGHT",-10,0)
flags:BindRow(review,actionButton)
check(rightOffset(actionText)==-10,"badge column changes action-button text insets")
review.route="behavior";flags:BindRow(review,neighbour)
check(rightOffset(neighbour.DropDown)==0,"a reused row keeps padding from another settings page")
review.route="rows"
local localTime=row("SETTINGS_SHOW_FRIEND_LOCAL_TIME","SETTINGS_LEGACY_ROWS_STATUS")
check(localTime.BFL_NewBadgeShown,"default-off Local Time option is missing its New badge")
review.route="automatic"
review.subButtons={navigation("","automatic")}
profile.enableBetaFeatures=false
flags:MarkRead("friendTags.dynamicTagGroupFilter", review)
flags:MarkRead("highestGroupOnly", review)
flags:MarkRead("enableRulesetGroups.retail", review)
flags:MarkRead("groupHeaderBackgrounds", review)
local tertiaryToggle=row("SETTINGS_ENABLE_TERTIARY_SORT","SETTINGS_GROUP_MANAGEMENT")
flags:RefreshNavigation(review)
check(tertiaryToggle.BFL_NewBadgeShown and review.navButtons[3].BFL_NewBadgeShown,"third sort opt-in is missing its New badge")
function review:GetHoveredGuideRow() return tertiaryToggle end
flags:HandleClick(review,"GLOBAL_MOUSE_DOWN","LeftButton")
flags:HandleClick(review,"GLOBAL_MOUSE_UP","LeftButton")
check(not tertiaryToggle.BFL_NewBadgeShown and not review.navButtons[3].BFL_NewBadgeShown,"hidden third sort keeps navigation badged")
check(profile.settingsNewReadState.enableTertiarySort=="3.1.9","third sort opt-in uses the wrong revision")
profile.enableTertiarySort=true
local tertiarySort=row("SORT_TERTIARY_LABEL","SETTINGS_GROUP_MANAGEMENT")
flags:RefreshNavigation(review)
check(tertiarySort.BFL_NewBadgeShown and review.navButtons[3].BFL_NewBadgeShown and review.subButtons[1].BFL_NewBadgeShown,
	"revealing tertiary sort does not badge the new row and navigation")
flags:MarkRead("tertiarySort",review)
check(not review.navButtons[3].BFL_NewBadgeShown and not review.subButtons[1].BFL_NewBadgeShown,"navigation stays badged after both third sort settings were read")
modules.LegacySettingsReview=review
profile.settingsNewReadState={useThemedDialogs="3.1.2",fontWindowTitle="next",previousOption="3.0.0"}
profile.changelogReadState={unchanged=true}
local changelogState=profile.changelogReadState
flags:ResetCurrentReadState()
check(flags:IsUnread("useThemedDialogs"),"current settings flags remain read after reset")
check(profile.settingsNewReadState.fontWindowTitle=="next" and profile.settingsNewReadState.previousOption=="3.0.0","reset erases another settings revision")
check(profile.changelogReadState==changelogState,"reset changes changelog read state")
check(review.navButtons[4].BFL_NewBadgeShown,"reset does not immediately update category badges")
review.active=false;flags:ResetCurrentReadState()
check(flags:IsUnread("useThemedDialogs"),"reset requires open settings")
-- Unread 3.2.0 options require their real client, style and editor context.
review.active = true
profile = { settingsNewReadState = { highestGroupOnly = "3.1.9" } }
for id, definition in pairs(flags.definitions) do
	if definition.revision ~= "3.2.0" then
		profile.settingsNewReadState[id] = definition.revision or "3.1.2"
	end
end

profile.settingsNewReadState["enableRulesetGroups.retail"] = nil
BFL.IsMainline = false
local function openRoute(route)
	review.route = route
	review.controlRows = {}
	review.subButtons = { navigation("", route) }
	flags:RefreshNavigation(review)
end

local function checkNewRow(key, id)
	local option = row(key)
	check(option.BFL_NewBadgeShown and option.BFL_NewSettingIDs[1] == id, key .. " lacks its NEW badge")
	return option
end

profile.settingsNewReadState["knownCharacters.specs"] = nil
openRoute("knownCharacters")
local knownOption = checkNewRow("KC_ENABLE", "knownCharacters.specs")
check(review.subButtons[1].BFL_NewBadgeShown, "Known characters navigation points to the character editor")
flags:MarkRead("knownCharacters.specs", review)
check(not knownOption.BFL_NewBadgeShown and not review.subButtons[1].BFL_NewBadgeShown,
	"Reading Known characters clears both badges")
modules.KnownCharacters = { HasSpecCatalog = function() return true end }
profile.settingsNewReadState["knownCharacters.colors"] = nil
openRoute("knownCharacters")
local palette = checkNewRow("KC_SPEC_COLORS", "knownCharacters.colors")
check(review.subButtons[1].BFL_NewBadgeShown, "Spec colors badge reaches the category")
flags:MarkRead("knownCharacters.colors", review)
check(not palette.BFL_NewBadgeShown and not review.subButtons[1].BFL_NewBadgeShown, "Palette read clears the category badge")
modules.KnownCharacters = nil
openRoute("headers")
profile.settingsNewReadState.groupHeaderBackgrounds = nil
local function groupRow(index, slot)
	local group = region(nil, "Button")
	group.orderIndex, group.BFL_SettingsExactSlots = index, true
	group.BFL_SettingGuide = { { "Name", "", "SETTINGS_GROUP_COLOR" },
		[slot] = { "Background", "", "SETTINGS_GROUP_HEADER_BACKGROUND" } }
	function group:LayoutGroupOrderBadge(width) self.badgeWidth = width end
	review.controlRows[#review.controlRows + 1] = group
	flags:BindRow(review, group, "SETTINGS_GROUP_ORDER")
	return group
end
local background, tag = groupRow(1, 5), groupRow(2, 2)
flags:RefreshNavigation(review)
check(background.BFL_NewBadgeShown and background.badgeWidth > 0 and not tag.BFL_NewBadgeShown
	and tag.badgeWidth == 0 and review.subButtons[1].BFL_NewBadgeShown, "show a single group background badge")
check(background.BFL_NewSettingIDs[5] == "groupHeaderBackgrounds" and tag.BFL_NewSettingIDs[2] == "groupHeaderBackgrounds",
	"regular and tag swatches must share the same background option")
function review:GetHoveredGuideRow() return tag end
flags:HandleClick(review, "GLOBAL_MOUSE_DOWN", "LeftButton")
flags:HandleClick(review, "GLOBAL_MOUSE_UP", "LeftButton")
check(background.BFL_NewBadgeShown, "an unrelated group action marked the background read")
function review:GetGuideSlot() return 2 end
flags:HandleClick(review, "GLOBAL_MOUSE_DOWN", "LeftButton")
flags:HandleClick(review, "GLOBAL_MOUSE_UP", "LeftButton")
check(profile.settingsNewReadState.groupHeaderBackgrounds == "3.3.0" and not background.BFL_NewBadgeShown
	and background.badgeWidth == 0, "a tag background click clears the shared badge in Classic without Table")
function review:GetGuideSlot() return 1 end
local priority = checkNewRow("SETTINGS_HIGHEST_GROUP_ONLY", "highestGroupOnly")
local rulesets = row("SETTINGS_RULESET_GROUPS")
check(not rulesets.BFL_NewBadgeShown, "Ruleset Groups is badged in Classic")
check(review.subButtons[1].BFL_NewBadgeShown and review.navButtons[3].BFL_NewBadgeShown,
	"Groups navigation misses a default-off 3.2.0 option")
function review:GetHoveredGuideRow() return priority end
flags:HandleClick(review, "GLOBAL_MOUSE_DOWN", "LeftButton")
flags:HandleClick(review, "GLOBAL_MOUSE_UP", "LeftButton")
check(profile.settingsNewReadState.highestGroupOnly == "3.2.0" and not priority.BFL_NewBadgeShown
	and not review.subButtons[1].BFL_NewBadgeShown, "reading Group Priority does not clear the row and navigation")
BFL.IsMainline = true
openRoute("headers")
local retailRulesetKey
for _, key in ipairs(BFL.LegacySettingsCatalog.search.headers.SETTINGS_GROUP_ORDER) do
	if key == "SETTINGS_RULESET_GROUPS" then retailRulesetKey = key; break end
end
check(retailRulesetKey, "Retail Ruleset Groups must be searchable and provide its localized help key")
rulesets = checkNewRow(retailRulesetKey, "enableRulesetGroups.retail")
check(review.subButtons[1].BFL_NewBadgeShown and review.navButtons[3].BFL_NewBadgeShown,
	"Retail Ruleset Groups has no aggregate badge")
flags:MarkRead("enableRulesetGroups.retail", review)
check(not rulesets.BFL_NewBadgeShown and not review.navButtons[3].BFL_NewBadgeShown,
	"Reading the Retail badge does not clear both levels")
BFL.IsForever = true
openRoute("headers")
rulesets = checkNewRow("SETTINGS_RULESET_GROUPS", "enableRulesetGroups")
check(review.subButtons[1].BFL_NewBadgeShown and review.navButtons[3].BFL_NewBadgeShown,
	"Forever Ruleset Groups has no aggregate badge")
flags:MarkRead("enableRulesetGroups", review)
check(not rulesets.BFL_NewBadgeShown and not review.navButtons[3].BFL_NewBadgeShown,
	"reading the Forever option leaves the groups category marked")
profile.settingsNewReadState.showTitleFriendAccountName = nil
openRoute("rows")
local titleAccount = checkNewRow("SETTINGS_SHOW_TITLE_FRIEND_ACCOUNT_NAME", "showTitleFriendAccountName")
check(review.subButtons[1].BFL_NewBadgeShown and review.navButtons[4].BFL_NewBadgeShown,
	"The Forever title account option aggregates to the rows and appearance badges")
function review:GetHoveredGuideRow() return titleAccount end
flags:HandleClick(review, "GLOBAL_MOUSE_DOWN", "LeftButton")
flags:HandleClick(review, "GLOBAL_MOUSE_UP", "LeftButton")
check(profile.settingsNewReadState.showTitleFriendAccountName == "3.2.6" and not titleAccount.BFL_NewBadgeShown,
	"Clicking the title account option marks it read for 3.2.6")
BFL.IsForever = false
check(not flags:IsAvailable(flags.definitions.showTitleFriendAccountName, review),
	"Clients without the Forever option do not show its badge")

local selectable, tableActive = false, false
modules.FriendsUI = {
	IsTableStyleSelectable = function() return selectable end,
	IsTableActive = function() return tableActive end,
}
openRoute("layout")
local windowLockButton = checkNewRow("SETTINGS_SHOW_WINDOW_LOCK_BUTTON", "showWindowLockButton")
check(review.navButtons[4].BFL_NewBadgeShown, "The window lock setting marks Appearance without Table support")
flags:MarkRead("showWindowLockButton", review)
check(not windowLockButton.BFL_NewBadgeShown and not review.navButtons[4].BFL_NewBadgeShown,
	"unsupported Table style keeps Appearance marked after reading the lock button setting")
selectable = true
openRoute("layout")
local style = checkNewRow("SETTINGS_FRIENDS_UI_STYLE", "tableInterfaceStyle")
local styleSwitch = checkNewRow("TABLE_SHOW_STYLE_SWITCH", "showInterfaceStyleSwitch")
flags:MarkRead("tableInterfaceStyle", review)
check(not style.BFL_NewBadgeShown and styleSwitch.BFL_NewBadgeShown and review.subButtons[1].BFL_NewBadgeShown,
	"reading the Table style badge also clears the separate header switch")
flags:MarkRead("showInterfaceStyleSwitch", review)
check(not review.navButtons[4].BFL_NewBadgeShown, "Appearance stays badged after reading both Layout settings")

local availableThemes = {}
modules.ThemeManager = { IsThemeAvailable = function(_, themeID) return availableThemes[themeID] end }
openRoute("theme")
check(not review.subButtons[1].BFL_NewBadgeShown, "unavailable theme choices mark the Theme page")
for _, themeID in ipairs({ "atrocity", "msuf" }) do
	availableThemes[themeID] = true
	openRoute("theme")
	checkNewRow("SETTINGS_THEME_DROPDOWN", "externalThemeChoices")
	check(review.subButtons[1].BFL_NewBadgeShown and review.navButtons[4].BFL_NewBadgeShown,
		themeID .. " does not mark the Theme navigation")
	availableThemes[themeID] = nil
end

local column = { id = "status" }
modules.TableView = {
	EditorColumn = function() return column end,
	CanWrap = function(_, entry) return entry.id ~= "status" end,
}
openRoute("table")
check(not review.subButtons[1].BFL_NewBadgeShown, "inactive Table page has an unread badge")
tableActive = true
profile.settingsNewReadState["table.columns"] = "3.2.0"
openRoute("table")
checkNewRow("TABLE_COLUMNS", "table.columns")
flags:MarkRead("table.columns", review)
local savedViews = checkNewRow("TABLE_SAVED_VIEWS", "table.savedViews")
check(review.subButtons[1].BFL_NewBadgeShown, "saved views mark the Table navigation")
flags:MarkRead("table.savedViews", review)
check(not savedViews.BFL_NewBadgeShown, "opening saved views clears its badge")
local alignment = checkNewRow("TABLE_COLUMN_ALIGNMENT", "table.alignment")
check(review.subButtons[1].BFL_NewBadgeShown, "alignment marks the Table page even for icon columns")
flags:MarkRead("table.alignment", review)
check(not alignment.BFL_NewBadgeShown and not review.subButtons[1].BFL_NewBadgeShown,
	"reading alignment clears the row badge and the Table navigation badge")
check(profile.settingsNewReadState["table.alignment"] == "3.2.0", "column alignment remembers its read state")
column = { id = "name" }
openRoute("table")
checkNewRow("TABLE_TEXT_DISPLAY", "table.wrap")
check(review.subButtons[1].BFL_NewBadgeShown, "selecting a wrappable column does not mark the Table page")
flags:MarkRead("table.wrap", review)
check(not review.subButtons[1].BFL_NewBadgeShown, "built-in column shows unread custom controls")
column = { id = "tags" }
openRoute("table")
checkNewRow("TABLE_TAG_LAYOUT", "table.tagsWrap")
check(not flags:IsAvailable(flags.definitions["table.wrap"], review), "the text badge is unavailable for Friend Tags")
check(review.subButtons[1].BFL_NewBadgeShown, "unread Tag layout marks the Table page")
flags:MarkRead("table.tagsWrap", review)
check(profile.settingsNewReadState["table.tagsWrap"] == "3.2.0", "Tag layout remembers its read state")
check(not review.subButtons[1].BFL_NewBadgeShown, "reading Tag layout clears the page badge")
column = { id = "custom:1", format = "%name%" }
openRoute("table")
checkNewRow("TABLE_HEADING", "table.title")
checkNewRow("TABLE_FORMAT", "table.format")
checkNewRow("TABLE_SORT_FIELD", "table.sortfield")
for _, id in ipairs({ "table.title", "table.format", "table.sortfield" }) do
	flags:MarkRead(id, review)
	check(profile.settingsNewReadState[id] == "3.2.0", id .. " has the wrong introduction revision")
end
check(not review.subButtons[1].BFL_NewBadgeShown and not review.navButtons[2].BFL_NewBadgeShown,
	"reading the Table editor options does not clear its page and category")

local packLoaded = false
modules.ClassIconPacks = { HasChoices = function() return packLoaded end }
openRoute("rows")
check(not flags:IsAvailable(flags.definitions["rows.classIcons"], review), "class style requires a loaded pack")
packLoaded = true
openRoute("rows")
checkNewRow("TABLE_CLASS_ICON_STYLE", "rows.classIcons")
check(review.subButtons[1].BFL_NewBadgeShown, "class style marks Display Options")
local oldSettings = profile.settingsNewReadState
local oldValue = profile.showSelfInFriendsList
local revision = flags.definitions["rows.classIcons"].revision
flags:MarkPageRead(review)
check(not flags:IsUnread("rows.classIcons") and flags:IsUnread("table.classIcons"), "reading a page preserves the other route for a shared option")
check(profile.showSelfInFriendsList == oldValue, "only read state changed")
local acknowledged = profile.settingsNewReadState
flags:MarkPageRead(review)
check(acknowledged == profile.settingsNewReadState, "no second write on an acknowledged page")
flags.definitions["rows.classIcons"].revision = "next"
check(flags:IsUnread("rows.classIcons"), "a later revision shows again")
flags.definitions["rows.classIcons"].revision = revision
profile.settingsNewReadState = oldSettings
openRoute("table")
checkNewRow("TABLE_CLASS_ICON_STYLE", "table.classIcons")
openRoute("rows")
flags:MarkRead("rows.classIcons", review)
check(not flags:IsUnread("table.classIcons") and not flags:IsUnread("rows.classIcons"),
	"both entries for the same class style share their read state")

local modernTooltipsAvailable = false
function BFL:CanUseModernFriendTooltip() return modernTooltipsAvailable end
openRoute("rows")
check(not flags:IsAvailable(flags.definitions.useLegacyFriendTooltip, review), "legacy-tooltip option is hidden in Legacy")
modernTooltipsAvailable = true
openRoute("rows")
checkNewRow("SETTINGS_LEGACY_FRIEND_TOOLTIP", "useLegacyFriendTooltip")

-- Menus attach through Blizzard's compositor rather than retaining custom
-- child frames or skin markers on pooled menu rows.
local pooled=region();pooled.GetTextWidth=function() return 24 end
pooled.Label,pooled.BGLabel=region(),region()
for _,text in ipairs({pooled.Label,pooled.BGLabel}) do text.SetFont=function() end end
env.GameFontHighlight={GetFont=function() return "Fonts/test.ttf",12,"" end}
env.GameFontNormal_NoShadow=env.GameFontHighlight
local menuButton=region();menuButton.fontString=region(menuButton,"FontString")
function menuButton:AttachTemplate(template) check(template=="BFLNewFeatureLabelMenuTemplate","menu badge uses a shared Blizzard font pool");return pooled end
env.MenuTemplates={AttachNewFeatureFrame=function(parent) check(parent==menuButton,"badge attaches to another menu row");return pooled end}
local description={AddInitializer=function(self,callback) self.initialize=callback end}
modules.NewFeatureBadge:AttachToMenu(description)
local beforeFrames=frameCreations;description.initialize(menuButton)
check(frameCreations==beforeFrames,"menu badge allocates persistent child frames")
check(pooled.scale==1 and pooled.mouse==false and not pooled.BFL_DarkManagedSubtree,"menu badge changes the compositor coordinate space or leaves skin state")
check(pooled.points[1][2]==menuButton.fontString,"menu badge is detached from its item text")
do
	local tableActive, column = true, { id = "note" }
	modules.FriendsUI = { IsTableActive = function() return tableActive end, IsTableStyleSelectable = function() return true end }
	modules.TableView = { editorView = "friends", EditorColumn = function() return column end,
		HasView = function() return true end, CanStyleColumn = function(_, value) return value.id ~= "status" end,
		CanWrap = function(_, value) return value.id ~= "status" end }
	BFL.IsMainline = true
	profile = { settingsNewReadState = {} }
	for id, definition in pairs(flags.definitions) do
		profile.settingsNewReadState[id] = definition.revision or "3.1.2"
	end
	profile.settingsNewReadState.showSelfInFriendsList = nil
	openRoute("rows")
	checkNewRow("SETTINGS_SHOW_SELF", "showSelfInFriendsList")
	for _, option in ipairs({
		{ "table.font", "TABLE_COLUMN_FONT" }, { "table.fontSize", "TABLE_COLUMN_FONT_SIZE" },
		{ "table.fontFlags", "SETTINGS_FONT_FLAGS" }, { "table.fontColor", "SETTINGS_FONT_COLOR" },
	}) do
		profile.settingsNewReadState[option[1]] = nil
		openRoute("table")
		local control = checkNewRow(option[2], option[1])
		function review:GetHoveredGuideRow() return control end
		flags:HandleClick(review, "GLOBAL_MOUSE_DOWN", "LeftButton")
		flags:HandleClick(review, "GLOBAL_MOUSE_UP", "LeftButton")
		check(not control.BFL_NewBadgeShown and profile.settingsNewReadState[option[1]] == "3.3.0",
			"clicking a font control records its own read revision")
	end
	profile.settingsNewReadState["table.font"] = nil
	openRoute("table")
	checkNewRow("TABLE_COLUMN_FONT", "table.font")
	column = { id = "status" }
	flags:MarkPageRead(review)
	check(flags:IsUnread("table.font"), "recheck the availability of the selected column on click")
	check(not flags:IsAvailable(flags.definitions["table.font"], review), "an icon-only column has no font badge")
	check(flags:RouteUnread("table", review), "table navigation retains the badge while other columns can be styled")
	tableActive = false
	check(not flags:RouteUnread("table", review), "font badges require the active table")
end
do
	profile.settingsNewReadState.toastQuickJoin = nil
	BFL.IsMainline = false
	openRoute("notifications")
	check(not review.subButtons[1].BFL_NewBadgeShown, "Classic notifications advertise Quick Join")
	BFL.IsMainline = true
	openRoute("notifications")
	local quick = checkNewRow("TAB_QUICK_JOIN", "toastQuickJoin")
	check(review.subButtons[1].BFL_NewBadgeShown and review.navButtons[2].BFL_NewBadgeShown,
		"Quick Join needs a navigation badge before native notifications are available")
	function review:GetHoveredGuideRow() return quick end
	flags:HandleClick(review, "GLOBAL_MOUSE_DOWN", "LeftButton")
	flags:HandleClick(review, "GLOBAL_MOUSE_UP", "LeftButton")
	check(not quick.BFL_NewBadgeShown and not review.subButtons[1].BFL_NewBadgeShown
		and profile.settingsNewReadState.toastQuickJoin == "3.3.0", "reading Quick Join clears its badge")
	for _, entry in ipairs({
		{ "toastSoundOnline", "NOTIF_SOUND_ONLINE" }, { "toastSoundOffline", "NOTIF_SOUND_OFFLINE" },
		{ "toastWrap1", "NOTIF_WRAP1" }, { "toastWrap2", "NOTIF_WRAP2" }, { "toastWrap3", "NOTIF_WRAP3" },
		{ "toastSoundQuickJoin", "NOTIF_SOUND_QUICK_JOIN", true }, { "toastQuickJoinAccent", "NOTIF_QUICK_JOIN_COLOR", true },
	}) do
		local id, key, group = entry[1], entry[2], entry[3]
		profile.settingsNewReadState[id] = nil
		BFL.IsMainline = false
		openRoute("notifications")
		check(review.subButtons[1].BFL_NewBadgeShown == not group, "Classic notification availability " .. id)
		BFL.IsMainline = true
		openRoute("notifications")
		local control = checkNewRow(key, id)
		check(review.subButtons[1].BFL_NewBadgeShown and review.navButtons[2].BFL_NewBadgeShown, "notification badges " .. id)
		function review:GetHoveredGuideRow() return control end
		flags:HandleClick(review, "GLOBAL_MOUSE_DOWN", "LeftButton")
		flags:HandleClick(review, "GLOBAL_MOUSE_UP", "LeftButton")
		check(not control.BFL_NewBadgeShown and not review.subButtons[1].BFL_NewBadgeShown
			and profile.settingsNewReadState[id] == "3.3.0", "read notification setting " .. id)
	end
end
io.write(string.format("PASS: per-setting New flags, click reading and category aggregation (%d checks)\n",checks))
