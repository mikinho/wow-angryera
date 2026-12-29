-- Verifies that the main page tree can handle Delete without leaving keyboard
-- propagation disabled across a later combat transition.

local AngryEra = {
    utils = {
        helpers = {
            EnsureUnitShortName = function(name)
                return name
            end,
            IterateGroupMembers = function() end,
            IsCategoryDescendant = function()
                return false
            end,
            selectedLastValue = function(value)
                return value
            end,
        },
        colors = {},
    },
}
local inertLibrary = setmetatable({}, {
    __index = function()
        return function() end
    end,
})
local app = {
    AngryEra = AngryEra,
    libs = {
        AceGUI = inertLibrary,
        DDM = inertLibrary,
    },
}

AngryAssign_Pages = {}
AngryAssign_Categories = {}
StaticPopupDialogs = {}
_G.OKAY = "Okay"
_G.CANCEL = "Cancel"

local selectedId = 7
function AngryEra:SelectedId()
    return selectedId
end

function AngryEra:Get(id)
    if id == 7 then
        return {
            Id = 7,
            Name = "Loatheb",
        }
    end
end

local shownPopup
function _G.StaticPopup_Show(name, text, _, data)
    shownPopup = {
        Name = name,
        Text = text,
        Data = data,
    }
end

local inCombat = true
function _G.InCombatLockdown()
    return inCombat
end

assert(loadfile("modules/ui/editor.lua"))("AngryEra", app)

local treeFrame = {
    Events = {},
    Scripts = {},
}

local keyboard = { Scripts = {}, PropagationCalls = {} }
local keyboardCount = 0
function _G.CreateFrame(kind, _, parent)
    assert(not inCombat and kind == "Frame" and parent == treeFrame, "keyboard creation must wait for combat to end")
    keyboardCount = keyboardCount + 1
    return keyboard
end

function keyboard:SetAllPoints(parent)
    assert(parent == treeFrame)
end

function keyboard:Show()
    assert(not inCombat and self.enabled and self.PropagateKeyboardInput, "capture must start with propagation enabled")
    self.shown = true
end

function keyboard:Hide()
    self.shown = false
end

function keyboard:EnableKeyboard(enabled)
    assert(not inCombat, "EnableKeyboard is restricted during combat")
    self.enabled = enabled
end

function keyboard:SetPropagateKeyboardInput(enabled)
    assert(not inCombat, "SetPropagateKeyboardInput is restricted during combat")
    self.PropagateKeyboardInput = enabled
    self.PropagationCalls[#self.PropagationCalls + 1] = enabled
end

function treeFrame:SetScript(name, callback)
    self.Scripts[name] = callback
end

function treeFrame:RegisterEvent(event)
    self.Events[event] = true
end

function treeFrame:UnregisterEvent(event)
    self.Events[event] = nil
end

keyboard.SetScript = treeFrame.SetScript

-- Run the real CreateWindow and toggle paths with stand-ins for AceGUI widgets.
_G.AngryAssign_State = { window = {}, tree = {} }
_G.UISpecialFrames = {}
_G.tinsert = table.insert
local function noop() end
local function widget()
    return setmetatable({}, { __index = inertLibrary })
end
treeFrame.HookScript = noop
AngryEra.GetConfig = noop
AngryEra.ClearSyncDraftConflict = noop
AngryEra.CanEditEntityLocally = noop
AngryEra.CanLocalPlayerPublish = noop
AngryEra.CanLocalPlayerOutput = noop
AngryEra.UpdateMedia = noop

local interrupt = true
function inertLibrary.Create(_, kind)
    if kind == "MultiLineEditBox" and interrupt then
        error("interrupted editor construction")
    end
    local control = widget()
    if kind == "Frame" then
        control.frame = widget()
        control.content = widget()
        control.frame.GetWidth = function()
            return 800
        end
        control.frame.GetHeight = function()
            return 600
        end
        function control.frame:HookScript(event, callback)
            assert(event == "OnHide")
            self.onHide = callback
        end
        function control:IsShown()
            return self.shown
        end
        function control:Show()
            self.shown = true
        end
        function control:Hide()
            self.shown = false
            if rawget(self.frame, "onHide") then
                self.frame.onHide()
            end
        end
    elseif kind == "EditBox" then
        control.editbox = widget()
        control.editbox.CreateTexture = widget
    elseif kind == "AngryTreeGroup" then
        control.treeframe = treeFrame
    elseif kind == "MultiLineEditBox" then
        control.button = widget()
        control.button.GetFontString = widget
    end
    return control
end

local ok, failure = pcall(AngryEra_ToggleWindow)
assert(not ok and failure:find("interrupted editor construction", 1, true))
assert(not AngryEra.window and #UISpecialFrames == 0, "an incomplete editor must not be registered")
interrupt = false
AngryEra_ToggleWindow()
local editor = AngryEra.window
assert(
    editor.shown and rawget(editor, "text") and rawget(editor, "button_menu"),
    "combat should allow full construction"
)
assert(#UISpecialFrames == 1 and AngryEra_Window == editor.frame, "only the completed editor should be registered")
AngryEra_ToggleWindow()
assert(not editor.shown and next(treeFrame.Events) == nil, "closing in combat must cancel keyboard setup")
AngryEra_ToggleWindow()
assert(editor.shown and AngryEra.window == editor, "the same editor should reopen before combat ends")
assert(keyboardCount == 0, "combat-first setup must defer keyboard creation")
assert(treeFrame.Events.PLAYER_REGEN_ENABLED == true, "combat-first setup should wait for regeneration")
assert(treeFrame.Scripts.OnUpdate == nil, "keyboard lifecycle should not poll combat state")

inCombat = false
treeFrame.Scripts.OnEvent(treeFrame, "PLAYER_REGEN_ENABLED")
assert(keyboard.shown == true, "the page tree should enable keyboard capture after combat")
assert(keyboard.PropagateKeyboardInput == true, "tree keyboard input should begin in propagating mode")
assert(#keyboard.PropagationCalls == 1, "regeneration should establish propagation exactly once")

keyboard.Scripts.OnKeyDown(keyboard, "DELETE")
assert(shownPopup and shownPopup.Name == "AngryEra_DeletePage", "Delete should open the selected page prompt")
assert(shownPopup.Data == 7 and shownPopup.Text == "Loatheb", "the Delete prompt should target the selected page")
assert(keyboard.PropagateKeyboardInput == false, "handled Delete should be consumed before bindings run")
local downstreamBindingCount = 0
if keyboard.PropagateKeyboardInput then
    downstreamBindingCount = downstreamBindingCount + 1
end
assert(downstreamBindingCount == 0, "a handled Delete must not also fire its normal keybinding")

keyboard.Scripts.OnKeyDown(keyboard, "1")
if keyboard.PropagateKeyboardInput then
    downstreamBindingCount = downstreamBindingCount + 1
end
assert(
    downstreamBindingCount == 1 and keyboard.PropagateKeyboardInput == true,
    "another key pressed before Delete key-up must still reach its normal binding"
)

keyboard.Scripts.OnKeyUp(keyboard, "DELETE")
assert(keyboard.PropagateKeyboardInput == true, "Delete key-up should restore normal keyboard propagation")

keyboard.Scripts.OnKeyDown(keyboard, "1")
if keyboard.PropagateKeyboardInput then
    downstreamBindingCount = downstreamBindingCount + 1
end
assert(downstreamBindingCount == 2, "ordinary keys should continue to downstream bindings")

keyboard.Scripts.OnKeyDown(keyboard, "DELETE")
assert(not keyboard.PropagateKeyboardInput, "simulate combat starting while Delete is held")
local propagationCallsBeforeCombat = #keyboard.PropagationCalls
inCombat = true
treeFrame.Scripts.OnEvent(treeFrame, "PLAYER_REGEN_DISABLED")
assert(keyboard.shown == false, "combat entry should disable tree keyboard capture")
assert(
    #keyboard.PropagationCalls == propagationCallsBeforeCombat,
    "combat entry must not call the restricted propagation API"
)

AngryEra_ToggleWindow()
AngryEra_ToggleWindow()
assert(editor.shown and not keyboard.shown, "reopening in combat must leave the keyboard child hidden")
inCombat = false
treeFrame.Scripts.OnEvent(treeFrame, "PLAYER_REGEN_ENABLED")
assert(keyboardCount == 1, "the editor should reuse its keyboard frame")
assert(keyboard.shown == true, "regeneration should restore tree keyboard capture")
assert(keyboard.PropagateKeyboardInput == true, "regeneration should restore downstream propagation")

selectedId = nil
shownPopup = nil
keyboard.Scripts.OnKeyDown(keyboard, "DELETE")
assert(shownPopup == nil, "Delete without a selected page should do nothing")
assert(keyboard.PropagateKeyboardInput == true, "an ignored Delete should also preserve propagation")

local suspend = AngryEra.utils.layout_editor.SuspendTreeKeyboardHandler
local resume = AngryEra.utils.layout_editor.ResumeTreeKeyboardHandler
assert(suspend(treeFrame) == true, "hiding the editor should suspend keyboard capture")
assert(keyboard.shown == false, "a hidden editor should not capture keyboard input")
assert(next(treeFrame.Events) == nil, "a hidden editor should unregister its combat lifecycle events")
assert(resume(treeFrame) == true, "showing the editor out of combat should resume keyboard capture")
assert(keyboard.shown == true, "a reshown editor should receive Delete keypresses")

print("Editor keyboard tests passed.")
