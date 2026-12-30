# 游戏侧支付宝标题/回调改造：7 站同步部署方案

> 2026-12-31 已完成全部 7 个站点的同步与验证。目标：
> - 支付宝商品标题统一为 `道具-交易订单_yyyy年MM月dd日HH:mm:ss`（北京时间，拉起订单时刻）。
> - 异步回调 `notify_url` 统一为 `https://game.<域名>/pay/notify`；同步回跳 `return_url` 统一为 `https://game.<域名>/pay/return`。
> - 游戏 `/pay/notify` 验签通过后先查本库订单：有单按原逻辑处理；无单把原始 form body 转发到后台配置的 `alipay_forward_notify_url`。
> - 不新增任何公网回调入口；转发地址由各站后台「支付配置 → 转发回调地址」填写（热读，保存即生效）。

## 1. 站点台账

| 站点域名 | 服务器 | SSH | gm 目录 | PayServer2 | AdminServer | api_server | JDK8 |
|---|---|---|---|---|---|---|---|
| zhihewlkj.cn | 8.134.34.198 | `-i ~/.ssh/id_jiuzhou` | `/data/gm` | 8896 | 8897 | 8899（`/data/gm/api_server.py`） | `/usr/lib/jvm/java-1.8.0-alibaba-dragonwell-8.31.30.514-1.1.alnx4.x86_64` |
| zhishuhe.cn | 8.163.244.79 | `-i ~/.ssh/id_rqsr` | `/data/gm` | 8896 | 8897 | 8899（`/data/gm/api_server.py`） | `/opt/jdk8` |
| muyunt.cn | 8.166.102.138 | `-i ~/.ssh/id_jiuzhou` | `/data/gm` | 8896 | 8897 | 8899（`/data/gm/api_server.py`） | `/opt/jdk8` |
| mupingx.cn | 8.134.63.106 | `-i ~/.ssh/id_rqsr` | `/data/gm` | 8896 | 8897 | 8899（`/data/gm/api_server.py`） | `/opt/jdk8` |
| yaoxiq.cn | 8.138.143.93 | `-i ~/.ssh/id_rqsr` | `/data/gm` | 8896 | 8897 | 8899（`/data/gm/api_server.py`） | `/opt/jdk8` |
| rqsr888.cn | 211.149.169.170 | `-p 22000 -i ~/.ssh/id_rqsr` | `/data/gm` | 8896 | 8897 | 8899（`/data/api_server.py`，cwd `/data`） | `/www/server/java/jdk1.8.0_371` |
| ljwh888.cn | 211.149.169.170 | `-p 22000 -i ~/.ssh/id_rqsr` | `/data/ljwh/gm` | 8906 | 8907 | 8909（`/data/ljwh/gm/api_server.py`） | `/www/server/java/jdk1.8.0_371` |

注意：
- 211 机器上 `/data/gm` 与 `/data/ljwh/gm` 各自跑一套，另有 `GmServer` 占 8898/8908（对应 `/gm/` 页面），切勿误杀。
- ljwh 的 `PayServer2.java` / `AdminServer.java` 必须保留站点常量：`baseDir=/data/ljwh/gm`、PayServer2 `port=8906` + `apiBase=http://127.0.0.1:8909/api/api.php`、AdminServer `listenPort=8907` + `accUrl=http://127.0.0.1:8909/api/api.php` + `listen_port` 默认 `8908`；已改好的模板在 `.deploy/sync/ljwh/`。其余站点部署前把 `backend/PayServer2.java`、`backend/AdminServer.java` 拷到 `/tmp/sync/<站>/` 即可（与本地模板一致）。
- rqsr 的后端目录是 `/data/gm`，但账号服脚本是 `/data/api_server.py`（不在 `/data/gm` 下）。
- 支付宝账号后台入口：`https://game.<域名>/admin/`；账号密码见各站 `gm.properties` 的 `admin_user` / `admin_pass`，不在仓库保存。

## 2. 标准部署步骤（每站）

1. 备份：在 gm 目录对 `PayServer2.java`、`AdminServer.java`、`api_server.py`（按实际路径）、`pay.properties` 执行 `cp -p <file> <file>.bak-<时间戳>`。
2. 替换 Java：把 `backend/PayServer2.java`、`backend/AdminServer.java` 拷到 gm 目录（ljwh 先按下表改常量）。
3. 打补丁 `api_server.py`（**严禁整文件覆盖**，各站有 `GAME_HOST`/`REG_URL`/凭证单位/备案号等定制）：
   `env PYTHONHOME=/data/py27 LD_LIBRARY_PATH=/data/py27/lib64 /data/py27/bin/python2.7 .deploy/common/patch_api_subject.py <api_server.py路径>`
   然后 `python2.7 -m py_compile` 检查语法。
4. 支付配置：确认 `pay.properties` 含 `alipay_notify_url=https://game.<域名>/pay/notify`、`alipay_return_url=https://game.<域名>/pay/return`、`order_prefix=P`；若无 `alipay_forward_notify_url=` 则追加一行空值。
5. 编译：`<jdk8>/bin/javac -encoding UTF-8 -cp '.:alipay-sdk.jar:bcprov.jar:commons-logging.jar:gson.jar:httpclient.jar:httpcore.jar:commons-codec.jar' PayServer2.java AdminServer.java`（需要 `-encoding UTF-8`）。
6. 重启三个服务（只杀对应目录的进程；用 `/proc/<pid>/cwd` 或完整 cmdline 判断，211 上避免误杀另一站点）：
   - api_server：`cd <api_server 所在目录> && setsid nohup env PYTHONHOME=/data/py27 LD_LIBRARY_PATH=/data/py27/lib64 /data/py27/bin/python2.7 <api_server.py绝对路径> > api_server.log 2>&1 < /dev/null &`
   - AdminServer：`cd <gm目录> && setsid nohup <jdk8>/bin/java -cp .:mysql-connector-j-8.0.33.jar AdminServer > admin.log 2>&1 < /dev/null &`
   - PayServer2：`cd <gm目录> && setsid nohup <jdk8>/bin/java -cp .:alipay-sdk.jar:bcprov.jar:commons-logging.jar:gson.jar:httpclient.jar:httpcore.jar:commons-codec.jar PayServer2 > payserver2.log 2>&1 < /dev/null &`
   - 可参考 `.deploy/sync/deploy_site.sh`（参数：`<S> <D> <JAVAC> <JAVA> <PORT_PAY> <PORT_ADMIN> <PORT_API> <TAG> [API_PY]`）。
7. 验证：
   - 本地 `/build?order=DIAG...&money=0.01&subject=OLDSHOULDIGNORE`：返回标题为 `道具-交易订单_yyyy年MM月dd日HH:mm:ss`、旧 subject 不出现。
   - 本地 `/notify` 假签 POST 返回 `fail`。
   - `pay_channels` 返回 `alipay: 1`。
   - 公网 `https://game.<域名>/pay/build` 表单里 `return_url` / `notify_url` 与域名一致、`product_code=QUICK_WAP_WAY`。
   - 公网 `https://game.<域名>/pay/return?out_trade_no=TEST` 302 到 `/recharge/pending.html?order=TEST`（pending 页 200）。
   - `https://game.<域名>/admin/login` 能登录。

## 3. 回调分流逻辑（PayServer2 `/notify`）

- 验签（`rsaCertCheckV1`）失败/异常：回 `fail`，不转发。
- 验签通过：调 `api_server order_info` 查本库：
  - `ret=0` 本库有单：`TRADE_SUCCESS`/`TRADE_FINISHED` 调 `mock_pay`，成功回 `success` 否则 `fail`；其他状态回 `success`。
  - `ret=1` 本库无单：每次热读 `pay.properties` 的 `alipay_forward_notify_url`，把原始 form body POST 过去（不跟随 302，超时 5s/10s）；目标 2xx 且响应 `success` 才回 `success`，否则回 `fail`。为空直接回 `fail`。
  - `order_info` 异常：回 `fail`，不转发。

## 4. qy alipay 模块配套（同证书共用）

- 账户表 `alipay_account_info` 需配置 `env_address`（如 `https://game.zhishuhe.cn`），用于拼 `return_url = env_address + /pay/return`；回调地址按账户配置/上游传入规则处理。
- 部署位置：zhishuhe 机器 `/www/wwwroot/pay/qy-module-alipay-server.jar`（JDK17，端口 48095，日志 `/home/www/logs/alipay-server.log`）。
- 方案细节见 [qy-alipay-callback-plan.md](../qy-alipay-callback-plan.md)。

## 5. 验证脚本

- `probe.sh`：查看各站 gm 目录、pay.properties、gm.properties 账号、进程与端口。
- `check_urls.sh <域名> <gm目录>`：检查 pay.properties 三项 URL、Java 常量、Nginx `/pay/` 反代端口。
- `verify_site.sh <port_pay> <port_admin> <port_api> <tag>`：本地健康检查（admin 登录用环境变量 `ADMIN_USER` / `ADMIN_PASS`）。
