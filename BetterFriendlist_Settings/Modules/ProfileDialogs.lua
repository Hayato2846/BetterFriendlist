local _, namespace = ...
local BFL = namespace.BFL
local Settings = BFL:GetModule("Settings")
local Components = BFL.SettingsComponents
local L = BFL.L
local UI = BFL.UI.CONSTANTS

local Frames = {}
Settings.ProfileDialogFrames = Frames

-- Create export frame
function Frames.CreateExportFrame(self)
	local frame = CreateFrame("Frame", "BetterFriendlistExportFrame", UIParent, "BasicFrameTemplateWithInset")
	frame:SetSize(500, 400)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:EnableMouse(true)
	frame:SetMovable(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:Hide()

	-- Title
	frame.title = frame:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlight")
	frame.title:SetPoint("TOP", 0, -5)
	frame.title:SetText(L.SETTINGS_EXPORT_TITLE)

	-- Info text
	frame.info = frame:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormal")
	frame.info:SetPoint("TOPLEFT", 15, -30)
	frame.info:SetPoint("TOPRIGHT", -15, -30)
	frame.info:SetJustifyH("LEFT")
	frame.info:SetText(L.SETTINGS_EXPORT_INFO)

	-- Scroll frame with edit box
	local scrollFrame = self:CreateSettingsScrollFrame(frame)
	scrollFrame:SetPoint("TOPLEFT", UI.SPACING_MEDIUM, -60)
	scrollFrame:SetPoint("BOTTOMRIGHT", -30, 50)
	frame.scrollFrame = scrollFrame

	local editBox = CreateFrame("EditBox", nil, scrollFrame)
	editBox:SetMultiLine(true)
	editBox:SetMaxLetters(0)
	editBox:SetMaxBytes(0)
	editBox:SetFontObject(BetterFriendlistFontHighlight)
	editBox:SetWidth(460)
	editBox:SetAutoFocus(false)
	editBox:SetScript("OnEscapePressed", function(self)
		frame:Hide()
	end)
	editBox:SetScript("OnKeyUp", function(self, key)
		if IsControlKeyDown() and key == "C" then
			frame:Hide()
		end
	end)
	frame.pasteBuffer = BFL.BufferedEditBox.Attach(editBox)
	frame:SetScript("OnHide", function(owner)
		owner.pasteBuffer:SetText("")
	end)
	scrollFrame:SetScrollChild(editBox)
	scrollFrame.editBox = editBox

	-- Copy All button
	local copyButton = CreateFrame("Button", nil, frame, Components:GetActionButtonTemplate("GameMenuButtonTemplate"))
	copyButton:SetPoint("BOTTOM", 0, 15)
	copyButton:SetSize(120, 25)
	copyButton:SetText(L.SETTINGS_EXPORT_BTN)
	copyButton:SetNormalFontObject("BetterFriendlistFontNormal")
	copyButton:SetHighlightFontObject("BetterFriendlistFontHighlight")
	copyButton:SetScript("OnClick", function()
		frame.pasteBuffer:Finish()
		editBox:HighlightText()
		editBox:SetFocus()
	end)

	self.exportFrame = frame
end

-- Create import frame
function Frames.CreateImportFrame(self)
	local frame = CreateFrame("Frame", "BetterFriendlistImportFrame", UIParent, "BasicFrameTemplateWithInset")
	frame:SetSize(500, 400)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:EnableMouse(true)
	frame:SetMovable(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:Hide()

	-- Title
	frame.title = frame:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontHighlight")
	frame.title:SetPoint("TOP", 0, -5)
	frame.title:SetText(L.SETTINGS_IMPORT_TITLE)

	-- Info text
	frame.info = frame:CreateFontString(nil, "OVERLAY", "BetterFriendlistFontNormal")
	frame.info:SetPoint("TOPLEFT", 15, -30)
	frame.info:SetPoint("TOPRIGHT", -15, -30)
	frame.info:SetJustifyH("LEFT")
	frame.info:SetText(L.SETTINGS_IMPORT_INFO)

	-- Scroll frame with edit box
	local scrollFrame = self:CreateSettingsScrollFrame(frame)
	scrollFrame:SetPoint("TOPLEFT", UI.SPACING_MEDIUM, -80)
	scrollFrame:SetPoint("BOTTOMRIGHT", -30, 50)
	frame.scrollFrame = scrollFrame

	local editBox = CreateFrame("EditBox", nil, scrollFrame)
	editBox:SetMultiLine(true)
	editBox:SetMaxLetters(0)
	editBox:SetMaxBytes(0)
	editBox:SetFontObject(BetterFriendlistFontHighlight)
	editBox:SetWidth(460)
	editBox:SetAutoFocus(true)
	editBox:SetScript("OnEscapePressed", function(self)
		frame:Hide()
	end)
	frame.pasteBuffer = BFL.BufferedEditBox.Attach(editBox)
	scrollFrame:SetScrollChild(editBox)
	scrollFrame.editBox = editBox

	local exportButton = Components:CreateButton(frame, L.BUTTON_EXPORT, function()
		Settings:ShowExportDialog()
		if Settings.exportFrame then Settings.exportFrame:Raise() end
	end, L.SETTINGS_EXPORT_TOOLTIP)
	exportButton:SetPoint("BOTTOM", -153, 15)
	exportButton:SetSize(144, 25)

	local preview, reviewedText
	local importButton = CreateFrame("Button", nil, frame, Components:GetActionButtonTemplate("GameMenuButtonTemplate"))
	frame.importButton = importButton
	importButton:SetPoint("BOTTOM", 0, 15)
	importButton:SetSize(144, 25)
	importButton:SetNormalFontObject("BetterFriendlistFontNormal")
	importButton:SetHighlightFontObject("BetterFriendlistFontHighlight")
	frame.info:SetWordWrap(true)
	frame.info:SetSpacing(4)
	function frame:ResetPreview()
		preview, reviewedText = nil, nil
		self.info:SetText(L.SETTINGS_IMPORT_INFO)
		scrollFrame:Show()
		importButton:SetText(L.FILTER_BUILDER_PREVIEW_APPLY)
	end
	frame:SetScript("OnHide", function(owner)
		owner.pasteBuffer:SetText("")
		owner:ResetPreview()
	end)
	local function Review(impact, text)
		preview, reviewedText = impact, text
		editBox:ClearFocus()
		scrollFrame:Hide()
		frame.info:SetText(impact.text)
		importButton:SetText(L.SETTINGS_IMPORT_BTN)
	end
	importButton:SetScript("OnClick", function()
		local text = frame.pasteBuffer:GetText()
		local result, err, changed
		if preview and text == reviewedText then
			result, err, changed = Settings.ProfileTransfer.ImportSettings(Settings, text, preview)
			if changed then Review(changed, text); return end
			if result then
				DEFAULT_CHAT_FRAME:AddMessage(L.SETTINGS_IMPORT_SUCCESS .. "\n" .. preview.summary)
				frame:Hide()
				return
			end
		else
			result, err = Settings.ProfileTransfer.PreviewImport(Settings, text)
			if result then Review(result, text); return end
		end
		frame:ResetPreview()
		StaticPopupDialogs["BETTERFRIENDLIST_IMPORT_ERROR"] = {
			text = "%s", button1 = OK, timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
		}
		StaticPopup_Show("BETTERFRIENDLIST_IMPORT_ERROR", L.SETTINGS_IMPORT_FAILED .. (err or L.ERROR_EXPORT_STRUCTURE))
	end)

	local cancelButton = Components:CreateButton(frame, L.SETTINGS_IMPORT_CANCEL, function() frame:Hide() end)
	cancelButton:SetPoint("BOTTOM", 153, 15)
	cancelButton:SetSize(144, 25)
	frame:ResetPreview()
	self.importFrame = frame
end
