-- Editor options. The container branch only changes behaviour that depends on
-- the runtime: clipboard access and writable state locations. Everything else
-- is identical on the host and inside a dev container.
local opt = vim.opt

opt.number = true
opt.relativenumber = true
opt.mouse = "a"
opt.showmode = false
opt.breakindent = true
opt.undofile = true
opt.ignorecase = true
opt.smartcase = true
opt.signcolumn = "yes"
opt.updatetime = 250
opt.timeoutlen = 300
opt.splitright = true
opt.splitbelow = true
opt.inccommand = "split"
opt.cursorline = true
opt.scrolloff = 10
opt.confirm = true

-- Detect the devcontainer runtimes that do not set DEVCONTAINER: VS Code sets
-- REMOTE_CONTAINERS, Podman and Docker leave their marker files behind.
local function in_container()
  -- The distrobox development box shares the desktop session, clipboard included.
  if vim.env.DISTROBOX_ENTER_PATH then
    return false
  end
  if vim.env.DEVCONTAINER == "1" or vim.env.REMOTE_CONTAINERS or vim.env.CODESPACES then
    return true
  end
  if vim.fn.filereadable("/.dockerenv") == 1 then
    return true
  end
  return vim.fn.filereadable("/run/.containerenv") == 1
end

vim.g.in_devcontainer = in_container()

if vim.g.in_devcontainer then
  -- The host terminal owns the system clipboard, so both registers tunnel
  -- through OSC 52 instead of looking for a missing X or Wayland provider.
  -- The module is a runtime submodule, loaded explicitly on Neovim 0.12.
  local osc52 = require("vim.ui.clipboard.osc52")
  vim.g.clipboard = {
    name = "OSC 52",
    copy = { ["+"] = osc52.copy("+"), ["*"] = osc52.copy("*") },
    paste = { ["+"] = osc52.paste("+"), ["*"] = osc52.paste("*") },
  }
  opt.clipboard = "unnamedplus"
  opt.undodir = { vim.fn.stdpath("state") .. "/undo" }
end
