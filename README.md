# S7-1200 液压站数字孪生 — 作业工程

S7-1200 液压站控制程序作业（作业一已完成；作业二/三为只读题目），
以及后续数字孪生（PLCSIM + Factory I/O）的载体项目。

## 目录

| 目录 | 内容 |
|---|---|
| `01-课程资料/` | 作业一/二/三题目与概述 PDF、模板归档 zap15/zap18（**原件，勿直接修改**） |
| `02-交付/` | 设计说明 v1.1、**实验指导书**（新手版，13 个实验）、**制作指导书**（从模板一步步做）；`archive/` 存旧版 |
| `03-程序/` | SCL 源码 `HydControl.scl`（单一事实来源，改程序只改这里） |
| `04-工程/` | TIA 工程 `HydProgramTemplate_V18`（**流水线产物，可随时重建**） |
| `05-工具/` | `pipeline/` 一键流水线脚本与用法 |
| `练习/` | 课程练习包（1200 V3.0），学习资料 |

## 一键流水线（恢复模板 → 导入 SCL → 编译 → 保存）

前置（一次性，均已配置好）：
- TIA Openness 白名单（powershell.exe）与 `Siemens TIA Openness` 用户组
- 计划任务 `TiaPipeline45110`（S4U，免注销刷新令牌）
- ALM 许可服务运行中（V6.2 SP5+）

```powershell
schtasks /Run /TN TiaPipeline45110
# 日志: 05-工具\pipeline\run_all_log.txt，成功标志 [OK] ALL DONE - 0 errors
```

约 90 秒：从 `HydTemplate.zap18`（ASCII 副本）重建工程到 `04-工程/`，
删除模板 Main，导入 `03-程序/HydControl.scl` 生成 10 块，编译 0 错后保存。

注意：脚本均为 ASCII 编码约定——`step_all.ps1` 中文路径用 `[char]` 码位拼接
（PS 5.1 无 BOM 文件按 GBK 解析），`run_all.cmd` 为 GBK 编码，改文件时勿转 UTF-8。

## 常用入口

- 打开工程（能跑通的成品）：TIA Portal V18 → `04-工程\HydProgramTemplate_V18\HydProgramTemplate_V18.ap18`
- 从零复现作业：`02-交付/作业一制作指导书.md`（从模板到成品的分步教程 + 每块设计思路）
- 跑起来看现象：`02-交付/实验指导书_作业一.md`（下载 PLCSIM + 13 个实验）
- PLCSIM 仿真：S7-PLCSIM V18 **经典版**（Advanced 不支持 S7-1200）
- 测试用例 TC-01..TC-26：见 `02-交付/Hydraulic_Twin_液压站数字孪生总体设计说明_v1.1.md`（下称"设计说明 v1.1"）§11 测试与验收计划
- 系统学 SCL：配套书《从代码到工厂》 https://scl.thneai.com （本地 `D:\PLC\scl`）
