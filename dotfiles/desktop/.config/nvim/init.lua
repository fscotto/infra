-- Neovim entrypoint: LazyVim base plus this repository's devcontainer module.
-- The configuration is managed by the Ansible playbook (profile_desktop_gnome);
-- runtime state such as lazy-lock.json stays local and is not overwritten.

-- Set <space> as the leader key. It must happen before lazy.nvim loads plugins.
vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

-- A Nerd Font is deployed by the Fedora desktop profile.
vim.g.have_nerd_font = true

require("config.options")
require("config.keymaps")
require("config.autocmds")
require("config.lazy")
require("config.devcontainer")
