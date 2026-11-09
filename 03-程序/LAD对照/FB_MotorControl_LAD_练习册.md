# FB_MotorControl_LAD 对照练习册（SCL → 梯形图）

> ✅ **2026-11-08 更新：本块已由程序化产线自动生成并导入工程（FB107，编译 0 错）！**
> 生成链路：练习包 LAD 样本逆向 FlgNet 格式 → Node 生成 XML → Openness 导入。
> 你可以：① 直接在 TIA 里打开 FB107 对照学习；② 仍照本册手工重搭一遍（学习效果更佳）；
> ③ 导出 FB107 的 XML 与 D:\PLC\lad_work\FB_MotorControl_LAD.xml 做 diff 看真实格式差异。

> 目标：把 SCL 版 FB_MotorControl（被调用 6 次的标准电机块）翻译成 LAD，接口完全相同，
> 两个版本并存于工程，对照学习。2026-11-08

## 0. 创建方法

TIA → 项目树 PLC_1 → 程序块 → 添加新块 → 函数块 → 名称 **FB_MotorControl_LAD**，语言选 **LAD**，
然后照下面 7 个网络逐级录入。（接口声明在 LAD 编辑器顶部"接口"区照抄 §1 表格）

## 1. 接口（与 SCL 版逐字相同）

| 类型 | 名称 | 数据类型 | 说明 |
|---|---|---|---|
| Input | StartRequest | Bool | 启动请求(电平) |
| Input | StopRequest | Bool | 停止请求(高有效) |
| Input | StartPermit | Bool | 启动条件(仅启动瞬间) |
| Input | RunPermit | Bool | 运行条件(持续互锁) |
| Input | MCC_Ready / MCC_Running | Bool | MCC 就绪 / 运行反馈 |
| Input | ResetFault | Bool | 故障复位 |
| Input | FeedbackTimeout | Time = T#10s | 反馈超时 |
| Output | RunCommand / IsRunning / IsReady / StartFailed / IsFaulted | Bool | 五个输出 |
| Static | statRunCmd / statFault | Bool | 命令保持 / 故障锁存 |
| Static | instFbTimer | TON | 反馈超时定时器(多重实例) |

## 2. 七个网络

### 网络 1：故障锁存（SR 置位优先）——对应 SCL 段1 + 段4 的锁存部分

```
     ResetFault ──┤/├─────┬──[ R ]── statFault
  instFbTimer.Q ──┤ ├─────┘   (SR)
```
- 元件：SR 触发器（基本指令 → 触发器 → **SR 置位优先**）
- 为什么置位优先：SCL 里段1复位在前、段4置位在后，同周期冲突时故障赢——安全侧取向
- R 端用 ResetFault 的**常闭**触点吗？——不，直接把 ResetFault 接到 SR 的 R 端（SR 框自带 R 输入）

### 网络 2：启动保持（起保停核心）——对应 SCL 段2 + 段3

```
  启动支路:                                停止串联组:
  StartRequest ─┤ ├─┐
  StartPermit  ─┤ ├─┤                   StartRequest ─┤ ├─
  RunPermit    ─┤ ├─┼─┬─                 StopRequest  ─┤/├─
  MCC_Ready    ─┤ ├─┤ │                  RunPermit    ─┤ ├─   ┌─────────
  statFault    ─┤/├─┘ │ └─────────┬───── MCC_Ready    ─┤ ├────┤         ( ) statRunCmd
  (NOT statRunCmd 由 SR 语义天然排除)     statFault    ─┤/├────┘
  自锁支路:
  statRunCmd  ─┤ ├────┘
```
- 结构 = (启动支路 ∥ 自锁) 串联 停止组 → 线圈 statRunCmd
- **对照要点**：这就是继电器时代的"启动按钮+自锁触点+停止按钮"，SCL 段2/段3 的 IF 两条 = LAD 一个梯级
- 注意：启动支路里【没有】NOT statRunCmd——自锁已并联，首次启动靠 StartRequest 支路本身

### 网络 3：反馈超时定时器——对应 SCL 段4 的 TON 调用

```
  statRunCmd ─┤ ├─ MCC_Running ─┤/├──┬─[ TON instFbTimer ]
                                    PT: FeedbackTimeout
```
- 元件：定时器操作 → TON（生成器调用，DB 名填 instFbTimer = 多重实例）

### 网络 4：超时联动（可省）——对应 SCL 段4 的"超时→故障+停机"
网络 1 的 S 端已接 instFbTimer.Q → statFault 置位；网络 2 的 statFault 常闭 → 自动停机。
**本网络无需搭建**——这是 LAD 的"隐藏胜利"：信号流一次连线，处处生效。

### 网络 5：输出 RunCommand / IsRunning——对应 SCL 段5 前两行

```
  statRunCmd ──┤ ├───────────────────( ) RunCommand
  statRunCmd ──┤ ├─ MCC_Running ─┤ ├─( ) IsRunning
```

### 网络 6：输出 IsReady——对应 SCL 段5 第三行

```
  StartPermit ─┤ ├─ RunPermit ─┤ ├─ MCC_Ready ─┤ ├─ statFault ─┤/├─( ) IsReady
```

### 网络 7：故障输出 ×2——对应 SCL 段5 末两行

```
  statFault ──┤ ├────( ) StartFailed
  statFault ──┤ ├────( ) IsFaulted
```

## 3. SCL ↔ LAD 对照总结

| SCL 结构 | LAD 等效 | 备注 |
|---|---|---|
| IF 条 THEN 锁存 := TRUE/FALSE（成对）| SR/RS 触发器 | 冲突时谁赢看语句顺序 vs S/R 优先级 |
| 启动 IF + 停止 IF + 保持变量 | 起保停梯级（启动∥自锁 串 停止组）| 继电器电路的直系翻译 |
| TON 实例调用 | TON 方框 | 完全同构 |
| AND / OR / NOT | 触点串联 / 并联 / 常闭 | 括号嵌套 = 分支嵌套 |
| 顺序执行的段 | 网络自上而下扫描 | 扫描语义相同：从上到下、从左到右 |

## 4. 验证方法

1. 编译 0 错
2. 替换测试（可选）：把 FB_PumpGroup 里的电机实例临时换成 FB_MotorControl_LAD（接口相同，直接可换）
   → 重跑实验 2/6/11，现象应与 SCL 版完全一致 = 逻辑等价性的最强证明
3. 对照阅读：TIA 里左右分屏 FB_MotorControl(SCL) | FB_MotorControl_LAD(LAD)
