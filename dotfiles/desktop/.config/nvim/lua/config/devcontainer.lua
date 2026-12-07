-- Register the devcontainer commands and their keymaps.
--
-- The default workflow keeps Neovim on the host (<leader>de, <leader>ds); the
-- resident workflow runs Neovim inside the container (<leader>dn) and needs a
-- project generated with `devcontainer-gen --nvim`.
require("devcontainer").setup()

local map = vim.keymap.set

map("n", "<leader>du", "<cmd>DCUp<cr>", { desc = "DevContainer: start" })
map("n", "<leader>dr", "<cmd>DCRebuild<cr>", { desc = "DevContainer: recreate" })
map("n", "<leader>de", "<cmd>DCExec<cr>", { desc = "DevContainer: run command" })
map("n", "<leader>ds", "<cmd>DCShell<cr>", { desc = "DevContainer: shell" })
map("n", "<leader>di", "<cmd>DCStatus<cr>", { desc = "DevContainer: status" })
map("n", "<leader>dl", "<cmd>DCLogs<cr>", { desc = "DevContainer: logs" })
map("n", "<leader>dd", "<cmd>DCDown<cr>", { desc = "DevContainer: remove" })
map("n", "<leader>dn", "<cmd>DCNvim<cr>", { desc = "DevContainer: Neovim inside container" })
