# 作业二 PROFINET 通信及诊断 — 仿真版

打开：TIA Portal V18 → `01_工程/HW2_PN/HW2_PN.ap18`

## 与纯诊断版的区别

本版程序里多一组**仿真辅助变量**（`simMode` 等），用于在没有实机时于 PLCSIM 中验证程序逻辑。
`simMode` 默认 FALSE，此时辅助变量不起作用，程序行为与纯诊断版一致。

| PLC | 辅助变量 | 置 1 后的效果 |
|---|---|---|
| PLC_1 | simEtComm | c 条判据成立 → Q0.0 |
| PLC_1 | simPnAny | d 条判据成立 → Q0.1 |
| PLC_1 | simEtMod | f 条判据成立 → Q100.0 |
| PLC_2 | simSelfPn | e 条判据成立 → Q0.0 |
| PLC_2 | simEtMod | f 条判据成立 → Q0.1 闪烁 |

**实机上请保持 simMode = FALSE。**

## 内容

| 目录 | 内容 |
|---|---|
| 01_工程 | TIA 工程 |
| 02_文档 | 设计说明、实验指导书（§12 为仿真验证步骤） |
| 03_源文件 | SCL 源文件（含辅助变量） |
| 04_监控表导入文件 | 监控表（PLC_1 22 行 / PLC_2 12 行，含辅助开关行） |

## 工程结构

一个项目三个站：PLC_1（IO 控制器）、ET200SP（IO 设备）、PLC_2（智能 IO 设备）。IO 系统 `pn_io_system`。
传输区：PLC_1 的 Q100 ↔ PLC_2 的 I2。

| 条目 | 实现 |
|---|---|
| c | PLC_1：DeviceStates → devState[1] → Q0.0 |
| d | PLC_1：DeviceStates → devState[0] → Q0.1 |
| e | PLC_2：ModuleStates → modState[0] → Q0.0 |
| f | PLC_1：ModuleStates → modState[0] → Q100.0 → 传输区 → PLC_2 I2.0 AND Clock_0.5Hz → Q0.1 |

## 验证状态

- 编译：TIA 界面软件和硬件全部重建，两台 PLC 均 0 错误
- 程序逻辑：见实验指导书 §12（仿真验证）
- 真实故障态 c/d/e/f：未验证（无实机，PLCSIM 不仿真 PROFINET IO 站故障）
- a、b 条：未操作
