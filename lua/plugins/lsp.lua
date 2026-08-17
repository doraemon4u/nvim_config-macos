return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        clangd = {
          cmd = {
            -- 优先 Homebrew LLVM（clang-tidy/格式化与 clang-format 同源）；无则回退 PATH（如 mason clangd）
            vim.fn.executable("/opt/homebrew/opt/llvm/bin/clangd") == 1
                and "/opt/homebrew/opt/llvm/bin/clangd"
              or "clangd",
            "--background-index",
            "--clang-tidy",
            "--completion-style=detailed",
            "--header-insertion=iwyu",
            "--fallback-style=llvm",
          },
        },
        -- 使用 cmake-language-server（mason 已安装）
        -- 禁用 extras.lang.cmake 默认的 neocmake，避免同一 buffer 双 LSP
        neocmake = { enabled = false },
        cmake = {
          cmd = {
            "cmake-language-server",
          },
        },
        -- 启动时按项目解析 Python 解释器（config/python_env.lua）；
        -- 未选择环境时返回 nil，保留 pyright 自身的 .venv 自动检测
        pyright = {
          settings = (function()
            local s = { python = {} }
            local interp = require("config.python_env").resolve_interpreter()
            if interp and interp ~= "python3" then
              s.python.pythonPath = interp
            end
            return s
          end)(),
        },
      },
    },
  },
}
