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
    PropagationCalls = {},
}

function treeFrame:EnableKeyboard(enabled)
    self.KeyboardEnabled = enabled
end

function treeFrame:SetPropagateKeyboardInput(enabled)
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

local attach = AngryEra.utils.layout_editor.AttachTreeKeyboardHandler
assert(type(attach) == "function", "the tree keyboard handler should be independently testable")
attach(treeFrame)

assert(treeFrame.KeyboardEnabled == false, "a page tree first opened in combat should keep keyboard capture disabled")
assert(#treeFrame.PropagationCalls == 0, "combat-first setup must defer the restricted propagation call")
assert(treeFrame.Events.PLAYER_REGEN_ENABLED == true, "combat-first setup should wait for regeneration")
assert(treeFrame.Scripts.OnUpdate == nil, "keyboard lifecycle should not poll combat state")

inCombat = false
treeFrame.Scripts.OnEvent(treeFrame, "PLAYER_REGEN_ENABLED")
assert(treeFrame.KeyboardEnabled == true, "the page tree should enable keyboard capture after combat")
assert(treeFrame.PropagateKeyboardInput == true, "tree keyboard input should begin in propagating mode")
assert(#treeFrame.PropagationCalls == 1, "regeneration should establish propagation exactly once")

treeFrame.Scripts.OnKeyDown(treeFrame, "DELETE")
assert(shownPopup and shownPopup.Name == "AngryEra_DeletePage", "Delete should open the selected page prompt")
assert(shownPopup.Data == 7 and shownPopup.Text == "Loatheb", "the Delete prompt should target the selected page")
assert(treeFrame.PropagateKeyboardInput == false, "handled Delete should be consumed before bindings run")
local downstreamBindingCount = 0
if treeFrame.PropagateKeyboardInput then
    downstreamBindingCount = downstreamBindingCount + 1
end
assert(downstreamBindingCount == 0, "a handled Delete must not also fire its normal keybinding")

treeFrame.Scripts.OnKeyDown(treeFrame, "1")
if treeFrame.PropagateKeyboardInput then
    downstreamBindingCount = downstreamBindingCount + 1
end
assert(
    downstreamBindingCount == 1 and treeFrame.PropagateKeyboardInput == true,
    "another key pressed before Delete key-up must still reach its normal binding"
)

treeFrame.Scripts.OnKeyUp(treeFrame, "DELETE")
assert(treeFrame.PropagateKeyboardInput == true, "Delete key-up should restore normal keyboard propagation")

treeFrame.Scripts.OnKeyDown(treeFrame, "1")
if treeFrame.PropagateKeyboardInput then
    downstreamBindingCount = downstreamBindingCount + 1
end
assert(downstreamBindingCount == 2, "ordinary keys should continue to downstream bindings")

local propagationCallsBeforeCombat = #treeFrame.PropagationCalls
inCombat = true
treeFrame.Scripts.OnEvent(treeFrame, "PLAYER_REGEN_DISABLED")
assert(treeFrame.KeyboardEnabled == false, "combat entry should disable tree keyboard capture")
assert(
    #treeFrame.PropagationCalls == propagationCallsBeforeCombat,
    "combat entry must not call the restricted propagation API"
)

inCombat = false
treeFrame.Scripts.OnEvent(treeFrame, "PLAYER_REGEN_ENABLED")
assert(treeFrame.KeyboardEnabled == true, "regeneration should restore tree keyboard capture")
assert(treeFrame.PropagateKeyboardInput == true, "regeneration should restore downstream propagation")

selectedId = nil
shownPopup = nil
treeFrame.Scripts.OnKeyDown(treeFrame, "DELETE")
assert(shownPopup == nil, "Delete without a selected page should do nothing")
assert(treeFrame.PropagateKeyboardInput == true, "an ignored Delete should also preserve propagation")

local suspend = AngryEra.utils.layout_editor.SuspendTreeKeyboardHandler
local resume = AngryEra.utils.layout_editor.ResumeTreeKeyboardHandler
assert(suspend(treeFrame) == true, "hiding the editor should suspend keyboard capture")
assert(treeFrame.KeyboardEnabled == false, "a hidden editor should not capture keyboard input")
assert(next(treeFrame.Events) == nil, "a hidden editor should unregister its combat lifecycle events")
assert(resume(treeFrame) == true, "showing the editor out of combat should resume keyboard capture")
assert(treeFrame.KeyboardEnabled == true, "a reshown editor should receive Delete keypresses")

print("Editor keyboard tests passed.")
