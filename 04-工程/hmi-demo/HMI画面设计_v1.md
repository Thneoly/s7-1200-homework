# HMI 演示画面设计稿 v1（HydHMI_v1.0 工程）

> 工程：D:\PLC\s7-1200-homework\04-工程\hmi-demo\project\HydHMI_v1.0\HydHMI_v1.0.ap18（11 块编译 0 错，含 hydHmi 命令并联层）
> 目标：点按钮/拖数字做实验，告别监视表。答辩级数字孪生演示。
> 重建说明：本稿 2026-11-08 从会话记录恢复（原版随目录误删）。

## 0. 设备与连接
1. TIA 打开 HydHMI_v1.0 → 添加新设备 → HMI → **KTP700 Basic PN**（WinCC Basic 免费）
   ⚠️ **必须 Basic，别选 Comfort！**（2026-11-09 实证：TP700 Comfort 下组态/编译全绿，但"开始仿真"按钮灰色——
   Comfort 面板属于 WinCC Comfort 授权范围，STEP 7 Professional 只自带 WinCC Basic。
   误选的补救：右键设备 → 更改设备 → KTP700 Basic，配置自动迁移）
   ⚠️ **必须 PN 版，别选 DP 版！**（同日实证：KTP700 Basic **DP**（PROFIBUS，订货号 2GB13）配不上 1214C 的 PN 口，
   编译报"未连接本地子网"且怎么拉线都消不掉。选 PN（2GB**0**3）。口诀：PN=网线配 1200/1500，DP=紫线配 300/400）
   ⚠️ **网络视图拉线是必修**（修正"仿真免配网络"的说法）：IP 不用配，但 PLC↔HMI 必须在网络视图用
   "连接→以太网"拉一根线生成子网，否则编译报"未连接本地子网"。另：连接表里别建重复连接（连接_1/连接_2 并存会翻倍报错）
2. HMI"连接"表新建 HMI_连接_1 → PLC = PLC_1
3. （规范起见）设备和网络里 PROFINET 连线

## 1. 变量总表
### 读写命令（写 hydHmi，站得稳无弹回）
| HMI 变量 | PLC 路径 | 用途 |
|---|---|---|
| cmd_systemRun | hydHmi.systemRun | 启停 |
| cmd_mainPressure / cmd_cirPressure | hydHmi.mainPressure / .cirPressure | 压力开关 |
| cmd_tempHH / cmd_levelLL | hydHmi.tempHH / .levelLL | 连锁开关 |
| cmd_ledTest / cmd_heaterMCC | hydHmi.ledTest / .heaterMCC | 灯测/加热电源 |
| cmd_useSimAnalog | hydHmi.useSimAnalog | 模拟量用 HMI 值 |
| cmd_hmiTemp / cmd_hmiLevel | hydHmi.hmiTemp / .hmiLevel | 温/液位原始值 |
| cmd_pumpSim / cmd_autoFeedback | hydHmi.pumpSim / .autoFeedback | 泵模型 |

### 只读监视
m_sysState(hydDB.sysState，配文本列表 0=待机 10=启动循环泵 20=启动主泵 30=开隔离阀 40=关泄压阀 50=运行 60=停主泵 70=开泄压 80=关隔离 90=故障)、m_tempValue、m_levelValue、m_runningLed、m_tempHHint、m_levelLLint、m_cir1Run/m_cir2Run、m_main1Run~3Run、m_isolation/m_relief/m_cooling、m_heaterRun

## 2~4. 三画面（见设计图/ 效果图与字符画）
- 画面1 主画面：油箱液位棒图+温度 / 5 泵运行灯 / 3 阀灯+运行灯 / 启停大按钮
- 画面2 泵组：pumpSim+autoFeedback 开关 / 每泵运行+启停灯（手动 .Start 属实验12，仍用监视表——%I 边沿写入不可靠，设计边界）
- 画面3 工况实验台：温/液位 IO 域+快捷值按钮(9000/11000/17000/21000, 13000/14500/18000)+连锁红灯+开关排

## 5. 模拟运行
1. PLCSIM 下载 HydHMI_v1.0 → RUN
2. TIA 选中 HMI → "开始仿真"（RT 模拟器自动连 PLCSIM）
3. 演示剧本：①工况台开 useSimAnalog+两压力 ②泵组开 pumpSim+autoFeedback ③主画面点启动→10→20→30→40→50 泵灯次第亮 ④液位 13000→全停→18000→复活 ⑤温度 21000→90→10000→停→启→复活

## 6. 答辩一句话
"操作员站命令与现场信号在 OB 并联（标准做法）；HMI 写 DB 规避仿真输入映像刷新；pumpSim/autoFeedback 是内置泵一阶惯性模型——数字孪生简配实现，升级路线是 Factory I/O。"
