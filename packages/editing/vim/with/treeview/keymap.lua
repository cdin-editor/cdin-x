-- Normal-mode navigation for the optional treeview integration.
--
-- Vim owns h/j/k/l while a document view is active. When the file tree owns
-- focus, there is no document motion to perform, so this with-entry delegates
-- those same keys to the treeview's focused commands. Keeping the map here
-- means vim core does not depend on treeview and the bindings disappear when
-- either package leaves.
local command = require "core.input.command"
local registry = require "vim.registry"

local M = {}

local KEYS = {
  h = function()
    return command.perform("treeview:collapse-or-parent")
  end,
  j = function()
    return command.perform("treeview:select-next")
  end,
  k = function()
    return command.perform("treeview:select-previous")
  end,
  l = function()
    return command.perform("treeview:expand-or-child")
  end,
}

function M.register()
  registry.register_key(KEYS)
end

function M.unregister()
  registry.unregister_key(KEYS)
end

return M
