# 小程序版本发布与提审（mp.weixin.qq.com/wxamp）

开发阶段的 CLI、模拟器自测和广告规则见 `miniprogram-devtools.md`。

小程序后台和公众号后台同域（`mp.weixin.qq.com`），但路径是 `/wxamp/...`，而且是**另一个账号**：同一个微信号下常同时挂着公众号和小程序，扫码时要选「小程序」那个账号。同一个浏览器 profile 同时只能登一个账号，登小程序会把公众号后台挤掉（先访问 `/cgi-bin/logout`，再打开登录页 `/cgi-bin/loginpage?url=%2Fwxamp%2Fwacodepage%2Fgetcodepage`）。

`token` 规则和公众号一样：每次登录都变，从当前 `/wxamp/...?token=` 的 URL 里现取。

## 登录（已自动化，2026-12-02 实测）

首选 `scripts/wxamp-login.mjs`：`ego-browser nodejs < scripts/wxamp-login.mjs`，输出 `{ok,token,url}`；只有页面只剩「扫码登录」时输出 `{needLogin:true}` 并 `handOff`，才让用户扫码。

脚本做的事（手动复现也照这个顺序）：

0. **已登录但不是小程序**（例如停在公众号后台）：不用退出。点右上角账号菜单 →「切换账号」→ 弹窗里选「小程序」段的账号，直接跳 `/wxamp/index/index?token=`，token 换新。
   - 公众号后台的入口是 `.account_box-arrow`（点 `.account_box-body` 不会展开菜单），菜单项 `<li><a><span>切换账号</span></a></li>`，按最深可见节点取坐标点；小程序后台的入口是 `.account_info`，菜单里「切换账号」是容器不是链接。
   - 两套账号列表 DOM：公众号后台/登录页是 `.switch-account-dialog_section`（公众号段在前）+ `.section-item__nickname`；小程序后台的切换弹窗是 `.account_list` + `.platform_title` + `.account_item` + `.account_name`（gh id 在 `.account_email`）。
   - 小程序后台的切换弹窗只列小程序；公众号后台的弹窗两段都有。
   - **登录公众号账号（不是切换）可能弹「验证密码」**（邮箱预填 `953212389@qq.com`）：这是账号安全验证，**必须交还用户本人填写密码**（用户 2026-12-02 要求：以后要填密码就呼叫他），不要自己填、不要找密码、不要点击提交未核实的输入。用户填好后可代点「确定」。
   - 同名账号：后台有**两个**小程序都叫 `YourTools`（`gh_415196cd0fc3` 是本次 4.0.9 发布所在，`gh_4e5ac1a42b6b` 是 `.secrets/wechat-mp/yourtools.json` 记录的 gh_id）。按昵称取的是第一个匹配；要精确时用 `.account_email` 的 gh id 消歧，改 `MP_NAME` 为按 gh 匹配。
   - 切换实际请求：`POST /cgi-bin/switchacct`，`f=json&username=<gh_…>&fingerprint=<页面给的>&token=<旧token>&lang=zh_CN&ajax=1`，成功后跳新后台；`fingerprint` 不手拼，走 UI 点击。
1. 开 `https://mp.weixin.qq.com/cgi-bin/loginpage?url=%2Fwxamp%2Fwacodepage%2Fgetcodepage`，已登录小程序会直接跳 `/wxamp/...?token=`；已登录公众号会跳 `/cgi-bin/home?...token=`（走第 0 步）。
2. 登录卡片有头像和「微信快捷登录」时点它：按钮在 `open.weixin.qq.com` 的 iframe 里，**AX 标 disabled，`@ref` 点击报 `element is disabled`，只能用 `loc=role:button[name='微信快捷登录']`**。
3. 点击后桌面微信弹出「微信公众平台 申请使用 / 你的昵称、头像 / 拒绝 / 允许」授权窗。**AXPress 无效，必须前台像素点击**，调 soft-ops-private 的 `scripts/wechat-allow.py`（按 pid 列出所有图层找弹窗，用弹窗自身屏幕坐标点「允许」）。弹窗可能出现在任一屏幕，鼠标停在别的屏也会跟过去点中，不要按主屏坐标手点；授权请求几分钟过期，点完立刻继续。
4. 授权成功后出现「选择账号登录」：同一昵称可能同时是公众号和小程序（两个 `YourTools`）。取 `.switch-account-dialog_section` 第一段（文字以「小程序」开头）里 `.section-item__nickname` 精确等于账号名的项，鼠标点中心。选错会进公众号后台。
5. 进 `/wxamp/index/index?token=` 后从 URL 取 token。

## 流程

1. **上传开发版**：**首选 `scripts/mp-ci.mjs`（官方 miniprogram-ci）**，没有上传密钥时才用开发者工具 CLI，不走网页。
   - `MP_APPID=wx… MP_KEY=<上传密钥.key> MP_PROJECT=<含 app.json 的目录> node scripts/mp-ci.mjs upload <版本号> "<描述>"`；生成预览码：`… mp-ci.mjs preview "<描述>" <绝对路径.png> [页面路径] [query]`。
   - 不需要开发者工具，也不用扫码登录，完全在后台跑，不碰用户桌面。效果和开发者工具上传一样，后台多一个开发版。`MP_ROBOT`（1～30）是后台显示的上传者编号，默认 1。
   - **上传者在后台的显示名（2026-12-02 用户反馈）**：走 miniprogram-ci 上传，后台「开发者」字段固定显示 `ci机器人N`（N=MP_ROBOT），改 robot 号也只是换机器人；审核版本卡片同样显示它。需要显示真人开发者名（如 `Wfly`）时，必须用**已登录的开发者工具 CLI** 上传：`cli upload --project <dir> -v <版本号> -d "<描述>"`（需设置→安全设置→服务端口开启，登录态用 `cli islogin` 核对）。所以：只在“不在乎上传者显示名”时才首选 mp-ci；给用户/审核看的版本走 devtools CLI。上传后到版本管理核对「开发者」字段再提审。
   - 一次性准备：①安装依赖：`mkdir -p ~/.cache/vft-kit/miniprogram-ci && cd $_ && npm i miniprogram-ci`。②在小程序后台「开发管理 → 开发设置 → 小程序代码上传」生成并下载上传密钥（`.key`），放进私有凭据目录，只按路径读取，不打印内容。③在同一处配置 IP 白名单：填本机出口 IP，或者关闭白名单（关闭后密钥一旦泄露，任何人都能上传代码）。
   - 报 `invalid ip` 一类错误时，是出口 IP 不在白名单里。代理会改变出口 IP，上传时要注意。
   - 报 `tunneling socket could not be established ... ETIMEDOUT` 时，是 shell 里的 `http(s)_proxy` 指向了连不上的代理，miniprogram-ci 会照用。用 `env -u http_proxy -u https_proxy -u HTTP_PROXY -u HTTPS_PROXY -u all_proxy -u ALL_PROXY node scripts/mp-ci.mjs …` 直连重试（大小写都要清）。
   - 只想验证密钥能不能用时跑 `preview`：它只生成预览码，不占开发版，也不影响线上和体验版。
   - 不能做的：没有模拟器，跑不了 automator 自测（见 `miniprogram-devtools.md`）。
   以下是开发者工具 CLI 兜底：
   ```bash
   /Applications/wechatwebdevtools.app/Contents/MacOS/cli upload --project <项目目录> -v <版本号> -d "<描述>"
   ```
   - 需要开发者工具「设置 → 安全设置 → 服务端口」已开启；没开时 CLI 会交互式询问，可以用 `echo y |` 确认，开启后首次调用可能报 `reading IDE port file`，重试一次即可。
   - 同一开发者覆盖上传后，如果体验版本来就指向该开发者的开发版，体验版自动更新；否则要在「版本管理」里「选为体验版」。
   - 版本号按线上版本递增，不要用日期（审核和回退列表按版本号展示）。
2. **查状态**：`ego-browser nodejs < scripts/wxamp-version-status.mjs`，读线上、审核中、开发版本。
3. **提交审核**：首选接口版 `scripts/wxamp-submit-audit-api.mjs`（参数写在脚本前：`globalThis.ARGS={version,desc,privacy}`，见脚本头注释），它自己回读 `audit_status`。页面版 `wxamp-submit-audit.mjs` 只作兜底。
4. **审核通过后发布**（2026-12-02 实测）：
   - 版本管理页「审核版本」卡片显示「审核通过待发布」时，点卡片右侧「提交发布」。
   - 弹窗「发布版本」：发布模式默认「全量发布」（灰度发布是另一个选项），确认后点「提交」。
   - 提交时前端依次发 `POST /wxamp/cgi/route`（`action=getticket`，`info` 为版本 JSON）拿 ticket，再 `GET /wxopen/waqrcode` 出二维码，然后轮询 `GET /wxamp/cgi/route`。界面弹「发布版本 / 请使用微信扫描二维码进行验证」——**必须管理员本人用手机微信扫码，桌面微信不能扫**，属于真人验证，交给用户（二维码截图放 `other/temp/wechat-mp/publish-qr.png`，过期重新点「提交发布」）。
   - 扫码确认后回读 `getcodepage`：`online_info` 版本变成本次版本才算发布成功，不以弹窗消失或页面提示为准。
   - 发布接口全链路（ticket 轮询、扫码确认）未抓全，暂不 API 化；扫码这步本来也不能自动化。

### 版本描述怎么写（2026-12-02 用户定）

上传的 `-d` 描述和提审的 `desc/version_desc` 都是**给审核看的门面**，一律笼统写，不要罗列实现细节：

- 首选模板：`优化使用体验，修复已知问题`、`代码优化，性能提升`、`完善页面细节与稳定性`，可加版本号。
- 不写：广告/插屏/激励视频、分享、接口/域名、具体页面模块名、bug 修复细节、审核相关字眼。写了这些等于主动给审核画重点，容易被要求补材料或驳回。
- 详细变更只留在本地交接/commit message；后台描述与它们不要求一致。

## 隐私选项（提审表单「用户隐私保护指引设置」）

- **未采集用户隐私**（`PRIVACY=none`）：会再弹一次确认框，提示代码里实际调用的隐私接口在发布后会被回收权限。`chooseAvatar`、`<input type="nickname">`、定位、相册等都属于隐私接口，选了「未采集」，发布后这些能力可能失效。
- **采集用户隐私**（`PRIVACY=collect`）：要先在「设置 → 服务内容声明 → 用户隐私保护指引」里如实勾选收集项（表单里也有「点击更新」链接 `/wxamp/wadevelopcode/privacy?ver=2&id=<开发者openid>&token=…`），指引内容不合规会影响审核结果。

## 接口（API 化进度）

都在已登录的 `mp.weixin.qq.com` 页面里用 `page.fetch` 调用（带 cookie）。路由型接口的格式是 `/wxamp/cgi/route?path=<urlencode(/wxopen/...)>&token=&lang=zh_CN&random=`。

| 动作 | 方法与路径 | 状态 |
|---|---|---|
| 版本状态 | `GET /wxamp/cgi/route?path=/wxopen/wacodepage?action=getcodepage&f=json&token=…`。返回的 `code_data` 是 JSON 字符串，内含 `online_info`、`experience_info`（提审后承载审核版本：`audit_status`、`fail_reason`、`audit_id`）、`develop_info.info_list[]`（`is_exper` 表示是否为体验版）；外层的 `can_submit_check` 表示能否提审 | ✅ 已实测 |
| 提审预检 | 点「提交审核」后依次调用：`aiability/evaluation/getAuditStatus`、`category/getMajorCategory`、`category/selfCheck`（带 version、describe）、`route path=/wxopen/wacodepage?action=check_domain`、`route path=/wxopen/waexperiencecode?action=check_plugin_version`、`version/CheckPrivacyApiAuth`（`ret:0, data.taskStatus:1` 即通过） | 仅抓到 |
| 隐私声明 | `GET /wxamp/cgi/version/updatePrivacyCollectMgr?is_not_collect=1&version_openid=<开发者openid>`；`is_not_collect=1` 表示未采集 | 仅抓到 |
| 隐私接口清单 | `POST /wxamp/cgi/version/getWxaDevPrivacyApiList`，body `openid=<开发者openid>`，返回代码里用到的隐私接口；`GET /wxamp/cgi/version/getMpPrivacyMetaMsg` | 仅抓到 |
| **提交审核** | ①`GET route path=/wxopen/wadevelopcode?action=get_class&openid=<开发版 open_id>&user_name=<上传者昵称>`：返回 `public_key_info`（JSON 字符串，取 `auto_id`）、`class_info`（`remark`、`speedup_type`）、`online_order_path`。②`GET /wxamp/cgi/version/updatePrivacyCollectMgr?is_not_collect=1|0&version_openid=<open_id>`。③`POST route path=/wxopen/wadevelopcode?action=submit_check`，`x-www-form-urlencoded`：`ticket=qrcheckTicket`、`openid`、`auto_id`、`version_desc`、`speedup_audit=0`、`speedup_type`（空时用「修复漏洞」）、`speedup_desc`、`encrypted_username`、`encrypted_password`（无需登录时留空）、`remark`、`order_path`、`feedback_info`、`feedback_status=1`、`only_run_wxwork=0`、`argue_item`、`preview_info={"pic_id_list":[],"video_id_list":[]}`、`feedback_stuff`；成功 `ret=0`。开发版的 `open_id`、`nick_name` 在 getcodepage 的 `develop_info.info_list[].basic_info` 里，同一版本号可能有多条（开发者工具和 ci 机器人各一条） | ✅ 2026-10-06 用接口独立提交成功，回读 `audit_status=1`；脚本 `scripts/wxamp-submit-audit-api.mjs` |
| 发布 | ①`POST /wxamp/cgi/route`（`action=getticket`）②`GET /wxopen/waqrcode` ③轮询 `GET /wxamp/cgi/route`；界面「发布版本」弹二维码，须管理员本人手机扫码 | 抓齐请求，扫码后回读未走完 |
| 订阅消息：我的模板 | `GET /wxamp/cgi/newtmpl/get_pritmpllist?token=…&lang=zh_CN&random=`，返回 `list[]`：`title`、`tid`、`priTmplId`（即前端 `requestSubscribeMessage` 和后端发送用的模板 ID）、`content`（字段占位如 `{{thing5.DATA}}`）、`sceneDesc` | ✅ 2026-10-07 已实测（只读） |
| 订阅消息：搜公共模板库 | `POST /wxamp/cgi/newtmpl/get_pubtmpllist?token=…`，`x-www-form-urlencoded` body `keyword=<urlencode>&start=0&limit=30`，返回 `pubTmplList.list[]`：`tid`、`title`、`type`（2=一次性）、`refCnt`、`keywordList.list[]`（`kid`、`name`、`rule`） | ✅ 2026-10-07 已实测（只读） |
| 订阅消息：选用模板 | 页面 `/wxamp/newtmpl/tmplselect?tid=<tid>&token=…`：按顺序点关键词 chip（DOM `.click()`，ego 的 `page.mouse.click` 在这页会卡死）→ 场景说明输入框（placeholder 含「场景」，≤15 字，用原生 value setter + `input` 事件）→ 点「提交」，成功后跳回 `mytmpl`，用「我的模板」接口回读 `priTmplId`。提交请求因整页跳转没抓到 | 仅页面流程（2026-10-07 用它选用了 YourTools「油价调整提醒」tid 1103） |

开放平台接口（`api.weixin.qq.com/wxaapi/newtmpl/*`、`cgi-bin/stable_token`）需要调用方 IP 在小程序「API IP 白名单」里，本机直连报 `40164 invalid ip`；后台页面内的 `/wxamp/cgi/newtmpl/*` 走登录 cookie，不受白名单限制，优先用它。换 token 时用 `stable_token`（`force_refresh:false`），不要用 `cgi-bin/token`，后者会让线上后端缓存的 token 5 分钟后失效。

下次推进：①发布扫码后的 ticket 轮询/确认接口（当前到二维码为止）；②抓订阅消息「选用」的提交接口（在 tmplselect 页提交前先 `performance.setResourceTimingBufferSize` 并挂 XHR 钩子到 `window.top` 或用 CDP `Network.requestWillBeSent`，整页跳转前把请求写进 `sessionStorage`）。

## 坑

- **点了「继续提交」没反应**：后台在 `CheckPrivacyApiAuth` 之后用 `window.open` 打开提审表单，必须用真实鼠标点击（`page.mouse.click`）。`element.click()` 不算用户手势，会被弹窗拦截。
- **页面里预先放着十几个隐藏的弹窗模板**：读弹窗或点按钮前，先过滤出 `.weui-desktop-dialog` 中 `offsetParent !== null` 的那个。
- **点「提交审核」后要等几秒**：先跑完预检接口才弹「须知」，立刻去找弹窗会找不到。
- **判断是否已登录别看整串 URL**：登录页 `loginpage?url=%2Fwxamp%2F…` 的参数里也带 `wxamp`，要看路径部分是不是 `/wxamp/...?token=`。
- **开了原始 CDP 之后**（如 `Network.enable`），之前 snapshot 拿到的 `@ref` 会失效，要改用文字或选择器定位。
- **开发者工具的模拟器别用模拟鼠标去点**：改用 miniprogram-automator，见 `miniprogram-devtools.md`。

## 小程序版本发布与提审

小程序后台同在 `mp.weixin.qq.com`，但路径是 `/wxamp/...`，而且是另一个账号（扫码时要选小程序账号）。上传走开发者工具 CLI，查状态和提审走后台：

- 上传开发版和生成预览码首选 `scripts/mp-ci.mjs`（官方 miniprogram-ci，用上传密钥代替登录，不需要开发者工具，不碰桌面）；**但它的上传者在后台显示为 `ci机器人N`**，需要显示真人开发者名时改用已登录的开发者工具 CLI（`cli upload`）；没有密钥时才用开发者工具 CLI
- 登录：`ego-browser nodejs < scripts/wxamp-login.mjs`，自动「微信快捷登录」→ 桌面微信「允许」弹窗（soft-ops-private 的 `wechat-allow.py`）→ 选「小程序」账号，输出 token；只剩扫码登录时才 handOff 给用户
- 查线上 / 审核中 / 开发版本：`ego-browser nodejs < scripts/wxamp-version-status.mjs`（接口已实测，只读）
- 审核通过后发布：版本管理「提交发布」→ 弹窗默认「全量发布」→ 提交 → 管理员本人手机扫码验证 → 回读 `online_info` 变成新版本才算成功
- 提交审核：首选接口版 `scripts/wxamp-submit-audit-api.mjs`（get_class 取 auto_id → 隐私声明 → submit_check → 回读，已实测）；页面点击版 `wxamp-submit-audit.mjs` 只作兜底。`audit.auditStatus=1` 才算进入审核
- 隐私选项的后果、已抓到的接口清单（含提交审核的 `submit_check`）和踩过的坑，见 `references/miniprogram-release.md`
- 开发阶段的自测：`cli auto` 开放端口后用 miniprogram-automator 驱动模拟器，不要用模拟鼠标点模拟器。请求、弹窗、插屏广告的打桩方法，连本地后端的构建方式，以及广告和分享的规则，见 `references/miniprogram-devtools.md`；公共函数在 `scripts/miniprogram-automator-helpers.cjs`
