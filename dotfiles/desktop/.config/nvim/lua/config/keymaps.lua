-- Keymaps that are local to this configuration. LazyVim provides the rest.
local map = vim.keymap.set

map("n", "<Esc>", "<cmd>nohlsearch<CR>", { desc = "Clear search highlight" })
map("n", "<leader>qq", "<cmd>qa<CR>", { desc = "Quit all windows" })
map("t", "<Esc><Esc>", "<C-\\><C-n>", { desc = "Leave terminal mode" })

-- Edit and reload the managed configuration without leaving Neovim.
map("n", "<leader>fc", function()
  vim.cmd.edit(vim.fn.stdpath("config") .. "/init.lua")
end, { desc = "Open init.lua" })
map("n", "<leader>fr", "<cmd>source $MYVIMRC<CR>", { desc = "Reload init.lua" })
