-- 关键词清洗与 URL 模板渲染：把用户文本变成浏览器可直接打开的 https 链接。
-- 纯函数、无 IO；动作不联网，也不读取页面内容。

local M = {}

-- RFC 3986 unreserved + encodeURIComponent 保留字符：只有这些不编码。
local UNRESERVED = {}
for char in string.gmatch("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()", ".") do
  UNRESERVED[char] = true
end

local PLACEHOLDER = "{关键词}"
local ALT_PLACEHOLDER = "{q}"
local URL_MAX_BYTES = 4096

function M.encode(text)
  local out = {}
  for index = 1, #text do
    local byte = string.byte(text, index)
    local char = string.char(byte)
    if UNRESERVED[char] then
      out[#out + 1] = char
    else
      out[#out + 1] = string.format("%%%02X", byte)
    end
  end
  return table.concat(out)
end

-- 按 UTF-8 码点截断；不切断多字节字符，非法序列原样返回交给宿主处理。
function M.truncate(text, max_chars)
  local limit = tonumber(max_chars) or 2000
  if limit < 1 then
    limit = 1
  end
  local length = utf8.len(text)
  if not length or length <= limit then
    return text
  end
  local offset = utf8.offset(text, limit + 1)
  if not offset then
    return text
  end
  return text:sub(1, offset - 1)
end

local function clean_line(line)
  -- 保留 \t 等空白，交给下面的 %s+ 折叠成一个空格。
  line = line:gsub("[%z\1-\8\11\12\14-\31\127]", "")
  line = line:gsub("%s+", " ")
  return line:match("^%s*(.-)%s*$") or ""
end

-- 去控制字符 → 按 multi_line 合并 → 去首尾空白 → UTF-8 安全截断。
function M.normalize(text, mode, max_chars)
  local lines = {}
  for raw in string.gmatch(type(text) == "string" and text or "", "[^\r\n]+") do
    local line = clean_line(raw)
    if line ~= "" then
      lines[#lines + 1] = line
    end
  end
  if #lines == 0 then
    return ""
  end
  local merged
  if mode == "first" then
    merged = lines[1]
  else
    merged = table.concat(lines, " ")
  end
  return M.truncate(merged, max_chars)
end

-- 宿主会再校验一次；这里先挡掉明显非法的模板，避免把无意义失败计成浏览器错误。
function M.is_https(url)
  if type(url) ~= "string" or #url == 0 or #url > URL_MAX_BYTES then
    return false
  end
  if not url:match("^https://") then
    return false
  end
  if url:find("%s") or url:find("%z") or url:find("\\", 1, true) then
    return false
  end
  local authority = url:sub(9):match("^[^/?#]*") or ""
  if authority == "" or authority:find("@", 1, true) then
    return false
  end
  return true
end

-- 返回 (url, state)：state = "direct" / "need_paste"；无法打开时返回 (nil, "invalid")。
-- 无占位符的模板降级为「打开首页 + 关键词留在剪贴板」，不模拟键盘输入。
function M.render(template, text)
  if type(template) ~= "string" then
    return nil, "invalid"
  end
  local url = template:match("^%s*(.-)%s*$") or ""
  if url == "" then
    return nil, "invalid"
  end
  local encoded = M.encode(text)
  local replaced = false
  if url:find(PLACEHOLDER, 1, true) then
    -- 函数式替换：encoded 里的 %XX 不会被 gsub 当成捕获引用。
    url = url:gsub(PLACEHOLDER, function()
      return encoded
    end)
    replaced = true
  end
  if url:find(ALT_PLACEHOLDER, 1, true) then
    url = url:gsub(ALT_PLACEHOLDER, function()
      return encoded
    end)
    replaced = true
  end
  if not M.is_https(url) then
    return nil, "invalid"
  end
  return url, replaced and "direct" or "need_paste"
end

return M
