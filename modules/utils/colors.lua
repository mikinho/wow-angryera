-- -------------------------------------------------------------------------------
-- Angry Era: modules/utils/colors.lua
--
-- Color constants and conversion helpers.
-- -------------------------------------------------------------------------------

--- Shared color handling for display, chat and export.
-- @module modules.utils.colors

local _, app = ...
local AngryEra = app.AngryEra

AngryEra.utils = AngryEra.utils or {}
AngryEra.utils.colors = {}
local colors = AngryEra.utils.colors

local function ClampColorChannel(value, default)
    value = tonumber(value)
    if not value or value ~= value or value == math.huge or value == -math.huge then
        return default
    end
    return math.max(0, math.min(value, 1))
end

colors.ColorTable = {
    ["|cblue"] = "|cff00cbf4",
    ["|cdeathknight"] = "|cffc41f3b",
    ["|cdemonhunter"] = "|cffa330c9",
    ["|cdh"] = "|cffa330c9",
    ["|cdk"] = "|cffc41f3b",
    ["|cdruid"] = "|cffff7d0a",
    ["|cevoker"] = "|cff33937f",
    ["|cgreen"] = "|cff0adc00",
    ["|chunter"] = "|cffabd473",
    ["|cmage"] = "|cff40C7eb",
    ["|cmonk"] = "|cff00ff96",
    ["|corange"] = "|cffff9d00",
    ["|cpaladin"] = "|cfff58cba",
    ["|cpink"] = "|cfff64c97",
    ["|cpriest"] = "|cffffffff",
    ["|cpurple"] = "|cffdc44eb",
    ["|cred"] = "|cffeb310c",
    ["|crogue"] = "|cfffff569",
    ["|cshaman"] = "|cff0070de",
    ["|cwarlock"] = "|cff8787ed",
    ["|cwarrior"] = "|cffc79c6e",
    ["|cyellow"] = "|cfffaf318",
}

local maximumEscapeBytes = 10 -- |c followed by eight hexadecimal digits
for name in pairs(colors.ColorTable) do
    maximumEscapeBytes = math.max(maximumEscapeBytes, #name)
end

--- Matches an eight-digit color or the longest registered name at a pipe.
-- Only inspect a bounded prefix even when a full word follows the escape.
-- @tparam string text Text containing the candidate escape.
-- @tparam number index One-based byte position of the pipe.
-- @treturn number|nil length Matched byte count, excluding any attached text.
-- @treturn string|nil code Display color, retaining the case of explicit hex.
function colors.MatchEscape(text, index)
    local prefix = text:sub(index, index + maximumEscapeBytes - 1)
    local hex = prefix:match("^|c%x%x%x%x%x%x%x%x")
    if hex then
        return #hex, hex
    end
    prefix = prefix:lower()
    for length = #prefix, 3, -1 do
        local code = colors.ColorTable[prefix:sub(1, length)]
        if code then
            return length, code
        end
    end
    return nil, nil
end

function colors.RGBToHex(r, g, b, a)
    r = math.ceil(255 * ClampColorChannel(r, 1))
    g = math.ceil(255 * ClampColorChannel(g, 1))
    b = math.ceil(255 * ClampColorChannel(b, 1))
    if a == nil then
        return string.format("%02x%02x%02x", r, g, b)
    else
        a = math.ceil(255 * ClampColorChannel(a, 1))
        return string.format("%02x%02x%02x%02x", r, g, b, a)
    end
end

function colors.HexToRGB(hex)
    if type(hex) ~= "string" or (#hex ~= 6 and #hex ~= 8) or not hex:match("^%x+$") then
        hex = "ffffff"
    end
    if string.len(hex) == 8 then
        return tonumber("0x" .. hex:sub(1, 2)) / 255,
            tonumber("0x" .. hex:sub(3, 4)) / 255,
            tonumber("0x" .. hex:sub(5, 6)) / 255,
            tonumber("0x" .. hex:sub(7, 8)) / 255
    else
        return tonumber("0x" .. hex:sub(1, 2)) / 255,
            tonumber("0x" .. hex:sub(3, 4)) / 255,
            tonumber("0x" .. hex:sub(5, 6)) / 255
    end
end
