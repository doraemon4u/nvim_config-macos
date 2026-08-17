return {
  {
    "folke/snacks.nvim",
    opts = {
      picker = {
        sources = {
          explorer = {
            -- Snacks explorer 默认使用 sidebar 预设（左侧），
            -- 通过覆盖 layout.position 将其移到右侧。
            -- 参考 snacks.nvim 源码注释：
            --   lua/snacks/picker/config/sources.lua
            layout = { layout = { position = "right" } },
          },
        },
      },
    },
  },
}