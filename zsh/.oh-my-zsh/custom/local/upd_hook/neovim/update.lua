local lazy = assert(package.loaded.lazy, "LazyVim did not load its plugin manager")
local config = require("lazy.core.config")
local plugin = require("lazy.core.plugin")
local timeout = 300000

local function update_plugins()
  -- LazyVim's Tree-sitter build can start async downloads. The tools phase
  -- updates parsers after the plugin phase has exited, using the new plugin code.
  -- Skip this build task even when lazy.nvim reloads plugin specs mid-update.
  local build_task = require("lazy.manage.task.plugin").build
  local skip_build = build_task.skip
  build_task.skip = function(spec, opts)
    return spec.name == "nvim-treesitter" or skip_build(spec, opts)
  end

  print("Updating LazyVim and its plugins...")
  lazy.update({ wait = true, show = false })

  local failed = {}
  for _, spec in ipairs(lazy.plugins()) do
    if plugin.has_errors(spec) then
      failed[#failed + 1] = spec.name
    end
  end
  table.sort(failed)
  assert(#failed == 0, "Lazy plugin updates failed: " .. table.concat(failed, ", "))
end

local function update_parsers()
  if not config.plugins["nvim-treesitter"] then
    return
  end
  lazy.load({ plugins = { "nvim-treesitter" } })
  print("Updating installed Tree-sitter parsers...")
  local updated = require("nvim-treesitter").update(nil, { summary = true }):wait(timeout)
  assert(updated ~= false, "One or more parsers failed to update")
end

local function wait_for_mason(label, start)
  local done, success, detail
  start(function(ok, result)
    done, success, detail = true, ok, result
  end)
  assert(vim.wait(timeout, function()
    return done
  end, 50), label .. " timed out")
  assert(success, label .. " failed: " .. tostring(detail))
end

local function update_mason()
  if not config.plugins["mason.nvim"] then
    return
  end
  lazy.load({ plugins = { "mason.nvim" } })
  local registry = require("mason-registry")
  print("Updating the Mason registry...")
  wait_for_mason("Mason registry update", registry.update)

  -- Explicit versions in Mason Tool Installer take precedence over the registry.
  local pins = {}
  local installer = config.plugins["mason-tool-installer.nvim"]
  if installer then
    for _, entry in ipairs(plugin.values(installer, "opts", false).ensure_installed or {}) do
      if type(entry) == "table" and type(entry[1]) == "string" and entry.version then
        pins[entry[1]] = true
      end
    end
  end

  local failed = {}
  local names = registry.get_installed_package_names()
  table.sort(names)
  for _, name in ipairs(names) do
    if pins[name] or not registry.has_package(name) then
      print("Keeping Mason package " .. name .. " as installed")
    else
      local ok, err = pcall(function()
        local package = registry.get_package(name)
        local installed = package:get_installed_version()
        local latest = package:get_latest_version()
        if installed and latest ~= installed then
          local installed_version = vim.version.parse(installed)
          local latest_version = vim.version.parse(latest)
          if installed_version and latest_version and vim.version.gt(installed_version, latest_version) then
            return
          end
          print(("Updating Mason package %s from %s to %s..."):format(name, installed, latest))
          wait_for_mason(name, function(callback)
            package:install({ version = latest }, callback)
          end)
        end
      end)
      if not ok then
        failed[#failed + 1] = tostring(err)
      end
    end
  end
  assert(#failed == 0, table.concat(failed, "\n"))
end

if arg[1] == "plugins" then
  update_plugins()
elseif arg[1] == "tools" then
  -- Start in a new Neovim process so it loads the updated plugin code.
  local parsers_ok, parsers_error = pcall(update_parsers)
  local mason_ok, mason_error = pcall(update_mason)
  if not parsers_ok or not mason_ok then
    error(table.concat({ parsers_error or "", mason_error or "" }, "\n"))
  end
else
  error("Expected a Neovim update phase (plugins or tools)")
end
