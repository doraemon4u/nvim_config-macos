return {
  {
    "stevearc/conform.nvim",
    opts = {
      formatters_by_ft = {
        c = { "clang_format" },
        cpp = { "clang_format" },
        -- extras.lang.python 只配了 pyright/ruff LSP，没有格式化；补上（ruff 由 mason 提供）
        python = { "ruff_format" },
      },

      formatters = {
        clang_format = {
          -- 优先 Homebrew clang-format（与 homebrew clangd 同版本），无则回退 PATH
          command = vim.fn.executable("/opt/homebrew/opt/llvm/bin/clang-format") == 1
              and "/opt/homebrew/opt/llvm/bin/clang-format"
            or "clang-format",
        },
      },
    },
  },
}
