return {
  {
    "mfussenegger/nvim-dap",
    -- 必须提供显式 config：否则 lazy.nvim 会调用不存在的 require("dap").setup()（nvim-dap 新版已移除 setup）
    -- F 键调试映射统一在 config/keymaps.lua 定义，此处只负责 adapter/配置/UI
    config = function()
      local dap = require("dap")
      local dapui = require("dapui")
      dapui.setup()

      -- extras.lang.clangd 注入的 codelldb adapter 使用 host="localhost"；
      -- 在 macOS 上 getaddrinfo("localhost") 优先返回 ::1 (IPv6)，
      -- 而 codelldb 只监听 IPv4 127.0.0.1 → 连接 IPv6 被拒 (ECONNREFUSED)。
      -- 强制走 IPv4 修复。
      if dap.adapters["codelldb"] then
        dap.adapters["codelldb"].host = "127.0.0.1"
      end

      -- debug 会话启动时自动弹出 UI 面板，结束/退出时自动关闭（类 CLion 调试窗口）
      dap.listeners.after.event_initialized["dapui"] = function()
        dapui.open()
      end
      dap.listeners.before.event_terminated["dapui"] = function()
        dapui.close()
      end
      dap.listeners.before.event_exited["dapui"] = function()
        dapui.close()
      end

      vim.keymap.set("n", "<leader>dt", function()
        dap.terminate()
      end, { desc = "DAP: Terminate" })
      vim.keymap.set("n", "<leader>du", function()
        dapui.toggle()
      end, { desc = "DAP: Toggle UI" })

      -- 启动时动态解析当前项目的构建目录与可执行文件，适配任意项目（大型多 target 也兜底扫描）
      local project = require("config.project")
      local function launch_program()
        local build_dir = project.find_build_dir()
        local binary = build_dir and project.find_binary(build_dir) or nil
        if not binary then
          vim.notify("未找到可执行文件，请先按 F1 编译", vim.log.levels.WARN)
        end
        return binary
      end
      local function launch_cwd()
        local build_dir = project.find_build_dir()
        return build_dir and project.project_root(build_dir) or vim.uv.cwd()
      end

      local codelldb_configs = {
        {
          type = "codelldb",
          request = "launch",
          name = "Launch project",
          program = launch_program,
          args = {},
          cwd = launch_cwd,
          stopOnEntry = false,
        },
        {
          type = "codelldb",
          request = "attach",
          name = "Attach to process",
          pid = require("dap.utils").pick_process,
          cwd = launch_cwd,
        },
      }
      dap.configurations.c = codelldb_configs
      dap.configurations.cpp = codelldb_configs
    end,
  },

  {
    "rcarriga/nvim-dap-ui",
    dependencies = {
      "nvim-neotest/nvim-nio",
      "mfussenegger/nvim-dap",
    },
  },

  {
    "mfussenegger/nvim-dap-python",
    -- 覆盖 extras.lang.python 的 setup("debugpy-adapter")：该命令不在 mason registry，无法安装；
    -- adapter 解释器由 config/python_env.lua 解析（专用 debugpy venv → conda base → python3），
    -- 调试目标解释器按项目选择（config/python_env.lua）。
    config = function()
      local dap = require("dap")
      local pyenv = require("config.python_env")
      require("dap-python").setup(pyenv.adapter_python())
      for _, cfg in ipairs(dap.configurations.python or {}) do
        if cfg.request == "launch" then
          cfg.pythonPath = function()
            local interp = pyenv.resolve_interpreter()
            pyenv.ensure_debugpy(interp)
            return interp
          end
        end
      end
    end,
  },
}
