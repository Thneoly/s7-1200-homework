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

## 1.5 画面连变量的两条路线

HMI 元素最终都要落到 HMI 变量表的一条条目上——区别只是**你手工预建（路线甲）还是让 TIA 在你直连时自动生成（路线乙）**。"完全不建 HMI 变量"不存在。

| | 路线甲：变量表先行 | 路线乙：元素直连 ⭐本工程采用 |
|---|---|---|
| 做法 | 先在 HMI 变量表逐条建（起名 cmd_/m_ 前缀、指定连接与 PLC 路径）→ 画面元素连这些**HMI 变量名** | 元素属性→连接→**直接浏览/手输 PLC 路径**，TIA 自动生成变量表条目 |
| 变量表里的样子 | 短名（cmd_systemRun） | 长名（= PLC 路径） |
| 优点 | 集中管理（改路径一处生效）、多元素共用一致、命名语义化 | **少一步，快**；连的时候路径即所见 |
| 缺点 | 先花 15 分钟建表 | 同一路径可能重复生成条目；采集周期要逐条调 |
| 适用 | 长期维护的项目、变量被多画面大量复用 | 一次性演示、快速出活 |

**本工程选乙**（演示性质，§3~§5 对照表写的全是直连路径）。§1 的 cmd_/m_ 命名表保留作路线甲的参考——将来想迁移：把自动生成的条目改名对齐 §1 即可，画面无需重连（改名后引用自动跟随）。

**两路线的本质差异**（殊途同归——最终都是变量表里一条指向 PLC 路径的条目，区别在谁规划、何时规划）：

| 差异 | 甲（先建表）| 乙（直连自动生成）|
|---|---|---|
| 重复条目 | 不可能，同一变量天然复用 | **同一路径可能被生成多次**→轮询翻倍、周期不一致 |
| 采集周期 | 建表时统一设 | 全默认值，事后逐条调 |
| 重构成本 | PLC 路径变了改一条 | 挨个元素/条目改 |
| 设计纪律 | 强制先盘完整交互面（接口先行）| 长出来的，做完才知全不全 |

**乙的补救技巧**（逼近甲的一致性）：第二次连同一 PLC 路径时，浏览框选"变量"分支下**已存在的那条**，别再去 PLC 侧选——避免重复生成。
一句话：甲=接口先行的契约式设计（团队/长期），乙=快速原型（个人/演示）——同软件开发里 API-first vs 边写边连的权衡。

⚠️ **不受路线影响的铁律**：命令连 `"hydHmi".xxx`，监视连 `"hydDB".xxx` / 输出全局量（如 `"cirPump1Out".Run`）；**%I 全局量（systemRun/mainPressure/temp…）永远不连**——映像每周期被物理端子覆盖，HMI 写入即被弹回（实验指导书 Q14）。

## 2. 事件与动作规范（四类交互模板，别配错语义）

| 模板 | 控件 | 事件 | 函数/动作 | 适用 |
|---|---|---|---|---|
| **保持型命令** | 按钮 | **单击** | 置位位 SetBit / 复位位 ResetBit | 启动/停止（⚠️ 禁止"按下置位+释放复位"——那是点动语义，松手即停机）|
| **开关切换** | 开关控件 | 点击自带取反 | 直连变量即可，无需配事件 | 所有 Bool（pumpSim、压力开关等 12 个）|
| **数值快设** | 按钮 | 单击 | 设置变量值 SetValue（整型）| 温/液位快捷按钮 |
| **数值手输** | IO 域 | 回车确认 | 输入/输出模式直连 | 温/液位原始值域 |

指示灯做法：WinCC Basic 无专用指示灯控件 → 用**圆** + "外观/背景色"动画（变量=1 → 绿/红，=0 → 浅灰）。

**IO 域 vs 符号 IO 域**：IO 域显示**值本身**（数字）；符号 IO 域按**文本列表**把值翻译成**文字**（50→"运行"），输入模式为下拉选文字。状态类显示用符号 IO 域，数值类用 IO 域。

**IO 域四种模式**：

| 模式 | 显示值 | 可写 | 备注 |
|---|---|---|---|
| 输出 | ✅ | ❌ | 纯指示（sysState、工程量显示）|
| 输入 | ❌（占位符）| ✅ 回车写入 | ⚠️ 空框不是坏了，在等输入——本项目不用 |
| 输入/输出 | ✅ + 可改 | ✅ | **数值输入框都用这个**（温/液位原始值）|
| 双状态 | 两个文字之一 | ✅ 点击翻转 | **Bool 专用文字开关**（"已启用/已停用"），与"开关"控件等价、造型不同 |

**带单位的数值显示（36.2℃ / 65.1%）**：⚠️ KTP Basic 面板的 IO 域**没有**"格式化模式"串（那是 RT Advanced 以上才有的能力），不能在 IO 域里嵌单位文字。标准做法 = **IO 域(纯数字) + 静态文本**两件套：单位进标签（"温度(℃)"）或贴在 IO 域右侧（小字号 "℃"），两控件选中后**分组**锁定对齐。

**文本列表搭建**（sysState 用）：项目树 HMI → 文本和图形列表 → 文本列表 → 新建 `sysStateText`：
0→待机 10→启动循环泵 20→启动主泵 30→开隔离阀 40→关泄压阀 50→运行 60→停止主泵 70→开泄压阀 80→关隔离阀 90→故障。
符号 IO 域属性：过程变量="hydDB".sysState，文本列表=sysStateText，模式=输出。
设计原则注记：**点动（按下置位+释放复位）只用于模拟自复位按钮**——本设计唯一属此类的是泵 .Start（实验12，已划归监视表，%I 边沿写入不可靠），HMI 上不使用。

## 3. 画面 1 主画面——元素对照表（直连版：浏览到对应 PLC 路径）

| 元素 | 控件 | **直连路径** | 事件/动作 |
|---|---|---|---|
| 状态显示 | **符号 IO 域(输出)** + 文本列表 sysStateText | **"hydDB".sysState** | — |
| 液位棒图 | 棒图(0-100) | **"hydDB".levelValue** | — |
| 温度显示 | IO 域(输出,1位小数) | **"hydDB".tempValue** | — |
| 加热器灯 | 圆+背景色 | **"hydDB".heaterRun** | — |
| 冷却阀灯 | 圆+背景色 | **"hydDB".coolingValveOpen** | — |
| 循环泵灯×2 | 圆+背景色 | **"cirPump1Out".Run / "cirPump2Out".Run** | — |
| 主泵灯×3 | 圆+背景色 | **"mainPump1Out".Run / "mainPump2Out".Run / "mainPump3Out".Run** | — |
| 隔离/泄压/冷却阀灯 | 圆+背景色 | **"isolationValve" / "reliefValve" / "coolingValveOpen"** | — |
| 系统运行灯 | 圆+背景色 | **"hydDB".systemRunningLed** | — |
| **启动按钮** | 按钮 | **"hydHmi".systemRun** | **单击→置位位** |
| **停止按钮** | 按钮 | **"hydHmi".systemRun** | **单击→复位位** |
| 页切按钮×2 | 按钮 | — | 单击→切换画面（画面_2 / 画面_3）|

> 命令一律 "hydHmi".xxx，监视一律 "hydDB".xxx / 输出全局量；**%I 全局量（systemRun/mainPressure/temp…）永远不连**（映像刷新弹回，Q14）。

## 4. 画面 2 泵组——元素对照表

| 元素 | 控件 | **直连路径** | 事件/动作 |
|---|---|---|---|
| 泵健康默认 | 开关 | **"hydHmi".pumpSim** | 点击取反 |
| 反馈自动跟随 | 开关 | **"hydHmi".autoFeedback** | 点击取反 |
| 运行灯×5 | 圆+背景色 | **"cirPump1Out".Run … "mainPump3Out".Run** | — |
| 启动灯×5（可选） | 圆 | "xxxPumpNOut".RunLed | — |
| 停止灯×5（可选） | 圆 | "xxxPumpNOut".StopLed | — |
| 页切按钮×2 | 按钮 | — | 切换画面（画面_1 / 画面_3）|

## 5. 画面 3 工况实验台——元素对照表（演示主力）

| 元素 | 控件 | **直连路径** | 事件/动作 |
|---|---|---|---|
| 温度原始值 | IO 域(输入/输出) | **"hydHmi".hmiTemp** (0-27648) | 回车写入 |
| 温度工程量 | IO 域(输出) | **"hydDB".tempValue** | — |
| HH 连锁红灯 | 圆+背景色 | **"hydDB".tempHHinterlock** | — |
| 温度快捷×4 | 按钮 | **"hydHmi".hmiTemp** | 单击→设置变量值 **9000/11000/17000/21000** |
| 液位原始值 | IO 域(输入/输出) | **"hydHmi".hmiLevel** | 回车写入 |
| 液位工程量 | IO 域(输出) 或棒图 | **"hydDB".levelValue** | — |
| LL 连锁红灯 | 圆+背景色 | **"hydDB".levelLLinterlock** | — |
| 液位快捷×3 | 按钮 | **"hydHmi".hmiLevel** | 单击→设置变量值 **13000/14500/18000** |
| **仿真工况源总开关** | 开关 | **"hydHmi".useSimAnalog** | ⚠️ 不开则本画面所有写入无效（PLC 读物理 %IW）|
| 开关排×6 | 开关 | **"hydHmi".mainPressure / .cirPressure / .tempHH / .levelLL / .heaterMCC / .ledTest** | 点击取反 |
| 页切按钮×2 | 按钮 | — | 切换画面（画面_1 / 画面_2）|

## 6. 模拟运行
1. PLCSIM 下载 HydHMI_v1.0 → RUN
2. TIA 选中 HMI → "开始仿真"（RT 模拟器自动连 PLCSIM）
3. 演示剧本：①工况台开 useSimAnalog+两压力 ②泵组开 pumpSim+autoFeedback ③主画面点启动→10→20→30→40→50 泵灯次第亮 ④液位 13000→全停→18000→复活 ⑤温度 21000→90→10000→停→启→复活

## 7. 答辩一句话
"操作员站命令与现场信号在 OB 并联（标准做法）；HMI 写 DB 规避仿真输入映像刷新；pumpSim/autoFeedback 是内置泵一阶惯性模型——数字孪生简配实现，升级路线是 Factory I/O。"
