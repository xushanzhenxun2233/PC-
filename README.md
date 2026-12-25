# 内存减负工具（RamCleaner）

面向 Windows 的一键内存减负脚本工具，以 PowerShell 脚本 `ram-tool.ps1` 为核心，`内存减负工具.exe` 为自动提权入口。提供**普通减负**与**游戏模式**两种策略，并对远控、系统组件、工业软件与授权许可组件设置硬性白名单保护。

> 本项目仅为个人自用整理，按「现状」提供。工具会停用第三方服务、计划任务与开机自启项，执行前请确认模式与清理清单，重要工作环境请先备份。

---

## 基本信息

| 项目 | 说明 |
| --- | --- |
| 应用名 | 内存减负工具（精简版） |
| 平台 | Windows（PowerShell 5.1+） |
| 入口 | `内存减负工具.exe`（双击自动 UAC 提权，运行时释放 `ram-tool.ps1`） |
| 核心脚本 | `ram-tool.ps1` |
| 状态与日志 | `state.json`（临时关闭记录）、`restore.log`（永久停用明细） |
| 自恢复计划任务 | `RamCleaner-AutoRestore`（下次登录恢复临时关闭项） |

---

## 两种模式与策略边界

### 1. 普通减负（默认，直接回车）
- **保留**：手机互联软件、远控软件、杀毒软件、系统与驱动组件、有窗口的程序，以及西门子博图 / STEP 7 / TIA Portal / ALM 相关服务、任务与自启。
  - 手机互联软件（OPPO 互联、Apple 移动设备、华为 HiSuite、小米 / vivo / 三星 / 爱思助手、adb 等）为**临时关闭**，记入 `state.json`，下次登录自动恢复。
  - 远控软件（ToDesk、向日葵 AweSun、UU远程 GameViewer、TeamViewer、AnyDesk、RustDesk 等）与杀毒软件（卡巴斯基、火绒、360、电脑管家等）由用户按编号选择保留项，直接回车表示全部保留。
- **永久关闭（不自动恢复）**：其他第三方服务、计划任务、开机自启、商店应用启动项、无窗口后台进程；壁纸引擎与模拟器（MuMu 等）同样按第三方软件永久关闭。

### 2. 游戏模式
- 只保留杀毒软件，其余全部**临时关闭**（远控、手机互联、壁纸、游戏平台、后台服务 / 自启 / 无窗口进程），记入 `state.json`，由计划任务 `RamCleaner-AutoRestore` 在下次登录时自动恢复。
- 例外：`MuMu` 模拟器 / `MuMuRemoteService` 属于「永远清理」，游戏模式下也永久关闭，不随登录恢复。
- 说明：被结束的进程不会自动重开；重新登录后原本的服务与自启项会照常启动。

### 3. 硬性保护（任何模式都不清理）
- 西门子 / 博图相关：路径或名称含 `Siemens`、`Automation License Manager`、`SIMATIC`、`PLCSIM`、`WinCC`、`TIA Portal`、`STEP 7`。
- 授权许可相关：`FlexNet/FlexLM/Flexera/lmgrd/lmadmin`、`Sentinel/HASP/hasplms/SafeNet`、`CodeMeter/Wibu`、`lservnt/RLM/Reprise`、`License Manager/Licensing/LicenseService`、`AdskLicensing/AGMService`、`MathWorks`、`NILicense`、`osppsvc`、`ClickToRunSvc`、`OfficeSoftwareProtection`，以及名称含「授权 / 许可 / 加密锁 / 加密狗」的组件。
- 兜底保护：名称 / 路径 / 描述命中远控关键词但不在已知目录中的，一律跳过；计划清单会单独列出「受保护（远控 / 授权许可相关，不清理）」。

---

## 目录结构

```text
.
├── 内存减负工具.exe   # 唯一入口，内置脚本并自动申请管理员权限
├── ram-tool.ps1       # 脚本本体（exe 运行时释放到同目录，勿单独删除）
└── 使用说明.txt        # 原始使用说明与常见问题
```

> 请把 `内存减负工具.exe` 与 `ram-tool.ps1` 放在**同一文件夹**使用，不要单独移动 exe。若 exe 所在目录不可写，脚本会释放到 `%LOCALAPPDATA%\RamCleaner`。

---

## 使用方法

### 图形入口
双击 `内存减负工具.exe` → UAC 弹窗点「是」→ 选择模式（直接回车为普通减负）→ 同类远控 / 杀毒检测到多个时按编号选择保留项（可多选，回车=全部保留）→ 核对清理清单 → 回车开始，输入 `Q` 取消。

### 命令行
```powershell
# 只预览不改动
powershell -ExecutionPolicy Bypass -File ram-tool.ps1 -DryRun

# 直接进游戏模式 / 普通模式
powershell -ExecutionPolicy Bypass -File ram-tool.ps1 -Mode Game
powershell -ExecutionPolicy Bypass -File ram-tool.ps1 -Mode Normal

# 手动立即恢复临时关闭项
powershell -ExecutionPolicy Bypass -File ram-tool.ps1 -Restore
```

---

## 安全与风险说明

- 本工具需要管理员权限以修改服务、计划任务与自启项；**`-DryRun` 可先预览全部改动**，建议首次使用前运行一次。
- 「普通减负」的永久关闭项**不会自动恢复**，请确认清单中无需要的后台程序（如同步盘、开发环境守护进程）后再执行。
- 工具内置远控、工业控制与授权许可白名单，但白名单无法覆盖所有软件；涉及工作机、生产机请先做系统还原点或完整备份。
- 杀毒软件可能因「停服务 / 改自启 / 登记计划任务」产生启发式误报，可按信任目录方式加入白名单，不要直接运行来路不明的 exe。

---

## 常见问题

<details>
<summary><b>Q1：卡巴斯基等杀毒软件报毒 / 拦截怎么办？</b></summary>

A：脚本需要停用服务、修改自启与登记计划任务，容易被启发式引擎误判为风险行为。可把 `ram-cleaner` 文件夹加入杀毒软件信任区 / 排除项后使用；请确认 exe 来自本仓库。

</details>

<details>
<summary><b>Q2：选错了模式，想恢复被永久关闭的软件？</b></summary>

A：普通模式的永久关闭项不进入 `state.json`，不会自动恢复。可到「任务管理器 → 启动应用」或软件自身设置里重新启用；服务类可在「服务」中把启动类型改回「自动」并启动。明细见 `restore.log`。

</details>

<details>
<summary><b>Q3：游戏模式怎么立刻恢复？</b></summary>

A：重启并重新登录系统，`RamCleaner-AutoRestore` 会自动恢复 `state.json` 中的临时关闭项；也可直接运行 `powershell -ExecutionPolicy Bypass -File ram-tool.ps1 -Restore`。

</details>

<details>
<summary><b>Q4：普通模式和游戏模式能反复切换吗？</b></summary>

A：可以。游戏模式的改动全部记录在 `state.json`，恢复后清空；普通模式的永久关闭项不进 `state.json`，不会被自动恢复，需手动开启。

</details>

<details>
<summary><b>Q5：为什么西门子博图 / 加密狗相关服务没有被关掉？</b></summary>

A：这是刻意的硬性保护。授权许可与工业控制组件（Siemens / STEP 7 / ALM、FlexNet、Sentinel、CodeMeter 等）在任何模式下都跳过，避免软件授权失效或工业环境异常。

</details>

<details>
<summary><b>Q6：能单独移动 exe 吗？</b></summary>

A：不要。`exe` 运行时会释放并调用同目录的 `ram-tool.ps1`；若目录不可写则回退到 `%LOCALAPPDATA%\RamCleaner`。删除 `ram-tool.ps1` 可能导致下次登录自动恢复失败。

</details>

---

## 免责声明

本项目仅供学习交流与个人 Windows 环境维护使用，按「现状」提供。停用服务、计划任务与自启项可能影响系统或第三方软件功能，请在执行前确认清单并自行备份；由此产生的风险由使用者自行承担。

## 许可证

本仓库暂未附带 `LICENSE` 文件，源码按「现状」提供，仅供学习参考。
