-- Exercise the dependency paths shared by both clients without network access.
local function read(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
end

local meta = read("pkgmeta.yaml")
local embeds = read("embeds.xml"):gsub("\\", "/")
local roots = {}
for root, url, tag in meta:gmatch("  (libs/[^:]+):%s+url: (%S+)%s+tag: (%S+)") do
    assert(url:match("^https://github%.com/"), "unexpected external source for " .. root)
    assert(tag ~= "latest", "pin the tested release of " .. root)
    roots[root] = true
end

local function check(path)
    local root = path:match("^(libs/[^/]+)/")
    if root then
        assert(roots[root], "missing external for " .. path)
    else
        read(path)
    end
end

for _, toc in ipairs({ "AngryEra.toc", "AngryEra_TBC.toc" }) do
    local manifest = read(toc):gsub("\\", "/")
    assert(manifest:find("embeds.xml", 1, true))
    for path in manifest:gmatch("\n(libs/%S+)") do
        check(path)
    end
end

for path in embeds:gmatch("file=\"([^\"]+)\"") do
    check(path)
end

local cursor = 1
for _, path in ipairs({
    "libs/Ace3/LibStub/LibStub.lua",
    "libs/Ace3/CallbackHandler-1.0/CallbackHandler-1.0.xml",
    "libs/Ace3/AceGUI-3.0/AceGUI-3.0.xml",
    "vendor/LibSharedMedia-3.0/LibSharedMedia-3.0.lua",
    "vendor/AceGUI-3.0-SharedMediaWidgets/widget.xml",
}) do
    cursor = assert(embeds:find(path, cursor, true), "missing or out of order: " .. path)
end

local widgets = "vendor/AceGUI-3.0-SharedMediaWidgets/"
for script in read(widgets .. "widget.xml"):gmatch("file=\"([^\"]+)\"") do
    read(widgets .. script)
end

print("Packaging tests passed.")
