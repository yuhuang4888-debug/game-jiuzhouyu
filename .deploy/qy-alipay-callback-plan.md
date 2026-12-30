# 方案 v3（按第二轮审核修改）：qy-cloud alipay 模块 与 游戏 PayServer2 共用一套支付宝证书

> 状态：方案确认中，尚未改代码。示例站点：zhishuhe.cn（8.163.244.79）。
> v3 修改：① 不新增公网回调入口，转发地址由你填在游戏后台；② alipay 模块订单的 return_url 改为 `envAddress + /pay/return`。

## 1. 统一规则（已确认）

| 项目 | 统一结果 |
|---|---|
| 商品标题 | `道具-交易订单_yyyy年MM月dd日HH:mm:ss`（半角冒号、24小时制、北京时间；取拉起支付宝订单那一刻） |
| 订单号 | `P + yyyyMMddHHmmss + 同秒递增序号`（两边现有算法已一致；不做撞号处理） |
| 支付宝异步回调 notify_url | `https://game.zhishuhe.cn/pay/notify`（两边下单都填这个） |
| 支付宝同步回跳 return_url | 游戏 PayServer2：取 `pay.properties` 的 `alipay_return_url`（`https://game.zhishuhe.cn/pay/return`）；alipay 模块订单：取账户表 `env_address` 拼 `/pay/return`（如 `https://game.zhishuhe.cn/pay/return`），`env_address` 为空则不设 |
| 回调分流 | 支付宝 → 游戏 `/pay/notify`；验签通过后：本库有订单→游戏本地处理；本库无订单→把原始回调 body 转发到游戏后台配置的转发地址 |
| 转发地址 | 游戏后台“支付配置”新增 `alipay_forward_notify_url`，由你填入现有正确的回调地址；**不新增 qy 侧回调接口** |
| 证书 | 两边同一套（以 zhishuhe 这套为准：`alipay_account_info.app_id` = 游戏 `pay.properties alipay_appid`，证书/私钥配套一致） |

## 2. alipay 模块改动（D:\CODE\pay\qy-cloud-master-jdk17）

### 2.1 账户表加回调地址栏
- `sql/mysql/通道/alipay_account_info_add_notify_url.sql`（新增）+ `alipay_account_info.sql` 同步：
```sql
ALTER TABLE `alipay_account_info`
  ADD COLUMN `notify_url` varchar(512) DEFAULT NULL COMMENT '支付宝异步回调地址（留空则用上游传入的 notifyUrl）' AFTER `env_address`;
```
- `AlipayAccountInfoDO` / `AlipayAccountInfoSaveReqVO` / `AlipayAccountInfoRespVO` 增加 `notifyUrl`（BeanUtils 自动映射）。
- 后台 UI：`qy-ui-admin-vue3-master/src/views/alipay/accountinfo/AccountInfoForm.vue` 增加“回调地址”输入；`index.vue` 增加列。
- 回填（zhishuhe 这套证书对应账号）：
```sql
UPDATE alipay_account_info SET notify_url='https://game.zhishuhe.cn/pay/notify'
WHERE app_id='<zhishuhe 那套 appid>';
```

### 2.2 标题统一（5 个 client 全改）
- 新增工具类（如 `service/alipay/AlipaySubjectUtils`）：
```java
DateTimeFormatter F = DateTimeFormatter.ofPattern("yyyy年MM月dd日HH:mm:ss");
String subject = "道具-交易订单_" + LocalDateTime.now(ZoneId.of("Asia/Shanghai")).format(F);
```
- `AlipayWapPayClient`、`AlipayAppPayClient`、`AlipayBarPayClient`、`AlipayPcPayClient`、`AlipayQrPayClient`：去掉 `RandomUtil.randomEle(accountInfoDO.getSubjectGroup())`，统一用该工具；`subjectGroup` 字段保留但不再使用。

### 2.3 回调地址 & 回跳地址统一（5 个 client 全改）
- `notifyUrl`：优先取账户表 `notify_url`，为空才回落 `reqDTO.getNotifyUrl()`：
```java
String notifyUrl = StrUtil.isNotBlank(accountInfoDO.getNotifyUrl())
        ? accountInfoDO.getNotifyUrl().trim() : reqDTO.getNotifyUrl();
request.setNotifyUrl(notifyUrl);
reqDTO.setNotifyUrl(notifyUrl);   // 让 alipay_pay_order.notify_url 落真实值
```
- `returnUrl`：取 `accountInfoDO.getEnvAddress()` 去尾部 `/` 后拼 `/pay/return`；`envAddress` 为空则不设：
```java
if (StrUtil.isNotBlank(accountInfoDO.getEnvAddress())) {
    request.setReturnUrl(StrUtil.removeSuffix(accountInfoDO.getEnvAddress().trim(), "/") + "/pay/return");
}
```
  - 5 个 client 全部按此设置（含 Wap；不再用 `notifyUrl` 当 `returnUrl`）。
- WAP client 的 `product_code` 由 `QUICK_WAP_PAY` 修正为官方值 `QUICK_WAP_WAY`（与游戏一致）。
- **不新增回调 Controller，不改 AlipayPayOrderServiceImpl 的回调处理逻辑**；qy 侧原回调路径继续使用，游戏转发目标由你在后台填现有回调地址。

## 3. 游戏侧改动（D:\CODE\game-jiuzhou\backend，以 zhishuhe 为例）

### 3.1 标题统一
- `PayServer2.java` `/build`：忽略 query 传来的 `subject`，服务端按北京时间生成 `道具-交易订单_yyyy年MM月dd日HH:mm:ss` 作为 `subject`/`body`。
- `api_server.py create_order`：把硬编码的 `非凡仙途-勾玉` 改为同样格式的标题（与 PayServer2 保持一致，最终以 PayServer2 生成值为准）。

### 3.2 `/pay/notify` 改造（核心）
1. 读原始 body（保留原字节/字符串），解析 form 参数；
2. `rsaCertCheckV1(f, alipayCertPath, "utf-8", "RSA2")` 验签：失败 → 记日志、返回 `fail`，**不转发**；
3. 验签通过后，用 `out_trade_no` 调 `api_server order_info` 查本库订单：
   - **查到订单（本库有）**：
     - `TRADE_SUCCESS` / `TRADE_FINISHED` → 调 `mock_pay`（现有逻辑，已到账返回 ret=0）；`mock_pay` 成功 → 返回 `success`，否则返回 `fail`（让支付宝重试）；
     - 其他 `trade_status` → 不处理，返回 `success`；
     - 不新增金额校验。
   - **查不到订单（ret=1 订单不存在）**：
     - 读 `pay.properties` 的 `alipay_forward_notify_url`（游戏后台配置）；为空 → 记错误、返回 `fail`；
     - HTTP POST **原始 body** 到该地址，`Content-Type: application/x-www-form-urlencoded; charset=utf-8`，不跟随 302，连接/读取超时 5s/10s；
     - 目标 HTTP 2xx 且响应体去空白后等于 `success` → 返回 `success`；否则记日志、返回 `fail`；
   - `order_info` 调用失败/空响应（无法判断本库有没有）→ 记日志、返回 `fail`，**不转发**。
4. 幂等：本地依赖 `mock_pay` 已到账 ret=0；转发目标沿用其自身的回调幂等逻辑。
5. 安全：转发目标仅来自服务端配置；必须先验签通过才转发。

### 3.3 游戏后台配置
- `AdminServer.java` 支付配置页（`pay_get`/`pay_save`，原文编辑 pay.properties）：
  - 提示文案（line 228）加上 `alipay_forward_notify_url`；
  - `defaultPay()` 模板（line 707-721）加上 `alipay_forward_notify_url=`；
  - 你在后台填入现有正确的回调地址即可（写入 `/data/gm/pay.properties`）。
- `PayServer2.java`：`/notify` 每次重读 `pay.properties` 的 `alipay_forward_notify_url`（热读，保存即生效，无需重启）；`alipay_notify_url` / `alipay_return_url` 启动时读取（改动需重启 PayServer2）。
- `pay.properties.example` 增加 `alipay_forward_notify_url=` 及注释。
- zhishuhe 需配置/确认：
  - `alipay_notify_url=https://game.zhishuhe.cn/pay/notify`
  - `alipay_return_url=https://game.zhishuhe.cn/pay/return`
  - `alipay_forward_notify_url=https://<你填的现有回调地址>`
  - `order_prefix=P`

## 4. 回调时序

```
支付宝
  │ POST notify_url = https://game.zhishuhe.cn/pay/notify（两边订单都发这里）
  ▼
游戏 PayServer2 /pay/notify
  ├─ rsaCertCheckV1 验签（失败 → fail，不转发）
  ├─ order_info 查本库
  │    ├─ 有订单 → TRADE_SUCCESS/FINISHED → mock_pay → success / fail
  │    └─ 无订单 → POST 原始 body → 游戏后台配置的 alipay_forward_notify_url（qy 现有回调地址）
  └─ 转发目标返回 success 才回支付宝 success，否则回 fail（支付宝重试）
```

同步回跳：`return_url` 均为 `https://game.zhishuhe.cn/pay/return`（游戏订单由 `alipay_return_url` 提供；alipay 模块订单由 `env_address + /pay/return` 拼接）。

## 5. 改动文件清单

**qy-cloud（D:\CODE\pay\qy-cloud-master-jdk17）**
- `qy-module-alipay/.../dal/dataobject/accountinfo/AlipayAccountInfoDO.java`（+notifyUrl）
- `.../controller/admin/accountinfo/vo/AlipayAccountInfoSaveReqVO.java`、`AlipayAccountInfoRespVO.java`（+notifyUrl）
- `.../service/alipay/AlipaySubjectUtils.java`（新增，统一标题）
- `.../service/alipay/AlipayWapPayClient.java`、`AlipayAppPayClient.java`、`AlipayBarPayClient.java`、`AlipayPcPayClient.java`、`AlipayQrPayClient.java`（标题、notifyUrl、returnUrl、Wap product_code）
- `sql/mysql/通道/alipay_account_info_add_notify_url.sql`、`alipay_account_info.sql`
- `qy-ui-admin-vue3-master/src/views/alipay/accountinfo/AccountInfoForm.vue`、`index.vue`

**游戏（D:\CODE\game-jiuzhou\backend）**
- `PayServer2.java`（标题生成、/pay/notify 分流/转发、转发配置热读）
- `api_server.py`（create_order 标题格式）
- `AdminServer.java`（支付配置提示 + 默认模板）
- `pay.properties.example`（+alipay_forward_notify_url）

## 6. 说明
- 游戏侧改造已完成并部署到全部 7 个站点：zhihe(8.134.34.198)、zhishuhe(8.163.244.79)、muyunt(8.166.102.138)、mupingx(8.134.63.106)、yaoxiq(8.138.143.93)、rqsr888 与 ljwh888(211.149.169.170，SSH 22000)；逐站同步方案见 `.deploy/sync/README.md`。各站 `alipay_forward_notify_url` 由后台「支付配置 → 转发回调地址」填写；zhishuhe 已填 `https://api.scpay365.com/admin-api/pay/notify/order/90`，其余待填。
- qy-cloud alipay 模块当前部署在 zhishuhe 这台机器：`/www/wwwroot/pay/qy-module-alipay-server.jar`（JDK17，端口 48095，日志 /home/www/logs/alipay-server.log）；改完代码需重新打包替换该 jar 并重启。
- 不新增任何公网回调入口；qy 侧回调走你填在游戏后台的现有地址，alipay 模块回调处理代码不动。
- 两侧不会同时下单，订单号按现有算法保持不变。
- 金额校验不在本次改动范围：游戏查到订单按现有逻辑处理，查不到就转发到后台配置的回调地址。
- 上线前核对：zhishuhe 的 `alipay_appid` 与 `alipay_account_info.app_id` 一致、证书为同一套；`alipay_account_info.env_address` 已设为 `https://game.zhishuhe.cn`（供拼 return_url）；游戏能访问转发的回调地址。
