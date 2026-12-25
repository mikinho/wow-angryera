-- Load the actual embedded widgets. Only the host frame, timer and registry are mocked.
local function noop() end
local function frame()
    local obj = {}
    function obj:SetScript(name, fn)
        self[name] = fn
    end
    function obj:SetText(value)
        self.text = tostring(value)
        if rawget(self, "OnTextChanged") then
            self:OnTextChanged(false)
        end
    end
    function obj:GetText()
        return self.text
    end
    function obj:HasFocus()
        return self.focused == true
    end
    function obj:CreateFontString()
        return frame()
    end
    return setmetatable(obj, {
        __index = function()
            return noop
        end,
    })
end

_G.CreateFrame = frame
_G.PlaySound = noop
local after
_G.C_Timer = {
    After = function(delay, fn)
        assert(delay == 0.3)
        after = fn
    end,
}
local constructor
local gui = {
    GetWidgetVersion = noop,
    RegisterWidgetType = function(_, name, fn)
        assert(name == "AngryEraSlider", "do not replace the shared slider")
        constructor = fn
    end,
    RegisterAsWidget = function(_, widget)
        widget.SetWidth = noop
        widget.SetHeight = noop
        widget.Fire = function(self, event, value)
            if event == "OnMouseUp" then
                self.submitted = value
            end
        end
        return widget
    end,
}
_G.LibStub = function(name)
    assert(name == "AceGUI-3.0")
    return gui
end
assert(loadfile("vendor/AngryEraSlider/AngryEraSlider.lua"))()
local function slider()
    after = nil
    local widget = constructor()
    widget:OnAcquire()
    widget:SetSliderValues(6, 24, 1)
    widget:SetValue(12)
    assert(after)
    return widget
end

for _, focused in ipairs({ true, false }) do
    local widget = slider()
    local box = widget.editbox
    box.focused = focused
    box.text = "18"
    box:OnTextChanged(true)
    after()
    assert(box:GetText() == "18" and widget:GetValue() == 12 and not widget.submitted)
    box:OnEnterPressed()
    assert(widget.submitted == 18, "Enter must submit the typed value after the delayed refresh")
end

local fresh = slider()
fresh.editbox.text = ""
after()
assert(tonumber(fresh.editbox:GetText()) == 12, "retain the font loading workaround for untouched inputs")
local focused = slider()
focused.editbox.focused = true
focused.editbox.text = ""
after()
assert(focused.editbox:GetText() == "", "do not disturb focus or selection")
local pooled = slider()
pooled:OnRelease()
pooled:OnAcquire()
pooled.editbox.text = "untouched"
after()
assert(pooled.editbox:GetText() == "untouched", "old timers cannot refresh a reused widget")

-- A newer or equal LibStub installation declines the registration. None of
-- our remaining template files may then overwrite its functions or frames.
local path = "vendor/LibDropDownMenu/"
local xml = assert(io.open(path .. "LibDropDownMenu.xml", "rb"))
local scripts = xml:read("*a")
xml:close()
local namespace = {}
local requests = 0
_G.LibStub = {
    NewLibrary = function(_, name, minor)
        assert(name == "LibDropDownMenu" and minor == 65, "r65 must register its actual minor")
        requests = requests + 1
        return nil
    end,
}
local loaded = 0
for file in scripts:gmatch("file=\"([^\"]+)\"") do
    assert(loadfile(path .. file))("AngryEra", namespace)
    loaded = loaded + 1
end
assert(loaded == 4 and requests == 1)
print("Embedded widget tests passed.")
