# PROFINET 通信及诊断 作业二设计说明

| 项目 | 内容 |
|---|---|
| 题目 | 1# S7-1200 作为 PROFINET 控制器连接 ET200SP 分布式 IO，2# S7-1200 作为 PROFINET IO 设备 |
| 工程 | `HW2_PN.ap18`（TIA Portal V18 Update 4） |
| 软件 | STEP 7 Professional V18 UPD4 |
| 日期 | 2026-12-13 |
| 验证状态 | 编译通过；程序逻辑已在 PLCSIM 仿真中验证（见 §9）；故障态待实机 |

---

## 1 题目要求

| 条目 | 要求 | 实现方式 |
|---|---|---|
| a | 通过"在线 → 硬件检测 → 网络中的 PROFINET 设备"获取 ET200SP 信息 | 操作，见 §7.1 |
| b | 通过自动检测方式获取 S7-1200 CPU 信息 | 操作，见 §7.2 |
| c | 1# CPU：ET200SP 通信故障（网线断开）时，立即置位 Q0.0 | DeviceStates |
| d | 1# CPU：任何 PN 设备通信故障时，立即置位 Q0.1 | DeviceStates |
| e | 2# CPU：PN 通信故障时，立即置位 Q0.0 | ModuleStates |
| f | ET200SP 模块故障（如 24V 电源缺失）时，2# CPU 的 Q0.1 以 0.5Hz 闪烁 | ModuleStates + 传输区 + 时钟存储器 |

题目注：c、d 步骤可用 1# 的 Q1.0 控制 ET200SP 供电、Q0.7 控制 2# 供电；e 步骤可用 2# 的 Q0.6 控制 1# 供电；f 步骤可用 1# 的 Q1.1 控制 ET200SP 模块供电。

## 2 系统结构

```
                 PROFINET 子网 PN_Net
   ┌───────────────────┼───────────────────┐
 PLC_1              ET200SP               PLC_2
 IO 控制器          IO 设备               智能 IO 设备
 设备编号 0         设备编号 1            设备编号 2
 CPU 1214C          IM 155-6 PN ST        CPU 1214C
                    DI16 ×2, DQ8 ×1
   │
   ├─ Q0.0  c) ET200SP 通信故障
   ├─ Q0.1  d) 任意 PN 设备通信故障
   ├─ Q100.0 ──传输区──► PLC_2 的 I2.0   ET200SP 模块故障
   ├─ Q1.0 / Q0.7 / Q1.1                   测试用供电控制
                                      PLC_2
                                       ├─ Q0.0  e) PN 通信故障
                                       ├─ Q0.1  f) 0.5Hz 闪烁
                                       └─ Q0.6  测试用供电控制
```

三个站在**同一个项目**里。ET200SP 和 PLC_2 **都分配给 PLC_1** 作为其 IO 设备。

### 2.1 硬件组态

| 站 | 设备 | 订货号 / 版本 | 备注 |
|---|---|---|---|
| PLC_1station | CPU 1214C DC/DC/DC | 6ES7 214-1AG40-0XB0 / V4.2 | IO 控制器，IP 192.168.0.1 |
| ET200SP_station | IM 155-6 PN ST | 6ES7 155-6AU00-0BN0 / V3.3 | 槽 0，接口模块 |
| | DI 16x24VDC ST | 6ES7 131-6BH00-0BA0 / V1.1 | 槽 1、2 |
| | DQ 8x24VDC/0.5A ST | 6ES7 132-6BF00-0BA0 / V1.1 | 槽 3 |
| PLC_2station | CPU 1214C DC/DC/DC | 6ES7 214-1AG40-0XB0 / V4.2 | 智能 IO 设备，IP 192.168.0.2 |

IO 系统：`pn_io_system`（编号 100）。

**接口模块选用 ST 型的理由**：作业 f 条要求诊断 ET200SP 上的模块故障。BA（基本型）接口模块不支持模块诊断，只有 ST（标准型）及以上才支持 ModuleStates。

### 2.2 智能设备与传输区

PLC_2 的 PROFINET 接口 → 操作模式 → 勾选"IO 设备"，已分配的 IO 控制器选 PLC_1 的 PROFINET 接口。

| 传输区 | 方向 | IO 控制器侧地址 | 智能设备侧地址 | 长度 |
|---|---|---|---|---|
| 传输区_1 | 设备 → 控制器 | I100 | Q2 | 1 字节 |
| 传输区_2 | 控制器 → 设备 | Q100 | I2 | 1 字节 |

f 条使用传输区_2：PLC_1 写 Q100.0，PLC_2 读 I2.0。

### 2.3 时钟存储器

PLC_2 的 CPU 属性 → 系统和时钟存储器 → 启用，时钟存储器起始字节 MB0。启用后 TIA 自动生成 `Clock_0.5Hz`（%M0.7），周期 2 秒。系统存储器起始字节为 MB1，两者不重叠。

## 3 PLC 变量

### 3.1 PLC_1

| 变量 | 数据类型 | 地址 | 用途 |
|---|---|---|---|
| etCommFault_Q | Bool | %Q0.0 | c) ET200SP 通信故障 |
| anyPnFault_Q | Bool | %Q0.1 | d) 任意 PN 设备通信故障 |
| etModFault_toPLC2 | Bool | %Q100.0 | f) ET200SP 模块故障，经传输区送 2# |
| etSupply | Bool | %Q1.0 | 测试：ET200SP 供电 |
| plc2Supply | Bool | %Q0.7 | 测试：2# CPU 供电 |
| etModuleSupply | Bool | %Q1.1 | 测试：ET200SP 模块供电 |

### 3.2 PLC_2

| 变量 | 数据类型 | 地址 | 用途 |
|---|---|---|---|
| pnFault_Q | Bool | %Q0.0 | e) PN 通信故障 |
| etModFlash_Q | Bool | %Q0.1 | f) ET200SP 模块故障 0.5Hz 闪烁 |
| etModFault_fromPLC1 | Bool | %I2.0 | f) 传输区输入，来自 1# |
| plc1Supply | Bool | %Q0.6 | 测试：1# CPU 供电 |
| Clock_0.5Hz | Bool | %M0.7 | 时钟存储器自动生成 |

## 4 程序设计

### 4.1 诊断指令说明

依据西门子官方文档《S7-1200 与分布式 IO 设备的诊断功能》：

**DeviceStates** —— 诊断网络中的设备

| 参数 | 本作业取值 | 说明 |
|---|---|---|
| LADDR | `"Local~pn_io_system"` | IO 系统硬件标识符，类型 HW_IOSYSTEM |
| MODE | 2 | 1 = 已组态，**2 = 故障**，3 = 已禁用，4 = 存在，5 = 有问题 |
| STATE | `Array[0..1023] of Bool` | 位 0 = 组显示（任一设备故障即为 1）；位 n = 设备编号 n 的状态 |
| 返回值 | Int | 0 = 指令正常，非 0 = 错误代码 |

**ModuleStates** —— 诊断设备里的模块

| 参数 | 本作业取值 | 说明 |
|---|---|---|
| LADDR | IO 设备的硬件标识符 | 类型 HW_DEVICE |
| MODE | 2 | 含义同上 |
| STATE | `Array[0..127] of Bool` | 位 0 = 组显示；**位 n = 槽位 n−1** |
| 返回值 | Int | 0 = 指令正常 |

### 4.2 PLC_1 程序（DB_PN_Diag + Main）

| 网络 | 逻辑 | 对应条目 |
|---|---|---|
| 1 | `devError := DeviceStates("Local~pn_io_system", 2, devState)` | — |
| 2 | `modError := ModuleStates("IM155-6_PN_ST~IODevice", 2, modState)` | — |
| 3 | `Q0.0 := devState[1]` | **c**：ET200SP 设备编号为 1 |
| 4 | `Q0.1 := devState[0]` | **d**：组显示位，任意设备故障 |
| 5 | `Q100.0 := modState[0]` | **f**：ET200SP 任一模块故障 → 传输区 |

### 4.3 PLC_2 程序（DB_Diag_2 + Main）

| 网络 | 逻辑 | 对应条目 |
|---|---|---|
| 1 | `modError := ModuleStates("Local~PROFINET_接口_1~IODevice", 2, modState)` | — |
| 2 | `Q0.0 := modState[0]` | **e**：本机作为 IO 设备的故障 |
| 3 | `Q0.1 := I2.0 AND Clock_0.5Hz` | **f**：1# 传来的故障信号 与 0.5Hz 相与 |

### 4.4 故障模拟层（仅用于仿真验证）

PLCSIM 不仿真 PROFINET IO（西门子官方说明），仿真里触发不了真实的 IO 设备故障。为了能在仿真里验证程序逻辑，每台 PLC 的 DB 里加了一组模拟变量，判据按下式计算：

```
判据 = 真实诊断位  OR  ( simMode AND 模拟位 )
```

| PLC | 模拟变量 | 置位后的效果 |
|---|---|---|
| PLC_1 | simEtComm | c 条判据成立 → Q0.0 |
| PLC_1 | simPnAny | d 条判据成立 → Q0.1 |
| PLC_1 | simEtMod | f 条判据成立 → Q100.0 |
| PLC_2 | simSelfPn | e 条判据成立 → Q0.0 |
| PLC_2 | simEtMod | f 条判据成立 → Q0.1 闪烁 |

`simMode` 默认 FALSE，此时模拟位不起作用，程序就是纯诊断，**与实机行为一致**。实机时保持 FALSE。

**模拟层验证的是什么、不验证什么**：它验证"判据 → 输出 → 传输区 → 闪烁"这段程序逻辑；它**不**验证 DeviceStates / ModuleStates 在真实故障下的行为，那部分只能在实机上确认。

### 4.5 设计要点

**e 条为什么用 ModuleStates 而不是 DeviceStates**
PLC_2 自己是从站，DeviceStates 只能看"别人"，看不到自己。改用 ModuleStates 诊断本机 PROFINET 接口下的 IODevice（硬件标识符），MODE 选故障，看组显示位。另一种做法是在 OB86 里判断（Event_Class = 16#39，Fault_ID = 16#CB）。

**f 条为什么要经过 1# 中转**
ET200SP 连在 PLC_1 上，和 PLC_2 没有直接关系。PLC_2 无法直接诊断 ET200SP，所以由 PLC_1 用 ModuleStates 诊断，再通过传输区把"有模块故障"这一个位传给 PLC_2。

**0.5Hz 为什么用时钟存储器**
CPU 自带时钟存储器，启用后 M0.7 就是 0.5Hz，不需要自己写定时器。

**数组长度必须建满**
DeviceStates 的 STATE 必须是 0..1023，ModuleStates 必须是 0..127，不能按实际设备数建小数组，否则指令报错。

**MODE 必须选 2**
MODE = 1 是"已组态"，诊断不出故障。本作业一律用 2。

**指令的返回值必须用 Int 接收**
两条指令返回 Int 型错误代码，必须写成 `"DB".err := "DeviceStates"(...)`。用 Bool 接会报类型转换错误，不接会报"该函数返回了一个值"。

## 5 监控表

已建两张监控表，带注释，就在工程里。实机测试时用它来观察判据位和输出位。

**PLC_1 → 作业2_PLC1诊断（22 行）**

| 变量 | 类型 | 注释 |
|---|---|---|
| "DB_PN_Diag".simMode | Bool | ★仿真总开关（实机保持 FALSE） |
| "DB_PN_Diag".simEtComm | Bool | 模拟：ET200SP 通信故障 → 测 c 条 |
| "DB_PN_Diag".simPnAny | Bool | 模拟：其他 PN 设备故障 → 测 d 条 |
| "DB_PN_Diag".simEtMod | Bool | 模拟：ET200SP 模块故障 → 测 f 条 |
| "DB_PN_Diag".devState[0] | Bool | 真实诊断：任意 IO 设备通信故障 |
| "DB_PN_Diag".devState[1] | Bool | 真实诊断：ET200SP（编号 1）通信故障 |
| "DB_PN_Diag".devState[2] | Bool | 真实诊断：PLC_2（编号 2）通信故障 |
| "DB_PN_Diag".devError | Int | DeviceStates 返回值 |
| "DB_PN_Diag".modState[0] | Bool | 真实诊断：ET200SP 任一模块故障 |
| "DB_PN_Diag".modState[2] / [3] / [4] | Bool | 真实诊断：槽 1 / 2 / 3 的模块故障 |
| "DB_PN_Diag".modError | Int | ModuleStates 返回值 |
| "DB_PN_Diag".etCommFault / anyPnFault / etModFault | Bool | 三条的判据（真实 OR 模拟） |
| "etCommFault_Q" | Bool | **c 条输出** %Q0.0 |
| "anyPnFault_Q" | Bool | **d 条输出** %Q0.1 |
| "etModFault_toPLC2" | Bool | **f 条输出** %Q100.0 |
| "etSupply" / "plc2Supply" / "etModuleSupply" | Bool | 测试：三个供电控制点 |

**PLC_2 → 作业2_PLC2诊断（12 行）**

| 变量 | 类型 | 注释 |
|---|---|---|
| "DB_Diag_2".simMode | Bool | ★仿真总开关（实机保持 FALSE） |
| "DB_Diag_2".simSelfPn | Bool | 模拟：本机 PN 通信故障 → 测 e 条 |
| "DB_Diag_2".simEtMod | Bool | 模拟：收到模块故障 → 测 f 条 |
| "DB_Diag_2".modState[0] | Bool | 真实诊断：本机 IO 设备通信故障 |
| "DB_Diag_2".modError | Int | ModuleStates 返回值 |
| "DB_Diag_2".pnFault / etModFault | Bool | 两条的判据 |
| "etModFault_fromPLC1" | Bool | 传输区输入 %I2.0 |
| "pnFault_Q" | Bool | **e 条输出** %Q0.0 |
| "etModFlash_Q" | Bool | **f 条输出** %Q0.1 |
| "Clock_0.5Hz" | Bool | 时钟存储器 %M0.7 |
| "plc1Supply" | Bool | 测试：1# CPU 供电 |

导入文件：`06-作业二\监控表_仿真版\PLC1_监控表.wtc`、`PLC2_监控表.wtc`。工程重建时在"监控与强制表"上右键 → 导入即可恢复。

## 6 开发过程中解决的问题

| 问题 | 原因 | 解决 |
|---|---|---|
| 指令报"形参 ERROR 无效" | DeviceStates / ModuleStates 只有 LADDR、MODE、STATE 三个形参 | 去掉 ERROR |
| 指令报"该函数返回了一个值" | 两条指令有返回值，必须接收 | 写成 `变量 := 指令(...)` |
| 报"无法将 Int 隐式转换为 Bool" | 返回值是 Int 型错误代码 | 用 Int 变量接收 |
| 报"操作数 Q0.0 未定义" | 优化访问的块里不能直接写绝对地址 | 在 PLC 变量表建变量，程序引用变量名 |
| Openness 编译报 0 错，界面却有 7 个错 | Openness 的编译结果不可靠 | 一界面编译结果为准 |

## 7 操作步骤（a、b 条）

### 7.1 硬件检测获取 ET200SP 信息（a 条）

1. 在线 → 硬件检测 → 网络中的 PROFINET 设备
2. 选择 PG/PC 接口类型和接口
3. 点"更新列表"，可访问节点里出现 ET200SP
4. 选中 → 确定，设备自动添加到项目

注意：检测能读出接口模块和各 I/O 模块，但**读不出底座颜色**。电位组需对照实物手动修改：白色底座 = 新电位组，灰色 = 使用左侧模块的电位组。

### 7.2 自动检测获取 1200 信息（b 条）

1. 添加新设备 → 非特定的 SIMATIC S7-1200，CPU 选非特定
2. 设备组态 → 点"获取"
3. 选择接口 → 搜索 → 选中目标 CPU → 检测
4. 订货号、固件版本、IP 地址等信息被读入

## 8 实机前核对清单

- [ ] ET200SP 接口模块和 I/O 模块的**固件版本**与实物一致（否则下载报组件错误）
- [ ] **电位组（底座颜色）**与实物一致
- [ ] 网络概览里 ET200SP 的**设备编号**是 1；不是的话修改程序中的 `devState[1]`
- [ ] 传输区地址与"智能设备通信"页一致（Q100 / I2）
- [ ] PLC_2 时钟存储器起始字节是 MB0
- [ ] 已给 ET200SP 和 PLC_2 **分配设备名称**
- [ ] PLC_1 和 PLC_2 **都已下载**（改过传输区的话两边都要重下）

## 9 验证状态

| 项目 | 状态 | 说明 |
|---|---|---|
| 编译 | ✅ | TIA 界面软件和硬件全部重建：两台 PLC 均 0 错误 |
| 指令参数正确 | ✅ | 仿真中 devError = 0、modError = 0，DeviceStates / ModuleStates 执行正常 |
| 程序逻辑（判据 → 输出 → 传输区 → 闪烁） | 见《实验指导书_作业二》§12 | 用模拟层在 PLCSIM 中逐条走 c/d/e/f |
| c/d/e/f 真实故障态 | ⏳ 待实机 | PLCSIM 不仿真 PROFINET IO |
| a、b 条 | ⏳ 待实机或远程实验室 | 操作题 |

