# PLC_1 变量表（1# CPU，控制器）

| 变量 | 数据类型 | 地址 | 用途 |
|---|---|---|---|
| etCommFault_Q | Bool | %Q0.0 | **c 条输出**：ET200SP 通信故障 |
| anyPnFault_Q | Bool | %Q0.1 | **d 条输出**：任意 PN 设备通信故障 |
| etModFault_toPLC2 | Bool | %Q100.0 | **f 条输出**：经传输区送 2#（对应 2# 的 I2.0） |
| etSupply | Bool | %Q1.0 | 测试：控制 ET200SP 供电（1 = 断电） |
| plc2Supply | Bool | %Q0.7 | 测试：控制 2# CPU 供电（1 = 断电） |
| etModuleSupply | Bool | %Q1.1 | 测试：控制 ET200SP 模块供电（1 = 断电） |

DB_PN_Diag 里的变量（块内，不占地址）：devState[0..1023]、modState[0..127]、devError、modError、simMode、simEtComm、simPnAny、simEtMod、etCommFault、anyPnFault、etModFault
