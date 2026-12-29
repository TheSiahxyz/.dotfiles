-- Show the segments found by bodyseg as subtitles and chapters when an analysed video is opened,
-- and cut the ones chosen from a list (Alt+o) without re-encoding.
-- Install: symlink this file into ~/.config/mpv/scripts/ (see README).

local utils = require("mp.utils")

local LABEL = "bodyseg segments"

-- bodyseg keeps the files for a video in a folder named after its full path
-- (src/bodyseg/mpv.py).
local function result_folder(video)
    local state = os.getenv("XDG_STATE_HOME")
    if not state or state == "" then
        state = (os.getenv("HOME") or "") .. "/.local/state"
    end
    return state .. "/bodyseg/videos" .. video
end

local function read(path)
    local file = io.open(path, "r")
    local text = file and file:read("*a")
    if file then
        file:close()
    end
    return text
end

-- The video must still be the file that was analysed, not another one put in its place.
-- Results of older bodyseg versions do not say which file it was.
local function is_same_video(video, source)
    if not source then
        return true
    end
    local info = utils.file_info(video)
    return info ~= nil and source == string.format("%d %d", info.size, info.mtime)
end

-- Resolve symlinked folders to the real path that bodyseg recorded. Returns nil for URLs.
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

-- Whether a subtitle is selected, and the segments file if it was already given by hand.
local function selected_or_loaded()
    local has_selected = false
    for _, track in ipairs(mp.get_property_native("track-list", {})) do
        if track.type == "sub" then
            has_selected = has_selected or track.selected
            local external = track["external-filename"]
            if external and external:match("[^/]*$") == "mpv.srt" then
                return has_selected, external
            end
        end
    end
    return has_selected, nil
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

-- PART_NAMES in src/bodyseg/mpv.py.
local PARTS = { "Waist to knee", "Below knee", "Waist to thigh", "Lower body" }

-- "Below knee (back+side) start" and the like.
local function is_edge(title)
    for _, part in ipairs(PARTS) do
        local rest = title:sub(1, #part) == part and title:sub(#part + 1):gsub("^ %([%a+]+%)", "")
        if rest == " start" or rest == " end" then
            return true
        end
    end
    return false
end

-- Whether bodyseg made this chapter from segments, also when another script saved and loaded it.
local function is_own(chapter)
    for title in ((chapter.title or "") .. ", "):gmatch("(.-), ") do
        if not is_edge(title) then
            return false
        end
    end
    return true
end

local function chapter_key(chapter)
    return string.format("%.3f %s", chapter.time, chapter.title or "")
end

local function read_chapters(path)
    local chapters, start = {}, nil
    for line in io.lines(path) do
        start = tonumber(line:match("^START=(%d+)")) or start
        local title = line:match("^title=(.*)")
        if title and start then
            chapters[#chapters + 1] = { time = start / 1000, title = title }
        end
    end
    return chapters
end

-- Add the chapters that the video does not have yet.
local function add_chapters(new)
    local chapters, known = mp.get_property_native("chapter-list", {}), {}
    for _, chapter in ipairs(chapters) do
        known[chapter_key(chapter)] = true
    end
    for _, chapter in ipairs(new) do
        if not known[chapter_key(chapter)] then
            chapters[#chapters + 1] = chapter
        end
    end
    table.sort(chapters, function(a, b) return a.time < b.time end)
    mp.set_property_native("chapter-list", chapters)
end

-- The list of segments to cut -------------------------------------------------------------------

local ROWS = 14
local HELP = {
    "Up/Down move   Enter go to   Space select   Ctrl+a select all",
    "o start   O end: add   Ctrl+o add to the end of the video",
    "Alt+n add a chapter (cut up to the next one)   Del remove added",
    "x cut selected   Esc close",
}

local overlay = mp.create_osd_overlay("ass-events")
local lists = {} -- what was selected and added, kept for each video until mpv quits
local list = { items = {}, cursor = 1 }
local is_loaded = false
local is_open = false
local queue, running, saved, failed = {}, nil, 0, 0

local function clock(seconds)
    local tenths = math.floor(seconds * 10 + 0.5)
    local whole = math.floor(tenths / 10)
    return string.format("%02d:%02d:%02d.%d", math.floor(whole / 3600),
        math.floor(whole / 60) % 60, whole % 60, tenths % 10)
end

local function seconds_of(time)
    local h, m, s, ms = time:match("(%d+):(%d+):(%d+),(%d+)")
    return h * 3600 + m * 60 + s + ms / 1000
end

-- One subtitle is one segment (_subtitles in src/bodyseg/mpv.py). The ones that need no check
-- start selected.
local function read_segments(path)
    local items, start, stop = {}, nil, nil
    for line in io.lines(path) do
        local from, to = line:match("^([%d:,]+) %-%-> ([%d:,]+)")
        local label = line:match("^{\\an7}(.-)  ")
        if from then
            start, stop = seconds_of(from), seconds_of(to)
        elseif label and start then
            local needs_check = line:find("[check]", 1, true) ~= nil
            items[#items + 1] = {
                start = start,
                stop = stop,
                label = label .. (needs_check and "  [check]" or ""),
                selected = not needs_check,
            }
        end
    end
    return items
end

local function selected_items()
    local chosen = {}
    for _, item in ipairs(list.items) do
        if item.selected then
            chosen[#chosen + 1] = item
        end
    end
    return chosen
end

local function draw()
    if not is_open then
        return
    end
    local width, height = mp.get_osd_size()
    overlay.res_y = 720
    overlay.res_x = height and height > 0 and 720 * width / height or 1280
    local title = "Segments to cut: %d of %d selected"
    local lines = { string.format(title, #selected_items(), #list.items) }
    local first = math.max(1, math.min(list.cursor - math.floor(ROWS / 2), #list.items - ROWS + 1))
    for number = first, math.min(#list.items, first + ROWS - 1) do
        local item = list.items[number]
        lines[#lines + 1] = string.format("%s{\\c&H%s&}%s %s ~ %s  %s{\\c&HFFFFFF&}",
            number == list.cursor and "> " or "\\h\\h", item.selected and "80FF80" or "FFFFFF",
            item.selected and "[x]" or "[\\h\\h]", clock(item.start), clock(item.stop), item.label)
    end
    if #list.items == 0 then
        lines[#lines + 1] = "No segments. Add one with o and O."
    end
    if list.mark then
        lines[#lines + 1] = "New segment starts at " .. clock(list.mark)
    end
    for _, help in ipairs(HELP) do
        lines[#lines + 1] = "{\\fs18}" .. help
    end
    -- The right side, away from the segment text at the top left.
    local x = math.max(10, overlay.res_x - 660)
    local style = string.format("{\\an7\\pos(%d,40)\\fs24\\bord2\\q2}", x)
    overlay.data = style .. table.concat(lines, "\\N{\\fs24}")
    overlay:update()
end

local function move(step)
    list.cursor = math.max(1, math.min(#list.items, list.cursor + step))
    draw()
end

local function go_to_segment()
    local item = list.items[list.cursor]
    if item then
        mp.commandv("seek", item.start, "absolute+exact")
    end
end

local function toggle_selected()
    local item = list.items[list.cursor]
    if item then
        item.selected = not item.selected
        move(1)
    end
end

local function toggle_all()
    local select = #selected_items() < #list.items
    for _, item in ipairs(list.items) do
        item.selected = select
    end
    draw()
end

local function sort_items(current)
    table.sort(list.items, function(a, b)
        if a.start ~= b.start then
            return a.start < b.start
        elseif a.stop ~= b.stop then
            return a.stop < b.stop
        end
        return a.label < b.label
    end)
    list.cursor = math.max(1, math.min(list.cursor, #list.items))
    for number, item in ipairs(list.items) do
        list.cursor = item == current and number or list.cursor
    end
end

local function shorten(title)
    local count, short = 0, {}
    for letter in title:gsub("[{}\\\n]", " "):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        count = count + 1
        if count > 30 then
            return table.concat(short) .. "..."
        end
        short[count] = letter
    end
    return table.concat(short)
end

-- Take the segments of the newest analysis, and keep what was selected, added and chapters.
local function refresh_segments(segments)
    local current, known, items = list.items[list.cursor], {}, {}
    for _, item in ipairs(list.items) do
        if item.added or item.chapter then
            items[#items + 1] = item
        else
            known[item.start .. "-" .. item.stop .. item.label] = item
        end
    end
    for _, item in ipairs(segments) do
        items[#items + 1] = known[item.start .. "-" .. item.stop .. item.label] or item
    end
    list.items = items
    sort_items(current)
end

-- In mkv, mpv counts the time before the first frame, too.
local function video_end()
    local stop = mp.get_property_number("duration")
    if stop and mp.get_property("file-format", ""):find("mkv", 1, true) then
        stop = stop - math.max(0, mp.get_property_number("demuxer-start-time", 0))
    end
    return stop
end

-- Every chapter that does not come from bodyseg is listed, up to the next such chapter.
local function list_chapters()
    if not is_loaded then
        return
    end
    local current, known, items, chapters = list.items[list.cursor], {}, {}, {}
    for _, item in ipairs(list.items) do
        if item.chapter then
            known[item.chapter] = item
        else
            items[#items + 1] = item
        end
    end
    for _, chapter in ipairs(mp.get_property_native("chapter-list", {})) do
        if not is_own(chapter) then
            chapters[#chapters + 1] = chapter
        end
    end
    table.sort(chapters, function(a, b) return a.time < b.time end)
    for number, chapter in ipairs(chapters) do
        local following = chapters[number + 1]
        local stop = following and following.time or video_end() or 0
        if stop > chapter.time then
            local key = chapter_key(chapter)
            local item = known[key] or { chapter = key, start = chapter.time }
            item.stop, item.title = stop, chapter.title or ""
            item.label = "Chapter: " .. shorten(item.title)
            items[#items + 1] = item
        end
    end
    list.items = items
    sort_items(current)
    draw()
end

local function add_chapter()
    local time = mp.get_property_number("time-pos")
    if not time then
        return
    end
    add_chapters({ { time = time, title = "Added " .. clock(time) } })
    mp.osd_message("Chapter added at " .. clock(time), 2)
end

-- mpv forgets added chapters when another file is opened.
local function restore_chapters()
    local chapters = {}
    for _, item in ipairs(list.items) do
        if item.chapter then
            chapters[#chapters + 1] = { time = item.start, title = item.title }
        end
    end
    if #chapters > 0 then
        add_chapters(chapters)
    end
end

local function remove_chapter(key)
    local rest = {}
    for _, chapter in ipairs(mp.get_property_native("chapter-list", {})) do
        if chapter_key(chapter) ~= key then
            rest[#rest + 1] = chapter
        end
    end
    mp.set_property_native("chapter-list", rest)
end

local function mark_start()
    list.mark = mp.get_property_number("time-pos")
    draw()
end

local function add_until(stop)
    if not list.mark then
        mp.osd_message("Set the start first (o)", 3)
        return
    end
    if not stop or stop <= list.mark then
        mp.osd_message("The end must be after the start", 3)
        return
    end
    local added = { start = list.mark, stop = stop, label = "Added", selected = true, added = true }
    list.items[#list.items + 1] = added
    sort_items(added)
    list.mark = nil
    draw()
end

local function remove_added()
    local item = list.items[list.cursor]
    if item and item.added then
        table.remove(list.items, list.cursor)
        sort_items()
        draw()
    elseif item and item.chapter then
        remove_chapter(item.chapter)
    elseif item then
        mp.osd_message("Segments found by bodyseg cannot be removed", 3)
    end
end

-- Any other ending, as in "clip.mp4.part", does not tell ffmpeg which format to write.
local EXTENSIONS = {}
for extension in ("mp4 m4v mov mkv webm ts mts m2ts avi flv wmv mpg mpeg 3gp ogv"):gmatch("%S+") do
    EXTENSIONS[extension] = true
end

-- A file name holds 255 bytes. This leaves room for the times, a number and the ending.
local MAX_STEM_BYTES = 215

-- Same names as slicing.lua: whole seconds, so that sorting by name keeps the order.
local function clip_name(video, item)
    local folder, name = utils.split_path(video)
    local stem, extension = name:match("^(.+)%.([^.]+)$")
    local is_known = extension ~= nil and EXTENSIONS[extension:lower()] == true
    stem = stem or name
    if #stem > MAX_STEM_BYTES then
        -- Do not cut a letter of several bytes in two.
        stem = stem:sub(1, MAX_STEM_BYTES + 1):match("^(.*)[%z\1-\127\194-\244][\128-\191]*$")
    end
    local base = string.format("%s%s_cut_%06d-%06d", folder, stem,
        math.floor(item.start + 0.5), math.floor(item.stop + 0.5))
    return base, is_known and extension or "mkv", is_known
end

local function link(from, to)
    local made = mp.command_native({
        name = "subprocess",
        args = { "ln", "-T", "--", from, to },
        playback_only = false,
        capture_stderr = true,
    })
    return made and made.status == 0
end

-- Give the finished clip its name. A clip that is already there is never replaced, also when
-- another mpv makes one at the same moment: linking fails if the name is taken.
local function keep_clip(job)
    local path, number = job.base .. "." .. job.extension, 2
    while true do
        if link(job.temporary, path) then
            return os.remove(job.temporary)
        elseif not utils.file_info(path) then
            return os.rename(job.temporary, path) -- This disk has no hard links.
        end
        path, number = string.format("%s_%d.%s", job.base, number, job.extension), number + 1
    end
end

-- ffmpeg goes to the next keyframe instead of the previous one in these.
local SEEKS_LATE = { ts = true, mts = true, m2ts = true, mpg = true, mpeg = true }
local KEYFRAME_SEARCH_SECONDS = { 10, 120 }
local SEEK_MARGIN_SECONDS = 1

-- Calls done with the time of the last keyframe up to the start, or nil if it is not known.
local function find_keyframe(job, done, attempt)
    attempt = attempt or 1
    local span = KEYFRAME_SEARCH_SECONDS[attempt]
    if not SEEKS_LATE[job.extension:lower()] or not span then
        done(nil)
        return
    end
    local origin = job.origin
    local from = math.max(0, job.start - span) + origin
    mp.command_native_async({
        name = "subprocess",
        args = {
            "ffprobe", "-v", "error", "-select_streams", "V:0",
            "-read_intervals", string.format("%.3f%%%.3f", from, job.start + origin + 1),
            "-show_entries", "packet=pts_time,dts_time,flags", "-of", "compact=p=0",
            "file:" .. job.video,
        },
        playback_only = false,
        capture_stdout = true,
        capture_stderr = true,
    }, function(success, result)
        local found
        for line in (success and result.stdout or ""):gmatch("[^\n]+") do
            local shown = tonumber(line:match("pts_time=([%d.]+)"))
            local decoded = tonumber(line:match("dts_time=([%d.]+)")) or shown
            -- Many pictures in mpg have no time to be shown at. It is a little after decoding.
            shown = shown or decoded and decoded + 0.1
            if shown and line:find("flags=K", 1, true) and shown - origin <= job.start + 0.001 then
                found = math.max(found or 0, decoded - origin)
            end
        end
        if found then
            done(found)
        else
            find_keyframe(job, done, attempt + 1)
        end
    end)
end

local function cut_command(job, keyframe)
    local start = keyframe or job.start
    local read_from = keyframe and math.max(0, keyframe - SEEK_MARGIN_SECONDS) or start
    local command = {
        "ffmpeg", "-nostdin", "-v", "error", "-y",
        "-ss", string.format("%.3f", read_from), "-i", "file:" .. job.video,
        "-t", string.format("%.3f", job.stop - start),
        -- Cover art, timecode and chapter tracks would shift the time of the clip.
        "-map", "0:V?", "-map", "0:a?",
    }
    local function add(...)
        for _, option in ipairs({ ... }) do
            command[#command + 1] = option
        end
    end
    if keyframe then
        -- Leave out everything before the keyframe.
        add("-ss", string.format("%.3f", math.max(0, start - read_from - 0.005)))
    end
    -- The subtitles of an unknown file may not fit into mkv.
    if job.is_known then
        -- A subtitle that starts before the clip would shift its time, too.
        add("-map", "0:s?", "-map", "0:t?", "-bsf:s", "noise=drop=lt(pts\\,0)")
    end
    add("-c", "copy", "-avoid_negative_ts", "make_zero")
    if job.extension:lower() == "m4v" then
        add("-f", "mp4") -- The default for this ending does not take HEVC.
    end
    add("file:" .. job.temporary)
    return command
end

local cut_next

local function run_ffmpeg(job, keyframe)
    mp.command_native_async({
        name = "subprocess",
        args = cut_command(job, keyframe),
        playback_only = false,
        capture_stdout = true,
        capture_stderr = true,
    }, function(success, result, problem)
        running = nil
        local is_done = success and result.status == 0
        if is_done then
            is_done, problem = keep_clip(job)
        elseif success and result.error_string == "init" then
            problem = "ffmpeg cannot be started. Is it installed?"
        end
        if is_done then
            saved = saved + 1
            -- So that pressing x again does not cut the same ones once more.
            for _, item in ipairs(job.items) do
                item.selected = false
            end
            draw()
        else
            failed = failed + 1
            os.remove(job.temporary)
            mp.msg.error("Cannot cut " .. job.base .. ": " .. tostring(problem or result.stderr))
        end
        cut_next()
    end)
end

cut_next = function()
    local job = table.remove(queue, 1)
    if not job then
        local problem = failed > 0 and string.format(", %d failed (see the console)", failed) or ""
        mp.osd_message(string.format("Saved %d clips%s", saved, problem), 5)
        saved, failed = 0, 0
        return
    end
    mp.osd_message(string.format("Cutting... %d left", #queue + 1), 60)
    -- Written under another name first, so that a failed cut never replaces a good clip.
    running = job.temporary
    find_keyframe(job, function(keyframe) run_ffmpeg(job, keyframe) end)
end

local function cut_selected()
    if running then
        mp.osd_message("Still cutting", 3)
        return
    end
    local chosen, seen = selected_items(), {}
    if #chosen == 0 then
        mp.osd_message("Select segments first (Space)", 3)
        return
    end
    for _, item in ipairs(chosen) do
        -- Two body parts are often visible at exactly the same time.
        local range = item.start .. "-" .. item.stop
        if seen[range] then
            table.insert(seen[range], item)
        else
            seen[range] = { item }
            local base, extension, is_known = clip_name(list.video, item)
            queue[#queue + 1] = {
                video = list.video, start = item.start, stop = item.stop, items = seen[range],
                base = base, extension = extension, is_known = is_known,
                origin = mp.get_property_number("demuxer-start-time", 0),
                temporary = string.format("%s.bodyseg-%d.%s", utils.split_path(list.video),
                    utils.getpid(), extension),
            }
        end
    end
    cut_next()
end

-- These keys mean this only while the list is open.
local KEYS = {
    { "UP", function() move(-1) end, true },
    { "DOWN", function() move(1) end, true },
    { "PGUP", function() move(-ROWS) end, true },
    { "PGDWN", function() move(ROWS) end, true },
    { "ENTER", go_to_segment },
    { "SPACE", toggle_selected },
    { "ctrl+a", toggle_all },
    { "o", mark_start },
    { "O", function() add_until(mp.get_property_number("time-pos")) end },
    { "ctrl+o", function() add_until(video_end()) end },
    { "DEL", remove_added },
    { "x", cut_selected },
}

local function close()
    is_open = false
    for _, key in ipairs(KEYS) do
        mp.remove_key_binding("list-" .. key[1])
    end
    mp.remove_key_binding("list-ESC")
    overlay:remove()
end

local function toggle_list()
    if is_open then
        close()
        return
    end
    if not list.video then
        mp.osd_message("Only local files can be cut", 3)
        return
    end
    is_open = true
    for _, key in ipairs(KEYS) do
        mp.add_forced_key_binding(key[1], "list-" .. key[1], key[2], { repeatable = key[3] })
    end
    mp.add_forced_key_binding("ESC", "list-ESC", close)
    draw()
end

mp.add_key_binding("alt+o", "cut-list", toggle_list)
mp.add_key_binding("alt+n", "add-chapter", add_chapter)
mp.observe_property("osd-dimensions", "native", draw)
mp.observe_property("chapter-list", "native", list_chapters)
-- mpv empties the chapters while it closes a video. That must not change the list.
mp.add_hook("on_unload", 50, function() is_loaded = false end)
mp.register_event("shutdown", function()
    if running then
        os.remove(running)
    end
end)

-- Opening a video -------------------------------------------------------------------------------

-- The segments file of this video, after showing it. Returns nil if it was not analysed.
local function show_segments(video)
    local has_selected, given = selected_or_loaded()
    if given then
        return given
    end
    local folder = result_folder(video)
    local subtitles, chapters = folder .. "/mpv.srt", folder .. "/mpv-chapters.txt"
    if not is_same_video(video, read(folder .. "/source")) then
        return nil
    end
    if not read(subtitles) or not read(chapters) then
        return nil
    end
    add_subtitles(subtitles, has_selected)
    add_chapters(read_chapters(chapters))
    return subtitles
end

mp.register_event("file-loaded", function()
    local video = real_path(mp.get_property("path", ""))
    local segments = video and show_segments(video)
    if not video then
        list = { items = {}, cursor = 1 }
        if is_open then
            close()
        end
        return
    end
    lists[video] = lists[video] or { video = video, items = {}, cursor = 1 }
    list = lists[video]
    refresh_segments(segments and read_segments(segments) or {})
    if SEEKS_LATE[(video:match("%.([^.]+)$") or ""):lower()] then
        -- Without this, Enter goes to the next keyframe after the segment starts.
        mp.set_property("file-local-options/hr-seek-demuxer-offset", 5)
    end
    restore_chapters()
    is_loaded = true
    list_chapters()
end)
