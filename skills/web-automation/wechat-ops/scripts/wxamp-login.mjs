// 小程序后台登录（mp.weixin.qq.com/wxamp），三种入口状态都能到小程序：
//   A 已登录小程序  → 直接返回 URL 里的 token
//   B 已登录公众号  → 账号菜单「切换账号」→ 选小程序（不需要退出）
//   C 未登录        → 微信快捷登录 + 桌面微信「允许」→ 选小程序
// 运行：ego-browser nodejs < wxamp-login.mjs
// 输出 JSON：{ok,token,url} / {needLogin:true}（只剩扫码登录，handOff 给用户）/ {ok:false,error}
// 坑（2026-12-02 实测）：
//  ① 快捷登录按钮在 open.weixin.qq.com iframe，AX 标 disabled、@ref 点击报 element is disabled，只能 loc=role:button 点；
//  ② 点后桌面微信用 layer 23 弹「申请使用」，必须前台像素点击 → soft-ops-private/scripts/wechat-allow.py；
//  ③ 账号列表两套 DOM：登录页/公众号后台是 .switch-account-dialog_section（小程序段在前）+ .section-item__nickname；
//     小程序后台的「切换账号」弹窗是 .account_list + .platform_title + .account_item + .account_name（gh_ id 在 .account_email）；
//  ④ 切换走 POST /cgi-bin/switchacct（带 fingerprint），不手拼；点 UI 即可，切完 URL 直接带新 token；
//  ⑤ 同一昵称常同时是公众号和小程序，必须限定「小程序」段，否则会进公众号后台。
const SPACE = "小程序版本状态";
const MP_NAME = "YourTools";
const ALLOW_PY = "/Users/wfly/Documents/code/wfly/bolierplate/project/vft-ai/skills/workplace-tools/soft-ops-private/scripts/wechat-allow.py";
const LOGIN_URL = "https://mp.weixin.qq.com/cgi-bin/loginpage?url=%2Fwxamp%2Fwacodepage%2Fgetcodepage";

const task = await taskSpace(SPACE);
const page = (await task.pages())[0] || (await task.newPage());
await page.goto(LOGIN_URL, { timeout: 45000 });
await page.waitForTimeout(2500);

const tokenOf = (url) => (url.match(/\/wxamp\/[^?]*\?.*token=(\d+)/) || [])[1];
// 两套账号列表都认；只取「小程序」平台段里昵称精确匹配的一项
const pickMini = () => page.evaluate((name) => {
  let item = null;
  const sec = [...document.querySelectorAll(".switch-account-dialog_section")]
    .find((s) => s.textContent.trim().startsWith("小程序"));
  if (sec) item = [...sec.querySelectorAll(".section-item")]
    .find((i) => (i.querySelector(".section-item__nickname")?.textContent || "").trim() === name);
  if (!item) {
    const list = [...document.querySelectorAll(".account_list")]
      .find((l) => (l.querySelector(".platform_title")?.textContent || "").trim().startsWith("小程序"));
    item = list && [...list.querySelectorAll(".account_item")]
      .find((i) => (i.querySelector(".account_name")?.textContent || "").trim() === name);
  }
  if (!item) return null;
  const b = item.getBoundingClientRect();
  return { x: b.x + b.width / 2, y: b.y + b.height / 2 };
}, MP_NAME);
async function clickText(text) {
  const r = await page.evaluate((t) => {
    // 菜单项是 <li><a><span>文本</span></a></li>，取最深、可见、文本精确相等的一项
    const els = [...document.querySelectorAll("a,div,span,li,button")]
      .filter((e) => (e.textContent || "").trim() === t && e.offsetParent !== null);
    const el = els[els.length - 1];
    if (!el) return null;
    const b = el.getBoundingClientRect();
    return { x: b.x + b.width / 2, y: b.y + b.height / 2 };
  }, text);
  if (r) await page.mouse.click(r.x, r.y, { label: text });
  return !!r;
}
async function switchToMini() {
  // 公众号后台账号菜单要点 .account_box-arrow（点 body 不展开），小程序后台是 .account_info
  if (!(await page.click(".account_box-arrow", { label: "展开账号菜单" }).then(() => true).catch(() => false))) {
    await page.click(".account_info", { label: "打开账号菜单" });
  }
  await page.waitForTimeout(1200);
  if (!(await clickText("切换账号"))) return false;
  for (let i = 0; i < 15; i++) {
    await page.waitForTimeout(500);
    const r = await pickMini();
    if (r) {
      await page.mouse.click(r.x, r.y, { label: `切到小程序 ${MP_NAME}` });
      await page.waitForURL(/\/wxamp\/[^?]*\?.*token=\d+/, { timeout: 20000 }).catch(() => {});
      await page.waitForTimeout(1500);
      return !!tokenOf(await page.url());
    }
  }
  return false;
}

let url = await page.url();
if (!tokenOf(url)) {
  const pubLoggedIn = /\/cgi-bin\/[^?]*\?.*token=\d+/.test(url); // 已登录公众号后台
  if (pubLoggedIn) {
    if (!(await switchToMini())) {
      console.log(JSON.stringify({ ok: false, error: "公众号已登录但没找到「切换账号」或小程序账号", url, spaceId: task.spaceId }));
      process.exit(1);
    }
  } else {
    const hasQuick = (await page.snapshot()).includes("微信快捷登录");
    if (!hasQuick) {
      console.log(JSON.stringify({ needLogin: true, spaceId: task.spaceId }));
      await task.handOff();
      process.exit(0);
    }
    await page.click("loc=role:button[name='微信快捷登录']", { label: "微信快捷登录" });
    // 授权弹窗可能出现在任一屏幕，脚本按 pid/图层找窗并前台像素点击
    const { spawnSync } = await import("node:child_process");
    spawnSync("python3", [ALLOW_PY, "--timeout", "25"], { stdio: "inherit", timeout: 40000 });
    const end = Date.now() + 15000;
    while (Date.now() < end) {
      await page.waitForTimeout(1000);
      url = await page.url();
      if (tokenOf(url)) break;
      if (await pickMini()) break;
      // 账号可能要求「验证密码」（邮箱预填）：属于用户本人凭据，交还用户填，不代填
      if (await page.evaluate(() => document.body.innerText.includes("验证密码"))) {
        console.log(JSON.stringify({ needPassword: true, spaceId: task.spaceId, url }));
        await task.handOff();
        process.exit(0);
      }
    }
  }
}
url = await page.url();
if (!tokenOf(url)) {
  // 账号选择（登录页版或小程序后台版），按昵称精确点小程序项
  const rect = await pickMini();
  if (!rect) {
    console.log(JSON.stringify({ ok: false, error: `账号列表里没有小程序「${MP_NAME}」`, url, spaceId: task.spaceId }));
    process.exit(1);
  }
  await page.mouse.click(rect.x, rect.y, { label: `选择小程序 ${MP_NAME}` });
  await page.waitForURL(/\/wxamp\/[^?]*\?.*token=\d+/, { timeout: 20000 }).catch(() => {});
  await page.waitForTimeout(1500);
  url = await page.url();
}
const token = tokenOf(url);
console.log(JSON.stringify(token ? { ok: true, token, url } : { ok: false, url, spaceId: task.spaceId }));
process.exit(token ? 0 : 1);
