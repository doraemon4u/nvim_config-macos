return {
  {
    "nvim-treesitter/nvim-treesitter",
    -- LazyVim 通过 opts_extend 将 ensure_installed 追加到核心列表，不会覆盖
    opts = {
      ensure_installed = {
        "c",
        "cpp",
        "cmake",
      },
    },
  },
}
