-- lua tools/BFL-SettingsPresentationSmoke.lua <repo>
-- Exercise production routing and adapter dispatch without shared native popups.
local root, checks = arg[1] or ".", 0
local function check(value,message) checks=checks+1;assert(value,message) end
local function read(path) local f=assert(io.open(root.."/"..path,"rb"));local s=f:read("*a"):gsub("\r\n","\n");f:close();return s end
local function method(path,owner,name,env)
 local s=read(path);local a=assert(s:find("function "..owner..":"..name.."(",1,true));local b=s:find("\nfunction ",a+1,true) or #s+1
 local c=s:find("\nlocal function ",a+1,true);if c and c<b then b=c end
 assert(load(s:sub(a,b-1),name,"t",env))()
end
local modules,theme={},"blizzard"
local BFL={L={},modules=modules}
function BFL:RegisterModule(name,m) modules[name]=m;return m end
function BFL:GetInteractionModule(name) return self:GetModule(name) end
function BFL:GetModule(name) return modules[name] end
function BFL:GetEffectiveTheme() return theme end
function BFL:UsesDarkSkinTheme() return theme=="dark" or theme=="custom" end
local settings={}
function settings:ShowLegacy(category,section) self.opened={category,section};self.opens=(self.opens or 0)+1 end
modules.Settings=settings
local env=setmetatable({BFL=BFL,Settings=settings,BetterFriendlistDB={enableSettingsCenterBeta=true}}, {__index=_G})
for _,name in ipairs({"IsSettingsCenterEnabled","ShowSettingsCenter","Show","ShowChangelog"}) do method("Modules/Settings.lua","Settings",name,env) end
check(not settings:IsSettingsCenterEnabled(),"saved beta opt-in can still reopen Settings Center")
settings:Show();settings:ShowSettingsCenter();settings:ShowChangelog()
check(settings.opens==3,"settings/changelog/compatibility link did not open standard Settings")
check(env.BetterFriendlistDB.enableSettingsCenterBeta==true,"routing rewrote an imported profile")
local toc=read("BetterFriendlist.toc")
check(not toc:find("LibSettingsDesigner",1,true) and not toc:find("Modules\\SettingsDesigner.lua",1,true),"retired Center still loads")
check(not read("BetterFriendlist_Settings/Data/LegacySettingsCatalog.lua"):find("SETTINGS_ENABLE_SETTINGS_CENTER",1,true),"retired option remains searchable")

do
 local loadAttempts, opened, fallback, loadsSuccessfully = 0, nil, nil, false
 local owner = {internals={}}
 local oldSettings = modules.Settings
 modules.Settings = owner
 BFL.UI = {CONSTANTS={}}
 BFL.OPTIONS_ADDON = "BetterFriendlist_Settings"
 local frame = {Show=function() end}
 local frameSettings = {
  IsSettingsWindowDetached=function() return true end,
  InitializeSettingsWindow=function() end,
  ApplySettingsWindowAttachment=function() end,
 }
 local oldFrameSettings = modules.FrameSettings
 modules.FrameSettings = frameSettings
 local openingEnv = setmetatable({Settings=owner, BFL=BFL, _G={BetterFriendlist=BFL}}, {__index=_G})
 openingEnv.StaticPopupDialogs = {}
 local oldChangelog = modules.Changelog
 assert(load(read("Modules/Changelog.lua"), "core Changelog", "t", openingEnv))("BetterFriendlist", BFL)
 assert(load(read("Modules/Database.lua"), "core DB", "t", openingEnv))("BetterFriendlist", BFL)
 assert(load(read("Modules/FilterSortRegistry.lua"), "core FilterSortRegistry", "t", openingEnv))("BetterFriendlist", BFL)
 assert(load(read("Modules/SettingsComponents.lua"), "core SettingsComponents", "t", openingEnv))("BetterFriendlist", BFL)
 assert(load(read("Modules/AutoRaidAssist.lua"), "core AutoRaidAssist", "t", openingEnv))("BetterFriendlist", BFL)
 openingEnv.C_AddOns = {LoadAddOn=function(addon)
  loadAttempts=loadAttempts+1
  assert(addon=="BetterFriendlist_Settings")
  if not loadsSuccessfully then return false,"MISSING" end
  local namespace = {}
  for path in read(addon.."/"..addon..".toc"):gmatch("[^\n]+") do
   if path:match("%.lua$") then
    assert(load(read(addon.."/"..path:gsub("\\","/")), path, "t", openingEnv))(addon,namespace)
   elseif path:match("^BetterFriendlist_Settings%.xml ") then
    openingEnv.BetterFriendlistSettingsFrame = frame
   end
  end
  function owner:LoadSettings() end
  function owner:RefreshCategories() end
  function owner:RefreshVisibleWindowAnchor() end
  function owner:SelectCategory(category) fallback=category end
  function owner:ScrollToLegacySection() end
  check(namespace.BFL==BFL and modules.LegacySettingsReview and modules.SettingsPreviewDock
    and BFL.LegacySettingsCatalog and BFL.LegacySettingsSocialSamples and owner.ProfileDialogFrames
    and modules.Changelog.ReadReleaseNotes and owner.ProfileTransfer and modules.FilterSortRegistry.CreateCustomQuickFilter
    and owner.QuickFilterDrafts and owner.BuildQuickFilterForm and owner.GetQuickFilterDraft and owner.OpenSmartGroupFilter
    and BFL.SettingsComponents.CreateSliderWithColorPicker and modules.AutoRaidAssist.RenderSettingsPage,
    "lazy settings used the wrong addon namespace")
  modules.LegacySettingsReview.Open=function(_, actualFrame, actualOwner, category, section)
   check(actualFrame==frame and actualOwner==owner,"lazy settings changed the frame or owner")
   opened={category,section}
  end
  return true
 end}
 function BFL:LoadOnDemandAddOn(name) return openingEnv.C_AddOns.LoadAddOn(name) end
 method("Modules/Settings.lua","Settings","LoadReview",openingEnv)
 method("Modules/Settings.lua","Settings","ShowLegacy",openingEnv)
 check(loadAttempts==0 and not modules.LegacySettingsReview and not openingEnv.BetterFriendlistSettingsFrame
   and not modules.Changelog.ReadReleaseNotes and not BFL.SettingsComponents.CreateSliderWithColorPicker
   and not modules.AutoRaidAssist.RenderSettingsPage,"settings loaded before the first open")
 owner:ShowLegacy(2)
 check(loadAttempts==1 and not fallback,"a missing settings companion opened an empty window")
 loadsSuccessfully=true
 owner:ShowLegacy("groups","layout")
 check(loadAttempts==2 and opened[1]=="groups" and opened[2]=="layout","first open lost its requested settings route")
 owner:ShowLegacy("theme")
 check(loadAttempts==2 and opened[1]=="theme","reopening settings loaded the same addon again")
 modules.FrameSettings,modules.LegacySettingsReview,modules.SettingsPreviewDock=oldFrameSettings,nil,nil
 modules.Changelog = oldChangelog
 modules.Settings, BFL.LoadOnDemandAddOn = oldSettings, nil
 BFL.LegacySettingsCatalog,BFL.LegacySettingsSocialSamples=nil,nil
end
-- Revisit a shared page, then change the profile and revisit it again.
do
 local pageSettings = {}
 local tab = { Show = function() end }
 local refreshes, presentations = 0, 0
 local review = { active = true, route = "layout" }
 modules.LegacySettingsReview = review
 function review:OnBuilt() presentations = presentations + 1 end
 function pageSettings:RefreshMainFrameControls() end
 local pageEnv = setmetatable({ Settings = pageSettings, BFL = BFL }, { __index = _G })
 method("BetterFriendlist_Settings/Modules/SettingsPanel.lua", "Settings", "NotifyLegacyReviewTabBuilt", pageEnv)
 method("BetterFriendlist_Settings/Modules/SettingsPanel.lua", "Settings", "ShowCategoryControls", pageEnv)
 local function refresh()
  refreshes = refreshes + 1
  tab.components = {}
  pageSettings:NotifyLegacyReviewTabBuilt(tab)
 end
 pageSettings:ShowCategoryControls(tab, refresh)
 local controls = tab.components
 review.route = "behavior"
 pageSettings:ShowCategoryControls(tab, refresh)
 check(refreshes == 1 and presentations == 2 and tab.components == controls, "shared routes rebuilt their controls")
 BFL.SettingsVersion = 1
 pageSettings:ShowCategoryControls(tab, refresh)
 check(refreshes == 2 and tab.components ~= controls, "a profile change left the page stale")
 pageSettings:ShowCategoryControls(tab, refresh)
 check(refreshes == 2 and presentations == 4, "the newly built page was not reused")
 BFL.SettingsVersion, modules.LegacySettingsReview = nil, nil
end
-- Table routes through the existing Settings window without creating general controls.
do
 local oldReview=modules.LegacySettingsReview
 local oldTable=modules.TableView
 local oldUI,oldLoadTable=BFL:GetModule("FriendsUI"),BFL.LoadTableView
 local previous={Hide=function(self) self.hidden=true end}
 local current={Hide=function(self) self.hidden=true end}
 local tab={components={previous}}
 local collects,layouts=0,0
 local editor={}
 function editor:Build(parent,rows,onLayoutChanged)
  check(parent==tab,"the Table editor uses the active General tab container")
  collects=collects+1
  rows[1]=current
  self.onLayoutChanged=onLayoutChanged
 end
 local loads=0
 modules.TableView=nil
 modules.FriendsUI={IsTableActive=function() return true end}
 function BFL:LoadTableView()
  if not modules.TableView then
   loads=loads+1
   modules.TableView={}
  end
  return modules.TableView
 end
 modules.TableSettings=editor
 modules.LegacySettingsReview={active=true,route="table"}
 local pageSettings={}
 function pageSettings:ShowLegacy(category,anchor) self.anchor=anchor end
 local pageEnv=setmetatable({
  BFL=BFL,Settings=pageSettings,settingsFrame={ContentScrollFrame={Content={GeneralTab=tab}}},
  Components=setmetatable({},{__index=function() error("Table opened an unrelated Settings control") end}),
  GetDB=function() return {} end,
 },{__index=_G})
 function pageSettings:NotifyLegacyReviewTabBuilt(parent)
  check(parent==tab and tab.components[1]==current,"only current Table rows reach the shared Settings layout")
  layouts=layouts+1
 end
 method("Modules/Settings.lua","Settings","ShowLegacyReview",pageEnv)
 method("BetterFriendlist_Settings/Modules/SettingsPanel.lua","Settings","GetLegacyFrame",pageEnv)
 for _,n in ipairs({"RefreshTablePage","RefreshGeneralTab"}) do method("BetterFriendlist_Settings/Modules/GeneralSettingsTab.lua","Settings",n,pageEnv) end
 pageSettings:ShowLegacyReview("table")
 check(pageSettings.anchor=="table","the direct Table route skips the Settings home page")
 check(pageSettings:RefreshGeneralTab() and previous.hidden and loads==1,"the Table route loads its model before building controls")
 check(pageSettings:RefreshGeneralTab() and not current.hidden and collects==2,"reopening retains displayed Table rows")
 editor.onLayoutChanged()
 check(layouts==3,"editor layout changes use the same shared Settings route")
 modules.TableSettings=nil
 modules.TableView,modules.LegacySettingsReview=oldTable,oldReview
 modules.FriendsUI,BFL.LoadTableView=oldUI,oldLoadTable
end
local hints={frame={Hide=function() end}}
local hintEnv=setmetatable({BFL=BFL,FeatureHints=hints,HasAction=function() return true end},{__index=_G})
method("BetterFriendlist_Interactions/Modules/FeatureHints.lua","FeatureHints","OpenEntry",hintEnv)
hints:OpenEntry({page="groups.management",category=3,legacySection="groupManagement"})
check(settings.opened[1]==3 and settings.opened[2]=="groupManagement","hint lost its direct standard-Settings destination")
local function widget()
 return {SetBackdrop=function(self,value) self.nativeBackdrop=value end,SetBackdropColor=function() end,SetBackdropBorderColor=function() end}
end
local frame=widget();frame.EditBox=widget();frame.button1=widget();frame.button2=widget()
local eui={IsSkinEnabled=function() return theme=="ellesmereui" end}
eui.facade={Shell=function(w) w.theme=theme end,EditBox=function(w) w.theme=theme end}
function eui:SkinActionButton(w) if w then w.theme=theme end end
local euiEnv=setmetatable({EllesmereUISkin=eui,SafeCall=function(api,key,...) return api[key](...) end},{__index=_G})
method("BetterFriendlist_ExternalSkins/Modules/EllesmereUISkin.lua","EllesmereUISkin","SkinInputDialog",euiEnv)
modules.EllesmereUISkin=eui
local elv={}
function elv:SkinModernEditBox(_,w) if w then w.theme=theme end end
function elv:SkinModernButton(_,w) w.theme=theme end
local elvEnv=setmetatable({ElvUISkin=elv,GetActiveSettingsSkin=function() return theme=="elvui" and {} end,
 EnsureTransparentBackdrop=function(w) w.backdrop={} end,ApplyModernElvUIBackdrop=function(_,w) w.theme=theme end},{__index=_G})
method("BetterFriendlist_ExternalSkins/Modules/ElvUISkin.lua","ElvUISkin","SkinInputDialog",elvEnv)
modules.ElvUISkin=elv
modules.SkinEngine={IsActive=function() return BFL:UsesDarkSkinTheme() end,RestoreFrame=function(w) w.theme=nil end}
for _,key in ipairs({"SkinFrame","SkinEditBox","SkinButton"}) do modules.SkinEngine[key]=function(_,w) w.theme=theme end end
local dialogs={inputDialog=frame}
local dialogEnv=setmetatable({BFL=BFL,Dialogs=dialogs},{__index=_G})
method("BetterFriendlist_Interactions/Modules/Dialogs.lua","Dialogs","RefreshInputDialogTheme",dialogEnv)
local shared={theme="FrameColor"};dialogEnv.StaticPopup1=shared
for _,nextTheme in ipairs({"blizzard","dark","custom","ellesmereui","elvui"}) do
 theme=nextTheme;dialogs:RefreshInputDialogTheme()
 for _,w in ipairs({frame,frame.EditBox,frame.button1,frame.button2}) do check(w.theme==(theme~="blizzard" and theme or nil),"private input dialog control missed "..theme) end
 check(shared.theme=="FrameColor","BFL changed a shared popup")
end
local styled={}
function eui:SkinCheckbox(w) if w then styled[w]=true end end
function eui:SkinIconButton() end
method("BetterFriendlist_ExternalSkins/Modules/EllesmereUISkin.lua","EllesmereUISkin","SkinRequestedActionControls",euiEnv)
theme="ellesmereui"
local assist={};eui:SkinRequestedActionControls({RaidFrame={ControlPanel={EveryoneAssistCheckbox=assist}}})
check(styled[assist],"EUI Assist All checkbox was skipped")
-- Execute the real list icon construction with atlas, legacy texture and custom references.
assert(loadfile(root.."/Modules/FilterSortRegistry.lua","t",env))("BetterFriendlist",BFL)
local registry=modules.FilterSortRegistry
local sharedFilterRegistry = registry
BFL.HasAtlas=function() return true end
BFL.GetAtlasOrTextureMarkup=function(atlas,_,height,width) return string.format("|A%s:%d:%d|a",atlas,height,width) end
check(registry:GetQuickFilterIcon("wowonline")==registry:GetQuickFilterIcon("wow"),"WoW Online and WoW Only use different built-in icons")
BFL.Compat={GetAtlasInfo=function() return {width=96,height=64} end}
check(registry:FormatIcon("logo-wow-forever",24):find(":27:18",1,true),"Forever icon loses its native aspect ratio or remains undersized")
-- Use the actual EUI state binder for both Modern buttons and Classic dropdowns.
local euiSource=read("BetterFriendlist_ExternalSkins/Modules/EllesmereUISkin.lua")
local a=assert(euiSource:find("local function ReflectControlState(",1,true))
local b=assert(euiSource:find("local function SkinWidget(",a,true))
local stateEnv=setmetatable({EllesmereUISkin=eui},{__index=_G})
assert(load(euiSource:sub(a,b-1).."\nBind=BindControlState", "EUI control state", "t", stateEnv))()
local function control(classic)
 local w={alpha=1,enabled=true,hooks={}}
 function w:GetAlpha() return self.alpha end
 function w:SetAlpha(v) self.alpha=v end
 function w:IsEnabled() return self.enabled end
 function w:HookScript(event,callback) self.hooks[event]=callback end
 function w:HasScript() return true end
 w.Text={SetTextColor=function(self,r,g,blue) self.gray=r==g and g==blue and r==.5 end}
 if classic then
  w.Button={enabled=true,hooks={},IsEnabled=w.IsEnabled,HookScript=w.HookScript,HasScript=w.HasScript}
  w.IsEnabled=nil
 end
 return w
end
theme="ellesmereui"
for _,classic in ipairs({false,true}) do
 local w=control(classic);local target=classic and w.Button or w
 stateEnv.Bind(w)
 check(w.alpha==1,"enabled EUI control was dimmed")
 target.enabled=false;target.hooks.OnDisable()
 check(w.alpha==.4 and w.Text.gray,"disabled EUI control still looks active")
 target.enabled=true;target.hooks.OnEnable()
 check(w.alpha==1 and not w.Text.gray,"re-enabling EUI control loses its normal appearance")
end
-- Disabled rows must still provide their hover/pin feedback.
local review={content={},ApplyModernSettingSelection=function() return true end,GetGuideBoundary=function() return 0 end}
local tint={fill={}}
function tint:ClearAllPoints() end;function tint:SetPoint() end;function tint:SetFrameLevel() end
function tint:Show() self.shown=true end
function tint:Hide() self.shown=false end
review.hoverTint=tint
local hoverEnv=setmetatable({Review=review,BFL=BFL},{__index=_G})
method("BetterFriendlist_Settings/Modules/LegacySettingsReview.lua","Review","ShowSettingHelpHighlight",hoverEnv)
review:ShowSettingHelpHighlight({BFL_SettingDisabled=true,GetWidth=function() return 300 end,GetFrameLevel=function() return 10 end},1)
check(tint.shown,"disabled setting rows suppress their hover highlight")
-- The real hover callback must not exclude Tab Position or any Friend Tabs slot.
local hoverRow={BFL_SettingGuide={{"Tab Position","Description"}}}
review.active=true;review.guideRowsByFrame={};review.route="friendTabs"
review.IsHelpInteractionLocked=function() return false end
review.GetHoveredGuideRow=function() return hoverRow end
review.GetGuideSlot=function() return 1 end
review.ShowSettingHelp=function(self, _, _, highlight) self.previewHighlighted=highlight end
review.ShowSettingHelpHighlight=function() review.highlighted=true end
method("BetterFriendlist_Settings/Modules/LegacySettingsReview.lua","Review","ShouldHighlightSettingHover",hoverEnv)
method("BetterFriendlist_Settings/Modules/LegacySettingsReview.lua","Review","UpdateSettingHelpHover",hoverEnv)
review:UpdateSettingHelpHover()
check(review.highlighted,"Friend Tabs settings suppress their hover highlight")
review.highlighted=false;hoverRow.BFL_SettingsExactSlots=true
review:UpdateSettingHelpHover()
check(not review.highlighted,"sortable tab visibility/order fields lost their deliberate hover exception")
review.route = "headers"
hoverRow.BFL_SuppressSettingHover = true
tint:Show()
review:UpdateSettingHelpHover()
check(not review.highlighted and not tint.shown and review.previewHighlighted == false,
	"group controls display a hover highlight in the list or preview")
hoverRow.BFL_SuppressSettingHover = nil
review:UpdateSettingHelpHover()
check(review.highlighted and review.previewHighlighted,"ordinary settings on the groups page lost their hover highlight")
-- Layout/reopening restores native portrait corners even after the first skin.
local elvSource=read("BetterFriendlist_ExternalSkins/Modules/ElvUISkin.lua")
local headerStart=assert(elvSource:find("local function SkinSettingsPreviewHeader(",1,true))
local headerEnd=assert(elvSource:find("local function SkinSettingsPreviewScene(",headerStart,true))
local skins=0
local shellEnv=setmetatable({CallElvUIHandler=function() skins=skins+1;return true end,
 SetTextureAlpha=function() end,ApplyModernElvUIBackdrop=function(_,w) w.backdropRestored=true end},{__index=_G})
assert(load(elvSource:sub(headerStart,headerEnd-1).."\nSkinPreviewHeader=SkinSettingsPreviewHeader","ElvUI preview shell","t",shellEnv))()
local function visible()
 return {shown=true,IsShown=function(self) return self.shown end,Hide=function(self) self.shown=false end}
end
local header=visible();header.native=visible();header.native.NineSlice=visible();header.native.Bg=visible()
header.topSurface={};header.tag={};header.battleNet={}
local adapter={SkinModernEditBox=function() end,SkinModernDropdown=function() end,SkinModernButton=function() end}
for _=1,3 do
 header.native.NineSlice.shown=true;header.native.Bg.shown=true
 shellEnv.SkinPreviewHeader(adapter,{}, {},header)
 check(not header.native.NineSlice.shown and not header.native.Bg.shown,"ElvUI preview restores native shell artwork after reopening")
 check(header.native.backdropRestored,"ElvUI preview loses its backdrop after layout")
end
check(skins==1,"preview refresh repeatedly rebuilds the ElvUI frame")
-- Build the preview toggle through the actual Settings action factory, then
-- execute its real style dispatch and ElvUI button renderer (not the icon path).
local components,creationEnv={},{}
BFL.SettingsComponents=components
setmetatable(creationEnv,{__index=_G})
creationEnv.BFL,creationEnv.Components,creationEnv.FIELD_WIDTH=BFL,components,170
local function texture()
 return {alpha=1,SetAlpha=function(self,v) self.alpha=v end,SetSize=function() end,SetPoint=function() end}
end
creationEnv.CreateFrame=function(_,_,parent,template)
 local w={template=template,normal=texture(),pushed=texture(),disabled=texture(),highlight=texture()}
 w.NormalTexture=w.disabled -- Native fields can alias a different state texture.
 function w:GetNormalTexture() return self.normal end
 function w:GetPushedTexture() return self.pushed end
 function w:GetDisabledTexture() return self.disabled end
 function w:GetHighlightTexture() return self.highlight end
 function w:SetSize() end;function w:SetText() end
 function w:SetNormalFontObject() end;function w:SetHighlightFontObject() end;function w:SetDisabledFontObject() end
 function w:CreateTexture() return texture() end
 return w
end
method("Modules/SettingsComponents.lua","Components","GetActionButtonTemplate",creationEnv)
local componentSource = read("Modules/SettingsComponents.lua")
local helperStart = assert(componentSource:find("local function BuildFrame(", 1, true))
local helperEnd = assert(componentSource:find("local function BindSlider(", helperStart, true))
assert(load(componentSource:sub(helperStart, helperEnd - 1) .. "\n_G.BuildFrame, _G.BindBuildScript = BuildFrame, BindBuildScript",
	"Settings button helpers", "t", setmetatable({ _G = creationEnv }, { __index = creationEnv })))()
method("Modules/SettingsComponents.lua","Components","CreateButton",creationEnv)
local dock={};creationEnv.Dock=dock
method("BetterFriendlist_Settings/Modules/SettingsPreviewDock.lua","Dock","CreateToggle",creationEnv)
local style={};local styleEnv=setmetatable({BFL=BFL,LegacySettingsStyle=style},{__index=_G})
method("Modules/LegacySettingsStyle.lua","LegacySettingsStyle","SkinActions",styleEnv)
elvEnv.SetTextureAlpha=function(t,v) if t then t:SetAlpha(v) end end
elvEnv.CallElvUIHandler=function(_,handler,w) check(handler=="HandleButton","preview bypasses the standard ElvUI button handler");w.handled=true;return true end
elvEnv.ApplyModernElvUIBackdrop=function(_,w) w.surfaceShown=true end
local stateStart=assert(elvSource:find("local function HideButtonStateTextures(",1,true))
local stateEnd=assert(elvSource:find("local function HideModernNativeChrome(",stateStart,true))
assert(load(elvSource:sub(stateStart,stateEnd-1).."\nHideButtonStateTexturesExport=HideButtonStateTextures","native states","t",elvEnv))()
elvEnv.HideButtonStateTextures=elvEnv.HideButtonStateTexturesExport
method("BetterFriendlist_ExternalSkins/Modules/ElvUISkin.lua","ElvUISkin","SkinModernButton",elvEnv)
method("BetterFriendlist_ExternalSkins/Modules/ElvUISkin.lua","ElvUISkin","SkinSettingsActions",elvEnv)
theme="elvui"
for _,mode in ipairs({{true,true},{true,false},{false,false}}) do
 BFL.IsMainline=mode[1];modules.FriendsUI={IsModernActive=function() return mode[2] end}
 local toggle=dock:CreateToggle({})
 local reference=components:CreateButton({},"Reference")
 check(toggle.template==reference.template,"preview uses a different template from the other Settings buttons")
 check(toggle.template==(mode[1] and mode[2] and "SharedButtonTemplate" or "UIPanelButtonTemplate"),"preview ignores client/layout template selection")
 check(not toggle.BFL_SettingsIconButton,"preview uses the borderless icon skin")
 style:SkinActions({toggle})
 check(toggle.handled and toggle.BFL_ElvUIModernButtonSkinned and toggle.surfaceShown,"ElvUI never skins the preview as a full Settings button")
 check(toggle.normal.alpha==0 and toggle.pushed.alpha==0 and toggle.disabled.alpha==0,"native button artwork remains above the ElvUI skin")
 check(toggle.Icon.alpha==1,"ElvUI skin hides the preview arrow")
 toggle.normal.alpha=1;style:SkinActions({toggle})
 check(toggle.normal.alpha==0 and toggle.surfaceShown,"preview skin is lost on a repeated refresh")
end
-- Welcome text uses the same formatter in chat and in its Settings comparison.
method("Core.lua","BFL","GetWelcomeMessage",env)
BFL.VERSION="3.2.0"
BFL.L.CORE_LOADED="|cff00ff00BetterFriendlist v%s%s|r. Report on Discord"
function BFL:GetThemeAccentColorCode(fallback) return theme=="custom" and "|cff00ccaa" or "|cff"..fallback end
theme="custom"
check(BFL:GetWelcomeMessage(" (WoW Forever)")=="|cff00ccaaBetterFriendlist v3.2.0 (WoW Forever)|r. Report on Discord",
 "welcome text keeps a hardcoded green in Custom")
theme="blizzard"
check(BFL:GetWelcomeMessage():find("|cff00ff00",1,true)==1,"Blizzard welcome text loses its original color")
check(read("BetterFriendlist_Settings/Modules/LegacySettingsReview.lua"):find('lines[2] = BFL:GetWelcomeMessage()',1,true),"welcome comparison bypasses the chat formatter")

-- The basic filter and sort choices are available without Beta Features.
local settingsSource = read("BetterFriendlist_Settings/Modules/GeneralSettingsTab.lua")
local favorites = assert(settingsSource:find('RegisterLegacySection(self, "showFavoritesGroup"', 1, true))
local first = assert(settingsSource:find('\n\tif IsLegacyReviewActive()', favorites, true))
local last = assert(settingsSource:find('\n\t-- Spacer before next section', first, true))
local beta, tertiary = false, false
local inline = {
	allFrames = {},
	tab = {},
	self = settings,
	L = setmetatable({}, { __index = function(_, key) return key end }),
	IsLegacyReviewActive = function() return true end,
}
inline.DB = { Get = function(_, key, fallback)
	if key == "enableBetaFeatures" then return beta end
	return fallback
end }
inline.Components = {
	CreateHeader = function(_, _, label) return { label = label } end,
	CreateDropdown = function(_, _, label, _, _, setter)
		return { label = label, setter = setter, SetTooltip = function() end }
	end,
	CreateCheckbox = function(_, _, opts) return { label = opts.label, setter = opts.callback } end,
}
local friends = {
	sortMode = "status",
	secondarySort = "name",
	filterMode = "all",
	SetFilterMode = function(self, id) self.filterMode = id end,
	IsTertiarySortEnabled = function() return tertiary end,
}
local registry = {
	GetVisibleSorters = function() return { { name = "Name", id = "name" } } end,
	GetVisibleQuickFilters = function() return { { name = "Retail Only", id = "retail" } } end,
}
inline.BFL = { GetModule = function(_, name)
	if name == "FriendsList" then return friends end
	if name == "FilterSortRegistry" then return registry end
end }
function settings:RefreshGeneralTab() self.inlineRefreshed = true end
local build = assert(load(settingsSource:sub(first, last - 1), "Inline filter controls", "t", setmetatable(inline, { __index = _G })))
build()
check(#inline.allFrames == 5 and inline.allFrames[1].label == "SETTINGS_LIST_DEFAULTS" and inline.allFrames[5].label == "SETTINGS_QUICK_FILTER",
	"the basic sort controls and QuickFilter are available with beta disabled")
inline.allFrames = {}
beta = true
build()
check(#inline.allFrames == 5 and inline.allFrames[1].label == "SETTINGS_LIST_DEFAULTS" and inline.allFrames[5].label == "SETTINGS_QUICK_FILTER",
	"the basic controls stay available with beta enabled")
inline.allFrames = {}
tertiary = true
build()
check(#inline.allFrames == 6 and inline.allFrames[5].label == "SORT_TERTIARY_LABEL",
	"the third sorter appears when it is enabled")
inline.allFrames[6].setter("retail")
check(friends.filterMode == "retail" and settings.inlineRefreshed, "visible QuickFilter applies its selection")
check(inline.DB:Get("enableInGameGroup", false) == false, "QuickFilter unexpectedly changes In-Game group membership")
-- Exercise the ordinary Settings overview with real row binding and mocked native widgets.
do
	local function noop() end
	local Widget = {}
	Widget.__index = Widget
	for _, methodName in ipairs({
		"SetPoint", "ClearAllPoints", "SetAllPoints", "SetJustifyH", "SetHeight", "SetWidth", "SetSize",
		"SetTextColor", "SetColorTexture", "SetAlpha", "SetHighlightTexture", "SetWordWrap",
		"EnableMouse", "RegisterForClicks", "RegisterForDrag", "SetAutoFocus", "SetFontObject", "SetTextInsets",
		"SetCursorPosition", "SetMaxLines",
	}) do Widget[methodName] = noop end
	function Widget:SetEnabled(value) self.disabled = not value end
	function Widget:SetText(value) self.text = value end
	function Widget:GetText() return self.text end
	function Widget:GetFontString() return self end
	function Widget:GetStringWidth() return #tostring(self.text or "") end
	function Widget:GetStringHeight() return 20 end
	function Widget:GetParent() return self.parent end
	function Widget:SetScript(key, callback) self.scripts[key] = callback end
	function Widget:GetScript(key) return self.scripts[key] end
	function Widget:GetHeight() return 30 end
	function Widget:IsShown() return self.shown end
	function Widget:GetChildren() return table.unpack(self.children or {}) end
	function Widget:ClickText(text)
		local callback
		for _, child in ipairs(self.children or {}) do
			if child.shown and not child.disabled and child.text == text then
				callback = child.scripts.OnClick
				if callback then callback(child); return end
			end
		end
		error("missing enabled action: " .. text)
	end
	function Widget:SetChecked(value) self.checked = value end
	function Widget:GetChecked() return self.checked end
	function Widget:Show() self.shown = true end
	function Widget:Hide() self.shown = false end
	function Widget:CreateFontString() return setmetatable({ scripts = {} }, Widget) end
	Widget.CreateTexture = Widget.CreateFontString

	local parent = setmetatable({ components = {} }, Widget)
	local formatIcon = function(icon) return sharedFilterRegistry:FormatIcon(icon, 24) end
	local owner = { internals = {} }
	owner.internals.HideComponentList = function(tab)
		for _, child in ipairs(tab.components) do child:Hide() end
		tab.components = {}
	end
	function owner:GetFilterSortTabHost() return parent end
	function owner:NotifyLegacyReviewTabBuilt() end
	function owner:RequestFilterSortLayout() end
	local entryA = { id = "a", name = "Alpha", icon = "a", visible = true }
	local entryB = { id = "b", name = "Beta", icon = "b", visible = false, isCustom = true }
	local entries = { entryA, entryB }
	local changedId
	local registry = {
		NormalizeDB = noop,
		MAX_FILTER_DEPTH = sharedFilterRegistry.MAX_FILTER_DEPTH,
		MAX_FILTER_NODES = sharedFilterRegistry.MAX_FILTER_NODES,
		GetQuickFilters = function() return entries end,
		GetFilterFieldCatalog = function() return {} end,
		GetSortFieldCatalog = function() return {} end,
		FormatIcon = function(_, icon) return formatIcon(icon) end,
		ResolveQuickFilter = function(_, id)
			for _, entry in ipairs(entries) do if entry.id == id then return entry end end
		end,
		IsQuickFilterVisible = function(self, id) return self:ResolveQuickFilter(id).visible end,
		SetQuickFilterVisibility = function(_, id) changedId = id end,
	}
	local components = {

		AnchorChain = noop,
		GetActionButtonTemplate = function() return "TestButton" end,
	}
	local modulesForFilters = { Settings = owner, FilterSortRegistry = registry }
	local bfl = { L = {}, UI = { CONSTANTS = {} }, SettingsComponents = components }
	function bfl:GetModule(name) return modulesForFilters[name] end
	local framesCreated = 0
	local db = { enableBetaFeatures = true, customQuickFilters = {}, customSorters = {} }
	function registry:EnsureDB() return db end
	local overviewEnv = setmetatable({
		BetterFriendlistDB = db, BFL_LOCALE_ENUS = bfl.L,
		wipe = function(values) for key in pairs(values) do values[key] = nil end end,
		unpack = table.unpack,
		CreateFrame = function(_, _, widgetParent)
			local widget = setmetatable({ parent = widgetParent, scripts = {}, shown = true }, Widget)
			if widgetParent then
				widgetParent.children = widgetParent.children or {}
				table.insert(widgetParent.children, widget)
			end
			framesCreated = framesCreated + 1
			return widget
		end,
	}, { __index = _G })
	function components:CreateHeader(host) return self:BuildFrame("test-header", "Frame", nil, host) end
	function components:CreateLabel(host, value)
		local label = self:BuildRegion("test-label", host, "FontString")
		label:SetText(value)
		return label
	end
	function components:CreateButton(host, name, onClick)
		local button = self:BuildFrame("test-action", "Button", nil, host)
		button:SetText(name)
		self:BindBuildScript(button, "OnClick", onClick)
		return button
	end
	function components:CreateModernDropdown(host)
		return self:BuildFrame("test-dropdown", "DropdownButton", nil, host)
	end
	assert(load(read("BetterFriendlist_Settings/Modules/ControlReuse.lua"), "Control reuse", "t", overviewEnv))(
		"BetterFriendlist_Settings", { BFL = bfl })
	bfl.RegisterLocale = noop
	assert(load(read("Locales/enUS.lua"), "enUS", "t", overviewEnv))("BetterFriendlist", bfl)
	for _, file in ipairs({ "SettingsTabs.lua", "QuickFilterDrafts.lua", "QuickFilterForm.lua", "FilterSortSettingsTab.lua" }) do
		assert(load(read("BetterFriendlist_Settings/Modules/" .. file), file, "t", overviewEnv))("BetterFriendlist_Settings", bfl)
	end
	function owner:EnsureFilterSortEditorPanel() end
	owner:RefreshFilterSortTab()
	local rows = parent.BFL_FilterSortEntryRows.default
	local firstRow, secondRow = rows[1], rows[2]
	check(firstRow.entryId == "a" and secondRow.entryId == "b", "initial filter row bindings")
	for _, icon in ipairs({ "logo-wow-retail", "logo-wow-forever", "friends-status-online",
		"Interface\\Icons\\INV_Misc_QuestionMark", 12345 }) do
		entryA.icon = icon
		owner:RefreshFilterSortTab()
		check(firstRow.bflIconButton.icon.text == formatIcon(icon), "rebound row uses the shared menu icon formatter")
	end
	for i = 1, 100 do
		entries = i % 2 == 1 and { entryB, entryA } or { entryA, entryB }
		owner:RefreshFilterSortTab()
		check(rows[1] == firstRow and rows[2] == secondRow and #rows == 2, "reorder reuses native filter rows")
		check(firstRow.entryId == entries[1].id and firstRow.bflCheck:GetChecked() == entries[1].visible,
			"reused filter rows show the current entry and toggle")
	end
	entries = { entryB }
	owner:RefreshFilterSortTab()
	firstRow.bflCheck.scripts.OnClick(firstRow.bflCheck)
	check(changedId == "b", "rebound checkbox acts on the current filter")
	check(not secondRow.shown and secondRow.entryId == nil and secondRow.bflCheck.scripts.OnClick == nil,
		"a spare filter row releases content and actions while hidden")

	local a = { type = "condition", field = "zone", op = "is", value = "Alpha" }
	local b = { type = "condition", field = "zone", op = "is", value = "Beta" }
	local ast = { type = "group", op = "AND", children = { a, b } }
	local entryC = { id = "c", name = "Test sorter", icon = "c", isCustom = true }
	local chain = { { field = "name", direction = "asc" }, { field = "level", direction = "desc" } }
	db.customQuickFilters.b = { ast = ast, name = "Beta", icon = entryB.icon }
	db.customSorters.c = { chain = chain, name = "Test sorter" }
	registry.GetFilterFieldCatalog = function()
		return { { id = "zone", type = "string", labelKey = "FILTER_BUILDER_FIELD_ZONE" } }
	end
	registry.GetSortFieldCatalog = function() return { { id = "name" }, { id = "level" } } end
	registry.GetSorters = function() return { entryC } end
	registry.ResolveSorter = function() return entryC end
	registry.GetOperatorsForField = function() return { "is", "contains", "empty" } end
	function registry:GetSettingsTemplateRules(kind, id)
		check(kind == "filter" and id == "b", "the draft reads the selected filter")
		return db.customQuickFilters[id].ast
	end
	local countReads, allowed = 0, true
	function registry:CanCountQuickFilterDraft() return allowed end
	function registry:CountQuickFilterDraft(rules)
		countReads = countReads + 1
		check(allowed, "the editor must not read the roster while masked")
		check(rules ~= ast, "the preview evaluates a working copy")
		return 1, 3
	end
	local filterWrites, sorterWrites = 0, 0
	function registry:SaveQuickFilterDraft(id, pending)
		check(id == "b" and pending == owner:GetQuickFilterDraft(), "apply binds the current draft")
		db.customQuickFilters[id] = { name = pending.name, ast = pending.ast, icon = pending.icon, smartGroup = pending.smartGroup }
		entryB.name, entryB.icon, entryB.visible = pending.name, pending.icon, pending.visible
		filterWrites = filterWrites + 1
		return id
	end
	function registry:UpdateCustomSorter(id, patch)
		check(id == "c" and patch.chain == chain, "save binds the current sorter")
		sorterWrites = sorterWrites + 1
	end
	local function CheckSavedFilter()
		local saved = db.customQuickFilters.b
		check(filterWrites == 0 and not saved.smartGroup and saved.name == "Beta" and saved.ast == ast and #ast.children == 2
			and ast.children[1] == a and ast.children[2] == b and a.value == "Alpha" and b.value == "Beta",
			"editing or switching tabs changed the saved filter before Apply")
	end
	function bfl.InitializeDropdown(widget, _, _, setter) widget.setter = setter end
	function bfl.SetDropdownText(widget, value) widget:SetText(value) end
	function bfl.FormatIcon() return "" end
	function bfl:ForceRefreshFriendsList() end
	local panel = overviewEnv.CreateFrame()
	panel.Content = overviewEnv.CreateFrame(nil, nil, panel)
	panel.title = panel:CreateFontString()
	function owner:EnsureFilterSortEditorPanel() return panel end
	parent.bflSelectedFilterId = "b"
	owner.QuickFilterDrafts:Start(parent, "b", true)
	parent.bflQuickSession.advanced = true
	owner:RefreshFilterSortTab()

	local function control(host, key, n)
		local slots = panel.Content.BFL_SettingsBuild.owners[host]
		return slots[key][n or 1].widget
	end
	local function row(role, n) return control(panel.Content, role .. "/", n) end
	local function typeText(box, text)
		box:SetText(text)
		box:GetScript("OnTextChanged")(box, true)
		box:GetScript("OnEditFocusLost")(box)
	end
	local function smartCheck(value)
		local widget = control(row("qf-smart-group"), "qf.checkbox/SettingsCheckboxTemplate")
		if value ~= nil then
			widget:SetChecked(value)
			widget:GetScript("OnClick")(widget)
		end
		return widget:GetChecked()
	end
	local draft = assert(owner:GetQuickFilterDraft(), "existing filter opened without a draft")
	local allCopy = { matchAll = true, name = "All copy", ast = { type = "group", op = "AND", children = {} } }
	local catalog = parent.bflQuickSession.catalog
	check(not owner.QuickFilterDrafts:Validate(allCopy, catalog).error, "a regular All Friends copy can match everyone")
	allCopy.smartGroup = true
	check(owner.QuickFilterDrafts:Validate(allCopy, catalog).error == bfl.L.QF_EMPTY,
		"a Smart Group requires a condition even when copied from All Friends")
	local stats = row("qf-stats")
	local tick = stats:GetScript("OnUpdate")
	local reads = countReads
	tick(stats, 1)
	check(countReads == reads, "no recount on idle frames")
	allowed = false
	tick(stats, 1)
	check(countReads == reads, "enabling a mask suppresses roster reads")
	allowed = true
	tick(stats, 1)
	check(countReads == reads + 1, "disabling a mask restores a fresh count")
	bfl.FriendsListVersion = 2
	tick(stats, 1)
	check(countReads == reads + 2, "a roster publication refreshes the count once")
	local children = draft.ast.children
	local draftA, draftB = children[1], children[2]
	check(draftA ~= a and draftB ~= b and draftA.value == a.value and draftB.value == b.value,
		"the editor isolates nested conditions from the saved filter")
	check(not draft.visible and not draft.dirty, "opening a hidden filter preserves its visibility and clean state")
	check(not smartCheck() and not owner:OpenSmartGroupFilter("b"), "existing filters require an explicit Smart Group opt-in")
	smartCheck(true)
	check(draft.smartGroup and not draft.visible and draft.dirty, "a Smart Group can use a filter hidden from the menu")
	CheckSavedFilter()
	typeText(control(row("qf-name"), "qf.name/InputBoxTemplate"), "Updated")
	check(draft.dirty and draft.name == "Updated", "the name editor updates the active draft")
	local first = row("qf-condition", 1)
	local spare = row("qf-condition", 2)
	local highWater = framesCreated
	for i = 1, 50 do
		if i % 2 == 1 then
			first:ClickText(bfl.L.FILTER_BUILDER_DOWN or "Down")
		else
			spare:ClickText(bfl.L.FILTER_BUILDER_UP or "Up")
		end
		check(children[1] == (i % 2 == 1 and draftB or draftA), "condition movement uses current position")
		check(row("qf-condition", 1) == first and row("qf-condition", 2) == spare and framesCreated == highWater,
			"condition edits reuse native controls")
		CheckSavedFilter()
	end
	first:ClickText("X")
	check(#children == 1 and children[1] == draftB, "deleting uses the current row binding")
	check(not spare:IsShown(), "an old condition row is hidden")
	check(next(spare.children[#spare.children].BFL_SettingsSlot.scripts) == nil, "retired condition actions release callbacks")
	control(row("qf-add"), "test-dropdown/").setter("zone")
	check(row("qf-condition", 2) == spare and spare:IsShown() and framesCreated == highWater, "a regrown condition list reuses its spare")
	check(draft.invalid and control(row("qf-actions"), "builder-button.button/TestButton").disabled,
		"a blank condition disables Apply")
	typeText(control(spare, "qf.value/InputBoxTemplate"), "Gamma")
	check(not draft.invalid and children[2].value == "Gamma" and children[1].value == "Beta",
		"the regrown input updates only the new condition")
	CheckSavedFilter()
	parent.bflBuilderKind = "sorter"
	owner:RefreshFilterSortTab()
	first, spare = row("sort-step", 1), row("sort-step", 2)
	highWater = framesCreated
	for i = 1, 50 do
		first:ClickText("Down")
		check(chain[1].field == (i % 2 == 1 and "level" or "name"), "sorter movement uses current position")
		check(row("sort-step", 1) == first and framesCreated == highWater, "sorter edits reuse native controls")
	end
	first:ClickText("X")
	check(#chain == 1 and chain[1].field == "level" and not spare:IsShown() and sorterWrites == 51,
		"sorting and deleting save once, and spare controls are hidden")
	CheckSavedFilter()
	parent.bflBuilderKind = "filter"
	owner:RefreshFilterSortTab()
	check(owner:GetQuickFilterDraft() == draft and draft.name == "Updated" and draft.ast.children[2].value == "Gamma",
		"editing a sorter lost the pending filter changes")
	CheckSavedFilter()
	row("qf-actions"):ClickText(bfl.L.QF_APPLY)
	local saved = db.customQuickFilters.b
	check(filterWrites == 1 and not owner:GetQuickFilterDraft() and saved.name == "Updated"
		and #saved.ast.children == 2 and saved.ast.children[1].value == "Beta" and saved.ast.children[2].value == "Gamma",
		"Apply commits the active filter once and retires the draft")
	check(saved.smartGroup and not entryB.visible and firstRow.bflSmartGroup:IsShown()
		and firstRow.bflSmartGroup:GetText() == bfl.L.QF_SMART_GROUP, "Apply shows the saved Smart Group on the overview row")
	bfl.LegacySettingsCatalog = { pages = { filters = { 11 } } }
	local opens = 0
	function owner:ShowLegacy(category)
		check(category == 11, "Edit QuickFilter uses the unified filter page")
		opens = opens + 1
	end
	db.enableBetaFeatures = false
	check(not owner:OpenSmartGroupFilter("b") and opens == 0, "a disabled beta cannot open the smart editor")
	db.enableBetaFeatures = true
	check(not owner:OpenSmartGroupFilter("missing") and opens == 0, "a stale Smart Group cannot select a fallback filter")
	parent.bflBuilderKind = "sorter"
	owner:RefreshFilterSortTab()
	check(not firstRow.bflSmartGroup:IsShown(), "a reused sorter row clears the Smart Group status")
	check(owner:OpenSmartGroupFilter("b") and opens == 1 and smartCheck(), "a Smart Group opens its hidden QuickFilter")
	check(owner:GetQuickFilterDraft().name == "Updated", "reopening the filter uses the applied name")
	smartCheck(false)
	local pending = owner:GetQuickFilterDraft()
	row("qf-navigation"):ClickText(bfl.L.QF_BACK)
	check(saved.smartGroup and firstRow.bflSmartGroup:IsShown(), "Back leaves the applied group intact")
	owner:ShowFilterSortCreateDialog("filter", "b")
	check(not smartCheck(), "copying a QuickFilter does not duplicate its Smart Group")
	smartCheck(true)
	control(row("qf-template"), "test-dropdown/").setter("qf:blank")
	check(smartCheck() and owner:GetQuickFilterDraft().smartGroup, "switching templates preserves the Smart Group choice")
	local copyID = parent.bflQuickSession.active
	row("qf-navigation"):ClickText(bfl.L.QF_BACK)
	check(owner:OpenSmartGroupFilter("b") and owner:GetQuickFilterDraft() == pending and not smartCheck(),
		"opening from a group resumes unapplied changes")
	control(row("qf-navigation"), "test-dropdown/").setter(copyID)
	check(smartCheck(), "a pending new Smart Group survives Back and editing another filter")
	row("qf-actions"):ClickText(bfl.L.QF_DISCARD)
	check(owner:OpenSmartGroupFilter("b") and owner:GetQuickFilterDraft() == pending, "discarding the copy leaves other drafts alone")
	typeText(control(row("qf-name"), "qf.name/InputBoxTemplate"), "Discard me")
	row("qf-actions"):ClickText(bfl.L.QF_DISCARD)
	check(filterWrites == 1 and not owner:GetQuickFilterDraft() and db.customQuickFilters.b == saved and saved.name == "Updated",
		"discarding a reopened filter keeps the last applied values")
	check(saved.smartGroup, "discarding an edit cannot disable a saved Smart Group")
	local deleted
	function registry:DeleteCustomQuickFilter(id)
		deleted = id
		db.customQuickFilters[id], entries = nil, {}
	end
	local function click(button) button:GetScript("OnClick")(button) end
	click(firstRow.bflDelete)
	local warning = parent.components[#parent.components]
	check(not deleted and firstRow.bflDelete:GetText() == bfl.L.QF_CONFIRM
		and warning:GetText():find(bfl.L.QF_SMART_REMOVE, 1, true), "deleting a linked filter first explains the group removal")
	click(firstRow.bflCopy)
	check(not warning:IsShown() and not deleted and db.customQuickFilters.b == saved, "cancelling deletion keeps the filter and group")
	click(firstRow.bflDelete)
	click(firstRow.bflDelete)
	check(deleted == "b" and not owner:OpenSmartGroupFilter("b"), "only confirmation removes the linked filter")

	-- Blizzard's SetupMenu queries selected text synchronously, including on a
	-- reused dropdown that has moved from a single-select to a multi-select slot.
	local compatSource = read("Utils/ClassicCompat.lua")
	local first = assert(compatSource:find("function Compat.InitializeMultiSelectDropdown(", 1, true))
	local stop = assert(compatSource:find("\nend", first, true)) + #"\nend"
	local compat = { IsModernDropdown = function() return true end, PrepareOwnedMenuDropdown = noop }
	local compatEnv = setmetatable({ Compat = compat, SkinDropdownMenu = noop }, { __index = _G })
	assert(load(compatSource:sub(first, stop - 1), "multi-select initialization", "t", compatEnv))()
	local host = overviewEnv.CreateFrame()
	local function defaultTranslator(selection) return selection.text end
	local function CreateDropdown()
		local dropdown = components:BuildFrame("font-dropdown", "DropdownButton", nil, host, nil, function()
			local button = overviewEnv.CreateFrame(nil, nil, host)
			button.selectionTranslator = defaultTranslator
			function button:SetSelectionTranslator(translator) self.selectionTranslator = translator end
			function button:SetSelectionText(selectionFunc) self.selectionFunc = selectionFunc end
			function button:ClearMenuState() self.menuCleared = true end
			function button:SetupMenu(callback)
				local selections = {}
				callback(self, { CreateCheckbox = function(_, text, selected)
					if selected() then selections[#selections + 1] = { text = text } end
				end })
				self.setupText = self.selectionFunc and self.selectionFunc() or self.selectionTranslator(selections[1])
			end
			return button
		end)
		components:TrackBuiltDropdown(dropdown)
		return dropdown
	end
	components:BeginControlBuild(host)
	local dropdown = CreateDropdown()
	dropdown:SetSelectionTranslator(function() return "old binding" end)
	dropdown:SetSelectionText(function() return "old selection" end)
	components:FinishControlBuild(host)
	components:BeginControlBuild(host)
	check(CreateDropdown() == dropdown, "group font dropdown reuses its native widget")
	compat.InitializeMultiSelectDropdown(dropdown, { labels = { "Outline" }, values = { "outline" } },
		function() return true end, noop, function() return "Outline" end)
	check(dropdown.setupText == "Outline", "SetupMenu can translate selected items during the rebuild")
	components:FinishControlBuild(host)
	components:BeginControlBuild(host)
	components:FinishControlBuild(host)
	check(dropdown.menuCleared and dropdown.selectionFunc == nil and dropdown.selectionTranslator == defaultTranslator,
		"a retired dropdown clears old selection bindings and keeps the template translator")
	components:BeginControlBuild(host)
	check(CreateDropdown() == dropdown and dropdown.selectionTranslator == defaultTranslator,
		"rebinding after retirement still keeps the template translator")
	components:FinishControlBuild(host)
end

io.write(string.format("PASS: Settings retirement, private dialog themes, Assist All and list icons (%d checks)\n",checks))
