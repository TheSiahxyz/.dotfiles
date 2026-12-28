-- Toggle lossless stream recording (stream-record) into a dated file.
local utils = require "mp.utils"

local RECORD_DIR = mp.command_native({ "expand-path", "~/Videos/recordings" })
local MAX_TITLE_BYTES = 120

-- Read at load time: change-OSD-media-title.lua clears it once a file loads.
local LAUNCH_TITLE = mp.get_property("force-media-title", "")

local current_path = nil

local function build_path()
    local title = LAUNCH_TITLE
    if title == "" then
        title = mp.get_property("media-title", "mpv"):gsub(" %[ %d+%% completed %]$", "")
    end
    local safe_title = title:gsub("[/\\:*?\"<>|%c]", "_")
    if #safe_title > MAX_TITLE_BYTES then safe_title = "mpv" end
    local name = os.date("%Y-%m-%d_%H-%M-%S") .. "_" .. safe_title .. ".mkv"
    return utils.join_path(RECORD_DIR, name)
end

local function stop()
    if not current_path then return end
    mp.set_property("stream-record", "")
    mp.osd_message("녹화 종료: " .. current_path, 4)
    current_path = nil
end

local function start()
    local path = build_path()
    local ok, err = mp.set_property("stream-record", path)
    if not ok then
        mp.msg.error("stream-record failed: " .. tostring(err))
        mp.osd_message("녹화 실패: " .. tostring(err), 4)
        return
    end
    current_path = path
    mp.osd_message("● 녹화 시작: " .. path, 4)
end

mp.add_key_binding("Alt+w", "toggle-record", function()
    if current_path then stop() else start() end
end)

-- Otherwise the next playlist entry would overwrite the same file.
mp.register_event("end-file", stop)
