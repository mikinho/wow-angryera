-- -------------------------------------------------------------------------------
-- Angry Era: modules/chat_output.lua
--
-- Chat output rendering + throttled sending to group chat.
-- -------------------------------------------------------------------------------

local _, app = ...
local AngryEra = app.AngryEra
local tags = AngryEra.utils.tags
local colors = AngryEra.utils.colors
local helpers = AngryEra.utils.helpers

local ChatOutputClassMap = tags.ChatOutputClassMap
local UtilityChatData = tags.UtilityChatData
local UtilityChatMap = tags.UtilityChatMap
local ColorTable = colors.ColorTable

local core = AngryEra.core
local isClassic = core.isClassic
local isClassicTBC = core.isClassicTBC
local isClassicWrath = core.isClassicWrath

local RaidTargetChatMap = {
    star = "{rt1}",
    rt1 = "{rt1}",
    circle = "{rt2}",
    rt2 = "{rt2}",
    diamond = "{rt3}",
    rt3 = "{rt3}",
    triangle = "{rt4}",
    rt4 = "{rt4}",
    moon = "{rt5}",
    rt5 = "{rt5}",
    square = "{rt6}",
    rt6 = "{rt6}",
    cross = "{rt7}",
    x = "{rt7}",
    rt7 = "{rt7}",
    skull = "{rt8}",
    rt8 = "{rt8}",
}

function AngryEra_OutputDisplayed()
    return AngryEra:OutputDisplayed()
end

local CHAT_OUTPUT_MODE = "chat"
local EXPORT_OUTPUT_MODE = "export"
local MAX_CHAT_MESSAGE_BYTES = 255
local MAX_CHAT_OUTPUT_MESSAGES = 100
local MAX_CHAT_PREPROCESS_BYTES = 32 * 1024
local MAX_CHAT_RENDERED_LINES = MAX_CHAT_PREPROCESS_BYTES + 1
local DisplayOutputLimits = AngryEra.utils.display and AngryEra.utils.display.Limits or {}
local MAX_OUTPUT_RENDERED_BYTES = DisplayOutputLimits.RenderedBytes or 64 * 1024
local MAX_OUTPUT_RENDERED_LINES = DisplayOutputLimits.RenderedLines or 512
local OUTPUT_TRUNCATION_MARKER = "[AngryEra: output truncated]"

local NamedColorEscapeMaximumBytes = 0
for colorEscape in pairs(ColorTable) do
    NamedColorEscapeMaximumBytes = math.max(NamedColorEscapeMaximumBytes, #colorEscape)
end

local function IsAsciiHexByte(byte)
    return byte ~= nil and (byte >= 48 and byte <= 57 or byte >= 65 and byte <= 70 or byte >= 97 and byte <= 102)
end

local function IsAsciiWordByte(byte)
    return byte ~= nil and (byte >= 48 and byte <= 57 or byte >= 65 and byte <= 90 or byte >= 97 and byte <= 122)
end

local function IsUtf8ContinuationByte(byte)
    return byte ~= nil and byte >= 128 and byte < 192
end

local function Utf8SafePrefix(text, byteLimit)
    local cut = math.min(#text, math.max(0, byteLimit))
    while cut > 0 and IsUtf8ContinuationByte(text:byte(cut + 1)) do
        cut = cut - 1
    end
    return text:sub(1, cut)
end

local function LimitOutputText(text, byteLimit, lineLimit, preserveHyperlinks)
    local allowedLength = math.min(#text, math.max(0, byteLimit))
    local maximumLineBreaks = math.max(0, lineLimit - 1)
    local lineBreakCount = 0
    local searchFrom = 1
    while searchFrom <= allowedLength do
        local newline = text:find("\n", searchFrom, true)
        if not newline or newline > allowedLength then
            break
        end
        if lineBreakCount >= maximumLineBreaks then
            allowedLength = newline - 1
            break
        end
        lineBreakCount = lineBreakCount + 1
        searchFrom = newline + 1
    end
    local prefix = Utf8SafePrefix(text, allowedLength)
    if preserveHyperlinks ~= true or #prefix == #text then
        return prefix
    end

    local cut = #prefix
    local cursor = 1
    while cursor <= cut do
        local first = text:find("|H", cursor, true)
        if not first or first > cut then
            break
        end
        local _, openLast = text:find("|h", first + 2, true)
        local closeFirst
        local last
        if openLast then
            closeFirst, last = text:find("|h", openLast + 1, true)
        end
        if not openLast or not closeFirst or not last then
            break
        end
        if last > cut then
            return text:sub(1, first - 1)
        end
        cursor = last + 1
    end
    return prefix
end

--- Returns the byte length of one valid RFC 3629 UTF-8 sequence.
-- Invalid, truncated, overlong, surrogate, and out-of-range sequences return
-- nil so the chat sanitizer can discard them before reaching Blizzard APIs.
local function ValidUtf8SequenceBytes(text, index)
    local first = text:byte(index)
    if not first then
        return nil
    end
    if first < 128 then
        return 1
    end

    local second = text:byte(index + 1)
    if first >= 194 and first <= 223 and IsUtf8ContinuationByte(second) then
        return 2
    end

    local third = text:byte(index + 2)
    if first == 224 then
        return second and second >= 160 and second <= 191 and IsUtf8ContinuationByte(third) and 3 or nil
    end
    if first >= 225 and first <= 236 or first >= 238 and first <= 239 then
        return IsUtf8ContinuationByte(second) and IsUtf8ContinuationByte(third) and 3 or nil
    end
    if first == 237 then
        return second and second >= 128 and second <= 159 and IsUtf8ContinuationByte(third) and 3 or nil
    end

    local fourth = text:byte(index + 3)
    if first == 240 then
        return second
                and second >= 144
                and second <= 191
                and IsUtf8ContinuationByte(third)
                and IsUtf8ContinuationByte(fourth)
                and 4
            or nil
    end
    if first >= 241 and first <= 243 then
        return IsUtf8ContinuationByte(second) and IsUtf8ContinuationByte(third) and IsUtf8ContinuationByte(fourth) and 4
            or nil
    end
    if first == 244 then
        return second
                and second >= 128
                and second <= 143
                and IsUtf8ContinuationByte(third)
                and IsUtf8ContinuationByte(fourth)
                and 4
            or nil
    end
    return nil
end

local function NamedColorEscapeBytes(text, index)
    local maximumLast = math.min(#text, index + NamedColorEscapeMaximumBytes - 1)
    local candidateLast = index + 1
    while candidateLast < maximumLast and IsAsciiWordByte(text:byte(candidateLast + 1)) do
        candidateLast = candidateLast + 1
    end
    local candidate = text:sub(index, candidateLast):lower()
    for length = #candidate, 3, -1 do
        if ColorTable[candidate:sub(1, length)] then
            return length
        end
    end
    return nil
end

--- Sanitizes untrusted text in one forward pass before chat tag resolution.
-- Complete pasted hyperlinks retain only their visible label; textures and
-- atlases are dropped. CRLF and CR normalize to LF, unsafe controls and invalid
-- UTF-8 are discarded, and every remaining pipe is removed. Plain searches
-- consume complete escape ranges once, so malformed openers cannot cause
-- repeated suffix scans.
local function SanitizeUntrustedChatText(text, preserveHyperlinkLabels)
    if type(text) ~= "string" or text == "" then
        return ""
    end

    local pieces = {}
    local cursor = 1
    local runStart = 1
    local textBytes = #text

    local function FlushRun(last)
        if last >= runStart then
            pieces[#pieces + 1] = text:sub(runStart, last)
        end
    end

    while cursor <= textBytes do
        local byte = text:byte(cursor)
        if byte == 124 then
            FlushRun(cursor - 1)
            local escapeType = text:sub(cursor + 1, cursor + 1)
            if escapeType == "H" and preserveHyperlinkLabels ~= false then
                local openLabel = text:find("|h", cursor + 2, true)
                local closeLabel = openLabel and text:find("|h", openLabel + 2, true) or nil
                if not closeLabel then
                    pieces[#pieces + 1] = SanitizeUntrustedChatText(text:sub(cursor), false)
                    cursor = textBytes + 1
                else
                    local label = text:sub(openLabel + 2, closeLabel - 1)
                    pieces[#pieces + 1] = SanitizeUntrustedChatText(label, false)
                    cursor = closeLabel + 2
                end
            elseif escapeType == "T" or escapeType == "A" then
                local terminator = escapeType == "T" and "|t" or "|a"
                local closeEscape = text:find(terminator, cursor + 2, true)
                cursor = closeEscape and closeEscape + 2 or textBytes + 1
            elseif escapeType == "c" then
                local colorBytes
                local exactHexColor = true
                for offset = 2, 9 do
                    if not IsAsciiHexByte(text:byte(cursor + offset)) then
                        exactHexColor = false
                        break
                    end
                end
                if exactHexColor then
                    colorBytes = 10
                else
                    colorBytes = NamedColorEscapeBytes(text, cursor)
                end
                cursor = cursor + (colorBytes or 1)
            elseif escapeType == "r" then
                cursor = cursor + 2
            else
                cursor = cursor + 1
            end
            runStart = cursor
        elseif byte == 13 then
            FlushRun(cursor - 1)
            if text:byte(cursor + 1) == 10 then
                cursor = cursor + 1
            end
            pieces[#pieces + 1] = "\n"
            cursor = cursor + 1
            runStart = cursor
        elseif byte < 32 and byte ~= 10 or byte == 127 then
            FlushRun(cursor - 1)
            cursor = cursor + 1
            runStart = cursor
        elseif byte >= 128 then
            local sequenceBytes = ValidUtf8SequenceBytes(text, cursor)
            if sequenceBytes then
                cursor = cursor + sequenceBytes
            else
                FlushRun(cursor - 1)
                cursor = cursor + 1
                runStart = cursor
            end
        else
            cursor = cursor + 1
        end
    end
    FlushRun(textBytes)
    return table.concat(pieces)
end

local function ResolveChatOutputTag(self, page, tagContent, outputMode)
    local normalizedTag = tagContent:lower()
    local raidTargetTag = RaidTargetChatMap[normalizedTag]
    if raidTargetTag then
        if outputMode == EXPORT_OUTPUT_MODE then
            return "{" .. tagContent .. "}"
        end
        return raidTargetTag
    end

    if normalizedTag == "page" then
        if outputMode == CHAT_OUTPUT_MODE then
            return SanitizeUntrustedChatText(page.Name or "")
        end
        return page.Name or ""
    end

    local lowerTag = "{" .. normalizedTag .. "}"

    if ChatOutputClassMap[lowerTag] then
        return ChatOutputClassMap[lowerTag]
    end

    if UtilityChatData and UtilityChatData[lowerTag] then
        local data = UtilityChatData[lowerTag]
        if self:GetConfig("chatoutput") == "Acronym" and data.key then
            return data.key
        end
        return data.name or data.key or UtilityChatMap[lowerTag]
    end

    if UtilityChatMap[lowerTag] then
        return UtilityChatMap[lowerTag]
    end

    local tagType, tagId = tagContent:match("^(%a+)%s+(%d+)$")
    if tagType then
        local numericId = tonumber(tagId)
        tagType = tagType:lower()
        if tagType == "spell" then
            return helpers.GetSpellLink(numericId)
        end
        if tagType == "boss" and not isClassicTBC and not isClassicWrath and EJ_GetEncounterInfo then
            return select(5, EJ_GetEncounterInfo(numericId))
        end
        if
            tagType == "journal"
            and not isClassicTBC
            and not isClassicWrath
            and C_EncounterJournal
            and C_EncounterJournal.GetSectionInfo
        then
            local section = C_EncounterJournal.GetSectionInfo(numericId)
            return section and section.link
        end
    end

    if tagContent:lower():match("^icon%s+") then
        return ""
    end

    return "{" .. tagContent .. "}"
end

local function StripChatOutputColors(text)
    return (
        text:gsub("(|c%w+)", function(c)
            local lowerC = c:lower()
            if ColorTable[lowerC] then
                return ""
            end
            for i = #c - 1, 3, -1 do
                local sub = lowerC:sub(1, i)
                if ColorTable[sub] then
                    return c:sub(i + 1)
                end
            end
            if lowerC:match("^|c%x%x%x%x%x%x%x%x") then
                return c:sub(11)
            end
            if lowerC:match("^|c%x+$") then
                return ""
            end
            return c
        end):gsub("|r", "")
    )
end

local function RenderPageOutput(self, page, options)
    if not page then
        return "", false
    end

    local ctx = self:GetTemplateContext()
    local outputMode = options.Mode
    local renderedText, _, renderError, renderedPage, _, _, renderTruncated = self:RenderPageContent(page, ctx, {
        UseActiveDisplayContext = options.UseActiveDisplayContext == true,
        MaximumRenderedBytes = outputMode == CHAT_OUTPUT_MODE and MAX_CHAT_PREPROCESS_BYTES or nil,
        MaximumRenderedLines = outputMode == CHAT_OUTPUT_MODE and MAX_CHAT_RENDERED_LINES or MAX_OUTPUT_RENDERED_LINES,
    })
    local preprocessingTruncated = renderTruncated == true or renderError == "rendered-output-too-large"
    local output
    if preprocessingTruncated then
        output = type(renderedText) == "string" and renderedText or ""
    else
        output = renderedText or page.Contents or ""
    end
    renderedPage = renderedPage or page

    if outputMode == CHAT_OUTPUT_MODE then
        if #output > MAX_CHAT_PREPROCESS_BYTES then
            output = output:sub(1, MAX_CHAT_PREPROCESS_BYTES)
            preprocessingTruncated = true
        end
        output = SanitizeUntrustedChatText(output)
    end

    local pieces = {}
    local outputBytes = 0
    local outputLineBreaks = 0
    local outputByteLimit = outputMode == CHAT_OUTPUT_MODE and MAX_CHAT_PREPROCESS_BYTES or MAX_OUTPUT_RENDERED_BYTES
    local outputLineLimit = outputMode == CHAT_OUTPUT_MODE and MAX_CHAT_RENDERED_LINES or MAX_OUTPUT_RENDERED_LINES
    local maximumOutputLineBreaks = outputLineLimit - 1
    local cursor = 1
    local function AppendPiece(piece, atomic)
        piece = StripChatOutputColors(tostring(piece))
        if piece == "" then
            return true
        end

        local remainingBytes = outputByteLimit - outputBytes
        local allowedLength = math.min(#piece, math.max(0, remainingBytes))
        local overflow = allowedLength < #piece
        local addedLineBreaks = 0
        local searchFrom = 1
        while searchFrom <= allowedLength do
            local newline = piece:find("\n", searchFrom, true)
            if not newline or newline > allowedLength then
                break
            end
            if outputLineBreaks + addedLineBreaks >= maximumOutputLineBreaks then
                allowedLength = newline - 1
                overflow = true
                break
            end
            addedLineBreaks = addedLineBreaks + 1
            searchFrom = newline + 1
        end

        if not overflow then
            pieces[#pieces + 1] = piece
            outputBytes = outputBytes + #piece
            outputLineBreaks = outputLineBreaks + addedLineBreaks
            return true
        end

        if not atomic and allowedLength > 0 then
            local prefix = Utf8SafePrefix(piece, allowedLength)
            if prefix ~= "" then
                pieces[#pieces + 1] = prefix
                outputBytes = outputBytes + #prefix
                outputLineBreaks = outputLineBreaks + addedLineBreaks
            end
        end
        preprocessingTruncated = true
        return false
    end

    while cursor <= #output do
        local tagFirst = output:find("{", cursor, true)
        if not tagFirst then
            AppendPiece(output:sub(cursor), false)
            break
        end
        local tagLast = output:find("}", tagFirst + 1, true)
        if not tagLast then
            AppendPiece(output:sub(cursor), false)
            break
        end
        if not AppendPiece(output:sub(cursor, tagFirst - 1), false) then
            break
        end
        local originalTag = output:sub(tagFirst, tagLast)
        local replacement = ResolveChatOutputTag(self, renderedPage, output:sub(tagFirst + 1, tagLast - 1), outputMode)
        if replacement == nil or replacement == false then
            if not AppendPiece(originalTag, false) then
                break
            end
        else
            if not AppendPiece(replacement, true) then
                break
            end
        end
        cursor = tagLast + 1
    end

    local result = StripChatOutputColors(table.concat(pieces))
    if outputMode == EXPORT_OUTPUT_MODE and preprocessingTruncated then
        result = result:gsub("\n+$", "")
        local separatorBytes = result ~= "" and 1 or 0
        result = LimitOutputText(
            result,
            MAX_OUTPUT_RENDERED_BYTES - #OUTPUT_TRUNCATION_MARKER - separatorBytes,
            MAX_OUTPUT_RENDERED_LINES - 1,
            true
        ):gsub("\n+$", "")
        result = result .. (result ~= "" and "\n" or "") .. OUTPUT_TRUNCATION_MARKER
    end
    return result, preprocessingTruncated
end

--- Renders a page into chat-ready plain output.
-- Applies variable rendering, tag substitution, and custom color stripping.
-- Page-authored UI escape sequences are removed before tag resolution, so
-- links produced by tags such as `{spell}` remain intact while remote-authored
-- escapes can never reach `SendChatMessage`. Named raid targets become
-- Blizzard's native `{rt1}` through `{rt8}` chat tokens so the game renders
-- their icons.
-- @tparam[opt] table page Page object.
-- @tparam[opt=false] boolean useActiveDisplayContext Render the exact active v3 snapshot.
-- @treturn string output Chat-ready text.
-- @treturn boolean truncated Whether rendered preprocessing exceeded its safety budget.
function AngryEra:RenderPageForChatOutput(page, useActiveDisplayContext)
    return RenderPageOutput(self, page, {
        Mode = CHAT_OUTPUT_MODE,
        UseActiveDisplayContext = useActiveDisplayContext,
    })
end

local function FindChatHyperlinks(text)
    local links = {}
    local cursor = 1
    while cursor <= #text do
        local first = text:find("|H", cursor, true)
        if not first then
            break
        end
        local _, openLast = text:find("|h", first + 2, true)
        local closeFirst
        local last
        if openLast then
            closeFirst, last = text:find("|h", openLast + 1, true)
        end
        if openLast and closeFirst and last then
            table.insert(links, {
                First = first,
                Last = last,
                Label = text:sub(openLast + 1, closeFirst - 1),
            })
            cursor = last + 1
        else
            break
        end
    end
    return links
end

local function FlattenOversizedChatHyperlinks(line)
    local links = FindChatHyperlinks(line)
    local pieces
    local cursor = 1
    for _, link in ipairs(links) do
        if link.Last - link.First + 1 > MAX_CHAT_MESSAGE_BYTES then
            pieces = pieces or {}
            table.insert(pieces, line:sub(cursor, link.First - 1))
            table.insert(pieces, SanitizeUntrustedChatText(link.Label))
            cursor = link.Last + 1
        end
    end
    if not pieces then
        return line
    end
    table.insert(pieces, line:sub(cursor))
    return table.concat(pieces)
end

local function FindLastSafeChatSpace(line, links)
    local lastSpace
    local linkIndex = 1
    local link = links[linkIndex]
    local limit = math.min(#line, MAX_CHAT_MESSAGE_BYTES + 1)
    for position = 1, limit do
        while link and position > link.Last do
            linkIndex = linkIndex + 1
            link = links[linkIndex]
        end
        local insideLink = link and position >= link.First
        if not insideLink and line:byte(position) == 32 then
            lastSpace = position
        end
    end
    return lastSpace
end

local function FindChatHyperlinkCrossing(links, cut)
    for _, link in ipairs(links) do
        if cut >= link.First and cut < link.Last then
            return link
        end
        if link.First > cut then
            return nil
        end
    end
end

local function QueueChatOutputMessage(queue, message)
    if #queue >= MAX_CHAT_OUTPUT_MESSAGES then
        return false
    end
    table.insert(queue, message)
    return true
end

local function ResolveChatOutputChannel()
    if not isClassic and (IsInGroup(LE_PARTY_CATEGORY_INSTANCE) or IsInRaid(LE_PARTY_CATEGORY_INSTANCE)) then
        return "INSTANCE_CHAT"
    end
    if IsInRaid() then
        return "RAID"
    end
    if IsInGroup() then
        return "PARTY"
    end
end

--- Cancels and invalidates the current paced chat-output generation.
-- Generation invalidation makes a callback already dispatched by AceTimer
-- inert, while capturing the timer token prevents stale work from canceling a
-- replacement output operation.
-- @treturn boolean canceled Whether a timer was pending.
function AngryEra:CancelChatOutput()
    self._chatOutputGeneration = (self._chatOutputGeneration or 0) + 1
    local timer = self.outputTimer
    self.outputTimer = nil
    if timer and type(self.CancelTimer) == "function" then
        pcall(self.CancelTimer, self, timer)
    end
    return timer ~= nil
end

--- Appends one rendered line to the send queue in chat-sized chunks.
-- `SendChatMessage` cannot deliver more than 255 bytes, so longer lines wrap
-- at the last space outside a generated hyperlink. Hyperlinks are kept atomic;
-- an individually oversized link falls back to its visible label. Plain text
-- uses a hard split that never lands inside a UTF-8 sequence.
-- @treturn boolean complete Whether the entire line fit in the bounded queue.
local function AppendWrappedChatOutputLines(queue, line)
    line = FlattenOversizedChatHyperlinks(line)
    while #line > MAX_CHAT_MESSAGE_BYTES do
        local links = FindChatHyperlinks(line)
        local space = FindLastSafeChatSpace(line, links)
        if space and space > 1 then
            if not QueueChatOutputMessage(queue, line:sub(1, space - 1)) then
                return false
            end
            line = line:sub(space + 1)
        else
            local cut = MAX_CHAT_MESSAGE_BYTES
            local crossingLink = FindChatHyperlinkCrossing(links, cut)
            if crossingLink and crossingLink.First > 1 then
                local prefixLast = crossingLink.First - 1
                while prefixLast > 0 and line:byte(prefixLast) == 32 do
                    prefixLast = prefixLast - 1
                end
                if prefixLast > 0 and not QueueChatOutputMessage(queue, line:sub(1, prefixLast)) then
                    return false
                end
                line = line:sub(crossingLink.First)
            else
                while cut > 1 and IsUtf8ContinuationByte(line:byte(cut + 1)) do
                    cut = cut - 1
                end
                if not QueueChatOutputMessage(queue, line:sub(1, cut)) then
                    return false
                end
                line = line:sub(cut + 1)
            end
        end
    end
    if line ~= "" and not QueueChatOutputMessage(queue, line) then
        return false
    end
    return true
end

--- Outputs rendered page content to current group chat channel.
-- Lines longer than the chat limit wrap at safe word or UTF-8 boundaries.
-- Output retains at most 100 messages and reports either queue or preprocessing
-- truncation locally. Starting another output or crossing a group lifecycle
-- boundary invalidates the current paced generation.
-- @tparam[opt] number id Page id, defaults to currently displayed id.
function AngryEra:OutputDisplayed(id)
    self:CancelChatOutput()

    if type(self.CanLocalPlayerOutput) ~= "function" or not self:CanLocalPlayerOutput() then
        self:Print(RED_FONT_COLOR_CODE .. "You don't have permission to output a page.|r")
        return
    end

    local useActiveDisplayContext = id == nil
    if useActiveDisplayContext then
        id = AngryAssign_State.displayed
    end
    local page = AngryAssign_Pages[id]

    local channel = ResolveChatOutputChannel()

    if channel and page then
        local output, preprocessingTruncated = self:RenderPageForChatOutput(page, useActiveDisplayContext)

        local queue = {}
        local queueTruncated = false
        for line in (output .. "\n"):gmatch("([^\n]*)\n") do
            if line ~= "" and not AppendWrappedChatOutputLines(queue, line) then
                queueTruncated = true
                break
            end
        end
        if queueTruncated then
            self:Print(
                RED_FONT_COLOR_CODE
                    .. "Chat output stopped after "
                    .. MAX_CHAT_OUTPUT_MESSAGES
                    .. " messages; shorten the page before trying again.|r"
            )
        elseif preprocessingTruncated then
            self:Print(
                RED_FONT_COLOR_CODE
                    .. "Chat output stopped after processing "
                    .. MAX_CHAT_PREPROCESS_BYTES
                    .. " rendered bytes; shorten the page before trying again.|r"
            )
        end

        if #queue > 0 then
            local idx = 1
            local generation = self._chatOutputGeneration
            -- Send the very first line instantly
            SendChatMessage(queue[idx], channel)
            idx = idx + 1

            -- If there are more lines, schedule them at a 0.2s interval
            if idx <= #queue and self._chatOutputGeneration == generation then
                local timer
                timer = self:ScheduleRepeatingTimer(function()
                    if self._chatOutputGeneration ~= generation or self.outputTimer ~= timer then
                        return
                    end
                    if
                        type(self.CanLocalPlayerOutput) ~= "function"
                        or not self:CanLocalPlayerOutput()
                        or ResolveChatOutputChannel() ~= channel
                    then
                        self:CancelChatOutput()
                        return
                    end
                    SendChatMessage(queue[idx], channel)
                    idx = idx + 1
                    if self._chatOutputGeneration ~= generation or self.outputTimer ~= timer then
                        return
                    end
                    if idx > #queue then
                        self.outputTimer = nil
                        self._chatOutputGeneration = generation + 1
                        self:CancelTimer(timer)
                    end
                end, 0.2)
                if self._chatOutputGeneration == generation then
                    self.outputTimer = timer
                elseif timer then
                    pcall(self.CancelTimer, self, timer)
                end
            end
        end
    end
end

--- Renders a page for export format `"Output"`.
-- Raid-target tokens retain their descriptive source spelling for pasting into
-- Discord or documents; every other template/tag transformation matches chat.
-- @tparam[opt] table page Page object.
-- @treturn string output Posting-ready text.
function AngryEra:ProcessPageForOutput(page)
    local output = RenderPageOutput(self, page, {
        Mode = EXPORT_OUTPUT_MODE,
    })
    return output
end
