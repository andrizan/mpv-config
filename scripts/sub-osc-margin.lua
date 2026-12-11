-- Raise subtitles above the OSC bar while it is visible.
--
-- The builtin OSC can do this itself (sub_margins), but it uses
-- sub-margin-y-offset, which ASS subtitles ignore with sub-ass-override=scale.
-- sub-pos also moves bottom-aligned, unpositioned ASS lines, so follow the
-- bottom margin the OSC publishes in user-data/osc/margins (dynamic_margins).
local base_pos = mp.get_property_number("sub-pos", 100)

mp.observe_property("user-data/osc/margins", "native", function(_, margins)
    local bottom = type(margins) == "table" and tonumber(margins.b) or 0
    mp.set_property_number("sub-pos", math.max(0, base_pos - bottom * 100))
end)
