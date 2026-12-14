
--[[

    https://github.com/stax76/mpv-scripts
    License: GNU GPL v2 (see licenses/GPL-2.0.txt in this config).

    This script instantly deletes the file that is currently playing
    via keyboard shortcut, the file is moved to the recycle bin and
    removed from the playlist.

    Modified 2026-12-12 (local patch): on Linux the file is moved to the FreeDesktop trash in pure
    Lua (no trash-cli): the home trash for files on the same filesystem as
    $XDG_DATA_HOME, otherwise $topdir/.Trash-$uid on the file's own mount.
    Missing trash folders are created with LuaJIT ffi mkdir.

    Modified 2026-12-14 (local patch): on Windows the file is moved to the Recycle Bin with
    SHFileOperationW through LuaJIT ffi (no PowerShell; the path needs no quoting), and a file
    that cannot be recycled asks before being deleted permanently. Without ffi, PowerShell is
    the fallback, with the path passed in the environment. On both systems the file is only
    removed from the playlist when moving it succeeded.

    Usage:
    Add bindings to input.conf:

    # delete directly
    KP0 script-message-to delete_current_file delete-file

    # delete with confirmation
    KP0 script-message-to delete_current_file delete-file KP1 "Press 1 to delete file"

    Press KP0 to initiate the delete operation,
    the script will ask to confirm by pressing KP1.
    You may customize the the init and confirm key and the confirm message.
    Confirm key and confirm message are optional.

    Similar scripts:
    https://github.com/zenyd/mpv-scripts#delete-file

]]--

key_bindings = {}

local utils = require 'mp.utils'

local is_windows = package.config:sub(1,1) == "\\"

-- utils.file_info takes UTF-8 paths on every platform, unlike io.open on Windows.
function file_exists(name)
    if not name or name == '' then
        return false
    end

    local info = utils.file_info(name)
    return info ~= nil and info.is_file
end

function is_protocol(path)
    return type(path) == 'string' and (path:match('^%a[%a%d_-]+://'))
end

local ok_ffi, ffi = pcall(require, "ffi")
if ok_ffi then
    ok_ffi = pcall(ffi.cdef, "int mkdir(const char *pathname, unsigned int mode);")
end

-- SHFILEOPSTRUCTW is only naturally aligned on 64-bit Windows (shellapi.h packs it
-- to 1 byte on 32-bit), so other builds use the PowerShell fallback.
local shell32
if ok_ffi and is_windows and ffi.abi("64bit") and pcall(ffi.cdef, [[
    typedef struct {
        void *hwnd;
        unsigned int wFunc;
        const wchar_t *pFrom;
        const wchar_t *pTo;
        unsigned short fFlags;
        int fAnyOperationsAborted;
        void *hNameMappings;
        const wchar_t *lpszProgressTitle;
    } SHFILEOPSTRUCTW;
    int __stdcall SHFileOperationW(SHFILEOPSTRUCTW *lpFileOp);
    int __stdcall MultiByteToWideChar(unsigned int CodePage, unsigned long dwFlags,
        const char *lpMultiByteStr, int cbMultiByte, wchar_t *lpWideCharStr, int cchWideChar);
]]) then
    local ok_load, lib = pcall(ffi.load, "shell32")
    shell32 = ok_load and lib or nil
end

local function is_dir(path)
    local info = utils.file_info(path)
    return info ~= nil and info.is_dir
end

-- mkdir -p with mode 0700 (448), through LuaJIT ffi since Lua has no mkdir.
local function make_dir(path)
    if is_dir(path) then return true end
    if not ok_ffi then return false end
    local parent = path:match("^(.+)/[^/]+$")
    if parent and not make_dir(parent) then return false end
    return ffi.C.mkdir(path, 448) == 0 or is_dir(path)
end

-- Longest mount point from /proc/self/mountinfo that contains path.
local function mount_point(path)
    local best = "/"
    local f = io.open("/proc/self/mountinfo", "r")
    if not f then return best end
    for line in f:lines() do
        local point = line:match("^%S+ %S+ %S+ %S+ (%S+)")
        if point then
            point = point:gsub("\\(%d%d%d)", function(o) return string.char(tonumber(o, 8)) end)
            if #point > #best and (path == point or path:sub(1, #point + 1) == point .. "/") then
                best = point
            end
        end
    end
    f:close()
    return best
end

local function user_id()
    local f = io.open("/proc/self/status", "r")
    if not f then return nil end
    for line in f:lines() do
        local uid = line:match("^Uid:%s+(%d+)")
        if uid then f:close() return uid end
    end
    f:close()
end

local function url_encode(s)
    return (s:gsub("[^%w%-%._~/]", function(c) return string.format("%%%02X", c:byte()) end))
end

-- Move path to the FreeDesktop trash (https://specifications.freedesktop.org/trash-spec/).
local function trash_linux(path)
    local data = os.getenv("XDG_DATA_HOME")
    if not data or data == "" then data = os.getenv("HOME") .. "/.local/share" end

    local trash, top = data .. "/Trash", nil
    local mount = mount_point(path)
    if mount ~= mount_point(data) then
        local uid = user_id()
        if not uid then return false, "unknown uid" end
        trash, top = (mount == "/" and "" or mount) .. "/.Trash-" .. uid, mount
    end

    if not (make_dir(trash) and make_dir(trash .. "/files") and make_dir(trash .. "/info")) then
        return false, "cannot create " .. trash
    end

    local _, base = utils.split_path(path)
    local stem, ext = base:match("^(.+)(%.[^.]+)$")
    if not stem then stem, ext = base, "" end
    local name, n = base, 1
    while utils.file_info(trash .. "/files/" .. name) or utils.file_info(trash .. "/info/" .. name .. ".trashinfo") do
        n = n + 1
        name = stem .. " (" .. n .. ")" .. ext
    end

    -- Paths in a $topdir trash are stored relative to $topdir.
    local stored = top and path:sub(#(top == "/" and "" or top) + 2) or path
    local info_path = trash .. "/info/" .. name .. ".trashinfo"
    local info, err = io.open(info_path, "w")
    if not info then return false, err end
    info:write("[Trash Info]\nPath=" .. url_encode(stored) .. "\nDeletionDate=" .. os.date("%Y-%m-%dT%H:%M:%S") .. "\n")
    info:close()

    local moved, move_err = os.rename(path, trash .. "/files/" .. name)
    if not moved then
        os.remove(info_path)
        return false, move_err
    end
    return true
end

-- UTF-8 -> NUL-terminated UTF-16, with `extra` more NULs at the end.
local function to_wide(s, extra)
    local n = ffi.C.MultiByteToWideChar(65001, 0, s, -1, nil, 0)
    if n == 0 then return nil end
    local buf = ffi.new("wchar_t[?]", n + extra)
    if ffi.C.MultiByteToWideChar(65001, 0, s, -1, buf, n) == 0 then return nil end
    return buf
end

-- FO_DELETE with FOF_ALLOWUNDO moves to the Recycle Bin (it needs a full path).
-- FOF_SILENT | FOF_NOCONFIRMATION | FOF_NOERRORUI hide all UI except the one
-- FOF_WANTNUKEWARNING keeps: the question before a file that cannot be recycled
-- (too big, or a drive without Recycle Bin) is deleted permanently.
local FO_DELETE = 0x3
local TRASH_FLAGS = 0x4 + 0x10 + 0x40 + 0x400 + 0x4000

-- Move path to the Recycle Bin. mpv opens files with FILE_SHARE_DELETE, so this
-- also works for the file that is playing.
local function trash_windows(path)
    -- pFrom is a list of NUL-terminated paths that ends with an empty one.
    local from = to_wide((path:gsub("/", "\\")), 1)
    if not from then return false, "invalid path" end

    local op = ffi.new("SHFILEOPSTRUCTW")
    -- Owner window for the permanent-delete question, so it shows above mpv.
    op.hwnd = ffi.cast("void *", mp.get_property_number("window-id", 0))
    op.wFunc = FO_DELETE
    op.pFrom = from
    op.fFlags = TRASH_FLAGS

    local rc = shell32.SHFileOperationW(op)
    if rc ~= 0 then
        return false, string.format("SHFileOperation error 0x%X", rc)
    end
    if op.fAnyOperationsAborted ~= 0 then
        return false, "cancelled"
    end
    return true
end

-- Fallback without LuaJIT ffi. The path goes through the environment, so it
-- needs no quoting inside the PowerShell code.
local function trash_powershell(path)
    local env = utils.get_env_list()
    env[#env + 1] = "MPV_TRASH_PATH=" .. path

    local res = mp.command_native({
        name = "subprocess",
        playback_only = false,
        capture_stderr = true,
        env = env,
        args = { 'powershell', '-NoProfile', '-NonInteractive', '-Command',
            "Add-Type -AssemblyName Microsoft.VisualBasic; " ..
            "[Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($env:MPV_TRASH_PATH, 'OnlyErrorDialogs', 'SendToRecycleBin')" },
    })
    if not res or res.status ~= 0 then
        local err = res and (res.stderr ~= "" and res.stderr or res.error_string)
        return false, err or "powershell failed"
    end
    return true
end

-- Returns false only when moving the file to the trash failed.
function delete_file(path)
    if is_protocol(path) or not file_exists(path) then
        return true
    end

    path = mp.command_native({"normalize-path", path})

    local ok, err
    if not is_windows then
        ok, err = trash_linux(path)
    elseif shell32 then
        ok, err = trash_windows(path)
    else
        ok, err = trash_powershell(path)
    end

    if not ok then
        mp.msg.error("Could not move file to trash: " .. tostring(err))
        mp.osd_message("Could not move file to trash: " .. tostring(err), 5)
        return false
    end
    return true
end

function remove_current_file()
    local count = mp.get_property_number("playlist-count")
    local pos   = mp.get_property_number("playlist-pos")
    local new_pos = 0

    if pos == count - 1 then
        new_pos = pos - 1
    else
        new_pos = pos + 1
    end

    mp.set_property_number("playlist-pos", new_pos)

    if pos > -1 then
        mp.commandv("playlist-remove", pos)
    end
end

function handle_confirm_key()
    local path = mp.get_property("path")

    if file_to_delete == path then
        mp.commandv("show-text", "")
        if delete_file(file_to_delete) then
            remove_current_file()
        end
        remove_bindings()
        file_to_delete = ""
    end
end

function cleanup()
    remove_bindings()
    file_to_delete = ""
    mp.commandv("show-text", "")
end

function get_bindings()
    return {
        { confirm_key,  handle_confirm_key },
    }
end

function add_bindings()
    if #key_bindings > 0 then
        return
    end

    local script_name = mp.get_script_name()

    for _, bind in ipairs(get_bindings()) do
        local name = script_name .. "_key_" .. (#key_bindings + 1)
        key_bindings[#key_bindings + 1] = name
        mp.add_forced_key_binding(bind[1], name, bind[2])
    end
end

function remove_bindings()
    if #key_bindings == 0 then
        return
    end

    for _, name in ipairs(key_bindings) do
        mp.remove_key_binding(name)
    end

    key_bindings = {}
end

-- script-message-to delete_current_file delete-file [<confirm key> <confirm message>]
mp.register_script_message("delete-file", function(key, message)
    local path = mp.get_property("path")

    if key == nil then
        if delete_file(path) then
            remove_current_file()
        end
    elseif message ~= nil and #key_bindings == 0 then
        confirm_key = key
        mp.add_timeout(10, cleanup)
        add_bindings()
        file_to_delete = path
        mp.commandv("show-text", message, "10000")
    end
end)
