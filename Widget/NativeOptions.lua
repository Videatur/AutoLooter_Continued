-- Blizzard-native view of the existing option schema. AceDB and the module
-- callbacks remain the single source of truth; all visible controls are native.
local ADDON_NAME, PRIVATE_TABLE = ...
local addon = AutoLooter
local ListHelper = PRIVATE_TABLE.ListHelper
local Util = PRIVATE_TABLE.Util
local unpack = unpack or table.unpack
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local UI = { expanded = {}, rows = {}, pool = {}, used = {} }
addon.NativeOptions = UI
local itemLists = {
    alertlist = { field = "alert", module = "AlertList" },
    whitelist = { field = "items", module = "WhiteList" },
    blacklist = { field = "ignore", module = "BlackList" },
    fishing = { field = "items", module = "WhiteList" },
}

local function supported()
    return ScrollUtil and ScrollUtil.InitScrollFrameWithScrollBar and MenuUtil
end

local function infoFor(path)
    local info = { options = addon.options, appName = ADDON_NAME, uiType = "dialog" }
    local node = addon.options
    info.handler = node.handler
    for i, key in ipairs(path) do
        info[i] = key
        node = node.args[key]
        info.handler = node.handler or info.handler
    end
    info.option, info.arg = node, node.arg
    return info
end

local methods = { get = true, set = true, func = true, values = true,
    disabled = true, hidden = true, validate = true, confirm = true }
local function read(info, field, ...)
    local value = info.option[field]
    if type(value) == "function" then return value(info, ...) end
    if methods[field] and type(value) == "string" and info.handler and type(info.handler[value]) == "function" then
        return info.handler[value](info.handler, info, ...)
    end
    return value
end

local function childPath(path, key)
    local result = { unpack(path) }
    result[#result + 1] = key
    return result
end

local function visible(info)
    if info.option.dialogHidden ~= nil then return not read(info, "dialogHidden") end
    return not read(info, "hidden")
end

local function ordered(args, path)
    local result = {}
    for key in pairs(args) do
        local info = infoFor(childPath(path, key))
        if visible(info) then result[#result + 1] = info end
    end
    table.sort(result, function(a, b)
        local ao, bo = read(a, "order") or 100, read(b, "order") or 100
        if ao ~= bo then return ao < bo end
        return tostring(read(a, "name") or a[#a]) < tostring(read(b, "name") or b[#b])
    end)
    return result
end

local function keys(values)
    local result = {}
    for key in pairs(values) do result[#result + 1] = key end
    table.sort(result, function(a, b)
        if type(a) == "number" and type(b) == "number" then return a < b end
        return tostring(values[a]) < tostring(values[b])
    end)
    return result
end

local function label(parent, font)
    local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    return text
end

local function atlas(texture, name, r, g, b, a)
    if C_Texture and C_Texture.GetAtlasInfo(name) then
        texture:SetAtlas(name)
    else
        texture:SetColorTexture(r, g, b, a or 1)
    end
end

-- Option tables carry `arg` hints for this view: helpKey, tooltipTitle,
-- compactMoney, addButton, createButton, keybind, clearSelection, profileReset.
local function hint(info, name)
    return type(info.arg) == "table" and info.arg[name] or nil
end
local function tooltip(control, info)
    control:SetScript("OnEnter", function(self)
        local helpKey = hint(info, "helpKey")
        local L = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)
        local desc = helpKey and L[helpKey] or read(info, "desc") or read(info, "usage")
        if desc and desc ~= "" then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(hint(info, "tooltipTitle") or read(info, "name") or "AutoLooter")
            GameTooltip:AddLine(desc, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    control:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

local function scrollArea(parent)
    local area = CreateFrame("ScrollFrame", nil, parent)
    area:EnableMouseWheel(true)
    local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", area, "TOPRIGHT", 5, 0)
    bar:SetPoint("BOTTOMLEFT", area, "BOTTOMRIGHT", 5, 0)
    local child = CreateFrame("Frame", nil, area)
    child:SetSize(1, 1)
    area:SetScrollChild(child)
    ScrollUtil.InitScrollFrameWithScrollBar(area, bar)
    local function updateBar(self)
        bar:SetShown(self:GetVerticalScrollRange() > .5)
    end
    area:HookScript("OnScrollRangeChanged", updateBar)
    area:SetScript("OnSizeChanged", function(self, width) child:SetWidth(width) end)
    area.Child, area.Bar, area.UpdateBarVisibility = child, bar, updateBar
    updateBar(area)
    return area
end

function UI:QueueRefresh()
    if self.pending then return end
    self.pending = true
    C_Timer.After(0, function()
        self.pending = false
        if self.frame and self.frame:IsShown() then self:Refresh() end
    end)
end

StaticPopupDialogs.AUTOLOOTER_NATIVE_CONFIRM = {
    text = "%s", button1 = YES, button2 = NO,
    OnAccept = function(_, action) action() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

function UI:Apply(info, field, ...)
    if read(info, "disabled") then return end
    local args = { ... }
    if info.option.validate then
        local valid = read(info, "validate", unpack(args))
        if valid ~= true and valid ~= nil then
            UIErrorsFrame:AddMessage(type(valid) == "string" and valid or read(info, "usage") or "Invalid value", 1, .2, .2)
            return
        end
    end
    local function commit()
        read(info, field, unpack(args))
        UI:QueueRefresh()
    end
    local confirm = read(info, "confirm", unpack(args))
    if hint(info, "profileReset") then
        confirm = LibStub("AceLocale-3.0"):GetLocale(ADDON_NAME)["Reset profile confirmation"]
    end
    if confirm then
        StaticPopup_Show("AUTOLOOTER_NATIVE_CONFIRM", info.option.confirmText or
            (type(confirm) == "string" and confirm) or ((read(info, "name") or "AutoLooter") .. "?"), nil, commit)
    else
        commit()
    end
end

-- Recycle controls across pages and refreshes: WoW frames cannot be destroyed.
function UI:Acquire(kind)
    self.used[kind] = (self.used[kind] or 0) + 1
    self.pool[kind] = self.pool[kind] or {}
    local index = self.used[kind]
    local row = self.pool[kind][index]
    if not row then
        row = CreateFrame("Frame", nil, self.content.Child)
        row.Label = label(row)
        row.Label:SetPoint("TOPLEFT", 0, -2)
        if kind == "toggle" then
            row.Control = CreateFrame("CheckButton", nil, row, "MinimalCheckboxTemplate")
            row.Control:SetSize(28, 28)
            row.Control:SetPoint("TOPLEFT", -4, 3)
            row.Control:SetScript("OnHide", function(control)
                if GameTooltip:IsOwned(control) then GameTooltip:Hide() end
            end)
            row.Label:SetPoint("TOPLEFT", 28, -3)
        elseif kind == "execute" or kind == "group" then
            row.Control = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            row.Control:SetPoint("TOPLEFT", 0, 0)
            row.Control:SetSize(280, 26)
        elseif kind == "input" or kind == "range" then
            row.Control = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
            row.Control:SetAutoFocus(false)
            row.Control:SetSize(kind == "range" and 120 or 340, 26)
            row.Control:SetPoint("TOPLEFT", 6, -25)
            row.Control:SetScript("OnEscapePressed", function(edit) edit:ClearFocus() end)
            row.Apply = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            row.Apply:SetSize(76, 24)
            row.Apply:SetPoint("LEFT", row.Control, "RIGHT", 10, 0)
            row.Apply:SetText(OKAY)
            if kind == "range" then
                row.Slider = CreateFrame("Slider", nil, row, "MinimalSliderTemplate")
                row.Slider:SetPoint("TOPLEFT", 5, -65)
                row.Slider:SetWidth(420)
                row.Slider:SetObeyStepOnDrag(true)
                if row.Slider.Low then row.Slider.Low:Hide() end
                if row.Slider.High then row.Slider.High:Hide() end
                if row.Slider.Text then row.Slider.Text:Hide() end
            end
        elseif kind == "select" then
            row.Control = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
            row.Control:SetPoint("TOPLEFT", 0, -25)
            row.Control:SetWidth(420)
        end
        self.pool[kind][index] = row
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 16, -self.y)
    row:SetWidth(self.content.Child:GetWidth() - 32)
    row.Label:SetWidth(row:GetWidth() - (kind == "toggle" and 32 or 0))
    if kind == "toggle" and self.path and self.path[1] == "fishing" then
        row.Label:SetWidth(row:GetWidth() - 52)
    end
    row.Label:Show()
    row:Show()
    return row
end

function UI:Text(text, heading)
    local row = self:Acquire("text")
    row.Label:SetFontObject(heading and "GameFontNormalLarge" or "GameFontHighlight")
    row.Label:SetText(text or "")
    local height = math.max(20, row.Label:GetStringHeight() + 12)
    row:SetHeight(height)
    self.y = self.y + height + (heading and 8 or 2)
end

-- `left` and `top` allow dense two-column sections without changing the
-- renderer used by the other option pages.
function UI:Toggle(info, key, text, left, top, width)
    local row = self:Acquire("toggle")
    local fishingCard = self.path and self.path[1] == "fishing"
    if fishingCard and not row.CardBackground then
        row.CardBackground = row:CreateTexture(nil, "BACKGROUND")
        row.CardBackground:SetAllPoints()
        atlas(row.CardBackground, "Professions-recipe-header-middle", .18, .16, .12)
    end
    if row.CardBackground then row.CardBackground:SetShown(fishingCard) end
    row.Control:ClearAllPoints()
    row.Label:ClearAllPoints()
    if fishingCard then
        row.Control:SetPoint("LEFT", 8, 0)
        row.Label:SetPoint("LEFT", row.Control, "RIGHT", 8, 0)
    else
        row.Control:SetPoint("TOPLEFT", -4, 3)
        row.Label:SetPoint("TOPLEFT", 28, -3)
    end
    if left then
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", left, -top)
        row:SetWidth(width)
        row.Label:SetWidth(width - 32)
    end
    row.Label:SetText(text or read(info, "name"))
    local control = row.Control
    control:SetChecked(read(info, "get", key) and true or false)
    control:SetEnabled(not read(info, "disabled"))
    row.Label:SetAlpha(control:IsEnabled() and 1 or .45)
    control:SetScript("OnClick", function(button)
        if key ~= nil then self:Apply(info, "set", key, button:GetChecked() and true or false)
        else self:Apply(info, "set", button:GetChecked() and true or false) end
    end)
    local labelWidth = math.min(row.Label:GetWidth(), row.Label:GetStringWidth())
    local labelGap = fishingCard and 8 or 4
    control:SetHitRectInsets(0, -(labelGap + labelWidth + 4), 0, 0)
    tooltip(control, info)
    local height = math.max(fishingCard and 54 or 32, row.Label:GetStringHeight() + (fishingCard and 24 or 12))
    row:SetHeight(height)
    if not top then self.y = self.y + height end
    return height
end

function UI:QueueListRefresh(page)
    self.listRefreshPending = self.listRefreshPending or {}
    if self.listRefreshPending[page] then return end
    self.listRefreshPending[page] = true
    C_Timer.After(.1, function()
        self.listRefreshPending[page] = nil
        if self.frame and self.frame:IsShown() and self.path[1] == page then
            self:Refresh()
        end
    end)
end

-- Show whitelist, blacklist, and tagged fishing entries beneath their controls.
-- Shared helpers for the other NativeOptions*.lua files.
UI.H = { hint = hint, itemLists = itemLists, supported = supported, infoFor = infoFor, read = read,
    childPath = childPath, visible = visible, ordered = ordered, keys = keys, label = label,
    atlas = atlas, tooltip = tooltip, scrollArea = scrollArea }
