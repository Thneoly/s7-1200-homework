# 作业二 PROFINET 通信及诊断 — 提交包

打开方式：用 TIA Portal V18 打开 `01_工程\HW2_PN\HW2_PN.ap18`。

## 内容

| 目录 | 内容 |
|---|---|
| 01_工程 | TIA 工程（组态、程序、PLC 变量、监控表都在里面） |
| 02_文档 | 设计说明、实验指导书 |
| 03_源文件 | 两台 PLC 的 SCL 源文件、PLC 变量表 |
| 04_监控表导入文件 | 监控表的导入文件（工程重建时用） |

## 工程结构

- 一个项目，三个站：PLC_1（IO 控制器）、ET200SP（IO 设备）、PLC_2（智能 IO 设备）
- IO 系统 `pn_io_system`；ET200SP 和 PLC_2 都分配给 PLC_1
- 传输区：PLC_1 的 Q100 ↔ PLC_2 的 I2

| 条目 | 实现 |
|---|---|
| c | PLC_1：DeviceStates → devState[1] → Q0.0 |
| d | PLC_1：DeviceStates → devState[0] → Q0.1 |
| e | PLC_2：ModuleStates → modState[0] → Q0.0 |
| f | PLC_1：ModuleStates → modState[0] → Q100.0 → 传输区 → PLC_2 的 I2.0 AND Clock_0.5Hz → Q0.1 |

## 验证状态

- 编译：TIA 界面全部重建，两台 PLC 均 0 错误
- 程序逻辑：可在 PLCSIM 里用模拟开关验证（见实验指导书 §12）
- 真实故障态（c/d/e/f）：待实机或远程实验室
- a、b 条：待实机或远程实验室

## 注意

- 监控表最上面的 `simMode` 是仿真用的总开关，**实机时保持 FALSE**
- ET200SP 的模块型号、固件版本、电位组是按目录默认组态的，实机时要对照实物核对（见设计说明 §8）
