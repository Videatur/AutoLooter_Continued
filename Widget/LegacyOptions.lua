-- Fallback options window for clients without the modern Settings/Menu API.
-- Uses only templates that exist on every client and reads the same AceConfig
-- option table as the native window, so AceDB stays the single source of truth.
local ADDON_NAME = ...
local addon = AutoLooter
local Legacy = {}
addon.LegacyOptions = Legacy

local function value(opt, field, info, ...)
    local v = opt[field]
    if type(v) == "function" then return v(info, ...) end
    return v
end

-- Flatten toggles, ranges and selects of the given top-level groups.
local function collect(groups)
    local list = {}
    local function walk(node, path)
        local sorted = {}
        for key, child in pairs(node.args or {}) do sorted[#sorted + 1] = { key = key, child = child } end
        table.sort(sorted, function(a, b)
            local ao, bo = a.child.order or 100, b.child.order or 100
            if ao ~= bo then return ao < bo end
            return tostring(a.key) < tostring(b.key)
        end)
        for _, e in ipairs(sorted) do
            local p = { unpack(path) }
            p[#p + 1] = e.key
            local info = { options = addon.options, appName = ADDON_NAME, uiType = "dialog", option = e.child, arg = e.child.arg }
            for i, k in ipairs(p) do info[i] = k end
            local t = e.child.type
            if t == "group" then walk(e.child, p)
            elseif (t == "toggle" or t == "range" or t == "select") and not e.child.hidden then
                list[#list + 1] = info
            end
        end
    end
    for _, key in ipairs(groups) do
        local g = addon.options.args[key]
        if g then walk(g, { key }) end
    end
    return list
end

function Legacy:Build()
    local frame = CreateFrame("Frame", "AutoLooterLegacyOptionsFrame", UIParent, "BasicFrameTemplateWithInset")
    self.frame = frame
    frame:SetSize(460, 520)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    if frame.TitleText then frame.TitleText:SetText("AutoLooter")
    elseif frame.TitleContainer and frame.TitleContainer.TitleText then frame.TitleContainer.TitleText:SetText("AutoLooter") end
    table.insert(UISpecialFrames, "AutoLooterLegacyOptionsFrame")

    local scroll = CreateFrame("ScrollFrame", "AutoLooterLegacyOptionsScroll", frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -32)
    scroll:SetPoint("BOTTOMRIGHT", -32, 12)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(400, 10)
    scroll:SetScrollChild(child)
    self.child, self.widgets = child, {}
    frame:SetScript("OnShow", function() self:Refresh() end)
end

local function setValue(info, ...)
    local opt = info.option
    if type(opt.set) == "function" then opt.set(info, ...) end
    Legacy:Refresh()
end

function Legacy:Refresh()
    for _, w in ipairs(self.widgets) do w:Hide() end
    local used, y = 0, 0
    local function acquire(kind)
        used = used + 1
        local w = self.widgets[used]
        if not w or w.kind ~= kind then
            if w then w:Hide() end
            w = CreateFrame("Frame", nil, self.child)
            w.kind = kind
            w:SetSize(390, 28)
            w.text = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            w.text:SetJustifyH("LEFT")
            if kind == "toggle" then
                w.check = CreateFrame("CheckButton", nil, w, "UICheckButtonTemplate")
                w.check:SetPoint("LEFT", 0, 0)
                w.text:SetPoint("LEFT", w.check, "RIGHT", 2, 0)
                w.text:SetPoint("RIGHT", -4, 0)
            else
                w.text:SetPoint("LEFT", 4, 0)
                w.text:SetWidth(210)
                w.button = CreateFrame("Button", nil, w, "UIPanelButtonTemplate")
                w.button:SetSize(160, 24)
                w.button:SetPoint("RIGHT", 0, 0)
            end
            self.widgets[used] = w
        end
        w:ClearAllPoints()
        w:SetPoint("TOPLEFT", 0, -y)
        w:Show()
        y = y + 28
        return w
    end

    for _, info in ipairs(collect({ "general", "chat", "fishing" })) do
        local opt = info.option
        local name = tostring(value(opt, "name", info) or info[#info])
        local disabled = value(opt, "disabled", info)
        local get = type(opt.get) == "function" and opt.get
        if opt.type == "toggle" then
            local w = acquire("toggle")
            w.text:SetText(name)
            w.check:SetChecked(get and get(info) and true or false)
            w.check:SetEnabled(not disabled)
            w.check:SetScript("OnClick", function(btn) setValue(info, btn:GetChecked() and true or false) end)
        elseif opt.type == "range" then
            local w = acquire("range")
            local cur = get and get(info) or opt.min
            w.text:SetText(name)
            w.button:SetText(tostring(cur))
            w.button:SetEnabled(not disabled)
            local step = opt.step or 1
            w.button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            w.button:SetScript("OnClick", function(_, mouse)
                local v = (get and get(info) or opt.min) + (mouse == "RightButton" and -step or step)
                if v > opt.max then v = opt.min elseif v < opt.min then v = opt.max end
                setValue(info, v)
            end)
        elseif opt.type == "select" then
            local w = acquire("select")
            local values = value(opt, "values", info) or {}
            local keys = {}
            for k in pairs(values) do keys[#keys + 1] = k end
            table.sort(keys, function(a, b) return tostring(values[a]) < tostring(values[b]) end)
            local cur = get and get(info)
            w.text:SetText(name)
            w.button:SetText(tostring(values[cur] or cur or "-"))
            w.button:SetEnabled(not disabled and #keys > 0)
            w.button:SetScript("OnClick", function()
                local idx = 0
                for i, k in ipairs(keys) do if k == cur then idx = i end end
                setValue(info, keys[idx % #keys + 1])
            end)
        end
    end
    self.child:SetHeight(math.max(y, 10))
end

function addon:OpenLegacyOptions()
    if not Legacy.frame then Legacy:Build() end
    if Legacy.frame:IsShown() then Legacy.frame:Hide() else Legacy.frame:Show() end
end
