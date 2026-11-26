# Moni-Action-WebSearch

在 Moni 里一键网搜：复制文字（或框选 OCR）后单击动作，用默认浏览器同时打开多个搜索引擎的结果页。

- 平台：Windows / macOS / Linux（`arch: ["any"]`）；适用于所有应用（`applies_to: []`）。
- 纯 Lua 5.4 动作，无随包二进制、无网络请求；包体约 20–40KB。
- 不依赖浏览器扩展、不做 DOM 注入；每个引擎就是一条带 `{关键词}` 的 https 地址模板。

## 工作方式

1. 取词：默认读取剪贴板；勾选「触发 OCR 框选」后先全屏框选并识别，识别文字**只写入剪贴板**并直接用于搜索（不弹编辑窗口、不注入前台应用）；
2. 清洗：去控制字符 → 多行按设置合并（`all` 空格连接 / `first` 只取第一行）→ 去首尾空白 → UTF-8 安全截断；
3. 渲染：把关键词按 `encodeURIComponent` 规则做百分号编码，替换模板里的 `{关键词}`（兼容 `{q}`）；
4. 打开：逐个调用 `ctx.open_url`，用系统默认浏览器打开；引擎之间默认间隔 120ms，避免一次弹出过多标签；
5. 汇总：通知「已打开 N 个，M 个失败」；单个引擎失败不影响其余引擎，全部失败返回 `A418_OPEN_URL_FAILED`。

## 默认搜索引擎（9 个，全部启用）

| # | 名称 | 类型 | URL 模板 |
| --- | --- | --- | --- |
| 1 | 秘塔 | ai | `https://metaso.cn/?q={关键词}` |
| 2 | 千问 | ai | `https://www.qianwen.com/?q={关键词}` |
| 3 | 元宝 AI 搜索 | ai | `https://so.qq.com/iaimode/search?query={关键词}` |
| 4 | 搜盘 | url | `https://www.wangpansousuo.com/s/{关键词}.html` |
| 5 | 海搜 | url | `https://haisou.cc/?q={关键词}` |
| 6 | 云搜 | url | `https://dash.yunso.net/index/user/s?wd={关键词}` |
| 7 | 百度搜索 | url | `https://www.baidu.com/s?wd={关键词}` |
| 8 | 搜狗微信 | url | `https://weixin.sogou.com/weixin?type=2&query={关键词}` |
| 9 | 头条搜索 | url | `https://so.toutiao.com/search?dvpf=pc&source=input&keyword={关键词}&page_num=0&pd=synthesis` |

`kind` 只用于分组提示，传统引擎与 AI 引擎的运行机制完全相同。

## 设置默认搜索引擎

动作格右键 →「设置默认搜索引擎」：每个引擎一个复选框，顶部「全选」（默认不勾选）。

- 只勾选部分引擎 → 未勾选的写入「取消名单」，下次运行只打开勾选项；
- 勾选「全选」→ 清空取消名单（全部启用，忽略上方逐项勾选）；
- **一条都不勾选 = 全部启用**（不会出现零引擎）；
- 存的是「取消名单」而不是「启用名单」：新增/改名引擎默认启用，不会因旧配置神秘消失。

## 新增一个搜索引擎

1. 用浏览器打开目标站点，免登录搜索一个词；
2. 复制地址栏 URL；
3. 把 URL 里的关键词替换成 `{关键词}`（或 `{q}`）；
4. 在「动作设置 → 搜索引擎」新增一行：名称、类型（`url` / `ai`）、URL 模板；
5. 保存即可。新增站点若是 https 公网域名，会自动加入打开白名单（`open.allow_option`），无需改 `action.json`。

如果站点地址栏里没有关键词（只用 POST 或前端状态），说明它不提供免登录 URL 搜索：此时模板里不含占位符，动作只打开首页，并提示「关键词已复制，请粘贴后回车」。

## 设置项

| 选项 | 默认 | 说明 |
| --- | --- | --- |
| 触发 OCR 框选 | 关 | 单击时先全屏框选识别，结果只写剪贴板 |
| 多行处理 | `all` | `all` 空格合并 / `first` 只取第一行 |
| 打开间隔（毫秒） | 120 | 0–1000，逐个打开标签之间的等待 |
| 关键词最大长度 | 2000 | 64–8000，按 UTF-8 码点截断 |
| 搜索引擎列表 | 9 条默认 | 最多 16 行；名称唯一 |

## 权限

`clipboard.read`、`clipboard.write`、`screen.capture`、`ocr.run`、`ui.form`、`store`、`open.url`、`notify`。

无 `net.fetch`、无 `process.spawn`、无 `input.inject`：动作不联网、不启动任何程序、不模拟键鼠。

## 错误码

| 码 | 含义 |
| --- | --- |
| `A101_NO_TEXT` | 没有可搜索的文字（剪贴板/OCR 为空） |
| `A302_UNSUPPORTED` | 引擎列表为空、URL 模板非法，或域名不在打开白名单 |
| `A418_OPEN_URL_FAILED` | 默认浏览器打开失败（全部引擎都失败） |
| `A500_ACTION_FAILED` | 剪贴板、框选、OCR、表单或保存失败 |
| `A502_CANCELLED` | 用户取消框选或表单 |

## 隐私与体积

- 关键词只在本机内存里编码后交给默认浏览器，不上传、不写日志原文（日志只记引擎数与成功/失败数）；
- OCR 分支复用宿主全屏冻结框选，识别文字只写剪贴板，不保存图片；
- 无二进制、无新依赖，动作包 < 100KB。

## 开发与测试

需要 RustMoni 仓库里的 `moni-actions-devtools`（随发行包分发）：

```bash
# 静态校验（清单/入口/语言包/打开白名单/菜单）
moni-actions-devtools check .

# 逐个重放 fixtures（剪贴板、OCR、默认全开、取消名单、降级、非法模板、全失败、{q} 别名、
# 默认引擎表单的部分勾选/全不勾选/全选优先/取消）
node tests/run-fixtures.mjs --devtools /path/to/moni-actions-devtools

# 清单与语言包一致性
node --test tests/manifest.test.mjs
```

`run-fixtures.mjs` 会把 `expect.ok === false` 的用例（`A101_NO_TEXT`、`A418_OPEN_URL_FAILED`、`A502_CANCELLED`）
按「预期失败」处理：devtools 先校验 expect，再因动作失败退出 1，两者都满足才算通过。

「设置默认搜索引擎」的表单由 `fixtures.forms` 队列重放（对象=提交值，`null`=取消），
已覆盖部分勾选、全不勾选=全部启用、全选优先、取消四种路径。

## 打包与上架

```bash
python tools/pack.py                      # 产出 <id>-<version>.zip（在仓库上一级目录）
node tools/moni_sign.mjs sign <zip>       # 可选：Ed25519 签名边车 .sig
```

zip 根必须直接是 `action.json`。市场创建商品时选择「Moni 动作」，平台勾选 Windows / macOS / Linux，价格 0。

## 许可

MIT。
