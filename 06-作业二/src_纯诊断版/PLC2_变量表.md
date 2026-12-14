# PLC_2 变量表（2# CPU，智能 IO 设备）

| 变量 | 数据类型 | 地址 | 用途 |
|---|---|---|---|
| pnFault_Q | Bool | %Q0.0 | **e 条输出**：PN 通信故障 |
| etModFlash_Q | Bool | %Q0.1 | **f 条输出**：ET200SP 模块故障，0.5Hz 闪烁 |
| etModFault_fromPLC1 | Bool | %I2.0 | 传输区输入，来自 1# 的 Q100.0 |
| plc1Supply | Bool | %Q0.6 | 测试：控制 1# CPU 供电（1 = 断电） |
| Clock_0.5Hz | Bool | %M0.7 | 时钟存储器自动生成（TIA 建的） |
| Clock_Byte / Clock_1Hz 等 | — | %MB0 | 时钟存储器自动生成 |
| System_Byte / FirstScan 等 | — | %MB1 | 系统存储器自动生成 |

DB_Diag_2 里的变量：modState[0..127]、modError、simMode、simSelfPn、simEtMod、pnFault、etModFault
