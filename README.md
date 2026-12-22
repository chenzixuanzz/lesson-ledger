# 课时账本（iOS 原生 App）

给课后辅导老师使用的独立 iPhone 应用：用一张周课表看清每周要去哪些机构、上哪些孩子的课；同一机构下的不同学生可以分别设置每节课单价，并按机构每月 1 号 / 15 号发薪日自动汇总结算周期内该拿多少课时费；支持隐藏课表上的价格，以及通过 iCloud Drive 文件夹在多台设备间同步课表。

- 原生 SwiftUI，不依赖浏览器、不嵌入网页
- 最低系统：iOS 17
- 仅 iPhone（`TARGETED_DEVICE_FAMILY = 1`），界面按屏幕宽度自适应，横屏或折叠屏展开后可获得更宽松的课表网格
- 所有数据保存在手机本地的 JSON 文件中，不上传服务器

## 功能

### 1. 周课表

- 固定 6 个时段：08:00–10:00、10:00–12:00、13:00–15:00、15:00–17:00、17:30–19:30、19:30–21:30
- 周一到周日七列，顶部显示学期名称、第几周和本周日期范围
- 课程格显示实际上课时间、学生 / 课程名和课时费；颜色代表机构
- 右上角眼睛按钮可一键隐藏 / 显示课时费：隐藏后课程格和本周预计课时费都不显示金额，适合截图发给家长查看空余时段
- 课程会按「开始时间最接近哪个时段」自动放入对应的时段行，例如 19:00 的课会放入第 6 节（19:30–21:30），与常见课程表软件的习惯一致
- 点击课程格：编辑或删除
- 点击空格：添加单节课程
- 顶部「+」：批量添加课程或添加单节课程
- 点击学期标题：设置学期名称、第 1 周开始日期、总周数

### 2. 批量添加课程

一次填写以下信息，生成多节固定课程：

- 勾选周次：第 1 周到学期总周数，可跨周、可跳选
- 勾选星期：周一到周日，可多选
- 开始 / 结束时间
- 机构
- 学生：可从该机构已有学生里选择，也可以选「＋ 新增学生」，填写姓名、可选年级和自己的每节课单价
- 每位学生单独设置「元 / 节」单价；同一机构的不同学生价格互不影响

保存前会自动检查冲突：同一日期、同一时段只能有一节课。如果有冲突，会列出冲突日期和已有课程名，不会写入。

同一批次生成的课程共享批次信息。编辑其中一节时，可以只删除这一节，也可以一次删除整个批次。

### 3. 机构、学生与单价

- 机构名称
- 每月发薪日：每月 1 号或 15 号
- 机构颜色（课表课程格使用）
- 学生名单：同一机构可以添加多位学生，每位学生可设置姓名、年级 / 备注和自己的每节课单价（元 / 节，不按小时折算）
- 机构页卡片直接显示该机构的学生和各自单价
- 添加 / 编辑单节课程时，也可以直接选择「＋ 新增学生」并填写该学生单价，学生会自动归到所选机构名下
- 单节课程仍支持「本节单独改价」，仅影响那一节；正常情况留空即按学生单价结算

### 4. 课时费结算

结算页选择「发薪月」，自动计算该月各机构的发薪金额。

结算区间按发薪日切分：

| 发薪日 | 统计区间 | 例子 |
| --- | --- | --- |
| 每月 1 号 | 上月 1 日到上月最后一天 | 12 月 1 日发薪，统计 11 月 1 日–11 月 30 日 |
| 每月 15 号 | 上月 15 日到本月 14 日 | 12 月 15 日发薪，统计 11 月 15 日–12 月 14 日 |

- 顶部分薪合计：所有机构该发薪月的金额总和、机构数、总节数
- 每个机构一张卡片：发薪日、结算区间、总金额、总节数
- 点击「核对明细」：按学生（带年级 / 备注）分组，列出节数、该学生单价、小计和实际上课日期
- 金额计算规则：优先使用单节自定义价；否则使用该课程学生的个人单价；兼容旧数据时回退到机构单价。`每位学生的单价 × 该结算区间内该学生的课程节数`

### 5. 备份与 iCloud Drive 多设备同步

- 「备份」标签页支持选择 iCloud Drive 里的一个文件夹（通过系统「文件」选择器），不需要付费开发者账号、也不用网页
- 连接后，每次修改课表都会自动把 `lesson-ledger-data.json` 写回这个文件夹；另一台 iPhone / iPad 选择同一个文件夹后即可查看同一份课表
- 打开 App、进入备份页或点「立即同步」时会检查云端更新；两台设备都改过数据时会提示冲突，让你选择「用云端覆盖本机」或「用本机覆盖云端」
- 也支持手动导出 `.json` 备份文件和从备份文件恢复
- 说明：这是基于 iCloud Drive 文件的多设备同步，不是 CloudKit 实时推送；需要各设备登录同一 Apple ID 并开启 iCloud Drive

### 6. 示例数据

首次打开会带入 3 家示例机构、6 个时段和若干示例课程（覆盖当前周以及之前 6 周，方便直接看到结算效果）。在「机构」页右上角菜单可以：

- 恢复示例数据
- 清空全部数据

清空后即可录入自己的机构和课程。

## 目录结构

```text
LessonLedger/
├── project.yml                      # XcodeGen 工程配置
├── .github/workflows/
│   ├── ios-build.yml                # 不签名编译检查
│   └── ios-testflight.yml           # 归档、签名并上传 TestFlight
├── LessonLedger/
│   ├── LessonLedgerApp.swift
│   ├── RootView.swift
│   ├── Models/Models.swift
│   ├── Engine/ScheduleEngine.swift   # 日期、时段、金额格式化
│   ├── Engine/SettlementEngine.swift # 1号 / 15号结算计算
│   ├── Store/AppStore.swift          # 本地 JSON 持久化
│   ├── Store/SampleData.swift
│   ├── Theme/Theme.swift
│   ├── Components/                   # 周课表网格、结算卡片、表单组件
│   ├── Features/Schedule/            # 周课表、批量添加、单节编辑、学期设置
│   ├── Features/Settlement/          # 结算页
│   ├── Features/Institutions/        # 机构列表与编辑
│   └── Resources/
│       ├── Assets.xcassets           # App 图标与强调色
│       └── PrivacyInfo.xcprivacy     # 隐私清单
└── README.md
```

## 验证状态

- 已完成：Swift 语法解析检查（全部 19 个 `.swift` 文件无语法错误）、排课与结算逻辑的样例数据模拟、工作流 YAML / plist 格式校验。
- 尚未完成：在 Xcode 中编译、模拟器运行、真机运行和 App Store 签名上传。这些步骤必须在 macOS / GitHub Actions 上执行，以首次 `iOS Build Check` 和 `iOS TestFlight` 的实际结果为准。
- 如果首次云端构建报错，保留失败日志即可继续修复；不需要你自己改 Swift 代码。

## 没有 Mac，如何装到 iPhone 上

你只有 Windows 和 Apple 开发者账号也可以完成：用 GitHub Actions 提供的云端 macOS 构建，自动签名后直接上传 TestFlight，再在 iPhone 上用 TestFlight 安装。

> 我当前在 Windows 环境中完成代码，无法在本机运行 Xcode 编译，也不能代替你登录 Apple / GitHub 账号。下面步骤需要你操作一次；第一次云端编译会验证 Swift 代码。

### 准备 1：在 Apple 侧建好 App 记录

1. 登录 [Apple Developer](https://developer.apple.com/account)，确认会员有效，并记下 **Team ID**（Membership details 页面）。
2. 在 Identifiers 中注册一个 App ID（Bundle ID），例如 `com.laoshi.lessonledger`。要唯一，建议用你自己的拼音或域名前缀。
3. 登录 [App Store Connect](https://appstoreconnect.apple.com)，在「App」中新建一个 App：
   - 平台：iOS
   - 名称：课时账本（或你喜欢的名字）
   - Bundle ID：选择上一步注册的那个
   - SKU：任意英文，例如 `lessonledger001`
4. 在「商务」中确认已同意最新协议（协议、税务和银行业务页面没有黄色未处理横幅），否则上传会被拒。
5. 创建 App Store Connect API Key：
   - 进入「用户和访问」→「集成」→「App Store Connect API」
   - 点「+」新建密钥，名称随意，权限选择 **Admin**（需要自动创建证书与描述文件）
   - 必须选择 **Team Key**，不要用 Individual Key
   - 记下页面顶部的 **Issuer ID** 和密钥列表里的 **Key ID**
   - 下载 `.p8` 文件（只能下载一次，妥善保存）

### 准备 2：上传到 GitHub

1. 在 GitHub 新建一个仓库，例如 `lesson-ledger`。
2. 把本目录 `LessonLedger` 里的全部文件上传到仓库根目录，确保 `project.yml`、`.github`、`LessonLedger` 文件夹在仓库根目录下。
3. 打开仓库「Settings」→「Secrets and variables」→「Actions」：
   - 在 **Variables** 新建：`APP_BUNDLE_ID` = 你的 Bundle ID
   - 在 **Secrets** 新建以下 4 个：

| 名称 | 填什么 |
| --- | --- |
| `APPLE_TEAM_ID` | Apple Developer 的 Team ID（不是 Issuer ID） |
| `ASC_KEY_ID` | API Key 的 Key ID |
| `ASC_ISSUER_ID` | App Store Connect API 页面顶部的 Issuer ID |
| `ASC_PRIVATE_KEY` | 下载的 `.p8` 文件全文，包含 `-----BEGIN PRIVATE KEY-----` 和 `-----END PRIVATE KEY-----` 两行 |

### 第一步：先跑编译检查

上传后进入仓库「Actions」：

1. 打开 `iOS Build Check`，点 `Run workflow`。
2. 它会安装 XcodeGen、生成 Xcode 工程，并在 iOS 模拟器目标上做不签名编译。
3. 出现红色错误时，把失败步骤的日志保留下来；这一步不需要任何 Apple 密钥。

### 第二步：上传到 TestFlight

1. 进入「Actions」→ `iOS TestFlight` → `Run workflow`；也可以推送一个 `v1.0.0` 标签触发。
2. 工作流会：
   - 安装 XcodeGen 并生成工程
   - 通过 App Store Connect API Key 让 Xcode 自动申请签名证书与描述文件
   - 归档 Release 版本
   - 用 `method=app-store-connect`、`destination=upload` 导出并直接上传 App Store Connect
3. 上传成功后，到 App Store Connect → TestFlight 等待构建处理完成（通常几分钟到十几分钟）。
4. 在 iPhone 上从 App Store 安装 TestFlight，用你的 Apple ID 登录；在 App Store Connect → TestFlight → 内部测试 中把自己加入内部测试员并分配构建，随后即可在 TestFlight 中安装「课时账本」。

### 后续更新版本

- 修改 `ios-testflight.yml` 顶部的 `APP_VERSION`（例如 `1.0.1`），或重新打一个 tag（如 `v1.0.1`）。
- 每次运行的 `GITHUB_RUN_NUMBER` 会自动作为构建号，不需要手动改。
- GitHub 私有仓库的 macOS 构建分钟数按 10 倍计费；公开仓库免费。建议开发阶段用 `iOS Build Check` 验证，只在要安装时跑 `iOS TestFlight`。

## 数据边界

- 数据保存在手机本地 `Documents/lesson-ledger-data.json`，删除 App 会同时删除本机数据；如已连接 iCloud Drive 同步文件夹，还会在该文件夹中保留一份 `lesson-ledger-data.json` 备份。
- 首次升级到「学生独立单价」版本时，会自动把旧版课程按「机构 + 学生姓名」迁移成学生档案，不改变已有课程的结算金额。
- 目前没有账号登录、CloudKit 自动同步、通知提醒；iCloud Drive 同步需各设备手动选择同一个文件夹。
- 没有接入真实支付或工资发放，只是按你的排课记录计算应结课时费。

## 如果以后有 Mac

```bash
brew install xcodegen
cd LessonLedger
xcodegen generate
open LessonLedger.xcodeproj
```

把 `project.yml` 中的 `__DEVELOPMENT_TEAM__` 和 `__BUNDLE_ID__` 替换成自己的值，即可在 Xcode 中选择真机运行。