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

local inCombat = false
function _G.InCombatLockdown()
    return inCombat
end

assert(loadfile("modules/ui/editor.lua"))("AngryEra", app)

local treeFrame = {
    Scripts = {},
    PropagationCalls = {},
}

function treeFrame:EnableKeyboard(enabled)
    self.KeyboardEnabled = enabled
end

function treeFrame:SetPropagateKeyboardInput(enabled)
    self.PropagateKeyboardInput = enabled
    self.PropagationCalls[#self.PropagationCalls + 1] = enabled
end

function treeFrame:SetScript(name, callback)
    self.Scripts[name] = callback
end

local attach = AngryEra.utils.layout_editor.AttachTreeKeyboardHandler
assert(type(attach) == "function", "the tree keyboard handler should be independently testable")
attach(treeFrame)

assert(treeFrame.KeyboardEnabled == true, "the page tree should receive Delete keypresses")
assert(treeFrame.PropagateKeyboardInput == true, "tree keyboard input should begin in propagating mode")
assert(#treeFrame.PropagationCalls == 1, "handler setup should establish propagation exactly once")

treeFrame.Scripts.OnKeyDown(treeFrame, "DELETE")
assert(shownPopup and shownPopup.Name == "AngryEra_DeletePage", "Delete should open the selected page prompt")
assert(shownPopup.Data == 7 and shownPopup.Text == "Loatheb", "the Delete prompt should target the selected page")
assert(treeFrame.PropagateKeyboardInput == true, "handled Delete must not disable keyboard propagation")
assert(#treeFrame.PropagationCalls == 1, "handled Delete must not mutate persistent propagation state")

-- Combat can begin before the user presses or releases another tree key. The
-- handler must not need a protected propagation call to recover in that state.
inCombat = true
treeFrame.Scripts.OnKeyDown(treeFrame, "1")
assert(treeFrame.PropagateKeyboardInput == true, "combat keybindings should continue to propagate")
assert(#treeFrame.PropagationCalls == 1, "combat keypresses must not touch protected propagation state")

inCombat = false
selectedId = nil
shownPopup = nil
treeFrame.Scripts.OnKeyDown(treeFrame, "DELETE")
assert(shownPopup == nil, "Delete without a selected page should do nothing")
assert(treeFrame.PropagateKeyboardInput == true, "an ignored Delete should also preserve propagation")

print("Editor keyboard tests passed.")
