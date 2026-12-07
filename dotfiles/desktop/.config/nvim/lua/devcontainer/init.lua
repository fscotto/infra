-- Dev container commands modelled on the two supported workflows.
--
-- Default (host editor): Neovim stays on the host and the container provides the
-- project toolchain. Use :DCUp once, then :DCExec for builds, tests and one-off
-- commands, or :DCShell for an interactive shell.
--
-- Resident (opt-in): the project was generated with `devcontainer-gen --nvim`,
-- so Neovim and its configuration are available inside the container. :DCNvim
-- opens a Neovim session there in a separate terminal window.
local cli = require("devcontainer.cli")
local term = require("devcontainer.terminals")

local M = {}

local function notify(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = "devcontainer" })
end

-- Resolve the project root and the engine once per command.
local function target()
  local root = cli.root()
  if not root then
    notify("no devcontainer configuration above " .. vim.fn.getcwd(), vim.log.levels.ERROR)
    return nil
  end
  if not cli.engine() then
    notify("neither podman nor docker is on PATH", vim.log.levels.ERROR)
    return nil
  end
  return root
end

local function exec_argv(root, command)
  local argv = cli.argv("exec", root)
  vim.list_extend(argv, command)
  return argv
end

function M.up(opts)
  opts = opts or {}
  local root = target()
  if not root then
    return
  end
  local extra = opts.rebuild and { "--remove-existing-container" } or nil
  term.spawn(cli.command(cli.argv("up", root, extra)), { direction = "float" })
end

function M.exec(cmd, direction, size)
  local root = target()
  if not root then
    return
  end
  local function run(value)
    local argv = exec_argv(root, { vim.o.shell, "-lc", value })
    term.spawn(cli.command(argv), { direction = direction, size = size })
  end
  if cmd == nil or cmd == "" then
    vim.ui.input({ prompt = "Command in the dev container: " }, function(input)
      if input and input ~= "" then
        run(input)
      end
    end)
    return
  end
  run(cmd)
end

function M.shell(direction, size)
  local root = target()
  if not root then
    return
  end
  term.spawn(cli.command(exec_argv(root, { vim.o.shell, "-l" })), { direction = direction, size = size })
end

function M.nvim()
  local root = target()
  if not root then
    return
  end
  local ok, err = term.detach(cli.command(exec_argv(root, { "nvim", "." })))
  if not ok then
    notify(err, vim.log.levels.ERROR)
  end
end

function M.down()
  local root = target()
  if not root then
    return
  end
  local ids = cli.ids(root)
  if #ids == 0 then
    notify("no container found for " .. root)
    return
  end
  local argv = { cli.engine(), "rm", "-f" }
  vim.list_extend(argv, ids)
  term.spawn(cli.command(argv), { direction = "float" })
end

function M.logs()
  local root = target()
  if not root then
    return
  end
  local ids = cli.ids(root)
  if #ids == 0 then
    notify("no container found for " .. root)
    return
  end
  term.spawn(cli.command({ cli.engine(), "logs", "-f", ids[1] }), { direction = "float" })
end

function M.status()
  local root = target()
  if not root then
    return
  end
  local ids = cli.ids(root)
  if #ids == 0 then
    notify("no container found for " .. root)
    return
  end
  local out = vim.fn.systemlist({
    cli.engine(),
    "ps",
    "-a",
    "--filter",
    "id=" .. ids[1],
    "--format",
    "{{.ID}} {{.Names}} {{.Status}} {{.Image}}",
  })
  notify(root .. "\n" .. table.concat(out, "\n"))
end

function M.setup(opts)
  opts = opts or {}
  if opts.cli and opts.cli ~= "" then
    vim.g.devcontainer_cli = opts.cli
  end
  if opts.engine and opts.engine ~= "" then
    vim.g.devcontainer_engine = opts.engine
  end
  vim.api.nvim_create_user_command("DCUp", function()
    M.up()
  end, { desc = "Start the project dev container" })
  vim.api.nvim_create_user_command("DCRebuild", function()
    M.up({ rebuild = true })
  end, { desc = "Recreate the project dev container" })
  vim.api.nvim_create_user_command("DCExec", function(opts)
    M.exec(opts.args)
  end, { desc = "Run a command in the project dev container", nargs = "*", complete = "shellcmd" })
  vim.api.nvim_create_user_command("DCShell", function()
    M.shell()
  end, { desc = "Open a shell in the project dev container" })
  vim.api.nvim_create_user_command("DCNvim", function()
    M.nvim()
  end, { desc = "Open Neovim inside the project dev container" })
  vim.api.nvim_create_user_command("DCDown", function()
    M.down()
  end, { desc = "Remove the project dev container" })
  vim.api.nvim_create_user_command("DCLogs", function()
    M.logs()
  end, { desc = "Follow the project container logs" })
  vim.api.nvim_create_user_command("DCStatus", function()
    M.status()
  end, { desc = "Show the project container status" })
end

return M
