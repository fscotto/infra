-- Small, runtime-independent autocommands.
local augroup = vim.api.nvim_create_augroup("user_config", { clear = true })

vim.api.nvim_create_autocmd("TextYankPost", {
  group = augroup,
  desc = "Briefly highlight yanked text",
  callback = function()
    vim.hl.on_yank({ timeout = 200 })
  end,
})

vim.api.nvim_create_autocmd("VimResized", {
  group = augroup,
  desc = "Keep splits even when the window is resized",
  command = "tabdo wincmd =",
})
