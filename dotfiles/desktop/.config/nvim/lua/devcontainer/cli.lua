-- Thin, explicit wrapper around the official Dev Container CLI.
--
-- Nothing here parses devcontainer.json, so both JSON and JSONC files generated
-- by this repository or by VS Code work unchanged. The engine is always passed
-- explicitly because the CLI has neither a configuration file nor an environment
-- variable for it, and some hosts run Podman without Docker.
local M = {}

-- Overrides, usable from init.lua or a local, unmanaged file:
--   vim.g.devcontainer_cli    = "devcontainer"
--   vim.g.devcontainer_engine = "podman"
local default_cli = "devcontainer"

-- Walk up from the current directory to the nearest devcontainer configuration.
function M.root()
  local dir = vim.fn.getcwd()
  while dir ~= "" do
    for _, candidate in ipairs({ "/.devcontainer/devcontainer.json", "/devcontainer.json" }) do
      if vim.fn.filereadable(dir .. candidate) == 1 then
        return dir
      end
    end
    local parent = vim.fn.fnamemodify(dir, ":h")
    if parent == dir then
      return nil
    end
    dir = parent
  end
  return nil
end

function M.engine()
  if vim.g.devcontainer_engine and vim.g.devcontainer_engine ~= "" then
    return vim.g.devcontainer_engine
  end
  if vim.fn.executable("podman") == 1 then
    return "podman"
  end
  if vim.fn.executable("docker") == 1 then
    return "docker"
  end
  return nil
end

function M.cli()
  if vim.g.devcontainer_cli and vim.g.devcontainer_cli ~= "" then
    return vim.g.devcontainer_cli
  end
  return default_cli
end

-- argv for `devcontainer <action> --workspace-folder <root> --docker-path <engine>`
function M.argv(action, root, extra)
  local argv = { M.cli(), action, "--workspace-folder", root }
  local engine = M.engine()
  if engine then
    vim.list_extend(argv, { "--docker-path", engine })
  end
  if extra then
    vim.list_extend(argv, extra)
  end
  return argv
end

-- Same argv, quoted once so it can be handed to a shell or a terminal.
function M.command(argv)
  return table.concat(vim.tbl_map(vim.fn.shellescape, argv), " ")
end

-- Container ids of the project, queried through the engine that owns them.
-- Both labels are checked because the CLI changed the label it writes.
function M.ids(root)
  local engine = M.engine()
  if not engine then
    return {}
  end
  local filters = {
    "label=devcontainer.local_folder=" .. root,
    "label=devcontainer.config_file=" .. root .. "/.devcontainer/devcontainer.json",
  }
  local ids = {}
  for _, filter in ipairs(filters) do
    local out = vim.fn.systemlist({ engine, "ps", "-q", "-a", "--filter", filter })
    if vim.v.shell_error ~= 0 then
      error("failed to query " .. engine .. ": " .. table.concat(out, " "))
    end
    for _, id in ipairs(out) do
      if id ~= "" and not vim.tbl_contains(ids, id) then
        table.insert(ids, id)
      end
    end
  end
  return ids
end

return M
