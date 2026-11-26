-- 右键「设置默认搜索引擎」：动态 boolean 字段 + labels，复选框由宿主表单渲染。
-- 语义：勾选部分引擎 → 其余写入取消名单；全选 / 一条不勾选 → 全部启用。

local engines = require("lib.engines")

local M = {}

local function fail(code, message_key, hint_key)
  error({
    code = code,
    message = ctx.t(message_key),
    hint = hint_key and ctx.t(hint_key) or nil,
  }, 0)
end

function M.configure()
  local all = engines.list(ctx.options)
  if #all == 0 then
    fail("A302_UNSUPPORTED", "error.no_engines")
  end

  local disabled = engines.disabled_set()
  local fields = {}
  local labels = {}
  local checked_count = 0
  for index, engine in ipairs(all) do
    local key = "e" .. index
    local checked = not disabled[engine.name]
    fields[key] = { type = "boolean", default = checked }
    -- 宿主表单直接显示动态字段名（e1/e2），labels 提供可读文本。
    labels[key] = index .. " " .. engine.name
    if checked then
      checked_count = checked_count + 1
    end
  end
  -- 键名 all 排序在最前，表单里呈现为顶部「全选」。
  fields.all = { type = "boolean", default = checked_count == #all }
  labels.all = ctx.t("form.defaults.select_all")

  local submitted, values = pcall(ctx.ui.form, {
    title = ctx.t("form.defaults.title"),
    fields = fields,
    labels = labels,
  })
  if not submitted then
    if type(values) == "table" and values.code == "A502_CANCELLED" then
      error(values, 0)
    end
    fail("A500_ACTION_FAILED", "error.form")
  end

  local selected = {}
  local select_all = type(values) == "table" and values.all == true
  if not select_all then
    for index, engine in ipairs(all) do
      if type(values) == "table" and values["e" .. index] == true then
        selected[#selected + 1] = engine.name
      end
    end
  end

  if select_all or #selected == 0 then
    -- 全选，或一条都不勾选：清空取消名单（全部启用）。
    if not engines.save_disabled(nil) then
      fail("A500_ACTION_FAILED", "error.store")
    end
    if select_all then
      ctx.notify(ctx.t("done.saved", #all))
      return { ok = true, enabled = #all }
    end
    ctx.notify(ctx.t("done.none_all"))
    return { ok = true, enabled = #all, none_selected = true }
  end

  local enabled_set = {}
  for _, name in ipairs(selected) do
    enabled_set[name] = true
  end
  local disabled_names = {}
  for _, engine in ipairs(all) do
    if not enabled_set[engine.name] then
      disabled_names[#disabled_names + 1] = engine.name
    end
  end
  if not engines.save_disabled(disabled_names) then
    fail("A500_ACTION_FAILED", "error.store")
  end
  ctx.notify(ctx.t("done.saved", #selected))
  return { ok = true, enabled = #selected, disabled = disabled_names }
end

return M
