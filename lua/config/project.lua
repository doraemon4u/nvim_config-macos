-- 项目工具：从当前文件所在目录向上定位 CMake 构建目录与可执行文件。
-- 供 keymaps.lua（F1 编译 / F2 清理 / F3 运行）与 dap.lua（F5 调试）共用，
-- 使按键在任何项目里都能工作，而不是写死单一项目路径。
local M = {}

local BUILD_DIR_NAMES = { "cmake-build-debug", "cmake-build-release", "build", "out" }

local SKIP_BINARY_EXT = { dylib = true, so = true, a = true, dll = true }

-- 向上查找含 CMakeCache.txt 的构建目录；找不到返回 nil
function M.find_build_dir()
  local start = vim.fn.expand("%:p:h")
  if start == "" then
    start = vim.uv.cwd()
  end
  local dir = start
  while dir and dir ~= "/" do
    for _, name in ipairs(BUILD_DIR_NAMES) do
      local candidate = dir .. "/" .. name
      if vim.fn.filereadable(candidate .. "/CMakeCache.txt") == 1 then
        return candidate
      end
    end
    -- 兼容自定义目录名（如 CMakePresets 生成的 out/foo）：仅在项目根做全量扫描
    if vim.fn.filereadable(dir .. "/CMakeLists.txt") == 1 or vim.fn.isdirectory(dir .. "/.git") == 1 then
      local dirs = vim.fn.glob(dir .. "/*", false, true)
      local newest, newest_time = nil, -1
      for _, d in ipairs(dirs) do
        if vim.fn.isdirectory(d) == 1 and vim.fn.filereadable(d .. "/CMakeCache.txt") == 1 then
          local t = vim.fn.getftime(d .. "/CMakeCache.txt")
          if t > newest_time then
            newest, newest_time = d, t
          end
        end
      end
      if newest then
        return newest
      end
    end
    dir = vim.fn.fnamemodify(dir, ":h")
  end
  return nil
end

-- 在构建目录里定位可执行文件：
-- 1. 优先 <build_dir>/<项目名>（CMake 默认 target 名）
-- 2. 兜底：扫描目录下最新的可执行文件（跳过库文件与 CMakeFiles）
function M.find_binary(build_dir)
  if not build_dir or build_dir == "" then
    return nil
  end
  local by_name = build_dir .. "/" .. vim.fn.fnamemodify(vim.fn.fnamemodify(build_dir, ":h"), ":t")
  if vim.fn.isdirectory(by_name) == 0 and vim.fn.executable(by_name) == 1 then
    return by_name
  end
  local entries = vim.fn.glob(build_dir .. "/*", false, true)
  local newest, newest_time = nil, -1
  for _, entry in ipairs(entries) do
    local base = vim.fn.fnamemodify(entry, ":t")
    if vim.fn.isdirectory(entry) == 0 and vim.fn.executable(entry) == 1 then
      local ext = vim.fn.fnamemodify(base, ":e")
      if not SKIP_BINARY_EXT[ext] and not string.find(base, "^lib") then
        local t = vim.fn.getftime(entry)
        if t > newest_time then
          newest, newest_time = entry, t
        end
      end
    end
  end
  return newest
end

function M.project_root(build_dir)
  if not build_dir then
    return nil
  end
  return vim.fn.fnamemodify(build_dir, ":h")
end

return M
