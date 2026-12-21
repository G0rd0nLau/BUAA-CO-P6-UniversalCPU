# P6 CPU 调试 testbench 与调试信号说明

本文档面向 `Code/Verilog/VI-CPU-1/mips.v`，提供一份可直接用于 Icarus Verilog / 本地 judge wasm 运行环境的 **全信号调试 testbench**（`mips_tb_debug.v`），并说明：

1. 如何搭建外部 IM / DM、时钟、复位与观测接口；
2. 如何分层观察 `mips.v` 内部流水线寄存器、Controller 各控制信号、转发/阻塞信号、GRF 全部 32 个寄存器、MDU 内部 HI/LO/count 以及写回/访存事件；
3. 实测仿真得到的逐周期信号值示例，以及日志格式、命令行开关和扩展方法。

> 重要：P6 提交要求禁止 CPU 源码内部 `$display`（`grf.v:35` 已注释）。本 testbench 是**外部验证环境**，所有打印都在 testbench 内完成，不修改 CPU 源文件。

---

## 1 文件与使用方式

### 1.1 目录建议

将 testbench 保存为独立文件，**不要放进 `Code/Verilog/VI-CPU-1/` 提交目录中**（避免本地 judge 递归收集 `.v` 时把 testbench 当作 RTL 一起编译）。建议放在工作目录，例如：

```text
E:\Documents\GitHub\
├── Code\Verilog\VI-CPU-1\          # RTL 源文件（提交用）
└── P6_debug\
    ├── mips_tb_debug.v             # 本文第 2 节的 testbench
    └── code.txt                    # 测试程序：每行一个 32 位十六进制机器码
```

`code.txt` 的每一行是 32 位指令机器码（十六进制），例如演示程序：

```text
20010005
20020007
00221820
ac030000
8c040000
00832820
2006ffff
a0060001
80070001
10e60003
20080123
20090bad
200a0bad
00220018
00005810
00006012
01816820
1000ffff
00000020
```

### 1.2 使用本地 Icarus 编译运行

在装有 Icarus Verilog 的环境：

```powershell
# 进入包含 RTL、testbench 与 code.txt 的目录
iverilog -g2005 -s mips_tb_debug -o mips_tb_debug.vvp `
    mips.v controller.v grf.v alu.v CMP.v npc.v pc.v ext.v `
    MDU.v BE.v DE.v FDreg.v DEreg.v EMreg.v MWreg.v `
    mips_tb_debug.v
vvp mips_tb_debug.vvp +MAX=30 +VERBOSE +FROM=4 +TO=7 +REGS +MEM
```

- 若源码在 `Code/Verilog/VI-CPU-1/`，把路径补全或先复制到工作目录；
- testbench 使用 `$readmemh("code.txt", imem)`，因此**当前工作目录**下必须有 `code.txt`；
- 编译参数 `-g2005` 足够；使用 `-g2012` 也兼容；
- 若源码文件是 GBK 注释导致 Icarus 读入问题，先转换为 UTF-8 再编译。

### 1.3 使用本地 judge 的 wasm Icarus 运行（本机实测方式）

本机没有原生 `iverilog` 时，可用 `BUAA-CO_P3-P7-local_judge/tools/wasm_runner.mjs`。准备一个临时工作目录（如 `%TEMP%\vi_tb_build`），把 `Code/Verilog/VI-CPU-1/*.v` 复制到 `src/`（排除任何 `mips_tb*.v`），把 `mips_tb_debug.v` 放在工作目录，生成 `compile.json`：

```json
{
  "work": "C:/Users/<user>/AppData/Local/Temp/vi_tb_build",
  "files": [".../src/mips.v", "..."],
  "units": [".../src/mips.v", "..."],
  "include": [".../src"],
  "defines": [],
  "output": ".../tb.vvp",
  "tb": ".../mips_tb_debug.v",
  "top": "mips_tb_debug"
}
```

然后：

```powershell
node BUAA-CO_P3-P7-local_judge\tools\wasm_runner.mjs compile "$env:TEMP\vi_tb_build\compile.json"
node BUAA-CO_P3-P7-local_judge\tools\wasm_runner.mjs run `
    "$env:TEMP\vi_tb_build\tb.vvp" "$env:TEMP\demo_code.txt" `
    +MAX=30 +VERBOSE +FROM=4 +TO=7 +REGS +MEM
```

实测说明：

- `compile` 打印 `error: Failed to open 'system.vpi' ...` 是 wasm 运行器的环境提示，编译产物仍生成（返回码 0），可继续 `run`；
- `run` 的第二个参数（如 `demo_code.txt`）会作为本次运行的 `code.txt` 数据源；
- 首次运行会有 `$readmemh: Not enough words in the file for the requested range [0:4095]` 的 WARNING，这是 `imem` 先初始化为 0 再读入短程序导致的正常提示。

### 1.4 命令行参数（plusargs）

| 参数 | 默认 | 作用 |
|---|---|---|
| `+MAX=n` | 40 | 复位释放后再仿真 n 个周期后结束并打印最终状态 |
| `+VERBOSE` | 关 | 打印每个周期指定范围内的全信号详情（`[CLK]/[F]/[D]/[E]/[M]/[W]/[CTL]`） |
| `+FROM=n` / `+TO=n` | 0 / 无穷 | `+VERBOSE` 详情打印的起止周期（含端点） |
| `+REGS` | 关 | 每个周期的紧凑行之后打印 GRF[0:31] 全部寄存器（每行 4 个） |
| `+MEM` | 关 | 结束时打印 DM 中所有非零字 |
| `+FINISH=hex` | 无 | 预留参数（当前版本未使用提前结束，仅保留解析） |

默认（无 `+VERBOSE`）输出：

- 每个周期一行紧凑流水线视图；
- 每个周期一行 `FWD ... | STALL=...` 转发/阻塞汇总；
- 每条 `DMW`（外部 DM 字节合并写）日志；
- 每条 `GRFW`（W 级 GRF 写事件）日志；
- 结束时 `FINAL STATE`：GRF[0:31] 与（加 `+MEM` 时）非零 DM 字。

---

## 2 `mips_tb_debug.v` 完整源码

```verilog
`timescale 1ns/1ps
// ============================================================================
// mips_tb_debug: P6 VI-CPU-1 full-signal debug testbench
//   - External IM (4096 words at 0x3000), external DM (3072 words at 0x0000)
//   - Byte-enable merge for SB/SH/SW
//   - Projects all mips internal wires, Controller outputs and GRF[0:31]
// Compile (Icarus):  iverilog -g2005 -s mips_tb_debug -o mips_tb_debug.vvp *.v mips_tb_debug.v
// Run:               vvp mips_tb_debug.vvp +MAX=40 +VERBOSE +REGS
// Options: +MAX=n (cycles), +VERBOSE, +FROM=n, +TO=n, +REGS, +MEM
// ============================================================================
module mips_tb_debug;

    reg clk;
    reg reset;

    wire [31:0] i_inst_addr;
    wire [31:0] i_inst_rdata;
    wire [31:0] m_data_addr;
    wire [31:0] m_data_rdata;
    wire [31:0] m_data_wdata;
    wire [3:0]  m_data_byteen;
    wire [31:0] m_inst_addr;
    wire        w_grf_we;
    wire [4:0]  w_grf_addr;
    wire [31:0] w_grf_wdata;
    wire [31:0] w_inst_addr;

    reg [31:0] imem [0:4095];
    reg [31:0] dmem [0:3071];
    integer i;
    integer lane;
    integer cycle;
    integer max_cycles;
    integer from_cycle;
    integer to_cycle;
    integer verbose;
    integer show_regs;
    integer show_mem;
    reg [31:0] merged;
    reg [31:0] dmem_addr_aligned;

    mips uut (
        .clk            (clk),
        .reset          (reset),
        .i_inst_rdata   (i_inst_rdata),
        .m_data_rdata   (m_data_rdata),
        .i_inst_addr    (i_inst_addr),
        .m_data_addr    (m_data_addr),
        .m_data_wdata   (m_data_wdata),
        .m_data_byteen  (m_data_byteen),
        .m_inst_addr    (m_inst_addr),
        .w_grf_we       (w_grf_we),
        .w_grf_addr     (w_grf_addr),
        .w_grf_wdata    (w_grf_wdata),
        .w_inst_addr    (w_inst_addr)
    );

    // External instruction memory: 0x3000 .. 0x6fff
    assign i_inst_rdata = (i_inst_addr >= 32'h00003000 &&
                           i_inst_addr <  32'h00007000)
                          ? imem[(i_inst_addr - 32'h00003000) >> 2] : 32'h00000000;

    // External data memory: 0x0000 .. 0x2fff (asynchronous read)
    assign m_data_rdata = (m_data_addr < 32'h00003000)
                          ? dmem[m_data_addr >> 2] : 32'h00000000;

    initial clk = 1'b0;
    always #5 clk = ~clk;

    initial begin
        cycle      = 0;
        max_cycles = 40;
        from_cycle = 0;
        to_cycle   = 32'h7fffffff;
        verbose    = $test$plusargs("VERBOSE");
        show_regs  = $test$plusargs("REGS");
        show_mem   = $test$plusargs("MEM");
        if (!$value$plusargs("MAX=%d", max_cycles)) max_cycles = 40;
        if (!$value$plusargs("FROM=%d", from_cycle)) from_cycle = 0;
        if (!$value$plusargs("TO=%d", to_cycle)) to_cycle = 32'h7fffffff;

        for (i = 0; i < 4096; i = i + 1) imem[i] = 32'h00000000;
        $readmemh("code.txt", imem);

        reset = 1'b1;
        repeat (2) @(negedge clk);
        reset = 1'b0;
        repeat (max_cycles) @(negedge clk);

        $display("============================================================");
        $display("FINAL STATE after %0d cycles (t=%0t)", cycle, $time);
        dump_grf();
        if (show_mem) dump_mem();
        $display("============================================================");
        $finish;
    end

    // ------------------------------------------------------------------------
    // Cycle counter, external DM write with byte enables, GRF write events
    // ------------------------------------------------------------------------
    always @(posedge clk) begin
        if (reset) begin
            for (i = 0; i < 3072; i = i + 1) dmem[i] <= 32'h00000000;
        end else begin
            cycle = cycle + 1;

            if (|m_data_byteen) begin
                if (m_data_addr >= 32'h00003000 || (^m_data_addr === 1'bx)) begin
                    $display("[%0d] ERROR: DM write address %h out of range", cycle, m_data_addr);
                end else begin
                    dmem_addr_aligned = {m_data_addr[31:2], 2'b00};
                    merged = dmem[m_data_addr >> 2];
                    for (lane = 0; lane < 4; lane = lane + 1)
                        if (m_data_byteen[lane])
                            merged[lane*8 +: 8] = m_data_wdata[lane*8 +: 8];
                    dmem[m_data_addr >> 2] <= merged;
                    $display("[%0d] DMW @PC=%h addr=%h be=%b wdata=%h => word[%h]=%h",
                             cycle, m_inst_addr, dmem_addr_aligned, m_data_byteen,
                             m_data_wdata, dmem_addr_aligned, merged);
                end
            end

            if (w_grf_we && (w_grf_addr != 5'd0)) begin
                $display("[%0d] GRFW @PC=%h $%0d <= %h",
                         cycle, w_inst_addr, w_grf_addr, w_grf_wdata);
            end
        end
    end

    // ------------------------------------------------------------------------
    // Per-cycle trace at negedge (all registers already updated)
    // ------------------------------------------------------------------------
    always @(negedge clk) begin
        if (!reset) begin

            // Compact one-line-per-cycle pipeline view
            $display("[%04d] F:%h/%h D:%h t=%0d st=%b | E:%h t=%0d A=%h B=%h out=%h mf=%b busy=%b | M:%h t=%0d a=%h be=%b rd=%h fwd=%h A3=%0d | W:%h we=%b a3=%0d wd=%h",
                     cycle,
                     uut.F_PC, uut.F_Instr,
                     uut.D_PC, uut.D_type, uut.D_stall,
                     uut.E_PC, uut.E_type, uut.E_inputA, uut.E_inputB,
                     uut.E_outputA, uut.E_mffix, uut.E_busy,
                     uut.M_PC, uut.M_type, uut.M_addr, uut.M_MemByteWrite,
                     uut.M_DE_data, uut.M_fwd_val, uut.M_fixed_A3,
                     uut.W_PC, uut.W_RegWrite, uut.W_A3, uut.W_WD_Reg);

            // Forwarding / stall summary (always printed, even without +VERBOSE)
            $display("       FWD D1[E8=%b M8=%b M=%b W=%b] D2[E8=%b M8=%b M=%b W=%b] E1[M8=%b M=%b W=%b] E2[M8=%b M=%b W=%b] M2[W=%b] | STALL=%b PCen=%b FDen=%b FDclr=%b DEclr=%b",
                     uut.D_RD1_from_E_PCplus8, uut.D_RD1_from_M_PCplus8,
                     uut.D_RD1_from_M, uut.D_RD1_from_W,
                     uut.D_RD2_from_E_PCplus8, uut.D_RD2_from_M_PCplus8,
                     uut.D_RD2_from_M, uut.D_RD2_from_W,
                     uut.E_RD1_from_M_PCplus8, uut.E_RD1_from_M, uut.E_RD1_from_W,
                     uut.E_RD2_from_M_PCplus8, uut.E_RD2_from_M, uut.E_RD2_from_W,
                     uut.M_RD2_from_W,
                     uut.D_stall, uut.PC_en, uut.FD_en, uut.FD_clear, uut.DE_clear);

            if (show_regs) dump_grf();

            if (verbose && cycle >= from_cycle && cycle <= to_cycle) begin
                $display("  [CLK] clk=%b reset=%b cycle=%0d t=%0t", clk, reset, cycle, $time);

                $display("  [F] PC=%h NPC=%h PCplus8=%h Instr=%h | i_inst_addr=%h i_inst_rdata=%h",
                         uut.F_PC, uut.F_NPC, uut.F_PCplus8, uut.F_Instr,
                         uut.i_inst_addr, uut.i_inst_rdata);

                $display("  [D] PC=%h PCplus8=%h Instr=%h Op=%b Funct=%b rs=%0d rt=%0d rd=%0d shamt=%0d imm16=%h imm26=%h",
                         uut.D_PC, uut.D_PCplus8, uut.D_Instr, uut.D_OpCode, uut.D_Funct,
                         uut.D_rs, uut.D_rt, uut.D_rd, uut.D_shamt, uut.D_imm16, uut.D_imm26);
                $display("      Ctrl: NPC_sel=%b RegDst=%b RegRa=%b EXTop=%b Type=%0d t_rs=%0d t_rt=%0d t=%0d | A1=%0d A2=%0d A3=%0d RD1=%h RD2=%h ext32=%h zero=%b",
                         uut.D_NPC_sel, uut.D_RegDst, uut.D_RegRa, uut.D_EXTop,
                         uut.D_type, uut.D_t_rs, uut.D_t_rt, uut.D_t,
                         uut.D_A1, uut.D_A2, uut.D_A3, uut.D_RD1, uut.D_RD2,
                         uut.D_ext32, uut.D_zero);
                $display("      Fix: fixedRD1=%h fixedRD2=%h fixed_A3=%0d t_rsuse=%0d t_rtuse=%0d t_new=%0d ismult=%b is_jap=%b stall=%b | bel_count=%0d bel_idx=%0d",
                         uut.D_fixedRD1, uut.D_fixedRD2, uut.D_fixed_A3,
                         uut.D_t_rsuse, uut.D_t_rtuse, uut.D_t_new,
                         uut.D_ismult, uut.D_is_jap, uut.D_stall,
                         uut.bel_count, uut.bel_idx);
                $display("      Fwd: D1_E8=%b D2_E8=%b D1_M8=%b D2_M8=%b D1_M=%b D2_M=%b D1_W=%b D2_W=%b",
                         uut.D_RD1_from_E_PCplus8, uut.D_RD2_from_E_PCplus8,
                         uut.D_RD1_from_M_PCplus8, uut.D_RD2_from_M_PCplus8,
                         uut.D_RD1_from_M, uut.D_RD2_from_M,
                         uut.D_RD1_from_W, uut.D_RD2_from_W);

                $display("  [E] PC=%h PCplus8=%h Instr=%h Op=%b Funct=%b rs=%0d rt=%0d rd=%0d shamt=%0d imm16=%h imm26=%h A3=%0d RD1=%h RD2=%h ext32=%h",
                         uut.E_PC, uut.E_PCplus8, uut.E_Instr, uut.E_OpCode, uut.E_Funct,
                         uut.E_rs, uut.E_rt, uut.E_rd, uut.E_shamt, uut.E_imm16,
                         uut.E_imm26, uut.E_A3, uut.E_RD1, uut.E_RD2, uut.E_ext32);
                $display("      Ctrl: ALUsrc=%b Type=%0d mffix=%b start=%b busy=%b t_rs=%0d t_rt=%0d t=%0d | t_rsuse=%0d t_rtuse=%0d t_new=%0d isPC8=%b",
                         uut.E_ALUsrc, uut.E_type, uut.E_mffix, uut.E_start, uut.E_busy,
                         uut.E_t_rs, uut.E_t_rt, uut.E_t,
                         uut.E_t_rsuse, uut.E_t_rtuse, uut.E_t_new, uut.E_isPCplus8);
                $display("      ALU/MDU: inputA=%h inputB=%h ALUout=%h MDUoutB=%h E_fixed_outputA=%h fixedRD1=%h fixedRD2=%h",
                         uut.E_inputA, uut.E_inputB, uut.E_outputA, uut.E_outputB,
                         uut.E_fixed_outputA, uut.E_fixedRD1, uut.E_fixedRD2);
                $display("      Fwd: E1_M8=%b E2_M8=%b E1_M=%b E2_M=%b E1_W=%b E2_W=%b | MDU HI=%h LO=%h count=%0d fixed_start=%b",
                         uut.E_RD1_from_M_PCplus8, uut.E_RD2_from_M_PCplus8,
                         uut.E_RD1_from_M, uut.E_RD2_from_M,
                         uut.E_RD1_from_W, uut.E_RD2_from_W,
                         uut.MDU.HI, uut.MDU.LO, uut.MDU.count, uut.MDU.fixed_start);

                $display("  [M] PC=%h PCplus8=%h Instr=%h Op=%b Funct=%b rs=%0d rt=%0d rd=%0d shamt=%0d imm16=%h imm26=%h A3=%0d",
                         uut.M_PC, uut.M_PCplus8, uut.M_Instr, uut.M_OpCode, uut.M_Funct,
                         uut.M_rs, uut.M_rt, uut.M_rd, uut.M_shamt, uut.M_imm16,
                         uut.M_imm26, uut.M_A3);
                $display("      Ctrl: MemByteWrite=%b Type=%0d t_rs=%0d t_rt=%0d t=%0d | t_rsuse=%0d t_rtuse=%0d t_new=%0d isPC8=%b",
                         uut.M_MemByteWrite, uut.M_type, uut.M_t_rs, uut.M_t_rt,
                         uut.M_t, uut.M_t_rsuse, uut.M_t_rtuse, uut.M_t_new,
                         uut.M_isPCplus8);
                $display("      MEM: outputA=%h RD1=%h RD2=%h RD2fixed=%h addr=%h WD_Mem=%h fixedWD_Mem=%h rdata=%h DE_data=%h fixed_data=%h m_data_addr=%h m_data_wdata=%h m_data_byteen=%b",
                         uut.M_outputA, uut.M_RD1, uut.M_RD2, uut.M_fixedRD2,
                         uut.M_addr, uut.M_WD_Mem, uut.M_fixedWD_Mem, uut.M_data,
                         uut.M_DE_data, uut.M_fixed_data, uut.m_data_addr,
                         uut.m_data_wdata, uut.m_data_byteen);
                $display("      WB: fixed_A3=%0d RegWriteData=%h fwd_val=%h | Fwd M2_W=%b",
                         uut.M_fixed_A3, uut.M_RegWriteData, uut.M_fwd_val,
                         uut.M_RD2_from_W);
                $display("      Custom: is_lb=%b is_lh=%b is_lw=%b is_lwld=%b/%b is_lhsb=%b/%b is_lhsh=%b/%b is_lhonez=%b/%b half=%h cnt=%0d",
                         uut.M_is_lb, uut.M_is_lh, uut.M_is_lw,
                         uut.M_is_lwld, uut.M_lwld_judge,
                         uut.M_is_lhsb, uut.M_lhsb_judge,
                         uut.M_is_lhsh, uut.M_lhsh_judge,
                         uut.M_is_lhonez, uut.M_lhonez_judge,
                         uut.M_lhonez_half, uut.M_lhonez_count);
                $display("              is_lwm=%b diff=%h is_jap=%b jap_data=%h is_lwmx=%b/%b is_lwer=%b dest=%h is_lpx=%b num=%0d dest=%0d is_lnb=%b ref=%h best=%0d idx=%0d x=%h dist=%h",
                         uut.M_is_lwm, uut.M_lwm_diff,
                         uut.M_is_jap, uut.M_jap_data,
                         uut.M_is_lwmx, uut.M_lwmx_judge,
                         uut.M_is_lwer, uut.M_lwer_dest,
                         uut.M_is_lpx, uut.M_lpx_number, uut.M_lpx_dest,
                         uut.M_is_lnb, uut.M_lnb_ref, uut.M_lnb_best,
                         uut.M_lnb_idx, uut.M_lnb_x, uut.M_lnb_dist);

                $display("  [W] PC=%h PCplus8=%h Instr=%h Op=%b Funct=%b A3=%0d outputA=%h data=%h RegWriteData=%h WD_Reg=%h",
                         uut.W_PC, uut.W_PCplus8, uut.W_Instr, uut.W_OpCode, uut.W_Funct,
                         uut.W_A3, uut.W_outputA, uut.W_data, uut.W_RegWriteData,
                         uut.W_WD_Reg);
                $display("      Ctrl: MemtoReg=%b RegWrite=%b PCtoReg=%b Type=%0d t_rs=%0d t_rt=%0d t=%0d | t_rsuse=%0d t_rtuse=%0d t_new=%0d",
                         uut.W_MemtoReg, uut.W_RegWrite, uut.W_PCtoReg, uut.W_type,
                         uut.W_t_rs, uut.W_t_rt, uut.W_t,
                         uut.W_t_rsuse, uut.W_t_rtuse, uut.W_t_new);
                $display("      GRF: WE=%b A1=%0d A2=%0d A3=%0d WD=%h RD1=%h RD2=%h WPC=%h | out we=%b addr=%0d wdata=%h inst_addr=%h",
                         uut.GRF.WE, uut.GRF.A1, uut.GRF.A2, uut.GRF.A3,
                         uut.GRF.WD, uut.GRF.RD1, uut.GRF.RD2, uut.GRF.WPC,
                         uut.w_grf_we, uut.w_grf_addr, uut.w_grf_wdata, uut.w_inst_addr);
                $display("  [CTL] PC_en=%b FD_en=%b DE_en=%b EM_en=%b MW_en=%b | FD_clear=%b DE_clear=%b EM_clear=%b MW_clear=%b | outputs: m_inst_addr=%h",
                         uut.PC_en, uut.FD_en, uut.DE_en, uut.EM_en, uut.MW_en,
                         uut.FD_clear, uut.DE_clear, uut.EM_clear, uut.MW_clear,
                         uut.m_inst_addr);
            end
        end
    end

    task dump_grf;
        integer r;
        begin
            for (r = 0; r < 32; r = r + 1) begin
                $write("  GRF[$%02d]=%08h", r, uut.GRF.regs[r]);
                if ((r % 4) == 3) $write("\n");
            end
        end
    endtask

    task dump_mem;
        integer k;
        begin
            $display("  Non-zero DM words:");
            for (k = 0; k < 3072; k = k + 1)
                if (dmem[k] !== 32'h00000000)
                    $display("    DM[%04h] = %08h", k << 2, dmem[k]);
        end
    endtask

endmodule
```

---

## 3 调试信号分层清单

以下信号均已在 testbench 中通过层级引用 `uut.*` 打印。若修改信号名/模块实例名，同步修改 testbench 中对应打印语句即可。

### 3.1 时钟、复位与全局控制

| 层级 | 信号 | 含义 | testbench 打印 |
|---|---|---|---|
| 顶层 | `clk` | 时钟，testbench 产生 10ns 周期（`always #5 clk = ~clk`） | `[CLK] clk=...`、紧凑行周期号 |
| 顶层 | `reset` | 同步高有效复位；testbench 在 `negedge clk` 保持高 2 拍后释放 | `[CLK] reset=...` |
| `uut` | `cycle`（TB 变量） | 非复位期间已完成的上升沿计数，从 0 开始 | `[0004]`、`[CLK] cycle=...` |
| `uut` | `PC_en, FD_en, DE_en, EM_en, MW_en` | 各级流水使能 | `STALL` 行与 `[CTL]` |
| `uut` | `FD_clear, DE_clear, EM_clear, MW_clear` | 各级清空（气泡/取消延迟槽） | `STALL` 行与 `[CTL]` |

### 3.2 F 级（取指）

| 信号 | 含义 |
|---|---|
| `uut.F_PC` | 当前取指 PC |
| `uut.F_NPC` | NPC 计算出的下一 PC |
| `uut.F_PCplus8` | `F_PC + 8`，链接指令写回/转发值 |
| `uut.F_Instr` | 指令字，等于外部 `i_inst_rdata` |
| `uut.i_inst_addr` / `uut.i_inst_rdata` | 外部 IM 地址/读数据端口 |

### 3.3 D 级（译码、读寄存器、分支）

| 分组 | 信号 | 含义 |
|---|---|---|
| 流水寄存器 | `D_PC, D_PCplus8, D_Instr` | D 级 PC、PC+8、指令 |
| 指令字段 | `D_OpCode, D_Funct, D_rs, D_rt, D_rd, D_shamt, D_imm16, D_imm26` | 从 `D_Instr` 拆出的字段（注意 `D_rs` 对 JAP 特判为 29） |
| 寄存器读写口 | `D_A1, D_A2, D_A3, D_RD1, D_RD2` | GRF 读地址、写地址、读数据 |
| 扩展/比较 | `D_ext32, D_zero, D_NPC_sel` | EXT 输出、CMP 结果、下一 PC 选择码 |
| Controller 输出 | `D_RegDst, D_RegRa, D_EXTop, D_type, D_t_rs, D_t_rt, D_t` | D 级控制与时间参数（`D_ALUsrc/MemtoReg/PCtoReg/mffix/start` 在本设计里 D 级未使用，由后续级重新译码） |
| 修正值 | `D_fixedRD1, D_fixedRD2, D_fixed_A3` | 经转发修正后的两个源操作数与目的寄存器号 |
| 时间参数展开 | `D_t_rsuse, D_t_rtuse, D_t_new` | D 级 `t_use/t_new`（此时等于原始 `t_rs/t_rt/t`） |
| 冒险辅助 | `D_ismult, D_stall, D_is_jap` | 是否 MDU 指令/是否阻塞/是否 JAP 特例 |
| BEL 统计 | `uut.bel_count, uut.bel_idx` | `mips.v` 顶部对 `D_fixedRD1/2` 的字节相等计数与最后命中下标（初值 4/3 当无命中） |
| 转发选择 | `D_RD1_from_E_PCplus8, D_RD2_from_E_PCplus8, D_RD1_from_M_PCplus8, D_RD2_from_M_PCplus8, D_RD1_from_M, D_RD2_from_M, D_RD1_from_W, D_RD2_from_W` | D 级 8 条转发选择信号 |

### 3.4 E 级（执行）

| 分组 | 信号 | 含义 |
|---|---|---|
| 流水寄存器 | `E_PC, E_PCplus8, E_Instr, E_A3, E_RD1, E_RD2, E_ext32` | D→E 锁存值（`E_RD1/2` 是 D 级修正后的值） |
| 指令字段 | `E_OpCode, E_Funct, E_rs, E_rt, E_rd, E_shamt, E_imm16, E_imm26` | 从 `E_Instr` 重新拆出的字段 |
| Controller | `E_ALUsrc, E_type, E_t_rs, E_t_rt, E_t, E_mffix, E_start` | E 级控制信号 |
| 时间参数展开 | `E_t_rsuse, E_t_rtuse, E_t_new` | 已减 1（`4'hf` 保持） |
| 转发修正 | `E_fixedRD1, E_fixedRD2` | E 级操作数转发结果 |
| 转发选择 | `E_RD1_from_M_PCplus8, E_RD2_from_M_PCplus8, E_RD1_from_M, E_RD2_from_M, E_RD1_from_W, E_RD2_from_W` | E 级 6 条转发选择信号 |
| ALU/MDU 输入 | `E_inputA, E_inputB` | ALU/MDU 的两个操作数（`E_inputB` 经 `ALUsrc` 选择） |
| ALU/MDU 结果 | `E_outputA`（ALU）、`E_outputB`（MDU，`mffix` 选择时）、`E_fixed_outputA` | `E_fixed_outputA = E_mffix ? E_outputB : E_outputA` |
| MDU 忙/结果 | `E_busy, E_start, E_mffix` | `busy` 与启动/结果选择 |
| 链接标记 | `E_isPCplus8` | 当前 E 级指令是否为 PC+8 类（jal/jalr/BLEZALC/BGEZALR/BEZAL/BEL） |
| 内部 | `uut.MDU.HI, uut.MDU.LO, uut.MDU.count, uut.MDU.fixed_start` | HI/LO 值、忙计数、组合自动启动 |

### 3.5 M 级（访存与写回修正）

| 分组 | 信号 | 含义 |
|---|---|---|
| 流水寄存器 | `M_PC, M_PCplus8, M_Instr, M_outputA, M_RD2, M_A3` | E→M 锁存值（`M_outputA` 为 ALU/MDU 结果，`M_RD2` 为转发后的 store 数据） |
| 指令字段 | `M_OpCode, M_Funct, M_rs, M_rt, M_rd, M_shamt, M_imm16, M_imm26` | 从 `M_Instr` 重新拆出 |
| Controller | `M_MemByteWrite, M_type, M_t_rs, M_t_rt, M_t` | M 级控制与字节写使能 |
| 时间参数展开 | `M_t_rsuse, M_t_rtuse, M_t_new` | 已减 2（`4'hf` 保持） |
| 转发修正 | `M_fixedRD2, M_RD2_from_W` | store 数据从 W 级转发；`M_fwd_val` 为 M 级对后续级的转发值 |
| 访存地址/数据 | `M_addr, M_WD_Mem, M_fixedWD_Mem, M_data, M_DE_data` | `M_addr=M_outputA`；`M_WD_Mem` 经 JAP 特判；`M_fixedWD_Mem` 为 BE 对齐后的写数据；`M_data=m_data_rdata`；`M_DE_data` 为 DE 抽取/扩展后的 load 值 |
| 外部存储端口 | `m_data_addr, m_data_wdata, m_data_byteen, m_data_rdata` | 顶层访存接口；testbench 据此合并写 DM |
| 写回修正 | `M_fixed_A3, M_fixed_data, M_RegWriteData, M_fwd_val` | 目的寄存器号修正、load 最终数据、最终写回值、M→D/E 转发值 |
| 链接标记 | `M_isPCplus8` | 当前 M 级指令是否为 PC+8 类 |
| 自定义指令判定/辅助 | `M_is_lb, M_is_lh, M_is_lw, M_is_lwld, M_lwld_judge, M_is_lhsb, M_lhsb_judge, M_is_lhsh, M_lhsh_judge, M_is_lhonez, M_lhonez_judge, M_lhonez_half, M_lhonez_count, M_is_lwm, M_lwm_diff, M_is_jap, M_jap_data, M_is_lwmx, M_lwmx_judge, M_is_lwer, M_lwer_dest, M_is_lpx, M_lpx_number, M_lpx_dest, M_is_lnb, M_lnb_ref, M_lnb_best, M_lnb_idx, M_lnb_x, M_lnb_dist` | 各自定义指令在 M 级的条件与中间计算值（具体含义见 `mips.v:491—574`） |

### 3.6 W 级（写回）

| 分组 | 信号 | 含义 |
|---|---|---|
| 流水寄存器 | `W_PC, W_PCplus8, W_Instr, W_A3, W_outputA, W_data, W_RegWriteData` | M→W 锁存值 |
| 指令字段 | `W_OpCode, W_Funct, W_rs, W_rt, W_rd, W_shamt, W_imm16, W_imm26` | 从 `W_Instr` 重新拆出 |
| Controller | `W_MemtoReg, W_RegWrite, W_PCtoReg, W_type, W_t_rs, W_t_rt, W_t` | W 级控制信号 |
| 时间参数展开 | `W_t_rsuse, W_t_rtuse, W_t_new` | 已减 3（`4'hf` 保持） |
| 最终写回 | `W_WD_Reg` | `PCtoReg ? PCplus8 : MemtoReg ? W_data : W_RegWriteData` |
| 顶层观测口 | `w_grf_we, w_grf_addr, w_grf_wdata, w_inst_addr` | 外部打印 GRF 写事件的端口（`W_RegWrite/W_A3/W_WD_Reg/W_PC` 的直接输出） |

### 3.7 GRF 全部寄存器与内部旁路

| 信号 | 含义 | 打印方式 |
|---|---|---|
| `uut.GRF.WE, A1, A2, A3, WD, RD1, RD2, WPC` | GRF 端口（写使能、两个读地址、写地址、写数据、读数据、写 PC） | `[W]` 下的 `GRF:` 行 |
| `uut.GRF.regs[0]` ～ `uut.GRF.regs[31]` | 32 个 32 位寄存器真实存储值；`regs[0]` 恒为 0 | `+REGS` 时逐周期；结束时始终打印 |
| `uut.GRF.RD1/RD2` 与 `regs[A1]/regs[A2]` 的差异 | 当 `WE && A3!=0 && A==A3` 时 `RDx=WD`，验证 GRF 内部写优先旁路（`grf.v:25—26`） | `[W]` 行对比 `GRF.RD1/RD2`、`GRF.WD`、`regs` |

### 3.8 写回/访存事件日志

| 日志 | 触发时刻 | 字段 |
|---|---|---|
| `[cycle] DMW @PC=<m_inst_addr> addr=<对齐地址> be=<m_data_byteen> wdata=<m_data_wdata> => word[<addr>]=<合并后整字>` | `posedge clk` 且 `|m_data_byteen` 且 `!reset` | 外部 DM 按字节使能合并写后的整字；地址越界（>=0x3000 或 X）打印 ERROR |
| `[cycle] GRFW @PC=<w_inst_addr> $<w_grf_addr> <= <w_grf_wdata>` | `posedge clk` 且 `!reset && w_grf_we && w_grf_addr!=0` | 退休指令的 GRF 写事件（与 P6 judge 所需观测一致；`$0` 不打印） |
| `FINAL STATE after N cycles` | 仿真结束 | GRF[0:31] 全量；加 `+MEM` 时打印所有非零 DM 字 |

---

## 4 实测逐周期信号示例

以下数据来自真实运行：演示程序见 1.1 的 `code.txt`，命令为 `+MAX=30 +VERBOSE +FROM=4 +TO=7 +REGS +MEM`（第 4～7 拍打开全信号详情）。

### 4.1 紧凑流水线视图与转发/阻塞摘要（节选）

```text
[0004] F:00003010/8c040000 D:0000300c t=6 st=0 | E:00003008 t=0 A=00000005 B=00000007 out=0000000c mf=0 busy=0 | M:00003004 t=2 a=00000007 be=0000 rd=00000000 fwd=00000007 A3=2 | W:00003000 we=1 a3=1 wd=00000005
       FWD D1[E8=0 M8=0 M=0 W=0] D2[E8=0 M8=0 M=0 W=0] E1[M8=0 M=0 W=1] E2[M8=0 M=1 W=0] M2[W=0] | STALL=0 PCen=1 FDen=1 FDclr=0 DEclr=0
[0005] F:00003014/00832820 D:00003010 t=5 st=0 | E:0000300c t=6 A=00000000 B=00000000 out=00000000 mf=0 busy=0 | M:00003008 t=0 a=0000000c be=0000 rd=00000000 fwd=0000000c A3=3 | W:00003004 we=1 a3=2 wd=00000007
       FWD D1[E8=0 M8=0 M=0 W=0] D2[E8=0 M8=0 M=0 W=0] E1[M8=0 M=0 W=0] E2[M8=0 M=1 W=0] M2[W=1] | STALL=0 PCen=1 FDen=1 FDclr=0 DEclr=0
[0006] F:00003018/2006ffff D:00003014 t=0 st=1 | E:00003010 t=5 A=00000000 B=00000000 out=00000000 mf=0 busy=0 | M:0000300c t=6 a=00000000 be=1111 rd=00000000 fwd=00000000 A3=3 | W:00003008 we=1 a3=3 wd=0000000c
       FWD D1[E8=0 M8=0 M=0 W=0] D2[E8=0 M8=0 M=0 W=1] E1[M8=0 M=0 W=0] E2[M8=0 M=0 W=0] M2[W=1] | STALL=1 PCen=0 FDen=0 FDclr=0 DEclr=1
[0007] F:00003018/2006ffff D:00003014 t=0 st=0 | E:00000000 t=19 A=00000000 B=00000000 out=00000000 mf=0 busy=0 | M:00003010 t=5 a=00000000 be=0000 rd=0000000c fwd=0000000c A3=4 | W:0000300c we=0 a3=3 wd=00000000
       FWD D1[E8=0 M8=0 M=1 W=0] D2[E8=0 M8=0 M=0 W=0] E1[M8=0 M=0 W=0] E2[M8=0 M=0 W=0] M2[W=0] | STALL=0 PCen=1 FDen=1 FDclr=0 DEclr=0
```

读法：

- 第 4 拍：`E` 为 `add $3,$1,$2`，`E_RD1_from_W=1`（$1=5 来自 W），`E_RD2_from_M=1`（$2=7 来自 M），ALU 输出 `out=0000000c`；M 级 `fwd=00000007` 即将转给后续级；W 级写 $1=5。
- 第 5 拍：`E` 为 `sw $3,0($0)`，`E_RD2_from_M=1`，`E_fixedRD2=0x0c`；M 级 `a=0000000c`（地址）、`fwd=0000000c`；`M2[W]=1` 表示 M 级 rt 与 W 级写寄存器匹配，store 数据将从 W 前递。
- 第 6 拍：`D` 为 `add $5,$4,$3` 依赖上一条 `lw $4,0($0)`（正在 E 级）；`E_type=5 (LW)`、`E_t_new=2`、`D_t_rsuse=1`，`D_stall=1`，于是 `PCen=0/FDen=0/DEclr=1`，E 级下一拍插气泡。同时 D 的 `$3` 由 W 级转发（`D2[W]=1`）。
- 第 7 拍：E 级气泡，load 进入 M 级且 `M_fixed_data=0x0c`；`D_RD1_from_M=1`，`M_fwd_val=0x0000000c` 直接转到 D 级，`D_stall=0`，流水恢复（所以 load-use 只阻塞 1 拍）。

### 4.2 全信号详情（第 4 拍原始日志节选）

```text
  [CLK] clk=0 reset=0 cycle=4 t=60000
  [F] PC=00003010 NPC=00003014 PCplus8=00003018 Instr=8c040000 | i_inst_addr=00003010 i_inst_rdata=8c040000
  [D] PC=0000300c PCplus8=00003014 Instr=ac030000 Op=101011 Funct=000000 rs=0 rt=3 rd=0 shamt=0 imm16=0000 imm26=0030000
      Ctrl: NPC_sel=00000 RegDst=0 RegRa=0 EXTop=1 Type=6 t_rs=1 t_rt=2 t=15 | A1=0 A2=3 A3=3 RD1=00000000 RD2=00000000 ext32=00000000 zero=0
      Fix: fixedRD1=00000000 fixedRD2=00000000 fixed_A3=3 t_rsuse=1 t_rtuse=2 t_new=15 ismult=0 is_jap=0 stall=0 | bel_count=4 bel_idx=3
      Fwd: D1_E8=0 D2_E8=0 D1_M8=0 D2_M8=0 D1_M=0 D2_M=0 D1_W=0 D2_W=0
  [E] PC=00003008 PCplus8=00003010 Instr=00221820 Op=000000 Funct=100000 rs=1 rt=2 rd=3 shamt=0 imm16=1820 imm26=0221820 A3=3 RD1=00000005 RD2=00000000 ext32=00001820
      Ctrl: ALUsrc=00 Type=0 mffix=0 start=0 busy=0 t_rs=1 t_rt=1 t=2 | t_rsuse=0 t_rtuse=0 t_new=1 isPC8=0
      ALU/MDU: inputA=00000005 inputB=00000007 ALUout=0000000c MDUoutB=00000000 E_fixed_outputA=0000000c fixedRD1=00000005 fixedRD2=00000007
      Fwd: E1_M8=0 E2_M8=0 E1_M=0 E2_M=1 E1_W=1 E2_W=0 | MDU HI=00000000 LO=00000000 count=0 fixed_start=0
  [M] PC=00003004 PCplus8=0000300c Instr=20020007 Op=001000 Funct=000111 rs=0 rt=2 rd=0 shamt=0 imm16=0007 imm26=0020007 A3=2
      Ctrl: MemByteWrite=0000 Type=2 t_rs=1 t_rt=15 t=2 | t_rsuse=0 t_rtuse=15 t_new=0 isPC8=0
      MEM: outputA=00000007 RD1=zzzzzzzz RD2=00000000 RD2fixed=00000000 addr=00000007 WD_Mem=00000000 fixedWD_Mem=00000000 rdata=00000000 DE_data=00000000 fixed_data=00000000 m_data_addr=00000007 m_data_wdata=00000000 m_data_byteen=0000
      WB: fixed_A3=2 RegWriteData=00000007 fwd_val=00000007 | Fwd M2_W=0
      Custom: ... is_lwm=0 diff=00000000 is_jap=0 jap_data=00000003 ...
  [W] PC=00003000 PCplus8=00003008 Instr=20010005 Op=001000 Funct=000101 A3=1 outputA=00000005 data=00000000 RegWriteData=00000005 WD_Reg=00000005
      Ctrl: MemtoReg=0 RegWrite=1 PCtoReg=0 Type=2 t_rs=1 t_rt=15 t=2 | t_rsuse=0 t_rtuse=15 t_new=0
      GRF: WE=1 A1=0 A2=3 A3=1 WD=00000005 RD1=00000000 RD2=00000000 WPC=00003000 | out we=1 addr=1 wdata=00000005 inst_addr=00003000
  [CTL] PC_en=1 FD_en=1 DE_en=1 EM_en=1 MW_en=1 | FD_clear=0 DE_clear=0 EM_clear=0 MW_clear=0 | outputs: m_inst_addr=00003004
```

> 说明：`M` 级行中 `RD1=zzzzzzzz` 是因为 `EMreg` 模块声明了 `E_RD1` 端口但顶层实例化未连接（`M_RD1` 悬空且未被使用），不是功能错误；若想让波形完全干净，可删除该端口或在 `mips.v:438—455` 补上连接。

### 4.3 最终状态（`+MAX=30 +REGS +MEM` 实测）

```text
============================================================
FINAL STATE after 30 cycles (t=320000)
  GRF[$00]=00000000  GRF[$01]=00000005  GRF[$02]=00000007  GRF[$03]=0000000c
  GRF[$04]=0000000c  GRF[$05]=00000018  GRF[$06]=ffffffff  GRF[$07]=ffffffff
  GRF[$08]=00000123  GRF[$09]=00000000  GRF[$10]=00000000  GRF[$11]=00000000
  GRF[$12]=00000023  GRF[$13]=00000028  GRF[$14]=00000000  GRF[$15]=00000000
  GRF[$16]=00000000  GRF[$17]=00000000  GRF[$18]=00000000  GRF[$19]=00000000
  GRF[$20]=00000000  GRF[$21]=00000000  GRF[$22]=00000000  GRF[$23]=00000000
  GRF[$24]=00000000  GRF[$25]=00000000  GRF[$26]=00000000  GRF[$27]=00000000
  GRF[$28]=00000000  GRF[$29]=00000000  GRF[$30]=00000000  GRF[$31]=00000000
  Non-zero DM words:
    DM[00000000] = 0000ff0c
============================================================
```

写事件日志示例（节选）：

```text
[5] GRFW @PC=00003000 $1 <= 00000005
[6] GRFW @PC=00003004 $2 <= 00000007
[7] DMW @PC=0000300c addr=00000000 be=1111 wdata=0000000c => word[00000000]=0000000c
[7] GRFW @PC=00003008 $3 <= 0000000c
[9] GRFW @PC=00003010 $4 <= 0000000c
[11] GRFW @PC=00003014 $5 <= 00000018
```

最终状态验证了：

- `$1=5, $2=7, $3=0x0c`：背靠背 ALU 与 W/M 转发；
- `$4=0x0c, $5=0x18`：store→load 同地址、load-use 阻塞与 M 级前递；
- `$6=0xffffffff, $7=0xffffffff`：`sb`/`lb` 字节通道与符号扩展正确，`DM[0]=0x0000ff0c`；
- `$8=0x123` 且 `$9` 保持 0：`beq` 成立时延迟槽执行、分支目标后的指令被跳过；
- `$12=0x23`、`$13=0x28`：`mult/mfhi/mflo` 与 HI/LO 写回正确。

---

## 5 如何扩展观测新的调试信号

1. 在 `mips_tb_debug.v` 中找到对应阶段的打印区（`[F]/[D]/[E]/[M]/[W]/[CTL]`），直接增加 `$display` 和 `uut.<signal>` 层级引用；
2. 若新信号是 5 位/16 位/32 位，分别用 `%0d`/`%h`；多位二进制可用 `%b`（如字节使能、转发选择）；
3. 若想只在特定条件打印（例如只在 stall 或某条指令时），可加：
   ```verilog
   if (uut.D_stall)
       $display("[%0d] STALL: D_PC=%h rs=%0d rt=%0d D_rsuse=%0d D_rtuse=%0d E_A3=%0d E_t_new=%0d",
                cycle, uut.D_PC, uut.D_rs, uut.D_rt, uut.D_t_rsuse,
                uut.D_t_rtuse, uut.E_A3, uut.E_t_new);
   ```
4. 若想在程序到达结尾自循环时自动停止，可在 `negedge clk` 块中检测 `uut.D_PC == FINISH_PC && ...` 后打印 `FINAL STATE` 并 `$finish`；当前 `+FINISH` 仅解析了十六进制值，未实现自动停止；
5. 若要观察 MDU 的逐拍状态，可在每个 `negedge clk` 打印 `uut.MDU.count / uut.MDU.busy / uut.MDU.fixed_start / uut.MDU.HI / uut.MDU.LO`（当前已在 `[E]` 的 `MDU HI/LO` 行中打印）。

---

## 6 常见问题与注意事项

| 现象 | 原因/处理 |
|---|---|
| 编译报 `$readmemh` 警告 | `imem` 大小 4096，短程序只读入前 N 行；testbench 已先把 4096 字清零，属正常提示 |
| 仿真一开始有 `GRFW` 写 `$0`？ | testbench 只在 `w_grf_we && w_grf_addr != 0` 时打印 `GRFW`，不会打印 `$0`；`W_RegWrite=1,A3=0` 在 `[W]` 行可见 |
| `M_RD1=zzzzzzzz` | `EMreg` 的 `E_RD1` 未连接导致的悬空信号，未被使用；可按 4.2 说明清理 |
| DM 写地址显示 ERROR | 测试程序产生越界 store（`m_data_addr >= 0x3000`）或地址 X（流水线气泡时偶发）；有 `byteen` 非零且地址 X 会报错，正常气泡应 `byteen=0000` |
| `i_inst_addr` 超出程序范围 | 程序跑飞或已执行到自循环后的延迟槽；用 `+MAX` 控制周期，检查分支偏移 |
| 输出中文乱码 | Windows PowerShell 下用 `-Encoding UTF8` 读取日志；源文件注释乱码与仿真无关，但建议统一 UTF-8 |
| 需要逐拍看 GRF 全部寄存器 | 加 `+REGS`；默认只在结束时打印，避免日志过大 |

---

## 7 与设计文档的对应关系

- 流水线阶段划分、15 条转发通路、W 级转发与 GRF 内部旁路：见《P6设计文档.md》第 3、4、5、7 节；
- 关键代码位置与审查发现（含 E 级 RD2 转发条件笔误、编码冲突、命名问题）：见《P6设计文档.md》第 7 节；
- 加指令时每类需要修改的控制/功能/冒险位置：见《P6设计文档.md》第 6 节；
- 本文 4 节的逐周期数据与《P6设计文档.md》第 8 节走查表来自同一次真实仿真。
