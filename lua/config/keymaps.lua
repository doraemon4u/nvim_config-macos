-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

local dap = require("dap")
local project = require("config.project")
local pyenv = require("config.python_env")

-- 调试 F 键（统一在此定义；dap.lua 只负责 adapter/配置/UI，避免重复与语义冲突）
vim.keymap.set("n", "<F5>", function()
  dap.continue()
end, { desc = "DAP: Run/Continue" })
vim.keymap.set("n", "<F9>", function()
  dap.toggle_breakpoint()
end, { desc = "DAP: Toggle Breakpoint" })
vim.keymap.set("n", "<F10>", function()
  dap.step_over()
end, { desc = "DAP: Step Over" })
vim.keymap.set("n", "<F11>", function()
  dap.step_into()
end, { desc = "DAP: Step Into" })
vim.keymap.set("n", "<F12>", function()
  dap.step_out()
end, { desc = "DAP: Step Out" })
vim.keymap.set("n", "<S-F5>", function()
  dap.restart()
end, { desc = "DAP: Restart" })

-- 编译 / 清除编译缓存 / 直接运行（类 CLion Build/Clean/Run），共享浮动终端输出
-- cmd 为 table 时 termopen 直接 exec（绕过 shell，交互程序 stdin 直达 pty）；
-- cmd 为 string 时走 shell（复合命令如 cmake --build ... && exec ... 必需）
local function open_floating_term(cmd, cwd, opts)
  local buf = vim.api.nvim_create_buf(false, false)
  local width = math.min(120, vim.o.columns - 8)
  local height = math.min(20, vim.o.lines - 8)
  -- 先声明 win 再定义闭包，避免 on_exit 捕获到全局 nil；随后先 termopen 再开窗
  local win
  -- 必须先 termopen 再开窗：terminal buffer 的窗口被 enter 时才会自动进入终端 insert 模式，
  -- 反过来（先开窗后 termopen）会停在 Normal 模式，键盘输入/粘贴/回车全部落在 nvim 层
  vim.fn.termopen(cmd, {
    cwd = cwd,
    on_exit = function(_, code)
      if opts.on_exit then
        opts.on_exit(code)
      end
      if opts.close_on_exit then
        pcall(vim.api.nvim_win_close, win, true)
      end
    end,
  })
  win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    row = math.max(1, math.floor((vim.o.lines - height) / 2)),
    col = math.max(1, math.floor((vim.o.columns - width) / 2)),
    width = width,
    height = height,
    style = "minimal",
    border = "rounded",
  })
  -- 兜底：确保进入终端 insert 模式（键盘输入直达进程）
  vim.schedule(function()
    if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == buf then
      pcall(vim.cmd, "startinsert")
    end
  end)
  -- 不做 Esc 吞键映射：交互程序（input()/TUI）的 Esc 必须发给进程；
  -- 退出终端模式请用默认 <C-\><C-n>，避免误触 Esc 切到 Normal 导致输入/回车不再送达进程
end

local function run_build(clean)
  local build_dir = project.find_build_dir()
  if not build_dir then
    vim.notify("未找到 CMake 构建目录（需含 CMakeCache.txt）", vim.log.levels.WARN)
    return
  end
  local args = clean
      and { "cmake", "--build", build_dir, "--target", "clean" }
      or { "cmake", "--build", build_dir, "-j" }
  open_floating_term(table.concat(vim.fn.map(args, "shellescape(v:val)"), " "), project.project_root(build_dir), {
    close_on_exit = true,
    on_exit = function(code)
      if code == 0 then
        vim.notify((clean and "清理完成" or "编译完成") .. " (" .. build_dir .. ")", vim.log.levels.INFO)
      else
        vim.notify("构建失败，退出码 " .. code, vim.log.levels.ERROR)
      end
    end,
  })
end

local function run_program()
  local build_dir = project.find_build_dir()
  if not build_dir then
    vim.notify("未找到 CMake 构建目录（需含 CMakeCache.txt）", vim.log.levels.WARN)
    return
  end
  local binary = project.find_binary(build_dir)
  if not binary then
    vim.notify("未找到可执行文件，请先按 F1 编译", vim.log.levels.WARN)
    return
  end
  local cmd = "cmake --build " .. vim.fn.shellescape(build_dir) .. " -j && exec " .. vim.fn.shellescape(binary)
  open_floating_term(cmd, project.project_root(build_dir), {
    close_on_exit = false,
    on_exit = function(code)
      vim.notify("运行结束，退出码 " .. code, vim.log.levels.INFO)
    end,
  })
end

vim.keymap.set("n", "<F1>", function()
  run_build(false)
end, { desc = "Build CMake project" })

vim.keymap.set("n", "<F2>", function()
  run_build(true)
end, { desc = "Clean CMake build cache" })

vim.keymap.set("n", "<F3>", function()
  run_program()
end, { desc = "Run project (build + run)" })

vim.api.nvim_create_user_command("Build", function()
  run_build(false)
end, { desc = "Build CMake project" })

vim.api.nvim_create_user_command("Clean", function()
  run_build(true)
end, { desc = "Clean CMake build cache" })

vim.api.nvim_create_user_command("Run", function()
  run_program()
end, { desc = "Build and run CMake project" })

-- Python：按项目选择 conda 环境（写入项目根 .nvim-python-env，dap/pythonPath 自动跟随）
vim.keymap.set("n", "<leader>pE", function()
  pyenv.select()
end, { desc = "Python: Select project env (conda)" })

-- Python：用当前项目环境直接运行文件（浮动终端，窗口保持打开）
-- list 形式直接 exec（不经 shell），-u 无缓冲保证 print 实时显示；交互 stdin 直达 pty
vim.keymap.set("n", "<leader>pR", function()
  local file = vim.fn.expand("%:p")
  if vim.bo.filetype ~= "python" or file == "" then
    vim.notify("仅在 Python 文件中运行（<leader>pR）", vim.log.levels.WARN)
    return
  end
  local interp = pyenv.resolve_interpreter()
  -- cwd 设为脚本所在目录：脚本内的相对路径（如 downloads/）与用户预期一致，不受 nvim 启动目录影响
  open_floating_term({ interp, "-u", file }, vim.fn.fnamemodify(file, ":h"), {
    close_on_exit = false,
    on_exit = function(code)
      vim.notify("运行结束，退出码 " .. code, vim.log.levels.INFO)
    end,
  })
end, { desc = "Python: Run current file" })

vim.api.nvim_create_user_command("PyEnv", function(opts)
  if opts.args ~= "" then
    pyenv.set_selected(opts.args)
  else
    pyenv.select()
  end
end, { desc = "Select project Python env (conda)", nargs = "?" })

vim.api.nvim_create_user_command("PyEnvClear", function()
  pyenv.clear()
end, { desc = "Clear project Python env selection" })
