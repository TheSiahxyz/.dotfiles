-- Show the segments found by bodyseg as subtitles and chapters when an analysed video is opened.
-- Install: symlink this file into ~/.config/mpv/scripts/ (see README).

local LABEL = "bodyseg segments"

-- bodyseg leaves a link to the result folder, named after the full path of the video
-- (src/bodyseg/mpv.py).
local function result_folder(video)
    local state = os.getenv("XDG_STATE_HOME")
    if not state or state == "" then
        state = (os.getenv("HOME") or "") .. "/.local/state"
    end
    return state .. "/bodyseg/videos" .. video
end

local function exists(path)
    local file = io.open(path, "r")
    if file then
        file:close()
    end
    return file ~= nil
end

-- Resolve symlinked folders to the real path that bodyseg recorded. Returns nil for URLs and the like.
local function real_path(path)
    local absolute = mp.command_native({ "normalize-path", path })
    if not absolute or absolute:sub(1, 1) ~= "/" then
        return nil
    end
    local found = mp.command_native({
        name = "subprocess",
        args = { "realpath", "--", absolute },
        playback_only = false,
        capture_stdout = true,
        capture_stderr = true,
    })
    return found and found.status == 0 and found.stdout:gsub("\n$", "") or nil
end

local function selected_or_loaded(subtitles)
    local has_selected = false
    for _, track in ipairs(mp.get_property_native("track-list", {})) do
        if track.type == "sub" then
            has_selected = has_selected or track.selected
            local external = track["external-filename"]
            if external and real_path(external) == subtitles then
                return has_selected, true
            end
        end
    end
    return has_selected, false
end

local function add_subtitles(path, beside)
    if not beside then
        mp.commandv("sub-add", path, "select", LABEL)
        return
    end
    -- Keep the original subtitles and show the segments as secondary subtitles at the top.
    mp.commandv("sub-add", path, "auto", LABEL)
    for _, track in ipairs(mp.get_property_native("track-list", {})) do
        if track.type == "sub" and track.title == LABEL then
            mp.set_property_native("secondary-sid", track.id)
        end
    end
end

local function add_chapters(path)
    local chapters = mp.get_property_native("chapter-list", {})
    local start
    for line in io.lines(path) do
        start = tonumber(line:match("^START=(%d+)")) or start
        local title = line:match("^title=(.*)")
        if title and start then
            chapters[#chapters + 1] = { time = start / 1000, title = title }
        end
    end
    table.sort(chapters, function(a, b) return a.time < b.time end)
    mp.set_property_native("chapter-list", chapters)
end

mp.register_event("file-loaded", function()
    local video = real_path(mp.get_property("path", ""))
    if not video then
        return
    end
    local folder = result_folder(video)
    local subtitles, chapters = folder .. "/mpv.srt", folder .. "/mpv-chapters.txt"
    if not exists(subtitles) or not exists(chapters) then
        return
    end
    local has_selected, is_loaded = selected_or_loaded(real_path(subtitles))
    if not is_loaded then
        add_subtitles(subtitles, has_selected)
        add_chapters(chapters)
    end
end)
