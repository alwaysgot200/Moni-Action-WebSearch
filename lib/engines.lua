-- 引擎清单：包内默认 9 条与用户配置合并，维护「显式取消勾选」名单。
-- 名单存取消项而不是启用项：新增/改名引擎默认启用，不会因旧名单神秘消失。

local query = require("lib.query")

local M = {}

M.DEFAULTS = {
  { name = "秘塔", kind = "ai", url = "https://metaso.cn/?q={关键词}" },
  { name = "千问", kind = "ai", url = "https://www.qianwen.com/?q={关键词}" },
  { name = "元宝 AI 搜索", kind = "ai", url = "https://so.qq.com/iaimode/search?query={关键词}" },
  { name = "搜盘", kind = "url", url = "https://www.wangpansousuo.com/s/{关键词}.html" },
  { name = "海搜", kind = "url", url = "https://haisou.cc/?q={关键词}" },
  { name = "云搜", kind = "url", url = "https://dash.yunso.net/index/user/s?wd={关键词}" },
  { name = "百度搜索", kind = "url", url = "https://www.baidu.com/s?wd={关键词}" },
  { name = "搜狗微信", kind = "url", url = "https://weixin.sogou.com/weixin?type=2&query={关键词}" },
  { name = "头条搜索", kind = "url", url = "https://so.toutiao.com/search?dvpf=pc&source=input&keyword={关键词}&page_num=0&pd=synthesis" },
}

local DISABLED_KEY = "engines.disabled"

local function as_text(value)
  if type(value) == "string" then
    return value
  end
  return ""
end

local function clean_name(value)
  local text = as_text(value):gsub("[%z\1-\31\127]", "")
  text = text:match("^%s*(.-)%s*$") or ""
  return query.truncate(text, 512)
end

-- 用户把默认行全删了（或配置损坏）时回到包内默认，保证永远有引擎可打开。
local function defaults()
  local list = {}
  for _, row in ipairs(M.DEFAULTS) do
    list[#list + 1] = { name = row.name, kind = row.kind, url = row.url }
  end
  return list
end

function M.list(options)
  local rows = type(options) == "table" and options.engines or nil
  local source = type(rows) == "table" and rows or nil
  if source == nil or #source == 0 then
    return defaults()
  end
  local list = {}
  local seen = {}
  for _, row in ipairs(source) do
    if type(row) == "table" then
      local name = clean_name(row.name)
      -- 名称是「默认引擎勾选」与取消名单的唯一键：为空或重复的行直接跳过。
      if name ~= "" and not seen[name] then
        seen[name] = true
        list[#list + 1] = {
          name = name,
          kind = row.kind == "ai" and "ai" or "url",
          url = as_text(row.url):match("^%s*(.-)%s*$") or "",
        }
      end
    end
  end
  if #list == 0 then
    return defaults()
  end
  return list
end

function M.disabled_set()
  local ok, raw = pcall(ctx.store.get, DISABLED_KEY)
  if not ok or type(raw) ~= "string" or raw == "" then
    return {}
  end
  local decoded_ok, decoded = pcall(ctx.json.decode, raw)
  if not decoded_ok or type(decoded) ~= "table" then
    return {}
  end
  local set = {}
  for _, name in ipairs(decoded) do
    if type(name) == "string" and name ~= "" then
      set[name] = true
    end
  end
  return set
end

function M.enabled(options)
  local all = M.list(options)
  local disabled = M.disabled_set()
  local enabled = {}
  for _, engine in ipairs(all) do
    if not disabled[engine.name] then
      enabled[#enabled + 1] = engine
    end
  end
  -- 全不勾选（或旧配置覆盖了全部引擎）= 全部启用。
  if #enabled == 0 then
    return all
  end
  return enabled
end

function M.save_disabled(names)
  if type(names) ~= "table" or #names == 0 then
    return pcall(ctx.store.remove, DISABLED_KEY)
  end
  local encoded_ok, encoded = pcall(ctx.json.encode, names)
  if not encoded_ok then
    return false
  end
  return pcall(ctx.store.set, DISABLED_KEY, encoded)
end

return M
