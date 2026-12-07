-- 一键网搜：剪贴板 / 框选 OCR 取词 → 逐个用默认浏览器打开已启用的搜索页。
-- 不做 DOM 注入、不依赖浏览器扩展：每个引擎就是一条带 {关键词} 的 https 模板。

local defaults = require("lib.defaults")
local engines = require("lib.engines")
local query = require("lib.query")

local function fail(code, message_key, hint_key)
  error({
    code = code,
    message = ctx.t(message_key),
    hint = hint_key and ctx.t(hint_key) or nil,
  }, 0)
end

local function from_clipboard()
  local ok, text = pcall(ctx.clipboard.read, "text")
  if not ok then
    fail("A500_ACTION_FAILED", "error.clipboard")
  end
  return text
end

-- 按 y→x 还原阅读顺序；识别文字原样换行连接，不在这里合并成一行。
local function join_blocks(blocks)
  local items = {}
  for _, block in ipairs(blocks or {}) do
    if type(block) == "table" and type(block.text) == "string" and block.text ~= "" then
      local box = type(block.box) == "table" and block.box or {}
      items[#items + 1] = {
        text = block.text,
        x = tonumber(box.x) or 0,
        y = tonumber(box.y) or 0,
      }
    end
  end
  table.sort(items, function(a, b)
    if a.y ~= b.y then
      return a.y < b.y
    end
    return a.x < b.x
  end)
  local lines = {}
  for _, item in ipairs(items) do
    lines[#lines + 1] = item.text
  end
  return table.concat(lines, "\n")
end

-- OCR 分支只写剪贴板：不弹编辑窗口（ETW）、不打开面板、不注入前台应用。
local function from_ocr()
  local picked, grab = pcall(ctx.capture.pick_region, { hint = ctx.t("hint.select") })
  if not picked then
    if type(grab) == "table" and grab.code == "A502_CANCELLED" then
      error(grab, 0)
    end
    fail("A500_ACTION_FAILED", "error.capture")
  end
  local recognized, ocr = pcall(ctx.ocr.recognize, grab.asset, { min_score = 0.6 })
  if not recognized then
    fail("A500_ACTION_FAILED", "error.capture")
  end
  local text = join_blocks(ocr and ocr.blocks)
  if text == "" then
    fail("A101_NO_TEXT", "error.empty")
  end
  local written = pcall(ctx.clipboard.write, text, "text")
  if not written then
    fail("A500_ACTION_FAILED", "error.clipboard")
  end
  return text
end

function run(_ctx)
  -- 右键「设置默认搜索引擎」：同一次运行内分支，不新增入口文件。
  if ctx.trigger == "menu" and type(ctx.params) == "table" and ctx.params.menu == "defaults" then
    return defaults.configure()
  end

  local raw
  if ctx.options.ocr_first == true then
    raw = from_ocr()
  else
    raw = from_clipboard()
  end

  -- 没有文字也照常打开搜索页：空关键词直接开各引擎首页（用户明确要求），
  -- 不把「剪贴板没字」当失败——那样用户只觉得点了没反应。
  local text = query.normalize(raw, ctx.options.multi_line, ctx.options.max_query_chars)

  local list = engines.enabled(ctx.options)
  if #list == 0 then
    fail("A302_UNSUPPORTED", "error.no_engines")
  end

  local opened, failed, degraded = 0, {}, {}
  local first_error = nil
  local interval = tonumber(ctx.options.open_interval_ms) or 0
  for index, engine in ipairs(list) do
    local url, state = query.render(engine.url, text)
    if url then
      local ok, err = pcall(ctx.open_url, url)
      if ok then
        opened = opened + 1
        -- 没有占位符的站点只能打开首页，关键词已留在剪贴板。
        if state == "need_paste" then
          degraded[#degraded + 1] = engine.name
        end
      else
        failed[#failed + 1] = engine.name
        if first_error == nil and type(err) == "table" then
          first_error = err
        end
      end
    else
      failed[#failed + 1] = engine.name
    end
    -- ctx.sleep 计入脚本预算：16 个引擎 × 1000ms 仍在 20s 内。
    if interval > 0 and index < #list then
      ctx.sleep(interval)
    end
  end

  if opened == 0 and #failed > 0 then
    if type(first_error) == "table" and first_error.code == "A302_UNSUPPORTED" then
      fail("A302_UNSUPPORTED", "error.not_allowed", "hint.not_allowed")
    end
    fail("A418_OPEN_URL_FAILED", "error.open_failed", "hint.open_failed")
  end

  if #degraded > 0 then
    ctx.notify(ctx.t("done.summary_degraded", opened, #failed, #degraded))
  else
    ctx.notify(ctx.t("done.summary", opened, #failed))
  end
  -- 日志只记数量与引擎名，不记录 query 原文。
  ctx.log("info", "searched", {
    engines = #list,
    opened = opened,
    failed = #failed,
    degraded = #degraded,
  })
  -- 空 Lua 表会被序列化成 {}，所以空结果不放字段，避免出现 {} 而不是 []。
  local result = { ok = true, opened = opened }
  if #failed > 0 then
    result.failed = failed
  end
  if #degraded > 0 then
    result.degraded = degraded
  end
  return result
end
