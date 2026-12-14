# 作业二 PROFINET 通信及诊断 — 纯诊断版

打开：TIA Portal V18 → `01_工程/HW2_PN/HW2_PN_PRUNE.ap18`

程序只使用 DeviceStates 和 ModuleStates 两条诊断指令，不含任何仿真辅助代码。

## 内容

| 目录 | 内容 |
|---|---|
| 01_工程 | TIA 工程 |
| 02_文档 | 设计说明 |
| 03_源文件 | SCL 源文件 |
| 04_监控表导入文件 | 监控表（PLC_1 19 行 / PLC_2 9 行） |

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
- 真实故障态 c/d/e/f：未验证（无实机）
- a、b 条：未操作
