-- Set media-title to "[pos/count] filename • N% completed • Chapter: ... • N dropped frames".
-- Title format inspired by https://github.com/nmoorthy524/mpv-Change-OSD-Media-Title
--
-- percent-pos changes on every frame, so build the title from the values the
-- observers deliver (no extra property reads) and only write force-media-title
-- when the text actually changes (about once per percent).
local parts = { pl = "", name = nil, percent = "", chapter = "", dropped = "" }
local last_title = nil

local function update_title()
    if not parts.name then return end
    local title = parts.pl .. parts.name .. parts.percent .. parts.chapter .. parts.dropped
    if title ~= last_title then
        last_title = title
        mp.set_property("force-media-title", title)
    end
end

local function update_playlist()
    local count = mp.get_property_number("playlist-count", 0)
    if count > 1 then
        parts.pl = "[" .. mp.get_property_number("playlist-pos", 0) + 1 .. "/" .. count .. "] "
    else
        parts.pl = ""
    end
    update_title()
end

mp.observe_property("filename", "string", function(_, value)
    parts.name = value
    update_title()
end)

mp.observe_property("playlist-count", "number", update_playlist)
mp.observe_property("playlist-pos", "number", update_playlist)

-- Rounded like the OSD formatting of ${percent-pos}.
mp.observe_property("percent-pos", "number", function(_, value)
    local percent = value and " • " .. string.format("%.0f", value) .. "% completed" or ""
    if percent ~= parts.percent then
        parts.percent = percent
        update_title()
    end
end)

mp.observe_property("chapter", "number", function()
    local chapter = mp.get_property_osd("chapter", "")
    parts.chapter = chapter ~= "" and " • Chapter: " .. chapter or ""
    update_title()
end)

mp.observe_property("frame-drop-count", "number", function(_, value)
    if not value or value == 0 then
        parts.dropped = ""
    else
        parts.dropped = " • " .. value .. (value == 1 and " dropped frame" or " dropped frames")
    end
    update_title()
end)
