-- Focused regression tests for the editor's modal and tree navigation keys.
-- Runs with plain Lua 5.4: no editor process, SDL, filesystem fixture or network.
package.path = "packages/editing/?.lua;packages/navigation/?.lua;" .. package.path

local function equal(actual, expected, label)
  if actual ~= expected then
    error(string.format("%s: expected %s, got %s",
      label, tostring(expected), tostring(actual)), 2)
  end
end

local function truthy(value, label)
  if not value then error(label .. ": expected a truthy value", 2) end
end

local selection = { line = 3, col = 1 }
local document = {
  lines = { "one", "two", "three", "four" },
  spans = {},
}
function document:get_selection()
  return self._line or selection.line, self._col or selection.col
end
function document:set_selection(line, col)
  self._line, self._col = line, col
  selection.line, selection.col = line, col
end
function document:has_selection() return false end

local view = { doc = document, vim_mode = "normal" }
local core = {
  active_view = view,
  command_view = {},
  docs = {},
}
function core.active_docview()
  if core.active_view == view then return view end
  return nil
end

local config = { vim_mode_enabled = true }
local keymap = {
  modkeys = { ctrl = false, alt = false, altgr = false, shift = false },
  added = {},
  removed = {},
}
function keymap.add(map)
  keymap.added[#keymap.added + 1] = map
end
function keymap.remove(map)
  keymap.removed[#keymap.removed + 1] = map
end

local commands = { registrations = {}, removed = {}, performed = {} }
function commands.perform(name)
  commands.performed[#commands.performed + 1] = name
end
function commands.add(guard, map)
  commands.registrations[#commands.registrations + 1] = {
    guard = guard,
    map = map,
  }
end
function commands.remove(names)
  commands.removed[#commands.removed + 1] = names
end

local mode = {
  NORMAL = "normal",
  INSERT = "insert",
  VISUAL = "visual",
  VISUAL_LINE = "visual_line",
}
function mode.get(target) return target.vim_mode or mode.NORMAL end
function mode.set(target, next_mode) target.vim_mode = next_mode end
function mode.is_visual(value)
  return value == mode.VISUAL or value == mode.VISUAL_LINE
end

local text = {}
function text.line_count(doc) return #doc.lines end
function text.clamp(doc, line)
  return math.max(1, math.min(#doc.lines, line))
end
function text.first_nonblank() return 1 end
function text.line_span(doc, line1, col1, line2, col2)
  local span = { line1, col1, line2, col2 }
  doc.spans[#doc.spans + 1] = span
  return span
end
function text.is_empty() return false end
function text.span(...) return { ... } end
function text.next(doc, line, col)
  return line, col + 1
end
function text.eol(doc, line) return #doc.lines[line] + 1 end
function text.motion_span(_, line1, col1, line2, col2)
  return { line1, col1, line2, col2 }
end

local operator_state = { last = nil }
local operators = {}
function operators.is_operator(char) return char == "d" end
function operators.apply(op, doc, target_view, span)
  operator_state.last = { op = op, span = span }
  return true, false
end
function operators.paste() end

local registry = {}
function registry.call_key() return false end
function registry.call_visual_key() return false end
function registry.call_gmap() return false end
function registry.wmap_get() return nil end

local exline = {}
function exline.open() end
function exline.history_prev() return false end
function exline.history_next() return false end

local objects = {}
function objects.find() return nil end

local now = 1
system = {
  get_time = function() return now end,
}
local function reset_state(line)
  selection.line = line or 3
  selection.col = 1
  document._line = nil
  document._col = nil
  document.spans = {}
  operator_state.last = nil
  view.vim_mode = mode.NORMAL
  core.active_view = view
  keymap.modkeys.shift = false
  keymap.modkeys.ctrl = false
  keymap.modkeys.alt = false
  keymap.modkeys.altgr = false
  now = now + 1
end

package.preload["core"] = function() return core end
package.preload["core.config"] = function() return config end
package.preload["core.input.command"] = function() return commands end
package.preload["core.input.keymap"] = function() return keymap end
package.preload["vim.registry"] = function() return registry end
package.preload["vim.ex.commandline"] = function() return exline end
package.preload["vim.vimode.mode"] = function() return mode end
package.preload["vim.vimode.text"] = function() return text end
package.preload["vim.vimode.textobjects"] = function() return objects end
package.preload["vim.vimode.operators"] = function() return operators end

local keys = require("vim.vimode.keys")

-- gg is a two-key sequence. It goes to the first line; a count selects a line.
reset_state(3)
truthy(keys.handle_key("g"), "first g")
truthy(keys.handle_key("g"), "second g")
equal(document:get_selection(), 1, "gg target")

reset_state(1)
truthy(keys.handle_key("3"), "count before gg")
truthy(keys.handle_key("g"), "counted first g")
truthy(keys.handle_key("g"), "counted second g")
equal(document:get_selection(), 3, "3gg target")

-- G is a complete motion and must not wait for another key.
reset_state(2)
keymap.modkeys.shift = true
truthy(keys.handle_key("g"), "Shift+G")
keymap.modkeys.shift = false
equal(document:get_selection(), 4, "G target")

reset_state(1)
truthy(keys.handle_key("3"), "count before G")
keymap.modkeys.shift = true
truthy(keys.handle_key("g"), "3G")
keymap.modkeys.shift = false
equal(document:get_selection(), 3, "3G target")

-- Operator-prefixed gg/G share the same motion tables. The pending state must
-- be captured before it is cleared, otherwise dgg reads pending.pre from nil.
reset_state(3)
truthy(keys.handle_key("d"), "d operator")
truthy(keys.handle_key("g"), "d followed by g")
truthy(keys.handle_key("g"), "dgg")
truthy(operator_state.last, "dgg applied")
equal(operator_state.last.op, "d", "dgg operator")
equal(operator_state.last.span[1], 3, "dgg start line")
equal(operator_state.last.span[3], 1, "dgg target line")

reset_state(2)
truthy(keys.handle_key("d"), "d operator for dG")
keymap.modkeys.shift = true
truthy(keys.handle_key("g"), "dG")
keymap.modkeys.shift = false
truthy(operator_state.last, "dG applied")
equal(operator_state.last.span[3], 4, "dG target line")

-- The tree receives h/j/k/l only through its own focus-scoped command map.
-- Document-focused Vim has already consumed those keys as text motions.
local tree_keymap = require("treeview.keymap")
tree_keymap.register()
local mapped = {}
for _, map in ipairs(keymap.added) do
  for key, command_name in pairs(map) do mapped[key] = command_name end
end
equal(mapped.h, "treeview:collapse-or-parent", "tree h")
equal(mapped.j, "treeview:select-next", "tree j")
equal(mapped.k, "treeview:select-previous", "tree k")
equal(mapped.l, "treeview:expand-or-child", "tree l")

package.preload["core.utils.common"] = function() return {} end
package.preload["treeview.cache"] = function() return {} end
package.preload["treeview.api"] = function()
  return { refresh_providers = {}, get_badge = function() return nil end }
end
package.preload["treeview.tree.operations"] = function() return {} end
package.preload["treeview.readonly"] = function() return { store = {} } end

local tree_commands = require("treeview.commands")
local calls = {}
local tree_view = {
  visible = true,
  move_cursor = function(_, dir) calls.move = dir end,
  collapse_or_go_to_parent = function() calls.h = true end,
  expand_or_go_to_first_child = function() calls.l = true end,
  open_cursor_item = function() calls.open = true end,
}
tree_commands.register(tree_view)

local focused
for _, registration in ipairs(commands.registrations) do
  if registration.guard and registration.map["treeview:select-next"] then
    focused = registration
    break
  end
end
truthy(focused, "focused tree command group")
core.active_view = view
equal(focused.guard(), false, "tree commands decline outside tree")
core.active_view = tree_view
equal(focused.guard(), true, "tree commands accept focused tree")
focused.map["treeview:select-next"]()
equal(calls.move, 1, "tree j command")
focused.map["treeview:select-previous"]()
equal(calls.move, -1, "tree k command")
focused.map["treeview:collapse-or-parent"]()
focused.map["treeview:expand-or-child"]()
equal(calls.h, true, "tree h command")
equal(calls.l, true, "tree l command")
tree_view.visible = false
equal(focused.guard(), false, "tree commands decline hidden tree")

tree_commands.unregister()
tree_keymap.unregister()
equal(#keymap.removed, 2, "tree keymap unregister")

print("input-key regression tests passed: gg, G, counts, dgg, dG and focused tree hjkl")
return true
