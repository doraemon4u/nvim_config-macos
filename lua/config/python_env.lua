local M = {}

local ENV_FILE = ".nvim-python-env"

local CONDA_ROOTS = {
  vim.env.CONDA_ROOT,
  vim.fn.expand("~/miniconda3"),
  vim.fn.expand("~/anaconda3"),
  vim.fn.expand("~/opt/anaconda3"),
  vim.fn.expand("~/opt/miniconda3"),
  "/opt/anaconda3",
  "/opt/miniconda3",
}

local function root_marker_exists(dir)
  for _, f in ipairs({ ".git", ".idea", ".vscode", "pyproject.toml", "setup.py", "requirements.txt", ENV_FILE }) do
    if vim.fn.filereadable(dir .. f) == 1 or vim.fn.isdirectory(dir .. f) == 1 then
      return true
    end
  end
  return false
end

function M.find_root(start)
  local dir = vim.fn.fnamemodify(start or vim.fn.getcwd(), ":p")
  while true do
    if root_marker_exists(dir) then
      return dir
    end
    local parent = vim.fn.fnamemodify(dir, ":h")
    if parent == dir then
      return nil
    end
    dir = parent
  end
end

-- 无 conda 命令时兜底扫描常见安装根目录下的 envs/
local function scan_conda_roots()
  local envs = {}
  for _, root in ipairs(CONDA_ROOTS) do
    if root and root ~= "" and vim.fn.isdirectory(root .. "/envs") == 1 then
      for _, env_dir in ipairs(vim.fn.glob(root .. "/envs/*", false, true)) do
        local py = env_dir .. "/bin/python"
        if vim.fn.executable(py) == 1 then
          envs[vim.fn.fnamemodify(env_dir, ":t")] = py
        end
      end
      if vim.fn.executable(root .. "/bin/python") == 1 then
        envs.base = envs.base or root .. "/bin/python"
      end
    end
  end
  return envs
end

local function conda_env_list()
  if vim.fn.executable("conda") ~= 1 then
    return nil
  end
  local ok, out = pcall(vim.fn.system, "conda env list --json")
  if not ok or vim.v.shell_error ~= 0 then
    return nil
  end
  local ok2, parsed = pcall(vim.json.decode, out)
  if not ok2 or not parsed or not parsed.envs then
    return nil
  end
  local envs = {}
  for _, path in ipairs(parsed.envs) do
    local parent = vim.fn.fnamemodify(path, ":h")
    local name = parent:match("envs$") and vim.fn.fnamemodify(path, ":t") or "base"
    local py = path .. "/bin/python"
    if vim.fn.executable(py) == 1 then
      envs[name] = py
    end
  end
  return envs
end

function M.envs()
  return conda_env_list() or scan_conda_roots()
end

function M.interpreter_for(name)
  if not name or name == "" then
    return nil
  end
  if name:sub(1, 1) == "/" then
    return vim.fn.executable(name) == 1 and name or nil
  end
  return M.envs()[name]
end

-- 解析当前项目应使用的解释器：选择文件 > 项目 .venv > 已激活的 conda 环境 > python3
function M.resolve_interpreter()
  local root = M.find_root()
  if root then
    local sel = root .. ENV_FILE
    if vim.fn.filereadable(sel) == 1 then
      local name = vim.fn.trim(vim.fn.readfile(sel)[1] or "")
      local py = M.interpreter_for(name)
      if py then
        return py
      end
    end
    for _, venv in ipairs({ ".venv", "venv" }) do
      local py = root .. "/" .. venv .. "/bin/python"
      if vim.fn.executable(py) == 1 then
        return py
      end
    end
  end
  if vim.env.CONDA_PREFIX and vim.fn.executable(vim.env.CONDA_PREFIX .. "/bin/python") == 1 then
    return vim.env.CONDA_PREFIX .. "/bin/python"
  end
  return "python3"
end

-- adapter 解释器（运行 debugpy adapter 进程）：优先专用 debugpy venv，其次 conda base，最后 python3
function M.adapter_python()
  local venv = vim.fn.expand("~/.venvs/debugpy/bin/python")
  if vim.fn.executable(venv) == 1 then
    M.ensure_debugpy(venv)
    return venv
  end
  local base = M.envs().base
  if base and vim.fn.executable(base) == 1 then
    M.ensure_debugpy(base)
    return base
  end
  M.ensure_debugpy("python3")
  return "python3"
end

-- 调试目标解释器必须能 import debugpy（adapter 注入需要）；缺失则异步 pip 安装
local debugpy_done = {}

function M.ensure_debugpy(interp)
  if debugpy_done[interp] then
    return true
  end
  vim.fn.system({ interp, "-c", "import debugpy" })
  if vim.v.shell_error == 0 then
    debugpy_done[interp] = true
    return true
  end
  vim.notify("正在为 " .. interp .. " 安装 debugpy（调试必需）", vim.log.levels.INFO)
  vim.fn.jobstart({ interp, "-m", "pip", "install", "debugpy" }, {
    on_exit = function(_, code)
      debugpy_done[interp] = code == 0
      vim.notify(
        code == 0 and "debugpy 安装完成: " .. interp
          or "debugpy 安装失败（退出码 " .. code .. "）: " .. interp,
        code == 0 and vim.log.levels.INFO or vim.log.levels.ERROR
      )
    end,
  })
  return false
end

function M.selected_name()
  local root = M.find_root()
  if not root then
    return nil
  end
  local sel = root .. ENV_FILE
  if vim.fn.filereadable(sel) ~= 1 then
    return nil
  end
  return vim.fn.trim(vim.fn.readfile(sel)[1] or "")
end

function M.set_selected(name)
  local root = M.find_root()
  if not root then
    vim.notify("未找到项目根，无法保存环境选择", vim.log.levels.WARN)
    return false
  end
  if name ~= "base" and not M.interpreter_for(name) then
    vim.notify("conda 环境中不存在: " .. name, vim.log.levels.WARN)
    return false
  end
  vim.fn.writefile({ name }, root .. ENV_FILE)
  vim.notify("项目 Python 环境: " .. name, vim.log.levels.INFO)
  if #vim.lsp.get_clients({ name = "pyright" }) > 0 then
    pcall(vim.cmd, "LspRestart pyright")
    vim.notify("pyright 已重启以应用新环境", vim.log.levels.INFO)
  end
  return true
end

function M.clear()
  local root = M.find_root()
  if not root then
    return
  end
  local sel = root .. ENV_FILE
  if vim.fn.filereadable(sel) == 1 then
    vim.fn.delete(sel)
    vim.notify("已清除项目 Python 环境选择", vim.log.levels.INFO)
  end
end

function M.select()
  local items = {}
  for name, py in pairs(M.envs()) do
    table.insert(items, { name = name, py = py })
  end
  table.sort(items, function(a, b)
    return a.name < b.name
  end)
  local current = M.selected_name()
  vim.ui.select(items, {
    prompt = "选择项目 Python 环境" .. (current and ("（当前: " .. current .. "）") or ""),
    format_item = function(item)
      return item.name .. "  (" .. item.py .. ")"
    end,
  }, function(choice)
    if choice then
      M.set_selected(choice.name)
    end
  end)
end

return M
