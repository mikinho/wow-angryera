local function TestHash(value)
    local hash = 0
    for index = 1, #value do
        hash = (hash * 131 + value:byte(index)) % 4294967296
    end
    return string.format("%08x", hash)
end

local currentTime = 1000
local unpackValues = unpack or rawget(table, "unpack")
local mustacheStreamingCalls = 0
local mustacheStreamWrites = 0

function _G.time()
    return currentTime
end
function _G.strsplit(separator, text)
    local parts = {}
    for piece in (text .. separator):gmatch("([^" .. separator .. "]*)" .. separator) do
        parts[#parts + 1] = piece
    end
    return unpackValues(parts)
end
_G.C_Timer = {
    After = function() end,
}
_G.IsInRaid = function()
    return false
end
_G.IsInGroup = function()
    return false
end
_G.UnitName = function()
    return "Viewer"
end
_G.UnitClass = function()
    return "Warrior", "WARRIOR"
end
_G.RAID_CLASS_COLORS = {
    WARRIOR = { colorStr = "ffc79c6e" },
}

local app = {
    AngryEra = {
        core = {
            isClassic = true,
            isClassicTBC = false,
            isClassicWrath = false,
        },
        utils = {
            helpers = {
                EnsureUnitFullName = function(player)
                    return player
                end,
                EnsureUnitShortName = function(player)
                    return player
                end,
                PlayerFullName = function()
                    return "Viewer-Realm"
                end,
                IterateGroupMembers = function() end,
            },
            tags = {
                ProcessTag = function(value, page)
                    if value:lower() == "{page}" then
                        return page and page.Name or value
                    end
                    return value
                end,
                ChatOutputClassMap = {},
                UtilityChatData = {},
                UtilityChatMap = {},
            },
        },
    },
    libs = {
        lwin = {},
        LSM = {},
        LibMustache = {
            render = function(text, context, _, write)
                local function Value(key)
                    key = key:match("^%s*(.-)%s*$")
                    local value = context[key]
                    if value == nil then
                        return "{{" .. key .. "}}"
                    end
                    return tostring(value)
                end

                if type(write) ~= "function" then
                    return (text:gsub("{{%s*([^{}]-)%s*}}", Value))
                end

                mustacheStreamingCalls = mustacheStreamingCalls + 1
                local cursor = 1
                while true do
                    local first, last, key = text:find("{{%s*([^{}]-)%s*}}", cursor)
                    if not first then
                        if cursor <= #text then
                            mustacheStreamWrites = mustacheStreamWrites + 1
                            write(text:sub(cursor))
                        end
                        break
                    end
                    if first > cursor then
                        mustacheStreamWrites = mustacheStreamWrites + 1
                        write(text:sub(cursor, first - 1))
                    end
                    mustacheStreamWrites = mustacheStreamWrites + 1
                    write(Value(key))
                    cursor = last + 1
                end
            end,
        },
    },
}

assert(loadfile("modules/identity.lua"))("AngryEra", app)
assert(loadfile("modules/utils/json.lua"))("AngryEra", app)
assert(loadfile("modules/utils/protocol.lua"))("AngryEra", app)
assert(loadfile("modules/utils/variables.lua"))("AngryEra", app)
assert(loadfile("modules/sync/schema.lua"))("AngryEra", app)
assert(loadfile("modules/sync/revisions.lua"))("AngryEra", app)
assert(loadfile("modules/sync/active_page.lua"))("AngryEra", app)
assert(loadfile("modules/sync/page_runtime.lua"))("AngryEra", app)
assert(loadfile("modules/utils/colors.lua"))("AngryEra", app)
assert(loadfile("modules/ui/display.lua"))("AngryEra", app)
assert(loadfile("modules/chat_output.lua"))("AngryEra", app)
assert(loadfile("modules/api.lua"))("AngryEra", app)

local AngryEra = app.AngryEra
local displayLimits = AngryEra.utils.display.Limits
local visibleLineLimit = displayLimits.VisibleLines

local localInstallationId = "ae3i:1:2:3:4"
local remoteInstallationId = "ae3i:a:b:c:d"
local rootCategorySyncId = localInstallationId .. ":category:3"
local categorySyncId = localInstallationId .. ":category:1"
local pageSyncId = localInstallationId .. ":page:2"
local remotePageSyncId = remoteInstallationId .. ":page:9"
local hashedCategorySyncId = localInstallationId .. ":category:5"
local hashedPageSyncId = localInstallationId .. ":page:6"

_G.AngryAssign_Meta = {
    SchemaVersion = 1,
    InstallationId = localInstallationId,
    EntityCounter = 10,
    EntityLocal = {
        [rootCategorySyncId] = { OwnedLocally = true },
        [categorySyncId] = { OwnedLocally = true },
        [pageSyncId] = { OwnedLocally = true },
        [hashedCategorySyncId] = { OwnedLocally = true },
        [hashedPageSyncId] = { OwnedLocally = true },
    },
    SyncScopes = {},
}
_G.AngryAssign_Categories = {
    [3] = {
        Id = 3,
        Name = "Raids",
        SyncId = rootCategorySyncId,
        OwnerId = localInstallationId,
        Vars = "$tier=Classic",
    },
    [1] = {
        Id = 1,
        Name = "Naxxramas",
        SyncId = categorySyncId,
        OwnerId = localInstallationId,
        CategoryId = 3,
        Vars = "",
    },
    [4025479151] = {
        Id = 4025479151,
        Name = "Legacy Folder",
        SyncId = hashedCategorySyncId,
        OwnerId = localInstallationId,
        Vars = "$raid=Legacy",
    },
}
_G.AngryAssign_Pages = {
    [2] = {
        Id = 2,
        Name = "Patchwerk",
        SyncId = pageSyncId,
        OwnerId = localInstallationId,
        CategoryId = 1,
        Contents = "MT = {{MT}}\n$MT = {{$MT}}",
        Vars = "MT=Zessy\n$MT=Meta",
    },
    [9] = {
        Id = 9,
        Name = "Remote",
        SyncId = remotePageSyncId,
        OwnerId = remoteInstallationId,
        CategoryId = 1,
        Contents = "remote body",
        Vars = "",
    },
    [3221957842] = {
        Id = 3221957842,
        Name = "Legacy Page",
        SyncId = hashedPageSyncId,
        OwnerId = localInstallationId,
        CategoryId = 4025479151,
        Contents = "Raid: {{$raid}}",
        Vars = "",
    },
}
_G.AngryAssign_State = {
    displayed = nil,
    display = {},
    tree = {},
    directionUp = false,
}

function AngryEra:GetSyncHashCallback()
    return TestHash
end
function AngryEra:CanLocalPlayerPublish()
    return true
end
function AngryEra:GetProtocolSession()
    return {
        InstallationId = localInstallationId,
        SessionId = "session-1",
    }
end
function AngryEra:GetCategoryBySyncId(syncId)
    for _, category in pairs(AngryAssign_Categories) do
        if category.SyncId == syncId then
            return category
        end
    end
end
function AngryEra:GetConfig(key)
    local defaults = {
        highlight = "",
        highlightColor = "ffd200",
        color = "ffffff",
        lineSpacing = 0,
        chatoutput = "Acronym",
    }
    return defaults[key]
end
function AngryEra:GetCurrentGroup()
    return nil
end
function AngryEra:UpdateBackdrop() end
AngryEra.GuildColors = nil

local rendered = {}
AngryEra.display_text = {
    Clear = function()
        rendered = {}
    end,
    AddMessage = function(_, line)
        rendered[#rendered + 1] = line
    end,
    IsShown = function()
        return true
    end,
}

local function RenderedBody()
    return table.concat(rendered, "\n")
end

local noteEventCount = 0
_G.WeakAuras = {
    ScanEvents = function(event)
        if event == AngryEra.NOTE_UPDATE_EVENT then
            noteEventCount = noteEventCount + 1
        end
    end,
}

AngryEra:ResetActivePageTransientState()

-- The activated exact snapshot renders normally.
local displayPayload, pagePayload = AngryEra:BuildActiveDisplayPayload(2, {
    UpdatedAt = time(),
    UpdatedBy = "Viewer-Realm",
})
assert(displayPayload, "local display preparation should succeed: " .. tostring(pagePayload))
local activated, activationError = AngryEra:ActivatePreparedActiveDisplay(displayPayload, pagePayload)
assert(activated == true, "local activation should succeed: " .. tostring(activationError))
AngryAssign_State.displayed = 2

AngryEra:UpdateDisplayed()
assert(#rendered > 1, "an activated display should render lines")
assert(RenderedBody():find("MT = |cffffd200Zessy|r", 1, true), "public variables should render and highlight")
assert(RenderedBody():find("$MT = Meta", 1, true), "metadata should render without highlighting")

local note = AngryEra:GetDisplayedNote()
assert(note and note.RevisionId ~= nil, "an activated display should expose revision identity")
assert(note.Meta.MT == "Meta", "metadata should reach the note API")
assert(#note.Ancestors == 2, "an activated display should expose the complete ancestor chain")
assert(
    note.Ancestors[1].SyncId == rootCategorySyncId and note.Ancestors[1].Name == "Raids",
    "the activated ancestor chain should start at the root"
)
assert(
    note.Ancestors[2].SyncId == categorySyncId and note.Ancestors[2].Name == "Naxxramas",
    "the activated ancestor chain should end at the direct parent"
)

-- A missing active snapshot falls back to local rendering instead of a blank display.
AngryEra:ResetActivePageTransientState()
AngryEra:UpdateDisplayed()
assert(#rendered > 1, "a locally authoritative page should render without an active snapshot")
assert(RenderedBody():find("MT = |cffffd200Zessy|r", 1, true), "fallback rendering should resolve variables")
assert(RenderedBody():find("$MT = Meta", 1, true), "fallback rendering should resolve metadata")

local fallbackNote = AngryEra:GetDisplayedNote()
assert(fallbackNote and fallbackNote.RevisionId == nil, "fallback snapshots should carry no revision identity")
assert(fallbackNote.Rendered:find("Zessy", 1, true), "fallback snapshots should carry the rendered text")
assert(#fallbackNote.Ancestors == 2, "fallback snapshots should retain the complete ancestor chain")
assert(
    fallbackNote.Ancestors[1].SyncId == rootCategorySyncId and fallbackNote.Ancestors[1].Name == "Raids",
    "fallback snapshots should retain the root ancestor identity"
)
assert(
    fallbackNote.Ancestors[2].SyncId == categorySyncId and fallbackNote.Ancestors[2].Name == "Naxxramas",
    "fallback snapshots should retain the direct-parent identity"
)

local originalContents = AngryAssign_Pages[2].Contents
do
    -- Count table misses instead of timing the formatter across Lua runtimes.
    local palette = AngryEra.utils.colors.ColorTable
    local longest = 0
    for key in pairs(palette) do
        longest = math.max(longest, #key)
    end
    local misses = 0
    setmetatable(palette, {
        __index = function(_, key)
            assert(#key <= longest, "color lookup must not include an entire attached word")
            misses = misses + 1
        end,
    })
    local suffix = string.rep("R", 16000)
    for _, prefix in ipairs({ "|cFF00ff00", "|cMaGe", "|cunknown" }) do
        local code = prefix == "|cMaGe" and palette["|cmage"] or prefix
        local plain = prefix == "|cunknown" and prefix .. suffix or suffix
        AngryAssign_Pages[2].Contents = prefix .. suffix
        misses = 0
        AngryEra:UpdateDisplayed()
        assert(RenderedBody() == code .. suffix, "display must preserve glued text and unknown escapes")
        assert(misses <= longest, "display color matching must use bounded lookups")
        misses = 0
        assert(AngryEra:ProcessPageForOutput(AngryAssign_Pages[2]) == plain, "export must strip only known colors")
        assert(misses <= longest, "export color matching must use bounded lookups")
    end
    setmetatable(palette, nil)
    AngryAssign_Pages[2].Contents = originalContents
end
local newlineResultLimitCount = 9000
AngryAssign_Pages[2].Contents = string.rep("\n", newlineResultLimitCount) .. "result-limit sentinel"
AngryEra:UpdateDisplayed()
assert(#rendered <= visibleLineLimit, "newline-heavy pages should never enqueue more lines than the display can retain")
assert(
    RenderedBody():find("[AngryEra: display truncated]", 1, true),
    "a bounded display should show a truncation marker"
)
assert(
    AngryEra._displayRenderDiagnostic == AngryEra.utils.display.RenderOutputTooLarge,
    "a bounded display should retain a machine-readable diagnostic"
)
AngryAssign_Pages[2].Contents = originalContents

local sparseChatOutput = AngryEra:RenderPageForChatOutput({
    Name = "Sparse Chat Page",
    Contents = string.rep("\n", 9000) .. "sparse sentinel",
})
assert(
    sparseChatOutput:sub(-#"sparse sentinel") == "sparse sentinel",
    "chat's byte-bounded renderer should preserve content after sparse blank lines"
)

local windowLines = {}
for index = 1, 100 do
    windowLines[index] = "line " .. index
end
AngryAssign_Pages[2].Contents = table.concat(windowLines, "\n")
AngryAssign_State.directionUp = false
AngryEra:UpdateDisplayed()
assert(#rendered == visibleLineLimit, "downward display rendering should use one fixed visible window")
assert(
    rendered[1] == "line " .. visibleLineLimit and rendered[#rendered] == "line 1",
    "downward display rendering should preserve the first visible window and reverse insertion order"
)

AngryAssign_State.directionUp = true
AngryEra:UpdateDisplayed()
assert(#rendered == visibleLineLimit, "upward display rendering should use one fixed ring")
assert(
    rendered[1] == "line 31" and rendered[#rendered] == "line 100",
    "upward display rendering should retain the final visible window in source order"
)

AngryAssign_Pages[2].Contents = "alpha\nbeta\n"
AngryAssign_State.directionUp = false
AngryEra:UpdateDisplayed()
assert(
    #rendered == 3 and rendered[1] == " " and rendered[2] == "beta" and rendered[3] == "alpha",
    "downward display rendering should preserve a trailing empty line and reverse only insertion order"
)
AngryAssign_State.directionUp = true
AngryEra:UpdateDisplayed()
assert(
    #rendered == 3 and rendered[1] == "alpha" and rendered[2] == "beta" and rendered[3] == " ",
    "upward display rendering should preserve source order and a trailing empty line"
)

local writesBeforeAmplification = mustacheStreamWrites
AngryAssign_State.directionUp = false
AngryAssign_Pages[2].Contents = string.rep("{{A}}", 4000)
AngryAssign_Pages[2].Vars = "{\"A\":\"" .. string.rep("\\n", 2400) .. "\"}"
AngryEra:UpdateDisplayed()
assert(mustacheStreamingCalls > 0, "display rendering should provide LibMustache's streaming writer")
assert(
    mustacheStreamWrites - writesBeforeAmplification < 10,
    "Mustache amplification should abort at the render budget instead of visiting every template token"
)
assert(#rendered <= visibleLineLimit, "amplified templates should remain bounded to the visible line limit")
assert(
    RenderedBody():find("[AngryEra: display truncated]", 1, true),
    "amplified templates should display a truncation marker"
)
AngryAssign_Pages[2].Contents = originalContents
AngryAssign_Pages[2].Vars = "MT=Zessy\n$MT=Meta"
AngryAssign_State.directionUp = false

local eventsBeforeAncestorRename = noteEventCount
AngryAssign_Categories[3].Name = "Classic Raids"
AngryEra:UpdateDisplayed()
fallbackNote = AngryEra:GetDisplayedNote()
assert(fallbackNote.Ancestors[1].Name == "Classic Raids", "fallback snapshots should refresh renamed ancestors")
assert(
    noteEventCount == eventsBeforeAncestorRename + 1,
    "renaming a fallback ancestor should publish one note update event"
)

-- Chat output intentionally keeps its exact-tuple requirement (no local fallback).
local chatOutput = AngryEra:RenderPageForChatOutput(AngryAssign_Pages[2], true)
assert(chatOutput == "", "active chat output must stay blank without its exact tuple")

-- A remote-owned page without an authoritative context stays blank.
AngryAssign_State.displayed = 9
local originalAuthoritativePageContext = AngryEra.HasAuthoritativePageContext
AngryEra.HasAuthoritativePageContext = function()
    return true
end
AngryEra:UpdateDisplayed()
assert(RenderedBody() == " ", "a remote page without context should not render local guesses")
assert(AngryEra:GetDisplayedNote() == nil, "a blank remote page should not publish receiver-private hierarchy")
AngryEra.HasAuthoritativePageContext = originalAuthoritativePageContext

-- A failing note API must never abort display rendering.
AngryAssign_State.displayed = 2
function AngryEra:NotifyDisplayedNoteChanged()
    error("api boom")
end
AngryEra:UpdateDisplayed()
assert(#rendered > 1, "a failing note API must not blank the display")
assert(RenderedBody():find("Zessy", 1, true), "rendering should complete despite note API errors")

-- Legacy hashed ids above 2^31 must prepare, activate, and render.
AngryEra:ResetActivePageTransientState()
local legacyDisplay, legacyPage = AngryEra:BuildActiveDisplayPayload(3221957842, {
    UpdatedAt = time(),
    UpdatedBy = "Viewer-Realm",
})
assert(legacyDisplay, "hashed local page ids should prepare: " .. tostring(legacyPage))
local legacyActivated, legacyActivationError = AngryEra:ActivatePreparedActiveDisplay(legacyDisplay, legacyPage)
assert(legacyActivated == true, "hashed local page ids should activate: " .. tostring(legacyActivationError))
AngryAssign_State.displayed = 3221957842
AngryEra.NotifyDisplayedNoteChanged = nil
AngryEra:UpdateDisplayed()
assert(RenderedBody():find("Raid: Legacy", 1, true), "hashed ids should render with inherited metadata")

print("Display fallback tests passed.")
