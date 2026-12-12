-- Native options: list rows and generic option renderer.
local ADDON_NAME, PRIVATE_TABLE = ...
local addon = AutoLooter
local UI = addon.NativeOptions
local H = UI.H
local hint, itemLists, read, ordered, keys, label, atlas, tooltip = H.hint, H.itemLists, H.read, H.ordered, H.keys, H.label, H.atlas, H.tooltip
local ListHelper = PRIVATE_TABLE.ListHelper
local Util = PRIVATE_TABLE.Util
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

function UI:RenderListItems(page)
    local config = itemLists[page]
    local saved = addon.db.profile[config.field] or {}
    local fishItems = addon.db.global.fishItems
    local items = {}
    self.unresolvedListItemIds = {}
    self.requestedListItemIds = self.requestedListItemIds or {}
    for key, link in pairs(saved) do
        local id = Util.getId(key) or Util.getId(link)
        local isFish = id and fishItems[id]
        if page == "blacklist" or page == "alertlist" or (page == "fishing" and isFish) or (page == "whitelist" and not isFish) then
            local name, _, quality, _, _, _, _, _, _, icon
            if GetItemInfo then
                name, _, quality, _, _, _, _, _, _, icon = GetItemInfo(id or link or key)
            end
            if not icon and id and GetItemInfoInstant then
                _, _, _, _, icon = GetItemInfoInstant(id)
            end
            if not name and id then
                self.unresolvedListItemIds[id] = true
                if not self.requestedListItemIds[id] and C_Item and C_Item.RequestLoadItemDataByID then
                    self.requestedListItemIds[id] = true
                    C_Item.RequestLoadItemDataByID(id)
                end
            end
            name = name or (type(link) == "string" and link:match("%[(.-)%]")) or tostring(key)
            items[#items + 1] = { key = key, link = link, id = id, name = name, quality = quality, icon = icon }
        end
    end
    table.sort(items, function(a, b)
        local first, second = a.name:lower(), b.name:lower()
        if first == second then return tostring(a.key) < tostring(b.key) end
        return first < second
    end)

    local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)
    self.y = self.y + 10
    self:Text(L[page == "fishing" and "Fishes (added in Whitelist)" or "Items list"] .. " (" .. #items .. ")", true)
    if #items == 0 then
        local emptyHelp = page == "alertlist" and "Alert empty list help" or page == "fishing" and "Fishing empty list help"
            or page == "blacklist" and "Blacklist empty list help" or "Whitelist empty list help"
        self:Text(L[emptyHelp])
        return
    end
    local gutter, columnWidth = self:GridMetrics()
    local firstY = self.y
    local rowHeight, rowGap = 42, 6
    for index, item in ipairs(items) do
        local row = self:Acquire("listItem")
        if not row.Background then
            row:EnableMouse(true)
            row.Background = row:CreateTexture(nil, "BACKGROUND")
            row.Background:SetAllPoints()
            atlas(row.Background, "Professions-recipe-header-middle", .18, .16, .12)
            row.Hover = row:CreateTexture(nil, "ARTWORK", nil, -1)
            row.Hover:SetAllPoints()
            row.Hover:SetColorTexture(.85, .75, .5, .075)
            row.Hover:Hide()
            row.Icon = row:CreateTexture(nil, "ARTWORK")
            row.Icon:SetSize(28, 28)
            row.Icon:SetPoint("LEFT", 8, 0)
            row.Remove = CreateFrame("Button", nil, row, "UIPanelCloseButton")
            row.Remove:SetSize(24, 24)
            row.Remove:SetPoint("RIGHT", -8, 0)
            row.Remove:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(REMOVE or DELETE or "Remove")
                GameTooltip:Show()
            end)
            row.Remove:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row.FishTag = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            row.FishTag:SetSize(24, 24)
            row.FishTag:SetPoint("RIGHT", row.Remove, "LEFT", -4, 0)
            row.FishTag:SetText("")
            row.FishTag.Icon = row.FishTag:CreateTexture(nil, "ARTWORK")
            row.FishTag.Icon:SetPoint("TOPLEFT", 4, -4)
            row.FishTag.Icon:SetPoint("BOTTOMRIGHT", -4, 4)
            row.FishTag.Icon:SetTexture("Interface\\Icons\\INV_Misc_Fish_02")
            row.FishTag:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row.Label:ClearAllPoints()
            row.Label:SetPoint("LEFT", row.Icon, "RIGHT", 9, 0)
            row.Label:SetFontObject("GameFontHighlight")
            row.Label:SetWordWrap(false)
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", index % 2 == 1 and 16 or 16 + columnWidth + gutter,
            -firstY - math.floor((index - 1) / 2) * (rowHeight + rowGap))
        row:SetSize(columnWidth, rowHeight)
        row.Hover:Hide()
        row.Icon:SetTexture(item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        local canTagFish = page == "whitelist" or page == "fishing"
        row.FishTag:SetShown(canTagFish)
        row.FishTag:SetEnabled(item.id ~= nil)
        row.FishTag:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(page == "fishing" and L["Remove fish tag"] or L["Mark as fish"])
            GameTooltip:Show()
        end)
        row.FishTag:SetScript("OnClick", function()
            if not item.id or saved[item.key] == nil then return end
            if page == "fishing" then
                fishItems[item.id] = nil
            else
                fishItems[item.id] = true
            end
            self:QueueRefresh()
        end)
        row.Label:ClearAllPoints()
        row.Label:SetPoint("LEFT", row.Icon, "RIGHT", 8, 0)
        row.Label:SetPoint("RIGHT", canTagFish and row.FishTag or row.Remove, "LEFT", -8, 0)
        row.Label:SetText(item.name)
        if item.quality ~= nil and GetItemQualityColor then
            local r, g, b = GetItemQualityColor(item.quality)
            row.Label:SetTextColor(r, g, b)
        elseif type(item.link) == "string" and item.link:match("|cff%x%x%x%x%x%x") then
            local r, g, b = item.link:match("|cff(%x%x)(%x%x)(%x%x)")
            row.Label:SetTextColor(tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255)
        else
            row.Label:SetTextColor(1, .82, 0)
        end
        row.Remove:SetScript("OnClick", function()
            if saved[item.key] == nil then return end
            ListHelper.RemoveItem(item.key, saved)
            local module = addon:GetModule(config.module, true)
            if module then module:UpdateState() end
            self:QueueRefresh()
        end)
        row:SetScript("OnEnter", function(self)
            self.Hover:Show()
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if type(item.link) == "string" and item.link:find("|Hitem:") then
                GameTooltip:SetHyperlink(item.link)
            elseif item.id and GameTooltip.SetItemByID then
                GameTooltip:SetItemByID(item.id)
            else
                GameTooltip:SetText(item.name)
            end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function(self) self.Hover:Hide(); GameTooltip:Hide() end)
    end
    self.y = firstY + math.ceil(#items / 2) * (rowHeight + rowGap)
end

-- AceConfig's price label is derived from the saved value. During a slider
-- drag the saved value intentionally stays untouched, so format the preview
-- from the pending slider value instead.
local function rangeLabel(info, value)
    if hint(info, "compactMoney") and GetMoneyString then
        return GetMoneyString(value)
    end
    return read(info, "name")
end

function UI:GridMetrics()
    local gutter = 18
    return gutter, math.floor((self.content.Child:GetWidth() - 32 - gutter) / 2)
end

function UI:ToggleGrid(entries, rightShift)
    local gutter = 18
    local availableWidth = self.content.Child:GetWidth() - 32 - (rightShift or 0)
    local columnWidth = math.floor((availableWidth - gutter) / 2)
    local startY, leftY, rightY = self.y, self.y, self.y
    for index, entry in ipairs(entries) do
        local left = (index % 2 == 1) and (16 + (rightShift or 0)) or (16 + (rightShift or 0) + columnWidth + gutter)
        local rowY = (index % 2 == 1) and leftY or rightY
        local height = self:Toggle(entry.info, entry.key, entry.text, left, rowY, columnWidth)
        if index % 2 == 1 then leftY = leftY + height else rightY = rightY + height end
    end
    self.y = math.max(leftY, rightY, startY)
end

function UI:Action(info, left, top, width)
    local kind = info.option.type
    local row = self:Acquire(kind)
    row.Label:Hide()
    if left then
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", left, -top)
        row:SetWidth(width)
        row.Control:SetWidth(width)
    else
        row.Control:SetWidth(280)
    end
    row.Control:SetText(read(info, "name"))
    if hint(info, "clearSelection") then
        row.Control:SetText(LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)["Clear selection"])
    end
    row.Control:SetEnabled(not read(info, "disabled"))
    row.Control:SetScript("OnClick", function()
        if kind == "group" then self:Select(info) else self:Apply(info, "func") end
    end)
    tooltip(row.Control, info)
    row:SetHeight(34)
    if not top then self.y = self.y + 34 end
    return 34
end

function UI:ActionGrid(entries)
    local gutter, columnWidth = self:GridMetrics()
    local startY, leftY, rightY = self.y, self.y, self.y
    for index, info in ipairs(entries) do
        local left = (index % 2 == 1) and 16 or (16 + columnWidth + gutter)
        local rowY = (index % 2 == 1) and leftY or rightY
        local height = self:Action(info, left, rowY, columnWidth)
        if index % 2 == 1 then leftY = leftY + height else rightY = rightY + height end
    end
    self.y = math.max(leftY, rightY, startY)
end

-- Keybinds live in the addon's profile and use temporary overrides. Capture
-- input in a full-screen listener, just like the fishing shortcut options.
function UI:RenderKeyBinding(info)
    local keybind = addon:GetModule("WhiteListKeybind", true)
    if not keybind then self:Action(info); return end
    local row = self:Acquire("execute")
    row.Label:ClearAllPoints()
    row.Label:SetPoint("TOPLEFT", 0, -2)
    row.Label:SetJustifyH("LEFT")
    row.Label:SetText(read(info, "name"))
    row.Label:Show()
    local labelHeight = math.max(18, row.Label:GetStringHeight())
    local control = row.Control
    control:ClearAllPoints()
    control:SetPoint("TOPLEFT", 6, -labelHeight - 7)
    control:SetWidth(280)
    control:SetText(keybind:GetKeyText())
    control:SetEnabled(not read(info, "disabled"))
    control:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then keybind:SetKey("")
        else keybind:StartListening() end
    end)
    tooltip(control, info)
    row:SetHeight(labelHeight + 42)
    self.y = self.y + row:GetHeight()
end

function UI:RenderMulti(info, valuesOverride, title)
    self.y = self.y + 10
    self:Text(title or read(info, "name"), true)
    local entries, values = {}, valuesOverride or read(info, "values") or {}
    for _, key in ipairs(keys(values)) do
        entries[#entries + 1] = { info = info, key = key, text = values[key] }
    end
    self:ToggleGrid(entries)
end

function UI:RenderChildren(children)
    local index = 1
    while index <= #children do
        local child, kind = children[index], children[index].option.type
        if kind == "toggle" then
            local entries = {}
            while index <= #children and children[index].option.type == "toggle" do
                entries[#entries + 1] = { info = children[index] }
                index = index + 1
            end
            self:ToggleGrid(entries)
        elseif kind == "group" and not child.option.inline then
            local groups = {}
            while index <= #children and children[index].option.type == "group" and not children[index].option.inline do
                groups[#groups + 1] = children[index]
                index = index + 1
            end
            self:ActionGrid(groups)
        else
            self:Render(child)
            index = index + 1
        end
    end
end

function UI:Render(info, centered)
    local option, kind = info.option, info.option.type
    if kind == "group" and option.inline then
        self.y = self.y + 12
        self:Text(read(info, "name"), true)
        self:RenderChildren(ordered(option.args, info))
    elseif kind == "description" or kind == "header" then
        self:Text(read(info, "name"), kind == "header")
    elseif kind == "toggle" then
        self:Toggle(info)
    elseif kind == "multiselect" then
        self:RenderMulti(info)
    elseif kind == "execute" and hint(info, "keybind") then
        self:RenderKeyBinding(info)
    elseif kind == "execute" or kind == "group" then
        self:Action(info)
    elseif kind == "input" or kind == "range" then
        local row = self:Acquire(kind)
        local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)
        row.Apply:SetText(hint(info, "addButton") and L["Add"]
            or hint(info, "createButton") and L["Create"] or OKAY)
        local compactPrice = kind == "range" and hint(info, "compactMoney")
        row.Label:SetText(kind == "range" and rangeLabel(info, read(info, "get") or option.min) or read(info, "name"))
        local edit = row.Control
        edit:ClearFocus()
        edit:SetText(tostring(read(info, "get") or ""))
        local enabled = not read(info, "disabled")
        local labelHeight = math.max(18, row.Label:GetStringHeight())
        edit:ClearAllPoints()
        edit:Show()
        row.Apply:Show()
        if compactPrice then
            edit:Hide()
            row.Apply:Hide()
            row.Label:ClearAllPoints()
            row.Label:SetJustifyH("CENTER")
        elseif centered and kind == "range" then
            row.Label:ClearAllPoints()
            row.Label:SetPoint("TOPLEFT", 0, -2)
            row.Label:SetJustifyH("CENTER")
            edit:SetPoint("TOP", row, "TOP", -43, -labelHeight - 7)
        else
            row.Label:ClearAllPoints()
            row.Label:SetPoint("TOPLEFT", 0, -2)
            row.Label:SetJustifyH("LEFT")
            edit:SetPoint("TOPLEFT", 6, -labelHeight - 7)
        end
        edit:SetEnabled(enabled)
        row.Apply:SetEnabled(enabled)
        local function submit()
            local value = compactPrice and row.Slider:GetValue() or edit:GetText()
            if kind == "range" then
                value = tonumber(value)
                if not value then return end
                value = math.max(option.min, math.min(option.max, value))
                value = math.floor(value / (option.step or 1) + .5) * (option.step or 1)
            end
            edit:ClearFocus()
            self:Apply(info, "set", value)
        end
        edit:SetScript("OnEnterPressed", submit)
        row.Apply:SetScript("OnClick", submit)
        edit:SetScript("OnReceiveDrag", function()
            local cursor, id, link = GetCursorInfo()
            if cursor == "item" and kind == "input" and enabled then
                edit:SetText(link or tostring(id))
                ClearCursor()
                submit()
            end
        end)
        tooltip(edit, info)
        if kind == "range" then
            local slider = row.Slider
            slider:ClearAllPoints()
            slider:Show()
            if compactPrice then
                slider:SetWidth(480)
                slider:SetPoint("TOP", row, "TOP", 0, -6)
                row.Label:SetPoint("TOP", slider, "BOTTOM", 0, -8)
                if not row.MinLabel then
                    row.MinLabel = label(row, "GameFontDisableSmall")
                    row.MaxLabel = label(row, "GameFontDisableSmall")
                    row.MinLabel:SetPoint("TOPLEFT", slider, "BOTTOMLEFT", 0, -8)
                    row.MaxLabel:SetPoint("TOPRIGHT", slider, "BOTTOMRIGHT", 0, -8)
                end
                row.MinLabel:SetText(tostring(option.min))
                row.MaxLabel:SetText(GetMoneyString(option.softMax or option.max))
                row.MinLabel:Show()
                row.MaxLabel:Show()
            elseif centered then
                slider:SetWidth(420)
                slider:SetPoint("TOP", row, "TOP", 0, -labelHeight - 47)
            else
                slider:SetWidth(420)
                slider:SetPoint("TOPLEFT", 5, -labelHeight - 47)
            end
            slider:SetScript("OnValueChanged", nil)
            slider:SetMinMaxValues(option.min, option.softMax or option.max)
            slider:SetValueStep(option.step or 1)
            slider:SetValue(read(info, "get") or option.min)
            slider:SetEnabled(enabled)
            slider:SetScript("OnValueChanged", function(_, value, userInput)
                if userInput then
                    if not compactPrice then edit:SetText(tostring(math.floor(value + .5))) end
                    row.Label:SetText(rangeLabel(info, value))
                end
            end)
            slider:SetScript("OnMouseUp", submit)
            tooltip(slider, info)
            if not compactPrice and row.MinLabel then row.MinLabel:Hide(); row.MaxLabel:Hide() end
        end
        row:SetHeight(compactPrice and 62 or labelHeight + (kind == "range" and 82 or 48))
        self.y = self.y + row:GetHeight()
    elseif kind == "select" then
        local row = self:Acquire(kind)
        row.Label:SetText(read(info, "name"))
        local values = read(info, "values") or {}
        local sound = option.arg and option.arg.soundPreview
        local soundLabels = sound and option.arg.soundLabels and option.arg.soundLabels() or {}
        local dropdown = row.Control
        local labelHeight = math.max(18, row.Label:GetStringHeight())
        dropdown:ClearAllPoints()
        dropdown:SetPoint("TOPLEFT", 0, -labelHeight - 7)
        dropdown:SetEnabled(not read(info, "disabled") and next(values) ~= nil)
        local selectedValue = read(info, "get")
        local selectedText = selectedValue and values[selectedValue]
        if sound then
            selectedText = values[selectedValue] and (soundLabels[selectedValue] or tostring(selectedValue)) or nil
            if not selectedText then
                for name, path in pairs(values) do if path == selectedValue then selectedText = soundLabels[name] or tostring(name); break end end
            end
            selectedText = selectedText or LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)["Custom sound"]
        end
        dropdown:SetDefaultText(selectedText or read(info, "name"))
        dropdown:SetupMenu(function(_, root)
            root:SetScrollMode(320)
            for _, key in ipairs(option.valueOrder or keys(values)) do
                local text = sound and (soundLabels[key] or tostring(key)) or values[key]
                local function choose()
                    self:Apply(info, "set", key)
                end
                if read(info, "get") ~= nil and read(info, "get") ~= false then
                    root:CreateRadio(text, function() return read(info, "get") == key or (sound and values[key] == read(info, "get")) end, choose)
                else
                    root:CreateButton(text, choose)
                end
            end
        end)
        tooltip(dropdown, info)
        if sound then
            if not row.Preview then
                row.Preview = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
                row.Preview:SetSize(82, 24)
                row.Preview:SetPoint("LEFT", dropdown, "RIGHT", 8, 0)
            end
            row.Preview:SetText(LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)["Preview"])
            row.Preview:SetEnabled(selectedValue ~= nil and selectedValue ~= false)
            row.Preview:SetScript("OnClick", function()
                local selected = read(info, "get")
                if option.arg.playSound then option.arg.playSound(selected); return end
                local path = values[selected] or selected
                if (type(path) == "string" and path ~= "") or type(path) == "number" then PlaySoundFile(path, "Master") end
            end)
            row.Preview:Show()
        elseif row.Preview then row.Preview:Hide() end
        row:SetHeight(labelHeight + 48)
        self.y = self.y + row:GetHeight()
    end
end

-- The old Ace view placed the main switches, price and rarity together. Keep
-- that information architecture, while giving the dense controls a balanced
-- Retail-style two-column layout.
