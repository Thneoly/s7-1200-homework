# HydControl.scl 代码阅读版（HydSCL_v1.1）

> 自动生成自 `03-程序/HydControl.scl`（880 行，10 个块）。源码含完整中文注释，本稿按块分章便于浏览。
> 变体：LAD 混合版见 04-工程/HydHybrid_LAD_v1.0；HMI 演示版（含 hydHmi 并联层）见 04-工程/hmi-demo。

## 调用层次

```
Main [OB1]  ←— 唯一访问全局变量的地方（输入/输出映射）
 └─ hydDB [FB_HydraulicSystem 的单背景 DB]
     ├─ FB_SystemSequence    状态机 0→10→…→90
     ├─ FB_PumpGroup ×2      instCirGroup(循环泵×2) / instMainGroup(主泵×3)
     │    └─ FB_MotorControl ×5   电机标准块（启保停/反馈超时/故障锁存）
     ├─ FB_TankControl       油箱：加热回差/冷却回差/H区禁加热
     ├─ FB_ValveControl      阀门时序
     ├─ FC_AnalogScale ×2    temp/level 原始值→工程量
     └─ FC_Indicators        指示灯逻辑
```

## 目录

- [FC FC_AnalogScale（29 行）](#fcanalogscale)
- [FC FC_Indicators（20 行）](#fcindicators)
- [FB FB_MotorControl（58 行）](#fbmotorcontrol)
- [FB FB_PumpGroup（192 行）](#fbpumpgroup)
- [FB FB_TankControl（72 行）](#fbtankcontrol)
- [FB FB_ValveControl（24 行）](#fbvalvecontrol)
- [FB FB_SystemSequence（198 行）](#fbsystemsequence)
- [FB FB_HydraulicSystem（205 行）](#fbhydraulicsystem)
- [OB Main（51 行）](#main)
- [DB hydDB（8 行）](#hyddb)

---

<a id="fcanalogscale"></a>
## FC FC_AnalogScale（29 行）

```iecst
FUNCTION "FC_AnalogScale" : Real
{ S7_Optimized_Access := 'TRUE' }
VERSION : 1.0
   VAR_INPUT
      rawValue : Int;              // 原始值 0..27648
      rawMin : Int;                // 原始下限
      rawMax : Int;                // 原始上限
      engMin : Real;               // 工程量下限
      engMax : Real;               // 工程量上限
   END_VAR
   VAR_OUTPUT
      valid : Bool;                // TRUE=量程内; FALSE=越界(返回值已夹紧)
   END_VAR
BEGIN
    // 段1: 越界处理 (R-09: 不将异常原始值误判为正常量程)
    IF #rawValue <= #rawMin THEN
        #valid := (#rawValue = #rawMin);
        #FC_AnalogScale := #engMin;
    ELSIF #rawValue >= #rawMax THEN
        #valid := (#rawValue = #rawMax);
        #FC_AnalogScale := #engMax;
    ELSE
        // 段2: 线性标定 (raw 0..27648 对应 eng 0.0..100.0)
        #valid := TRUE;
        #FC_AnalogScale := #engMin + (INT_TO_REAL(#rawValue - #rawMin) * (#engMax - #engMin)) / INT_TO_REAL(#rawMax - #rawMin);
    END_IF;
END_FUNCTION
```

---

<a id="fcindicators"></a>
## FC FC_Indicators（20 行）

```iecst
FUNCTION "FC_Indicators" : Bool
{ S7_Optimized_Access := 'TRUE' }
VERSION : 1.0
   VAR_INPUT
      ledTest : Bool;             // 操作台灯测试
      systemActive : Bool;        // 系统启动流程/运行中
      mainRunningCount : Int;     // 主泵运行台数
      mainTargetCount : Int;      // 主泵目标台数
      mainPressure : Bool;        // 主管压力正常
   END_VAR
BEGIN
    // 段1: systemRun 启动系统后, 主泵达到目标台数运行 且 主管压力正常 → 灯亮;
    // 灯测试时全亮(含系统运行灯); 台数口径=目标数量(v1.1 §2.7 假设, 待讲师确认)
    #FC_Indicators := #ledTest
                      OR (#systemActive
                          AND (#mainRunningCount >= #mainTargetCount)
                          AND #mainPressure);
END_FUNCTION
```

---

<a id="fbmotorcontrol"></a>
## FB FB_MotorControl（58 行）

```iecst
FUNCTION_BLOCK "FB_MotorControl"
{ S7_Optimized_Access := 'TRUE' }
VERSION : 1.0
   VAR_INPUT
      StartRequest : Bool;              // 启动请求(电平)
      StopRequest : Bool;               // 停止请求(电平, 高有效; 低有效按钮在调用方取反)
      StartPermit : Bool;               // 启动条件(仅启动瞬间需要满足)
      RunPermit : Bool;                 // 运行条件(持续互锁, 失效自动停止)
      MCC_Ready : Bool;                 // MCC 准备好
      MCC_Running : Bool;               // 运行反馈
      ResetFault : Bool;                // 故障复位
      FeedbackTimeout : Time := T#10s;  // 反馈超时(泵 10s / 加热器 3s)
   END_VAR
   VAR_OUTPUT
      RunCommand : Bool;                // 运行命令
      IsRunning : Bool;                 // 运行中(命令+反馈)
      IsReady : Bool;                   // 允许启动
      StartFailed : Bool;               // 启动失败(反馈超时)
      IsFaulted : Bool;                 // 故障锁存(需复位)
   END_VAR
   VAR
      statRunCmd : Bool;                // 命令保持
      statFault : Bool;                 // 故障锁存
      instFbTimer : TON;                // 反馈超时定时器(多重实例)
   END_VAR
BEGIN
    // 段1: 故障复位
    IF #ResetFault THEN
        #statFault := FALSE;
    END_IF;

    // 段2: 启动 — 需同时满足 启动条件 + 运行条件 + MCC + 无故障
    IF NOT #statRunCmd AND #StartRequest AND #StartPermit AND #RunPermit AND #MCC_Ready AND NOT #statFault THEN
        #statRunCmd := TRUE;
    END_IF;

    // 段3: 停止 — 启动命令撤销 / 停止请求 / 运行条件失效 / MCC 丢失 / 故障
    //      (启动条件 StartPermit 不参与! 启动命令是"命令"不是"许可", 撤销必须停机)
    IF #statRunCmd AND (NOT #StartRequest OR #StopRequest OR NOT #RunPermit OR NOT #MCC_Ready OR #statFault) THEN
        #statRunCmd := FALSE;
    END_IF;

    // 段4: 反馈超时 — 命令发出后 FeedbackTimeout 内无 MCC_Running → 故障锁存并停机
    #instFbTimer(IN := #statRunCmd AND NOT #MCC_Running, PT := #FeedbackTimeout);
    IF #instFbTimer.Q THEN
        #statFault := TRUE;
        #statRunCmd := FALSE;
    END_IF;

    // 段5: 输出
    #RunCommand := #statRunCmd;
    #IsRunning := #statRunCmd AND #MCC_Running;
    #IsReady := #StartPermit AND #RunPermit AND #MCC_Ready AND NOT #statFault;
    #StartFailed := #statFault;
    #IsFaulted := #statFault;
END_FUNCTION_BLOCK
```

---

<a id="fbpumpgroup"></a>
## FB FB_PumpGroup（192 行）

```iecst
FUNCTION_BLOCK "FB_PumpGroup"
{ S7_Optimized_Access := 'TRUE' }
VERSION : 1.1
   VAR_INPUT
      GroupSize : Int := 2;                 // 组内泵数: 循环泵组=2, 主泵组=3
      TargetRunCount : Int := 1;            // 目标运行台数: 循环 1, 主 2
      ModeLocal : Bool;                     // TRUE=本地操作台模式
      AutoRun : Bool;                       // 自动运行请求(远程模式生效; 本地模式用于补齐)
      SystemActive : Bool;                  // 系统启停流程进行中(本地模式自动补齐的门控)
      ForceClear : Bool;                    // TRUE=无条件清空期望集合(停止序列/故障, 两种模式)
      LedTest : Bool;                       // 灯测试
      FeedbackTimeout : Time := T#10s;      // 反馈超时
      ResetFault : Bool;                    // 故障复位
      PumpIn : Array[1..3] of "typePumpIn"; // 泵输入 (Stop 低有效!)
      StartPermit : Array[1..3] of Bool;    // 各泵启动条件(组外计算, 不含数量约束)
      RunPermit : Array[1..3] of Bool;      // 各泵运行条件(组外计算, 不含数量约束)
   END_VAR
   VAR_OUTPUT
      PumpOut : Array[1..3] of "typePumpOut";
      RunningCount : Int;                   // 反馈确认的运行台数
      DesiredCount : Int;                   // 期望运行台数
      AnyFaulted : Bool;                    // 组内有故障泵
   END_VAR
   VAR
      statDesired : Array[1..3] of Bool;    // 期望运行集合
      statStartPrev : Array[1..3] of Bool;  // Start 上一周期(上升沿)
      statStopPrev : Array[1..3] of Bool;   // Stop 按下信号上一周期
      instMotor : Array[1..3] of "FB_MotorControl";  // 通用电机多重实例
   END_VAR
   VAR_TEMP
      tempI : Int;
      tempJ : Int;
      tempCount : Int;
      tempStartEdge : Bool;
      tempStopEdge : Bool;
   END_VAR
BEGIN
    // ============================== 段1: 手动/故障仲裁 ==============================
    // 原文机制(概述 p11 条3): 运行数量不足则启动并 +1; 达到预期无法再启动;
    // 手动多启动的泵通过不满足运行条件停止并 -1。优先级 = 序号(1 最高)。
    FOR #tempI := 1 TO 3 DO
        IF #tempI <= #GroupSize THEN
            // Start 高有效; Stop 低有效(0=按下) → 停止请求 = NOT Stop
            #tempStartEdge := #PumpIn[#tempI].Start AND NOT #statStartPrev[#tempI];
            #tempStopEdge := (NOT #PumpIn[#tempI].Stop) AND NOT #statStopPrev[#tempI];
            #statStartPrev[#tempI] := #PumpIn[#tempI].Start;
            #statStopPrev[#tempI] := NOT #PumpIn[#tempI].Stop;

            // 段1.1: 故障泵立即移出期望集合, 复位前不再被选择(含本地手动启动)
            IF #instMotor[#tempI].IsFaulted THEN
                #statDesired[#tempI] := FALSE;
            END_IF;

            IF #ModeLocal THEN
                // 段1.2: 本地启动请求(故障锁存泵拒绝; 达到目标台数时替换最低优先级在运行泵)
                IF #tempStartEdge AND NOT #statDesired[#tempI]
                   AND NOT #instMotor[#tempI].IsFaulted
                   AND #StartPermit[#tempI] AND #RunPermit[#tempI] AND #PumpIn[#tempI].MCC THEN
                    #tempCount := 0;
                    FOR #tempJ := 1 TO 3 DO
                        IF #tempJ <= #GroupSize AND #statDesired[#tempJ] THEN
                            #tempCount := #tempCount + 1;
                        END_IF;
                    END_FOR;
                    IF #tempCount >= #TargetRunCount THEN
                        FOR #tempJ := #GroupSize TO 1 BY -1 DO
                            IF #statDesired[#tempJ] AND #tempJ <> #tempI THEN
                                #statDesired[#tempJ] := FALSE;
                                EXIT;
                            END_IF;
                        END_FOR;
                    END_IF;
                    #statDesired[#tempI] := TRUE;
                END_IF;
                // 段1.3: 本地停止请求(常闭按钮按下)
                IF #tempStopEdge THEN
                    #statDesired[#tempI] := FALSE;
                END_IF;
            END_IF;
        END_IF;
    END_FOR;

    // ============================== 段2: 期望集合生成/补齐 ==============================
    IF NOT #ModeLocal THEN
        // 远程模式: 按 AutoRun 维持目标台数
        IF #AutoRun THEN
            // 段2.1: 已在期望集合的泵仅按"可用性"保留(MCC/手阀/无故障)——
            //        启动条件失效不逐出运行中的泵(TC-21: 启动条件不影响已运行设备)
            #tempCount := 0;
            FOR #tempI := 1 TO 3 DO
                IF #tempI <= #GroupSize AND #statDesired[#tempI] THEN
                    IF #PumpIn[#tempI].MCC AND #PumpIn[#tempI].Valve
                       AND NOT #instMotor[#tempI].IsFaulted THEN
                        #tempCount := #tempCount + 1;
                    ELSE
                        #statDesired[#tempI] := FALSE;
                    END_IF;
                END_IF;
            END_FOR;
            // 段2.2: 新选泵需满足全部条件(启动条件+运行条件+可用性)
            FOR #tempI := 1 TO 3 DO
                IF #tempI <= #GroupSize AND #tempCount < #TargetRunCount
                   AND NOT #statDesired[#tempI]
                   AND #StartPermit[#tempI] AND #RunPermit[#tempI]
                   AND #PumpIn[#tempI].MCC AND #PumpIn[#tempI].Valve
                   AND NOT #instMotor[#tempI].IsFaulted THEN
                    #statDesired[#tempI] := TRUE;
                    #tempCount := #tempCount + 1;
                END_IF;
            END_FOR;
        ELSE
            // 段2.3: 无自动请求 → 清空(电机命令撤销即停机)
            FOR #tempI := 1 TO 3 DO
                IF #tempI <= #GroupSize THEN
                    #statDesired[#tempI] := FALSE;
                END_IF;
            END_FOR;
        END_IF;
    ELSIF #AutoRun AND #SystemActive THEN
        // 段2.4: 本地模式, 系统启停流程中低于目标时按优先级补齐
        //       (原文示例: 停 2# 后 1# 自动重启; IDLE 下不补齐 → 手动停止循环泵不被复活)
        #tempCount := 0;
        FOR #tempI := 1 TO 3 DO
            IF #tempI <= #GroupSize AND #statDesired[#tempI] THEN
                #tempCount := #tempCount + 1;
            END_IF;
        END_FOR;
        FOR #tempI := 1 TO 3 DO
            IF #tempI <= #GroupSize AND #tempCount < #TargetRunCount
               AND NOT #statDesired[#tempI]
               AND #StartPermit[#tempI] AND #RunPermit[#tempI]
               AND #PumpIn[#tempI].MCC AND #PumpIn[#tempI].Valve
               AND NOT #instMotor[#tempI].IsFaulted THEN
                #statDesired[#tempI] := TRUE;
                #tempCount := #tempCount + 1;
            END_IF;
        END_FOR;
    END_IF;

    // ============================== 段3: 强制清空(最终裁决) ==============================
    // 停止序列/故障期间无条件清空期望集合——保证本地模式下主泵也能停止(评审 #7/#8)
    IF #ForceClear THEN
        FOR #tempI := 1 TO 3 DO
            IF #tempI <= #GroupSize THEN
                #statDesired[#tempI] := FALSE;
            END_IF;
        END_FOR;
    END_IF;

    // ============================== 段4: 电机调用与输出 ==============================
    #RunningCount := 0;
    #AnyFaulted := FALSE;
    FOR #tempI := 1 TO 3 DO
        IF #tempI <= #GroupSize THEN
            // 通用电机块: Stop 低有效在此取反(唯一的极性转换点)
            #instMotor[#tempI](
                StartRequest := #statDesired[#tempI],
                StopRequest := NOT #PumpIn[#tempI].Stop,
                StartPermit := #StartPermit[#tempI],
                RunPermit := #RunPermit[#tempI],
                MCC_Ready := #PumpIn[#tempI].MCC,
                MCC_Running := #PumpIn[#tempI].Feedback,
                ResetFault := #ResetFault,
                FeedbackTimeout := #FeedbackTimeout);

            #PumpOut[#tempI].Run := #instMotor[#tempI].RunCommand;
            // 运行灯/停止灯: 命令语义; 灯测试时全亮
            #PumpOut[#tempI].RunLed := #instMotor[#tempI].RunCommand OR #LedTest;
            #PumpOut[#tempI].StopLed := NOT #instMotor[#tempI].RunCommand OR #LedTest;

            IF #instMotor[#tempI].IsRunning THEN
                #RunningCount := #RunningCount + 1;
            END_IF;
            #AnyFaulted := #AnyFaulted OR #instMotor[#tempI].IsFaulted;
        ELSE
            // 未使用的组槽位输出清零
            #PumpOut[#tempI].Run := FALSE;
            #PumpOut[#tempI].RunLed := FALSE;
            #PumpOut[#tempI].StopLed := FALSE;
        END_IF;
    END_FOR;

    // 段5: 期望台数统计
    #DesiredCount := 0;
    FOR #tempI := 1 TO 3 DO
        IF #tempI <= #GroupSize AND #statDesired[#tempI] THEN
            #DesiredCount := #DesiredCount + 1;
        END_IF;
    END_FOR;
END_FUNCTION_BLOCK
```

---

<a id="fbtankcontrol"></a>
## FB FB_TankControl（72 行）

```iecst
FUNCTION_BLOCK "FB_TankControl"
{ S7_Optimized_Access := 'TRUE' }
VERSION : 1.0
   VAR_INPUT
      tempRaw : Int;                  // 油箱温度原始值 %IW12
      levelRaw : Int;                 // 油箱液位原始值 %IW14
      tempHHSwitch : Bool;            // 温度开关 TS 高高信号 %I0.4
      levelLLSwitch : Bool;           // 液位开关 LS 低低信号 %I0.5
   END_VAR
   VAR_OUTPUT
      tempValue : Real;               // 温度工程量 0..100
      levelValue : Real;              // 液位工程量 0..100
      tempValid : Bool;
      levelValid : Bool;
      tempLL : Bool;                  // T < 20.0 (低低)
      tempL : Bool;                   // 20.0 <= T < 35.0 (低)
      tempH : Bool;                   // 60.0 < T <= 75.0 (高)
      tempHHgrade : Bool;             // T > 75.0 (高高, 等级)
      levelLLgrade : Bool;            // H < 50.0 (低低, 等级)
      levelL : Bool;                  // 50.0 <= H < 60.0 (低)
      levelH : Bool;                  // 75.0 < H <= 80.0 (高)
      levelHHgrade : Bool;            // H > 80.0 (高高, 等级)
      tempHHinterlock : Bool;         // HH 连锁 = TS 开关 OR 模拟量等级
      levelLLinterlock : Bool;        // LL 连锁 = LS 开关 OR 模拟量等级
      heatRequest : Bool;             // 加热请求(回差: <35 开, >=38 停)
      coolRequest : Bool;             // 冷却请求(回差: >40 开, <=38 停)
   END_VAR
   VAR
      statHeatOn : Bool;              // 加热回差记忆
      statCoolOn : Bool;              // 冷却回差记忆
   END_VAR
BEGIN
    // ============================== 段1: 模拟量标定 ==============================
    #tempValue := "FC_AnalogScale"(rawValue := #tempRaw, rawMin := 0, rawMax := 27648, engMin := 0.0, engMax := 100.0, valid => #tempValid);
    #levelValue := "FC_AnalogScale"(rawValue := #levelRaw, rawMin := 0, rawMax := 27648, engMin := 0.0, engMax := 100.0, valid => #levelValid);

    // ============================== 段2: 温度等级(严格边界) ==============================
    // T=20 不属 LL; T=35 不属 L; T=60 不属 H; T=75 属 H 不属 HH
    #tempLL := #tempValue < 20.0;
    #tempL := (#tempValue >= 20.0) AND (#tempValue < 35.0);
    #tempH := (#tempValue > 60.0) AND (#tempValue <= 75.0);
    #tempHHgrade := #tempValue > 75.0;

    // ============================== 段3: 液位等级(严格边界) ==============================
    #levelLLgrade := #levelValue < 50.0;
    #levelL := (#levelValue >= 50.0) AND (#levelValue < 60.0);
    #levelH := (#levelValue > 75.0) AND (#levelValue <= 80.0);
    #levelHHgrade := #levelValue > 80.0;

    // ============================== 段4: LL/HH 连锁合成 ==============================
    // 概述 p5 原文: 开关信号 与 模拟量比较结果 相或(OR), 用于泵与加热器的连锁条件
    #tempHHinterlock := #tempHHSwitch OR #tempHHgrade;
    #levelLLinterlock := #levelLLSwitch OR #levelLLgrade;

    // ============================== 段5: 加热回差 (RSP=35 启动 / SP=38 停止) ==============================
    IF #tempValue < 35.0 THEN
        #statHeatOn := TRUE;
    ELSIF #tempValue >= 38.0 THEN
        #statHeatOn := FALSE;
    END_IF;
    #heatRequest := #statHeatOn;

    // ============================== 段6: 冷却回差 (SP=40 开启 / RSP=38 关闭) ==============================
    IF #tempValue > 40.0 THEN
        #statCoolOn := TRUE;
    ELSIF #tempValue <= 38.0 THEN
        #statCoolOn := FALSE;
    END_IF;
    #coolRequest := #statCoolOn;
END_FUNCTION_BLOCK
```

---

<a id="fbvalvecontrol"></a>
## FB FB_ValveControl（24 行）

```iecst
FUNCTION_BLOCK "FB_ValveControl"
{ S7_Optimized_Access := 'TRUE' }
VERSION : 1.0
   VAR_INPUT
      coolRequest : Bool;        // 冷却请求(来自温控回差)
      CirPumpRunning : Bool;     // 冷却阀运行条件: 循环泵运行
      isolationOpen : Bool;      // 隔离阀开命令(常闭阀, 主泵系统运行时开)
      reliefOpen : Bool;         // 泄压阀开命令(常开阀, 主泵系统停止时开)
   END_VAR
   VAR_OUTPUT
      coolingValveOpen : Bool;   // 打开冷却阀
      isolationValve : Bool;     // 打开线路隔离阀
      reliefValve : Bool;        // 打开蓄能器泄压阀
   END_VAR
BEGIN
    // 段1: 冷却阀 — 启动条件无, 运行条件 = 循环泵运行 (无位置反馈, 输出即命令)
    #coolingValveOpen := #coolRequest AND #CirPumpRunning;

    // 段2: 隔离阀/泄压阀 — 顺序状态机命令直接输出
    #isolationValve := #isolationOpen;
    #reliefValve := #reliefOpen;
END_FUNCTION_BLOCK
```

---

<a id="fbsystemsequence"></a>
## FB FB_SystemSequence（198 行）

```iecst
FUNCTION_BLOCK "FB_SystemSequence"
{ S7_Optimized_Access := 'TRUE' }
VERSION : 1.1
   VAR_INPUT
      systemRun : Bool;              // 操作台系统启停命令
      tempHHinterlock : Bool;        // 温度 HH 连锁 (T>75 停止液压站)
      cirRunningCount : Int;         // 循环泵运行台数(反馈确认)
      mainRunningCount : Int;        // 主泵运行台数(反馈确认)
      mainTargetCount : Int := 2;    // 主泵目标台数
      mainPressure : Bool;           // 主管压力正常
   END_VAR
   VAR_OUTPUT
      state : Int;                   // 0=IDLE 10=START_CIRC 20=START_MAIN 30=OPEN_ISOLATION
                                     // 40=CLOSE_RELIEF 50=RUNNING 60=STOP_MAIN 70=OPEN_RELIEF
                                     // 80=CLOSE_ISOLATION 90=FAULT
      cirAutoRun : Bool;             // 循环泵组自动运行请求(首次启动后保持, §2.5)
      mainAutoRun : Bool;            // 主泵组自动运行请求
      isolationOpen : Bool;          // 隔离阀开命令
      reliefOpen : Bool;             // 泄压阀开命令
      pressureMask : Bool;           // 主管压力豁免窗口(启动阶段)
      systemActive : Bool;           // 系统启动流程进行中或运行中
      forceClearMain : Bool;         // 停止序列/故障期间强制清空主泵期望集合(两种模式)
   END_VAR
   VAR
      statPressSeen : Bool;          // 主管压力已建立标志
      statCirKeepRun : Bool;         // 循环泵持续运行锁存: 首次系统启动后保持
                                     // (§2.5 系统停止不停止循环泵, 保持调节油温; 仅可手动停)
      statPrevState : Int;           // 上一周期状态(阀门步迁移检测, 复位步进定时器)
      instStepTimer : TON;           // 阀门命令保持延时(非位置确认)
      instPressTimer : TON;          // RUNNING 后压力建立宽限计时
      instPhaseTimer : TON;          // 启动阶段看门狗(状态10/20 合计 45s, 设计决策)
   END_VAR
   VAR_TEMP
      tempStepIN : Bool;             // 本周期步进定时器输入
      tempPressIN : Bool;            // 本周期压力宽限定时器输入
      tempPhaseIN : Bool;            // 本周期看门狗定时器输入
      tempPressLatch : Bool;         // 本周期压力建立标志锁存
   END_VAR
BEGIN
    // ============================== 段1: 定时器统一调用(每周期仅一次) ==============================
    // 命令保持延时在 30/40/70/80 四个阀门步投入;
    // 阀门步之间迁移时(30→40, 70→80) IN 断开一周期复位定时器, 每步独立计 2s
    #tempStepIN := ((#state = 30) OR (#state = 40) OR (#state = 70) OR (#state = 80))
                   AND (#state = #statPrevState);
    #instStepTimer(IN := #tempStepIN, PT := T#2s);

    // RUNNING 状态且压力尚未建立时, 宽限计时投入
    #tempPressLatch := #statPressSeen;
    IF (#state = 50) AND #mainPressure THEN
        #tempPressLatch := TRUE;      // 本周期即锁存, 供段3使用
    END_IF;
    #tempPressIN := (#state = 50) AND NOT #tempPressLatch;
    #instPressTimer(IN := #tempPressIN, PT := T#10s);

    // 启动阶段看门狗: 状态 10/20 合计 45s 内未完成 → FAULT(诊断聚合, 题目未规定)
    #tempPhaseIN := (#state = 10) OR (#state = 20);
    #instPhaseTimer(IN := #tempPhaseIN, PT := T#45s);

    // ============================== 段2: 全局故障判定 ==============================
    // T > 75: 停止液压站系统 — 启停流程中的任何状态立即进 FAULT
    IF #tempHHinterlock AND (#state >= 10) AND (#state < 60) THEN
        #state := 90;
    END_IF;
    // 启动看门狗超时(泵全部不可用/反馈缺失等) → FAULT, 避免无期限停留在启动步
    IF #instPhaseTimer.Q AND ((#state = 10) OR (#state = 20)) THEN
        #state := 90;
    END_IF;

    // ============================== 段3: 状态机 ==============================
    // 注: cirAutoRun 由段4统一输出(持续运行锁存); 各状态体不再单独赋值
    CASE #state OF
        0:  // ---------- IDLE: 待机; 泄压阀开, 隔离阀关 ----------
            #mainAutoRun := FALSE;
            #isolationOpen := FALSE;
            #reliefOpen := TRUE;
            #pressureMask := TRUE;
            #statPressSeen := FALSE;
            #tempPressLatch := FALSE;
            IF #systemRun AND NOT #tempHHinterlock THEN
                #statCirKeepRun := TRUE;   // 首次启动后循环泵持续运行(§2.5)
                #state := 10;
            END_IF;

        10: // ---------- START_CIRCULATION: 启动 1 台循环泵 ----------
            #mainAutoRun := FALSE;
            #isolationOpen := FALSE;
            #reliefOpen := TRUE;
            #pressureMask := TRUE;
            IF #cirRunningCount >= 1 THEN
                #state := 20;
            END_IF;
            IF NOT #systemRun THEN
                #state := 70;
            END_IF;

        20: // ---------- START_MAIN: 启动 2 台主泵 ----------
            #mainAutoRun := TRUE;
            #isolationOpen := FALSE;
            #reliefOpen := TRUE;
            #pressureMask := TRUE;   // 主泵建压前豁免主管压力运行条件
            IF #mainRunningCount >= #mainTargetCount THEN
                #state := 30;
            END_IF;
            IF NOT #systemRun THEN
                #state := 60;
            END_IF;

        30: // ---------- OPEN_ISOLATION: 打开线路隔离阀 ----------
            #mainAutoRun := TRUE;
            #isolationOpen := TRUE;
            #reliefOpen := TRUE;
            #pressureMask := TRUE;
            IF #instStepTimer.Q THEN
                #state := 40;
            END_IF;
            IF NOT #systemRun THEN
                #state := 60;
            END_IF;

        40: // ---------- CLOSE_RELIEF: 关闭蓄能器泄压阀 ----------
            #mainAutoRun := TRUE;
            #isolationOpen := TRUE;
            #reliefOpen := FALSE;
            #pressureMask := TRUE;
            IF #instStepTimer.Q THEN
                #state := 50;
            END_IF;
            IF NOT #systemRun THEN
                #state := 60;
            END_IF;

        50: // ---------- RUNNING: 系统运行 ----------
            #mainAutoRun := TRUE;
            #isolationOpen := TRUE;
            #reliefOpen := FALSE;
            // 压力豁免: 直至压力首次建立; 建立后丢失 → FAULT; 宽限期未建立 → FAULT
            // (主管压力自锁矛盾的处理, v1.1 §7 策略)
            #statPressSeen := #tempPressLatch;
            #pressureMask := NOT #statPressSeen;
            IF NOT #systemRun THEN
                #state := 60;                 // 正常停机
            ELSIF #statPressSeen AND NOT #mainPressure THEN
                #state := 90;                 // 压力建立后丢失
            ELSIF (NOT #statPressSeen) AND #instPressTimer.Q THEN
                #state := 90;                 // 宽限期内压力始终未建立
            END_IF;

        60: // ---------- STOP_MAIN: 停止主泵(循环泵保持运行调节油温) ----------
            #mainAutoRun := FALSE;
            #isolationOpen := TRUE;
            #reliefOpen := FALSE;
            #pressureMask := TRUE;
            IF #mainRunningCount <= 0 THEN
                #state := 70;
            END_IF;

        70: // ---------- OPEN_RELIEF_STOP: 打开泄压阀 ----------
            #mainAutoRun := FALSE;
            #isolationOpen := TRUE;
            #reliefOpen := TRUE;
            #pressureMask := TRUE;
            IF #instStepTimer.Q THEN
                #state := 80;
            END_IF;

        80: // ---------- CLOSE_ISOLATION_STOP: 关闭隔离阀 ----------
            #mainAutoRun := FALSE;
            #isolationOpen := FALSE;
            #reliefOpen := TRUE;
            #pressureMask := TRUE;
            IF #instStepTimer.Q THEN
                #state := 0;
            END_IF;

        90: // ---------- FAULT: 故障停机(高高温度/压力丢失/启动看门狗) ----------
            // 循环泵保持运行(维持冷却能力, 与停止顺序一致); 主系统停止并强制清空
            #mainAutoRun := FALSE;
            #isolationOpen := FALSE;
            #reliefOpen := TRUE;
            #pressureMask := TRUE;
            // TC-18: 不发生未经请求的自动重启 — systemRun 归零且温度恢复后才回 IDLE
            IF NOT #systemRun AND NOT #tempHHinterlock THEN
                #state := 0;
            END_IF;

    END_CASE;

    // ============================== 段4: 公共输出 ==============================
    // 循环泵持续运行: 首次系统启动后保持(停止/故障后仍运行调节油温, §2.5)
    #cirAutoRun := #statCirKeepRun;
    // 停止序列(60-80)与故障(90)期间: 两种模式下都强制清空主泵期望集合
    #forceClearMain := (#state >= 60);
    #systemActive := (#state >= 10) AND (#state < 90);
    // 记录本周期状态(供下周期阀门步迁移检测)
    #statPrevState := #state;
END_FUNCTION_BLOCK
```

---

<a id="fbhydraulicsystem"></a>
## FB FB_HydraulicSystem（205 行）

```iecst
FUNCTION_BLOCK "FB_HydraulicSystem"
{ S7_Optimized_Access := 'TRUE' }
VERSION : 1.0
   VAR_INPUT
      systemRun : Bool;                    // %I0.0
      localRemote : Bool;                  // %I0.1 (TRUE=本地操作台)
      mainPressure : Bool;                 // %I0.2
      cirPressure : Bool;                  // %I0.3
      tempHHSwitch : Bool;                 // %I0.4 (TS)
      levelLLSwitch : Bool;                // %I0.5 (LS)
      ledTest : Bool;                      // %I0.6
      heaterMCC : Bool;                    // %I1.0
      heaterFeedback : Bool;               // %I1.1
      tempRaw : Int;                       // %IW12
      levelRaw : Int;                      // %IW14
      cirPumpIn : Array[1..2] of "typePumpIn";
      mainPumpIn : Array[1..3] of "typePumpIn";
   END_VAR
   VAR_OUTPUT
      cirPumpOut : Array[1..2] of "typePumpOut";
      mainPumpOut : Array[1..3] of "typePumpOut";
      heaterRun : Bool;                    // %Q1.0
      coolingValveOpen : Bool;             // %Q1.1
      systemRunningLed : Bool;             // %Q0.0
      isolationValve : Bool;               // %Q0.1
      reliefValve : Bool;                  // %Q0.2
      tempValue : Real;                    // 调试观察
      levelValue : Real;                   // 调试观察
      tempHHinterlock : Bool;              // 调试观察
      levelLLinterlock : Bool;             // 调试观察
      sysState : Int;                      // 调试观察: 状态机状态
      sysPressureMask : Bool;              // 调试观察: 压力豁免窗口
   END_VAR
   VAR
      instTank : FB_TankControl;           // 油箱(等级/回差/连锁)
      instCirGroup : FB_PumpGroup;         // 循环泵组
      instMainGroup : FB_PumpGroup;        // 主泵组
      instHeater : FB_MotorControl;        // 加热器(复用通用电机块)
      instValves : FB_ValveControl;        // 阀门
      instSequence : FB_SystemSequence;    // 顺序状态机
      statSystemRunPrev : Bool;            // systemRun 上一周期(上升沿=操作员重启=显式复位)
   END_VAR
   VAR_TEMP
      tempCirIn3 : Array[1..3] of "typePumpIn";    // 组块接口为 [1..3], 循环泵组拷贝
      tempCirStartPermit : Array[1..3] of Bool;
      tempCirRunPermit : Array[1..3] of Bool;
      tempMainStartPermit : Array[1..3] of Bool;
      tempMainRunPermit : Array[1..3] of Bool;
      tempMainPressureMasked : Bool;
      tempCirPressureMasked : Bool;
      tempResetFault : Bool;
   END_VAR
BEGIN
    // ============================== 段1: 油箱控制 ==============================
    #instTank(
        tempRaw := #tempRaw,
        levelRaw := #levelRaw,
        tempHHSwitch := #tempHHSwitch,
        levelLLSwitch := #levelLLSwitch);

    // ============================== 段2: 顺序状态机 ==============================
    // 泵组台数取上一周期值(实例数据), 一个扫描周期滞后可接受
    #instSequence(
        systemRun := #systemRun,
        tempHHinterlock := #instTank.tempHHinterlock,
        cirRunningCount := #instCirGroup.RunningCount,
        mainRunningCount := #instMainGroup.RunningCount,
        mainTargetCount := 2,
        mainPressure := #mainPressure);

    // ============================== 段3: 条件计算(与 v1.1 §2.3 条件表逐条对应) ==============================
    // 循环泵 启动条件 = 液位不得低/低低;
    //         运行条件 = MCC + 循环压力 + 手阀开 + 液位不低低
    // 主泵   启动条件 = 循环泵运行 + 液位不得低/低低 + 温度不得低低;
    //         运行条件 = MCC + 主管压力(带启动豁免) + 手阀开 + 液位不低低 + 温度不高高 + 循环泵运行
    // (数量约束由 FB_PumpGroup 结构性保证: 期望集合 <= 目标台数)
    #tempMainPressureMasked := #mainPressure OR #instSequence.pressureMask;
    // 循环压力豁免: 仅在 RUNNING(状态50)强制执行——循环泵未运行时循环管路压力
    // 尚未建立, 与主管压力同样的先有鸡先有蛋问题(v1.1 §7 设计推断, 待讲师确认)
    #tempCirPressureMasked := #cirPressure OR (#instSequence.state <> 50);
    // 故障复位: 绑定 systemRun 上升沿(=操作员重新启动的显式动作);
    // 停止过程中 systemRun=FALSE 不复位 → 故障泵不会被自动重新选择(评审 #5)
    #tempResetFault := #systemRun AND NOT #statSystemRunPrev;

    // 段3.1: 循环泵条件(槽位 1..2)
    #tempCirIn3[1] := #cirPumpIn[1];
    #tempCirIn3[2] := #cirPumpIn[2];
    #tempCirStartPermit[1] := (NOT #instTank.levelL) AND (NOT #instTank.levelLLinterlock);
    #tempCirStartPermit[2] := #tempCirStartPermit[1];
    #tempCirRunPermit[1] := #cirPumpIn[1].MCC
                            AND #tempCirPressureMasked
                            AND #cirPumpIn[1].Valve
                            AND (NOT #instTank.levelLLinterlock);
    #tempCirRunPermit[2] := #cirPumpIn[2].MCC
                            AND #tempCirPressureMasked
                            AND #cirPumpIn[2].Valve
                            AND (NOT #instTank.levelLLinterlock);

    // 段3.2: 主泵条件(槽位 1..3)
    #tempMainStartPermit[1] := (#instCirGroup.RunningCount >= 1)
                               AND (NOT #instTank.levelL)
                               AND (NOT #instTank.levelLLinterlock)
                               AND (NOT #instTank.tempLL);
    #tempMainStartPermit[2] := #tempMainStartPermit[1];
    #tempMainStartPermit[3] := #tempMainStartPermit[1];
    #tempMainRunPermit[1] := #mainPumpIn[1].MCC
                             AND #tempMainPressureMasked
                             AND #mainPumpIn[1].Valve
                             AND (NOT #instTank.levelLLinterlock)
                             AND (NOT #instTank.tempHHinterlock)
                             AND (#instCirGroup.RunningCount >= 1);
    #tempMainRunPermit[2] := #mainPumpIn[2].MCC
                             AND #tempMainPressureMasked
                             AND #mainPumpIn[2].Valve
                             AND (NOT #instTank.levelLLinterlock)
                             AND (NOT #instTank.tempHHinterlock)
                             AND (#instCirGroup.RunningCount >= 1);
    #tempMainRunPermit[3] := #mainPumpIn[3].MCC
                             AND #tempMainPressureMasked
                             AND #mainPumpIn[3].Valve
                             AND (NOT #instTank.levelLLinterlock)
                             AND (NOT #instTank.tempHHinterlock)
                             AND (#instCirGroup.RunningCount >= 1);

    // ============================== 段4: 泵组调用 ==============================
    #instCirGroup(
        GroupSize := 2,
        TargetRunCount := 1,
        ModeLocal := #localRemote,
        AutoRun := #instSequence.cirAutoRun,
        SystemActive := #instSequence.systemActive,
        ForceClear := FALSE,              // 循环泵不清空(§2.5 停止后保持运行调节油温)
        LedTest := #ledTest,
        FeedbackTimeout := T#10s,
        ResetFault := #tempResetFault,
        PumpIn := #tempCirIn3,
        StartPermit := #tempCirStartPermit,
        RunPermit := #tempCirRunPermit);
    #cirPumpOut[1] := #instCirGroup.PumpOut[1];
    #cirPumpOut[2] := #instCirGroup.PumpOut[2];

    #instMainGroup(
        GroupSize := 3,
        TargetRunCount := 2,
        ModeLocal := #localRemote,
        AutoRun := #instSequence.mainAutoRun,
        SystemActive := #instSequence.systemActive,
        ForceClear := #instSequence.forceClearMain,   // 停止序列/故障强制清空(两种模式)
        LedTest := #ledTest,
        FeedbackTimeout := T#10s,
        ResetFault := #tempResetFault,
        PumpIn := #mainPumpIn,
        StartPermit := #tempMainStartPermit,
        RunPermit := #tempMainRunPermit);
    #mainPumpOut[1] := #instMainGroup.PumpOut[1];
    #mainPumpOut[2] := #instMainGroup.PumpOut[2];
    #mainPumpOut[3] := #instMainGroup.PumpOut[3];

    // ============================== 段5: 加热器(温度设定点即启停命令, 无启动条件) ==============================
    // 运行条件 = MCC + 温度不得高/高高 + 液位不低低 + 循环泵运行; 超时 3s
    #instHeater(
        StartRequest := #instTank.heatRequest,
        StopRequest := FALSE,
        StartPermit := TRUE,
        RunPermit := #heaterMCC
                     AND (NOT #instTank.tempH)
                     AND (NOT #instTank.tempHHinterlock)
                     AND (NOT #instTank.levelLLinterlock)
                     AND (#instCirGroup.RunningCount >= 1),
        MCC_Ready := #heaterMCC,
        MCC_Running := #heaterFeedback,
        ResetFault := #tempResetFault,
        FeedbackTimeout := T#3s);
    #heaterRun := #instHeater.RunCommand;

    // ============================== 段6: 阀门 ==============================
    #instValves(
        coolRequest := #instTank.coolRequest,
        CirPumpRunning := (#instCirGroup.RunningCount >= 1),
        isolationOpen := #instSequence.isolationOpen,
        reliefOpen := #instSequence.reliefOpen);
    #coolingValveOpen := #instValves.coolingValveOpen;
    #isolationValve := #instValves.isolationValve;
    #reliefValve := #instValves.reliefValve;

    // ============================== 段7: 系统运行灯 ==============================
    #systemRunningLed := "FC_Indicators"(
        ledTest := #ledTest,
        systemActive := #instSequence.systemActive,
        mainRunningCount := #instMainGroup.RunningCount,
        mainTargetCount := 2,
        mainPressure := #mainPressure);

    // ============================== 段8: 调试观察量 ==============================
    #tempValue := #instTank.tempValue;
    #levelValue := #instTank.levelValue;
    #tempHHinterlock := #instTank.tempHHinterlock;
    #levelLLinterlock := #instTank.levelLLinterlock;
    #sysState := #instSequence.state;
    #sysPressureMask := #instSequence.pressureMask;
    // systemRun 上一周期更新(供下周期上升沿检测)
    #statSystemRunPrev := #systemRun;
END_FUNCTION_BLOCK
```

---

<a id="main"></a>
## OB Main（51 行）

```iecst
ORGANIZATION_BLOCK "Main"
{ S7Task := 'OB1' }
VERSION : 1.0
   VAR_TEMP
      tempCirIn : Array[1..2] of "typePumpIn";
      tempMainIn : Array[1..3] of "typePumpIn";
      tempCirOut : Array[1..2] of "typePumpOut";
      tempMainOut : Array[1..3] of "typePumpOut";
   END_VAR
BEGIN
    // ============================== 段1: 输入映射(全局 → 接口) ==============================
    // Main 是唯一访问全局变量的地方; Stop 低有效由 FB_PumpGroup 统一取反
    #tempCirIn[1] := "cirPump1In";
    #tempCirIn[2] := "cirPump2In";
    #tempMainIn[1] := "mainPump1In";
    #tempMainIn[2] := "mainPump2In";
    #tempMainIn[3] := "mainPump3In";

    // ============================== 段2: 顶层调用(单背景 DB) ==============================
    "hydDB"(
        systemRun := "systemRun",
        localRemote := "localRemote",
        mainPressure := "mainPressure",
        cirPressure := "cirPressure",
        tempHHSwitch := "tempHH",
        levelLLSwitch := "levelLL",
        ledTest := "ledTest",
        heaterMCC := "heaterMCC",
        heaterFeedback := "heaterFeedback",
        tempRaw := "temp",
        levelRaw := "level",
        cirPumpIn := #tempCirIn,
        mainPumpIn := #tempMainIn,
        cirPumpOut => #tempCirOut,
        mainPumpOut => #tempMainOut);

    // ============================== 段3: 输出映射(接口 → 全局) ==============================
    "cirPump1Out" := #tempCirOut[1];
    "cirPump2Out" := #tempCirOut[2];
    "mainPump1Out" := #tempMainOut[1];
    "mainPump2Out" := #tempMainOut[2];
    "mainPump3Out" := #tempMainOut[3];
    "heaterRun" := "hydDB".heaterRun;
    "coolingValveOpen" := "hydDB".coolingValveOpen;
    "systemRunningLed" := "hydDB".systemRunningLed;
    "isolationValve" := "hydDB".isolationValve;
    "reliefValve" := "hydDB".reliefValve;
END_ORGANIZATION_BLOCK


// 顶层系统单背景 DB (OB1 不能声明 VAR static 多重实例)
```

---

<a id="hyddb"></a>
## DB hydDB（8 行）

```iecst
// 顶层系统单背景 DB (OB1 不能声明 VAR static 多重实例)
DATA_BLOCK "hydDB"
{ S7_Optimized_Access := 'TRUE' }
VERSION : 1.0
   FB_HydraulicSystem
BEGIN
END_DATA_BLOCK
```
