local AngryEra = {
    core = {
        isClassic = true,
        isClassicTBC = false,
        isClassicWrath = false,
    },
    utils = {
        helpers = {},
        tags = {
            ChatOutputClassMap = {},
            UtilityChatData = {},
            UtilityChatMap = {},
        },
    },
}

function AngryEra:GetConfig(key)
    assert(key == "chatoutput")
    return "Acronym"
end

function AngryEra:GetTemplateContext()
    return {}
end

local activeRenderFailure = false
local lastRenderOptions
function AngryEra:RenderPageContent(page, _, options)
    lastRenderOptions = options
    if activeRenderFailure and options and options.UseActiveDisplayContext then
        return "", {}, "missing-active-display-context", page
    end
    local renderedPage = options and options.UseActiveDisplayContext and page.ActiveSnapshot or page
    local contents = renderedPage.Contents
    if options and options.MaximumRenderedBytes and #contents > options.MaximumRenderedBytes then
        return contents:sub(1, options.MaximumRenderedBytes),
            {},
            "rendered-output-too-large",
            renderedPage,
            nil,
            nil,
            true
    end
    return contents, {}, nil, renderedPage
end

local app = { AngryEra = AngryEra }
assert(loadfile("modules/utils/colors.lua"))("AngryEra", app)
assert(loadfile("modules/chat_output.lua"))("AngryEra", app)

local markerSource = "{STAR} {rt1} {Circle} {DIAMOND} {Triangle} {MOON} {Square} {X} {cross} {SKULL}"
local output = AngryEra:RenderPageForChatOutput({
    Name = "Target Page",
    Contents = markerSource,
})

assert(
    output == "{rt1} {rt1} {rt2} {rt3} {rt4} {rt5} {rt6} {rt7} {rt7} {rt8}",
    "chat output should continue normalizing named and explicit raid-target tokens"
)

local exportedOutput = AngryEra:ProcessPageForOutput({
    Name = "Discord Page",
    Contents = markerSource .. " {PAGE}",
})
assert(
    exportedOutput == markerSource .. " Discord Page",
    "Export -> Output should preserve every raid-target token's exact source spelling while resolving other tags"
)

AngryAssign_State = { displayed = 1 }
AngryAssign_Pages = {
    [1] = { Name = "Displayed Page" },
}

local pageOutput = AngryEra:RenderPageForChatOutput({
    Name = "Rendered Page",
    Contents = "{PAGE}",
})
assert(pageOutput == "Rendered Page", "{page} should use the page passed to the renderer")
assert(
    lastRenderOptions.MaximumRenderedBytes == 32 * 1024,
    "chat rendering should pass the bounded preprocessing budget to RenderPageContent"
)

local activeOutput = AngryEra:RenderPageForChatOutput({
    Name = "Stored Page",
    Contents = "{PAGE}",
    ActiveSnapshot = {
        Name = "Exact Active Page",
        Contents = "{PAGE}",
    },
}, true)
assert(activeOutput == "Exact Active Page", "Active chat output should use the exact display snapshot")

activeRenderFailure = true
activeOutput = AngryEra:RenderPageForChatOutput({
    Name = "Unsafe Local Fallback",
    Contents = "must not be sent",
}, true)
activeRenderFailure = false
assert(activeOutput == "", "Active chat output must remain blank when its exact tuple is unavailable")

AngryEra.utils.helpers.GetSpellLink = function(id)
    return "|cff71d5ff|Hspell:" .. id .. "|h[Frostbolt]|h|r"
end

local strippedOutput = AngryEra:RenderPageForChatOutput({
    Name = "Colored Page",
    Contents = "|cffff0000Tanks|r and |cFF00FF00Heals|r",
})
assert(strippedOutput == "Tanks and Heals", "glued hex color codes must strip cleanly from chat output")

local sanitizedOutput = AngryEra:RenderPageForChatOutput({
    Name = "Hostile Page",
    Contents = "|Hitem:123|h[Epic Cloak]|h pull |T133784:16|t now ||grouped",
})
assert(
    sanitizedOutput == "[Epic Cloak] pull  now grouped",
    "chat output must keep pasted link names while dropping every other escape and leftover pipe"
)

local sanitizedPageNameOutput = AngryEra:RenderPageForChatOutput({
    Name = "|Hitem:123|h[Injected Link]|h |T133784:16|t ||tail",
    Contents = "{page}",
})
assert(
    sanitizedPageNameOutput == "[Injected Link]  tail",
    "the page tag must not reintroduce UI escapes after content sanitization"
)

local sanitizedActivePageNameOutput = AngryEra:RenderPageForChatOutput({
    Name = "Stored Page",
    Contents = "{page}",
    ActiveSnapshot = {
        Name = "|Aatlas:16:16|a Active ||Page",
        Contents = "{page}",
    },
}, true)
assert(sanitizedActivePageNameOutput == " Active Page", "the page tag must sanitize the exact active snapshot name")

local spellOutput = AngryEra:RenderPageForChatOutput({
    Name = "Spell Page",
    Contents = "{spell 116} |Tbad|t",
})
assert(spellOutput == "|Hspell:116|h[Frostbolt]|h ", "links produced by tag resolution must survive chat sanitization")

local exportOutput = AngryEra:ProcessPageForOutput({
    Name = "Export Page",
    Contents = "A||B |cffff0000Rend|r",
})
assert(exportOutput == "A||B Rend", "export output should strip colors while preserving literal pipes")
assert(lastRenderOptions.MaximumRenderedBytes == nil, "export rendering must not inherit the chat preprocessing budget")

local exportPageNameOutput = AngryEra:ProcessPageForOutput({
    Name = "Boss | Phase",
    Contents = "{page}",
})
assert(exportPageNameOutput == "Boss | Phase", "Output export must preserve literal pipes in the page tag")
assert(
    AngryEra:RenderPageForChatOutput({ Name = "Boss | Phase", Contents = "{page}" }) == "Boss  Phase",
    "chat output must continue removing page-name pipes at the SendChatMessage boundary"
)

local malformedEscapeOutput = AngryEra:RenderPageForChatOutput({
    Name = "Malformed Page",
    Contents = "before |H" .. string.rep("|H", 10000),
})
assert(
    malformedEscapeOutput == "before " .. string.rep("H", 10001),
    "a malformed hyperlink opener must lose its pipes while preserving safe plain text in one bounded pass"
)

local byteSanitizedOutput = AngryEra:RenderPageForChatOutput({
    Name = "Byte Page",
    Contents = "one\r\ntwo\rthree\0" .. string.char(128) .. "ok\t!",
})
assert(
    byteSanitizedOutput == "one\ntwo\nthreeok!",
    "chat sanitation must normalize line endings and drop invalid UTF-8 and unsafe controls"
)

local budgetedOutput, budgetTruncated = AngryEra:RenderPageForChatOutput({
    Name = "Expanded Page",
    Contents = string.rep("x", 40 * 1024),
})
assert(
    #budgetedOutput == 32 * 1024 and budgetTruncated == true,
    "chat preprocessing must stop at the rendered byte budget"
)

local expandedTagsOutput, expandedTagsTruncated = AngryEra:RenderPageForChatOutput({
    Name = "Expanded Tags Page",
    Contents = string.rep("{spell 116}", 2000),
})
local expandedTagsRemainder = expandedTagsOutput:gsub("|H.-|h.-|h", "")
assert(
    expandedTagsTruncated == true
        and #expandedTagsOutput <= 32 * 1024
        and not expandedTagsRemainder:find("|H", 1, true)
        and not expandedTagsRemainder:find("|h", 1, true),
    "post-sanitization tag expansion must stop before an atomic hyperlink crosses the work budget"
)

local ordinarySpellLink = AngryEra.utils.helpers.GetSpellLink
AngryEra.utils.helpers.GetSpellLink = function(id)
    return "|Hspell:" .. id .. "|h[" .. string.rep("x", 25) .. "]|h"
end
local amplifiedExportOutput = AngryEra:ProcessPageForOutput({
    Name = "Amplified Export Page",
    Contents = string.rep("{spell 116}", 1600),
})
local _, amplifiedExportOpenLinks = amplifiedExportOutput:gsub("|H", "")
local _, amplifiedExportLinkDelimiters = amplifiedExportOutput:gsub("|h", "")
assert(
    #amplifiedExportOutput <= 64 * 1024
        and amplifiedExportOutput:sub(-#"[AngryEra: output truncated]") == "[AngryEra: output truncated]",
    "posting-ready tag expansion must stay inside the shared render budget and surface truncation"
)
assert(
    amplifiedExportLinkDelimiters == amplifiedExportOpenLinks * 2,
    "making room for the export truncation marker must drop a whole generated hyperlink"
)

local malformedBoundaryExport = AngryEra:ProcessPageForOutput({
    Name = "Malformed Boundary Export Page",
    Contents = string.rep("{spell 116}", 1559) .. "|Hbad|h" .. string.rep("{spell 116}", 2),
})
local _, malformedBoundaryOpenLinks = malformedBoundaryExport:gsub("|Hspell:116|h%[", "")
local _, malformedBoundaryClosedLinks = malformedBoundaryExport:gsub("%]|h", "")
assert(
    malformedBoundaryExport:sub(-#"[AngryEra: output truncated]") == "[AngryEra: output truncated]"
        and malformedBoundaryOpenLinks == malformedBoundaryClosedLinks,
    "malformed authored escapes must not influence generated hyperlink truncation boundaries"
)
AngryEra.utils.helpers.GetSpellLink = ordinarySpellLink

local lineBoundExportOutput = AngryEra:ProcessPageForOutput({
    Name = "Line-bound Export Page",
    Contents = string.rep("line\n", 600),
})
local _, lineBoundExportBreaks = lineBoundExportOutput:gsub("\n", "")
assert(
    lineBoundExportBreaks <= 511
        and lineBoundExportOutput:sub(-#"[AngryEra: output truncated]") == "[AngryEra: output truncated]",
    "posting-ready output must include its marker inside the shared line budget"
)

local outputPermissionChecks = 0
local deniedOutputMessage
function AngryEra:CanLocalPlayerOutput()
    outputPermissionChecks = outputPermissionChecks + 1
    return false
end
function AngryEra:Print(message)
    deniedOutputMessage = message
end
_G.RED_FONT_COLOR_CODE = "<red>"
AngryEra:OutputDisplayed(1)
assert(outputPermissionChecks == 1, "chat output should use its independent local authority check")
assert(
    deniedOutputMessage and deniedOutputMessage:find("permission to output", 1, true),
    "denied chat output should explain the permission failure"
)

local outputAllowed = true
function AngryEra:CanLocalPlayerOutput()
    return outputAllowed
end
local sentMessages = {}
_G.SendChatMessage = function(message, channel)
    table.insert(sentMessages, { Message = message, Channel = channel })
end
local inRaid = true
local inGroup = true
_G.IsInRaid = function()
    return inRaid
end
_G.IsInGroup = function()
    return inGroup
end
local repeatingCallback
local repeatingToken
local nextTimerToken = 0
local timerCallbacks = {}
local canceledTimers = {}
function AngryEra:ScheduleRepeatingTimer(callback)
    nextTimerToken = nextTimerToken + 1
    local token = "chat-output-timer-" .. nextTimerToken
    timerCallbacks[token] = callback
    repeatingCallback = callback
    repeatingToken = token
    return token
end
function AngryEra:CancelTimer(token)
    assert(type(token) == "string" and timerCallbacks[token], "chat output should cancel a timer it owns")
    canceledTimers[token] = true
    if repeatingToken == token then
        repeatingCallback = nil
        repeatingToken = nil
    end
    return true
end

local function DrainChatOutput()
    while repeatingCallback do
        local callback = repeatingCallback
        callback()
    end
end

local function SentText(index)
    return sentMessages[index] and sentMessages[index].Message
end

local longWords = {}
for i = 1, 60 do
    table.insert(longWords, "word" .. i)
end
local wordsLine = table.concat(longWords, " ")
AngryAssign_Pages[2] = {
    Name = "Long Page",
    Contents = "short\n" .. wordsLine .. "\n" .. string.rep("x", 600),
}
AngryEra:OutputDisplayed(2)
DrainChatOutput()
assert(#sentMessages > 3, "long content should queue multiple wrapped chat lines")
for _, sent in ipairs(sentMessages) do
    local message = sent.Message
    assert(#message > 0 and #message <= 255, "every queued chat line must fit the send limit")
    assert(not message:find("\n", 1, true), "queued chat lines must never contain newlines")
    assert(sent.Channel == "RAID", "raid output should retain its validated channel")
end
assert(SentText(1) == "short", "the first rendered line should send immediately and unchanged")
local expectedStream = (wordsLine .. string.rep("x", 600)):gsub(" ", "")
local sentText = {}
for index = 2, #sentMessages do
    sentText[#sentText + 1] = SentText(index)
end
local actualStream = table.concat(sentText):gsub(" ", "")
assert(actualStream == expectedStream, "wrapping must preserve every non-space character in order")

sentMessages = {}
AngryEra.utils.helpers.GetSpellLink = function(id)
    return "|cff71d5ff|Hspell:" .. id .. "|h[Power Word: Fortitude]|h|r"
end
AngryAssign_Pages[3] = {
    Name = "Linked Page",
    Contents = string.rep("x", 230) .. "{spell 116}",
}
AngryEra:OutputDisplayed(3)
DrainChatOutput()
assert(
    #sentMessages == 2
        and SentText(1) == string.rep("x", 230)
        and SentText(2) == "|Hspell:116|h[Power Word: Fortitude]|h",
    "wrapping must move a boundary-crossing hyperlink intact to the next message"
)

sentMessages = {}
local oversizedLinkLabel = "[" .. string.rep("z", 260) .. "]"
AngryEra.utils.helpers.GetSpellLink = function(id)
    return "|Hspell:" .. id .. "|h" .. oversizedLinkLabel .. "|h"
end
AngryAssign_Pages[4] = {
    Name = "Oversized Link Page",
    Contents = "{spell 116}",
}
AngryEra:OutputDisplayed(4)
DrainChatOutput()
assert(#sentMessages == 2, "an oversized hyperlink label should wrap as plain text")
local oversizedLinkMessages = SentText(1) .. SentText(2)
assert(
    oversizedLinkMessages == oversizedLinkLabel
        and not oversizedLinkMessages:find("|H", 1, true)
        and not oversizedLinkMessages:find("|h", 1, true),
    "an individually oversized hyperlink must fall back to its visible label"
)

sentMessages = {}
AngryAssign_Pages[7] = {
    Name = "Exact Boundary Page",
    Contents = string.rep("a", 255),
}
AngryEra:OutputDisplayed(7)
assert(#sentMessages == 1 and #SentText(1) == 255, "an exact 255-byte line must remain one message")

sentMessages = {}
local eAcute = string.char(195, 169)
AngryAssign_Pages[8] = {
    Name = "UTF-8 Boundary Page",
    Contents = string.rep("a", 254) .. eAcute,
}
AngryEra:OutputDisplayed(8)
DrainChatOutput()
assert(
    #sentMessages == 2 and #SentText(1) == 254 and SentText(2) == eAcute,
    "a UTF-8 sequence crossing byte 255 must move intact to the next message"
)

sentMessages = {}
AngryAssign_Pages[9] = {
    Name = "Hard Boundary Page",
    Contents = string.rep("b", 256),
}
AngryEra:OutputDisplayed(9)
DrainChatOutput()
assert(
    #sentMessages == 2 and #SentText(1) == 255 and SentText(2) == "b",
    "a 256-byte ASCII line must split exactly at the chat boundary"
)

sentMessages = {}
AngryAssign_Pages[10] = {
    Name = "Permission Page",
    Contents = "allowed-first\nmust-not-send",
}
AngryEra:OutputDisplayed(10)
local permissionTimer = repeatingToken
local permissionCallback = repeatingCallback
outputAllowed = false
permissionCallback()
assert(
    #sentMessages == 1 and SentText(1) == "allowed-first" and canceledTimers[permissionTimer],
    "paced output must stop before sending after local output permission is lost"
)
outputAllowed = true

sentMessages = {}
AngryAssign_Pages[11] = {
    Name = "Channel Page",
    Contents = "raid-first\nwrong-group",
}
AngryEra:OutputDisplayed(11)
local channelTimer = repeatingToken
local channelCallback = repeatingCallback
inRaid = false
channelCallback()
assert(
    #sentMessages == 1 and SentText(1) == "raid-first" and canceledTimers[channelTimer],
    "paced output must stop when the current group channel changes"
)
inRaid = true

sentMessages = {}
AngryAssign_Pages[12] = {
    Name = "Old Queue",
    Contents = "old-first\nold-stale",
}
AngryAssign_Pages[13] = {
    Name = "New Queue",
    Contents = "new-first\nnew-second\nnew-third",
}
AngryEra:OutputDisplayed(12)
local staleTimer = repeatingToken
local staleCallback = repeatingCallback
AngryEra:OutputDisplayed(13)
local replacementTimer = repeatingToken
staleCallback()
assert(
    canceledTimers[staleTimer]
        and not canceledTimers[replacementTimer]
        and AngryEra.outputTimer == replacementTimer
        and #sentMessages == 2,
    "an already-dispatched stale callback must not send or cancel its replacement"
)
DrainChatOutput()
assert(
    #sentMessages == 4
        and SentText(1) == "old-first"
        and SentText(2) == "new-first"
        and SentText(3) == "new-second"
        and SentText(4) == "new-third",
    "the replacement output generation must finish after stale work becomes inert"
)

sentMessages = {}
AngryAssign_Pages[5] = {
    Name = "Newline Page",
    Contents = string.rep("\n", 9000) .. "x",
}
AngryEra:OutputDisplayed(5)
assert(
    #sentMessages == 1 and SentText(1) == "x",
    "newline-heavy pages must send only their real content without exploding the line splitter"
)

sentMessages = {}
deniedOutputMessage = nil
local tinyLines = {}
for i = 1, 150 do
    table.insert(tinyLines, "line" .. i)
end
AngryAssign_Pages[6] = {
    Name = "Bounded Output Page",
    Contents = table.concat(tinyLines, "\n"),
}
AngryEra:OutputDisplayed(6)
DrainChatOutput()
assert(
    #sentMessages == 100 and SentText(1) == "line1" and SentText(100) == "line100",
    "chat output must stop at the bounded message count without reordering the retained prefix"
)
assert(
    deniedOutputMessage and deniedOutputMessage:find("stopped after 100 messages", 1, true),
    "truncated chat output must explain the local safety limit"
)

local outputId = false
function AngryEra:OutputDisplayed(id)
    outputId = id
end

AngryEra_OutputDisplayed()
assert(outputId == nil, "The output keybinding should defer to the actively displayed page")

print("Chat output tests passed.")
