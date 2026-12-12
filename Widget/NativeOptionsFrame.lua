-- Native options: navigation, window creation and public entry points.
local ADDON_NAME, PRIVATE_TABLE = ...
local addon = AutoLooter
local UI = addon.NativeOptions
local H = UI.H
local itemLists, supported, infoFor, read, childPath, visible, ordered, keys, label, atlas, scrollArea = H.itemLists, H.supported, H.infoFor, H.read, H.childPath, H.visible, H.ordered, H.keys, H.label, H.atlas, H.scrollArea
local unpack = unpack or table.unpack

function UI:Navigation()
    for _, row in ipairs(self.rows) do row:Hide() end
    self.navHeaders = self.navHeaders or {}
    for _, header in pairs(self.navHeaders) do header:Hide() end
    local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)
    local sections = {
        { name = L["Settings"], keys = { "general", "alertlist", "chat" } },
        { name = L["Item lists"], keys = { "whitelist", "blacklist" } },
        { name = L["Other options"], keys = { "fishing", "type", "profile" } },
    }
    local index, y = 0, 4
    local rootOrder = { "general", "alertlist", "whitelist", "blacklist", "chat", "fishing", "type", "profile", "debug" }
    local function navigationChildren(group, path)
        if #path > 0 then return ordered(group.args, path) end
        local result, seen = {}, {}
        for _, key in ipairs(rootOrder) do
            if key ~= "debug" and group.args[key] then
                local info = infoFor(childPath(path, key))
                if visible(info) then
                    result[#result + 1], seen[key] = info, true
                end
            end
        end
        -- Future modules stay reachable without changing the curated order.
        for _, info in ipairs(ordered(group.args, path)) do
            local key = info[#info]
            if not seen[key] and key ~= "debug" then result[#result + 1] = info end
        end
        return result
    end
    local function addGroups(path, depth, supplied)
        local group = infoFor(path).option
        for _, info in ipairs(supplied or navigationChildren(group, path)) do
            if info.option.type == "group" and not info.option.inline then
                index = index + 1
                local row = self.rows[index]
                if not row then
                    row = CreateFrame("Button", nil, self.nav.Child, "SettingsCategoryListButtonTemplate")
                    row:SetHeight(28)
                    -- Keep the native category art, with AutoLooter's own state.
                    -- Blizzard's handlers expect SettingsPanel category objects.
                    row:SetScript("OnEnter", nil)
                    row:SetScript("OnLeave", nil)
                    row:SetScript("OnMouseDown", nil)
                    row:SetScript("OnMouseUp", nil)
                    row.Selected = row.Texture
                    row.Selected:ClearAllPoints()
                    row.Selected:SetAllPoints()
                    atlas(row.Selected, "Options_List_Active", .45, .33, .10, .8)
                    local hover = row:CreateTexture(nil, "HIGHLIGHT")
                    hover:SetAllPoints()
                    atlas(hover, "Options_List_Hover", .6, .5, .25, .2)
                    row.Toggle:ClearAllPoints()
                    row.Toggle:SetPoint("LEFT", 7, 0)
                    row.Label:SetWordWrap(false)
                    self.rows[index] = row
                end
                local id = table.concat(info, "\001")
                local children = false
                for _, child in pairs(info.option.args) do
                    if info[1] ~= "type" and child.type == "group" and not child.inline then children = true; break end
                end
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", depth * 12, -y)
                row:SetWidth(self.nav.Child:GetWidth() - depth * 12)
                row.Label:ClearAllPoints()
                row.Label:SetPoint("LEFT", 34, 0)
                row.Label:SetPoint("RIGHT", -8, 0)
                row.Label:SetText(read(info, "name"))
                local selected = id == table.concat(self.path, "\001")
                row.Selected:SetShown(selected)
                row.Label:SetFontObject((selected or depth > 0) and "GameFontHighlight" or "GameFontNormal")
                row.Toggle:SetShown(children)
                local toggleArt = self.expanded[id] and "UI-MinusButton" or "UI-PlusButton"
                row.Toggle:SetNormalTexture("Interface\\Buttons\\" .. toggleArt .. "-UP")
                row.Toggle:SetPushedTexture("Interface\\Buttons\\" .. toggleArt .. "-DOWN")
                row.Toggle:SetScript("OnClick", function()
                    self.expanded[id] = not self.expanded[id]
                    self:Select(info)
                end)
                row:SetScript("OnClick", function()
                    if children then self.expanded[id] = not self.expanded[id] end
                    self:Select(info)
                end)
                row:Show()
                y = y + 30
                if children and self.expanded[id] then addGroups(info, depth + 1) end
            end
        end
    end
    local seen = {}
    for sectionIndex, section in ipairs(sections) do
        local groups = {}
        for _, key in ipairs(section.keys) do
            if addon.options.args[key] then
                local info = infoFor({ key })
                if visible(info) then groups[#groups + 1] = info; seen[key] = true end
            end
        end
        if #groups > 0 then
            local header = self.navHeaders[sectionIndex]
            if not header then
                header = CreateFrame("Frame", nil, self.nav.Child, "SettingsCategoryListHeaderTemplate")
                header.Background:ClearAllPoints()
                header.Background:SetPoint("TOPLEFT", header, "TOPLEFT", 0, 0)
                -- Use the same native size and text placement as Settings.
                header.Background:SetAtlas("Options_CategoryHeader_" .. (((sectionIndex - 1) % 3) + 1), true)
                header.Label:ClearAllPoints()
                header.Label:SetPoint("LEFT", 20, -1)
                header.Label:SetPoint("RIGHT", -6, 0)
                header.Label:SetFontObject("GameFontHighlightMedium")
                self.navHeaders[sectionIndex] = header
            end
            y = y + (sectionIndex == 1 and 0 or 12)
            header:ClearAllPoints()
            header:SetPoint("TOPLEFT", 0, -y)
            local headerWidth = self.nav.Child:GetWidth()
            header.Background:SetScale(1)
            -- Keep native height, but never extend past the inner divider.
            header.Background:SetWidth(math.min(header.Background:GetWidth(), headerWidth))
            header:SetSize(headerWidth, 30)
            header.Label:SetText(section.name)
            header:Show()
            y = y + 34
            addGroups({}, 0, groups)
        end
    end
    local extra = {}
    for _, info in ipairs(ordered(addon.options.args, {})) do
        if not seen[info[#info]] and info[#info] ~= "debug" then extra[#extra + 1] = info end
    end
    if #extra > 0 then addGroups({}, 0, extra) end
    self.nav.Child:SetHeight(math.max(y, self.nav:GetHeight()))
end

function UI:Refresh()
    for _, pool in pairs(self.pool) do for _, row in ipairs(pool) do row:Hide() end end
    self.used, self.y = {}, 8
    self:Navigation()
    local info = infoFor(self.path)
    self.title:SetText(read(info, "name"))
    self.profile:SetText(addon.db:GetCurrentProfile())
    local listPage = #self.path == 1 and itemLists[self.path[1]] and self.path[1]
    if not listPage then self.unresolvedListItemIds = nil end
    if #self.path == 1 and self.path[1] == "general" then
        self:RenderGeneral(info)
    elseif #self.path == 1 and self.path[1] == "type" then
        self:RenderType(info)
    elseif #self.path == 1 and self.path[1] == "fishing" then
        self:RenderFishing()
    elseif #self.path == 1 and self.path[1] == "chat" then
        self:RenderChat(info)
    elseif #self.path == 1 and self.path[1] == "profile" then
        self:RenderProfiles(info)
    elseif listPage then
        self:RenderListPage(info)
    else
        self:RenderChildren(ordered(info.option.args, self.path))
    end
    if listPage then self:RenderListItems(listPage) end
    self.content.Child:SetHeight(math.max(self.y + 12, self.content:GetHeight()))
    self.content:UpdateScrollChildRect()
    self.content:SetVerticalScroll(math.min(self.content:GetVerticalScroll(), self.content:GetVerticalScrollRange()))
    self.content:UpdateBarVisibility()
end

function UI:Create()
    local frame = CreateFrame("Frame", "AutoLooterNativeOptionsFrame", UIParent, "SettingsFrameTemplate")
    self.frame = frame
    frame:Hide()
    -- Preserve native horizontal margins and corner artwork while reducing
    -- the empty space below the controls. Only the straight middle stretches.
    local innerFrame = frame:CreateTexture(nil, "OVERLAY", nil, 2)
    innerFrame:SetAtlas("Options_InnerFrame", true)
    local innerWidth, nativeHeight = innerFrame:GetWidth(), innerFrame:GetHeight()
    local frameWidth = innerWidth + 34
    local frameHeight = math.min(nativeHeight + 86, 620)
    local innerHeight, capHeight = frameHeight - 86, 12
    local coordinates = { innerFrame:GetTexCoord() }
    local function segment(texture, offset, height, startRatio, endRatio)
        texture:SetPoint("TOPLEFT", frame, "TOPLEFT", 17, -42 - offset)
        texture:SetSize(innerWidth, height)
        local function interpolate(a, b, ratio) return a + (b - a) * ratio end
        texture:SetTexCoord(
            interpolate(coordinates[1], coordinates[3], startRatio), interpolate(coordinates[2], coordinates[4], startRatio),
            interpolate(coordinates[1], coordinates[3], endRatio), interpolate(coordinates[2], coordinates[4], endRatio),
            interpolate(coordinates[5], coordinates[7], startRatio), interpolate(coordinates[6], coordinates[8], startRatio),
            interpolate(coordinates[5], coordinates[7], endRatio), interpolate(coordinates[6], coordinates[8], endRatio))
    end
    segment(innerFrame, 0, capHeight, 0, capHeight / nativeHeight)
    local middle = frame:CreateTexture(nil, "OVERLAY", nil, 2)
    middle:SetAtlas("Options_InnerFrame", true)
    segment(middle, capHeight, innerHeight - capHeight * 2, capHeight / nativeHeight, 1 - capHeight / nativeHeight)
    local bottom = frame:CreateTexture(nil, "OVERLAY", nil, 2)
    bottom:SetAtlas("Options_InnerFrame", true)
    segment(bottom, innerHeight - capHeight, capHeight, 1 - capHeight / nativeHeight, 1)
    -- Keep the Blizzard background artwork, with less scenery showing through.
    local backgroundBase = frame.Bg:CreateTexture(nil, "BACKGROUND", nil, -8)
    backgroundBase:SetAllPoints()
    backgroundBase:SetColorTexture(.025, .02, .015, .8)
    frame:SetSize(frameWidth, frameHeight)
    frame:SetScale(math.min(1, (UIParent:GetWidth() - 40) / frameWidth, (UIParent:GetHeight() - 40) / frameHeight))
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame.NineSlice.Text:SetText("AutoLooter")
    -- This standalone window closes directly, including during combat.
    frame.ClosePanelButton:SetScript("OnClick", function() frame:Hide() end)
    table.insert(UISpecialFrames, "AutoLooterNativeOptionsFrame")

    local left = CreateFrame("Frame", nil, frame)
    left:SetPoint("TOPLEFT", 18, -54)
    left:SetPoint("BOTTOMLEFT", 18, 46)
    left:SetWidth(199)
    self.nav = CreateFrame("Frame", nil, left)
    self.nav:SetPoint("TOPLEFT", 0, 0)
    self.nav:SetPoint("BOTTOMRIGHT", 0, 0)
    self.nav.Child = CreateFrame("Frame", nil, self.nav)
    self.nav.Child:SetPoint("TOPLEFT", self.nav, "TOPLEFT", 0, 0)
    self.nav.Child:SetPoint("TOPRIGHT", self.nav, "TOPRIGHT", 0, 0)

    local right = CreateFrame("Frame", nil, frame)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 16, 0)
    right:SetPoint("BOTTOMRIGHT", -22, 47)
    -- Both columns share the inherited Settings background.
    self.title = label(right, "GameFontNormalLarge")
    self.title:SetPoint("TOPLEFT", 18, -15)
    self.title:SetPoint("RIGHT", -20, 0)
    self.content = scrollArea(right)
    self.content:SetPoint("TOPLEFT", 4, -46)
    self.content:SetPoint("BOTTOMRIGHT", -24, 8)
    local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)
    local profileCaption = label(frame, "GameFontDisableSmall")
    profileCaption:SetText(L["Profile"] .. ":")
    profileCaption:SetPoint("BOTTOMLEFT", 24, 16)
    self.profile = label(frame, "GameFontHighlightSmall")
    self.profile:SetPoint("LEFT", profileCaption, "RIGHT", 5, 0)
    local close = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    close:SetSize(110, 24)
    close:SetPoint("BOTTOMRIGHT", -15, 9)
    close:SetText(CLOSE)
    close:SetScript("OnClick", function() frame:Hide() end)
    frame:SetScript("OnShow", function()
        self.requestedListItemIds = {}
        self:Refresh()
    end)
    frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    frame:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    frame:SetScript("OnEvent", function(_, _, itemID, success)
        local page = self.path[1]
        if success and frame:IsShown() and itemLists[page]
            and self.unresolvedListItemIds and self.unresolvedListItemIds[itemID] then
            self:QueueListRefresh(page)
        end
    end)
    frame:SetScript("OnHide", function()
        GameTooltip:Hide()
        local keybind = addon:GetModule("WhiteListKeybind", true)
        if keybind then keybind:StopListening() end
        for _, kind in ipairs({ "input", "range" }) do
            for _, row in ipairs(self.pool[kind] or {}) do row.Control:ClearFocus() end
        end
    end)
    self.path = { "general" }
    self.nav.Child:SetWidth(self.nav:GetWidth())
    self.content.Child:SetWidth(self.content:GetWidth())

    local function insertLink(link)
        if not link or not frame:IsShown() then return end
        for _, row in ipairs(self.pool.input or {}) do
            if row:IsShown() and row.Control:HasFocus() then row.Control:Insert(link); return end
        end
    end
    if type(ChatEdit_InsertLink) == "function" then
        hooksecurefunc("ChatEdit_InsertLink", insertLink)
    elseif ChatFrameUtil and type(ChatFrameUtil.InsertLink) == "function" then
        hooksecurefunc(ChatFrameUtil, "InsertLink", insertLink)
    end
    LibStub("AceConfigRegistry-3.0").RegisterCallback(self, "ConfigTableChange", function(_, name)
        if name == ADDON_NAME then self:QueueRefresh() end
    end)
    for _, event in ipairs({ "OnProfileChanged", "OnProfileCopied", "OnProfileReset" }) do
        addon.db.RegisterCallback(self, event, function()
            self.requestedListItemIds = {}
            self:QueueRefresh()
        end)
    end
end

function addon:OpenOptions()
    if not SettingsCategoryListButtonMixin and C_AddOns and C_AddOns.LoadAddOn then
        C_AddOns.LoadAddOn("Blizzard_Settings_Shared")
    end
    if not supported() or not SettingsCategoryListButtonMixin then
        self:OpenLegacyOptions()
        return
    end
    if not UI.frame then
        local ok, err = pcall(UI.Create, UI)
        if not ok then
            -- Do not keep a half-built window around.
            if UI.frame then UI.frame:Hide() end
            UI.frame = nil
            geterrorhandler()(err)
            self:OpenLegacyOptions()
            return
        end
    end
    UI.frame:Show()
    UI:Refresh()
end

function addon:ToggleOptions()
    if self.LegacyOptions and self.LegacyOptions.frame and self.LegacyOptions.frame:IsShown() then
        self.LegacyOptions.frame:Hide(); return
    end
    if UI.frame and UI.frame:IsShown() then UI.frame:Hide(); return end
    self:OpenOptions()
end

function addon:RegisterOptionsPanel()
    local panel = CreateFrame("Frame")
    panel.name = ADDON_NAME
    local title = label(panel, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("AutoLooter")
    local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    button:SetSize(260, 28)
    button:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -20)
    button:SetText(LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)["Show/Hide UI"])
    button:SetScript("OnClick", function() self:ToggleOptions() end)
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(panel, ADDON_NAME))
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
    self.optionsFrame = panel
end


