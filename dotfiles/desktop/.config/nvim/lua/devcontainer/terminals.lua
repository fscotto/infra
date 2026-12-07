-- Terminal plumbing for the devcontainer module.
--
-- LazyVim already ships toggleterm, so container commands reuse it and fall back
-- to a plain split terminal when it is unavailable. Neovim inside the container
-- needs its own terminal window, so that path delegates to the session terminal
-- emulator or tmux instead of embedding the UI.
local M = {}

function M.spawn(command, opts)
  opts = opts or {}
  local ok, toggleterm = pcall(require, "toggleterm.terminal")
  if ok then
    local Terminal = toggleterm.Terminal:new({
      cmd = command,
      direction = opts.direction or "float",
      close_on_exit = false,
      auto_insert = true,
    })
    Terminal:toggle(opts.size)
    return
  end
  vim.cmd(opts.direction == "horizontal" and "botright split" or "botright vsplit")
  vim.fn.termopen(command)
  vim.cmd.startinsert()
end

-- Open a command in a separate terminal window and detach from it.
function M.detach(command)
  local argv
  -- TMUX/TMUX_PANE are inherited by the resident container, where tmux is usually
  -- absent: checking the variable alone hands crun a missing executable.
  if vim.env.TMUX and vim.env.TMUX_PANE and vim.fn.executable("tmux") == 1 then
    argv = { "tmux", "split-window", "-h", "-t", vim.env.TMUX_PANE, command }
  elseif vim.fn.executable("gnome-terminal") == 1 then
    argv = { "gnome-terminal", "--", "sh", "-lc", command }
  elseif vim.fn.executable("foot") == 1 then
    argv = { "foot", "sh", "-lc", command }
  elseif vim.fn.executable("kitty") == 1 then
    argv = { "kitty", "sh", "-lc", command }
  elseif vim.fn.executable("alacritty") == 1 then
    argv = { "alacritty", "-e", "sh", "-lc", command }
  else
    return false, "no supported terminal emulator found (tmux, gnome-terminal, foot, kitty, alacritty)"
  end
  if vim.fn.jobstart(argv, { detach = true }) <= 0 then
    return false, "failed to start " .. argv[1]
  end
  return true
end

return M
