# 【RPA进程监控调试项目】

# SAP 卡死监控与自动重启脚本

本项目提供了一套 PowerShell 脚本，用于解决 RPA 机器人在执行过程中因 SAP GUI 卡死或无响应而导致流程中断的问题。脚本通过监控 SAP 进程的响应状态和 CPU 活动，在判定异常后自动清理相关进程并重启 RPA。

## 目录
- [功能特性](#功能特性)
- [文件清单](#文件清单)
- [快速开始](#快速开始)
- [配置说明](#配置说明)
- [部署建议](#部署建议)
- [故障排查](#故障排查)

## 功能特性
- **双重检测机制**：
  1. **窗口响应检测**：监控 SAP 进程的 `Responding` 状态。
  2. **CPU 活动检测**：监控 SAP 进程在指定时间内的 CPU 时间增量，防止“假死”（界面无响应但进程未挂起）。
- **自动恢复**：
  - 判定卡死后，强制结束指定的 RPA 和 SAP 进程。
  - 自动调用用户配置的启动命令重新拉起 RPA。
- **日志记录**：详细记录监控状态、异常触发及恢复操作到日志文件。
- **高度可配置**：支持自定义进程名、检测间隔、判定阈值等。

## 文件清单
| 文件路径 | 说明 |
| --- | --- |
| `scripts/sap_watchdog.ps1` | 核心监控脚本（PowerShell），负责检测与恢复逻辑。 |
| `scripts/start_rpa_example.bat` | RPA 启动脚本示例。**请根据实际环境修改此文件中的路径。** |

## 快速开始

### 1. 环境准备与安装
1.  确保运行机器为 Windows 系统，并已安装 PowerShell（Windows 自带）。
2.  **建议安装路径**：在 C 盘根目录创建文件夹 `C:\rpa`，并将本项目所有文件放入该目录。
    *   推荐目录结构：
        *   `C:\rpa\scripts\sap_watchdog.ps1`
        *   `C:\rpa\scripts\start_rpa_example.bat`
        *   `C:\rpa\logs\` (自动创建)

### 2. 修改配置
打开 `scripts/start_rpa_example.bat`，将 `RPA_HOME` 和 `RPA_EXE` 修改为你实际的 RPA 程序安装路径。

### 3. 手动测试运行
以**管理员身份**打开 PowerShell 终端，进入项目目录（例如 `C:\rpa`），执行以下命令：

```powershell
# 允许执行脚本（如果尚未开启）
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope Process

# 运行监控脚本
.\scripts\sap_watchdog.ps1 `
  -SapProcessNames "saplogon", "saplgpad" `
  -RpaProcessNames "rap", "RPAClient", "RPAService" `
  -CheckIntervalSec 15 `
  -FreezeConfirmChecks 4 `
  -CpuDeltaThresholdSec 0.05 `
  -RestartRpaCommand "C:\rpa\scripts\start_rpa_example.bat" `
  -LogFile "C:\rpa\logs\sap_watchdog.log"
```

如果看到 `INFO SAP Watchdog started`，说明脚本已正常启动。

## 配置说明

脚本 `sap_watchdog.ps1` 支持以下参数：

| 参数名 | 类型 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `SapProcessNames` | String[] | `saplogon`, `saplgpad` | 需要监控的 SAP 进程名称列表（不带 .exe）。 |
| `RpaProcessNames` | String[] | `rap`, `RPAClient`, `RPAService` | 在恢复时需要被强制结束的 RPA 进程名称列表。 |
| `CheckIntervalSec` | Int | `15` | 监控循环的检查间隔（秒）。 |
| `FreezeConfirmChecks` | Int | `4` | 连续检测到异常多少次后才判定为卡死并执行重启。 |
| `CpuDeltaThresholdSec` | Double | `0.05` | CPU 时间增量阈值（秒）。如果在检查间隔内 CPU 增长小于此值，视为低活动。 |
| `RestartRpaCommand` | String | `C:\rpa\start_rpa.bat` | 用于重启 RPA 的命令或脚本的完整路径。 |
| `LogFile` | String | `C:\rpa\logs\sap_watchdog.log` | 日志文件输出路径。 |

## 部署建议

为了实现无人值守的自动恢复，建议使用 **Windows 任务计划程序** 将脚本配置为开机自启。

### 使用命令行创建任务计划
以管理员权限打开 CMD 或 PowerShell，执行以下命令（注意替换路径）：

```cmd
schtasks /Create /TN "SAP_Watchdog" /SC ONSTART /RU SYSTEM /RL HIGHEST /TR "powershell.exe -ExecutionPolicy Bypass -WindowStyle Hidden -File C:\rpa\scripts\sap_watchdog.ps1 -RestartRpaCommand 'C:\rpa\scripts\start_rpa_example.bat' -LogFile 'C:\rpa\logs\sap_watchdog.log'"
```

*   `/TN "SAP_Watchdog"`: 任务名称。
*   `/SC ONSTART`: 触发器，开机启动。
*   `/RU SYSTEM`: 以 SYSTEM 账户运行（确保有杀进程权限）。
*   `/RL HIGHEST`: 使用最高权限运行。

## 故障排查

1.  **脚本无法运行，提示权限错误**：
    *   确保 PowerShell 执行策略允许运行脚本：`Set-ExecutionPolicy RemoteSigned`。
    *   右键脚本文件 -> 属性，勾选“解除锁定”（如果存在）。

2.  **误判卡死**：
    *   如果 SAP 正常处于空闲状态被误判，请尝试减小 `CpuDeltaThresholdSec` 或增大 `FreezeConfirmChecks`。
    *   检查日志文件，确认是因 `Responding=false` 还是 `Low CPU` 触发的重启。

3.  **RPA 重启失败**：
    *   检查 `RestartRpaCommand` 路径是否正确。
    *   手动运行 `start_rpa_example.bat` 确认是否能正常启动 RPA。
