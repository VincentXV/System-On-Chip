# 11.bpu — RISC-V Always-Predicted-Jump Branch Predictor (BPU)

本專案複製自 `10.benchmark`（並整合 `release` 的 `isa/` 與 `test_all_isa.py` 測試套件），在 5 級管線 RV32IM+Zicsr 處理器中加入 **BPU（Always Predicted Jump）** 分支預測器，消除條件分支（Taken）與 `JAL` 在 `EXE` 階段解析所造成的 2-cycle Flush 懲罰。

---

## 1. 新增與修改檔案一覽

| 類型 | 檔案路徑 | 說明 |
| :--- | :--- | :--- |
| **[NEW]** | `rtl/core/if/bpu.v` | IF 階段組合邏輯預先解碼器（`B-type` 與 `JAL` 永遠預測跳轉；`JALR` 維持不預測交由 `EXE` 解析） |
| **[MODIFY]** | `rtl/core/if/pc_reg.v` | 新增 `pred_taken_i` / `pred_target_i`，在無 flush / stall 時依預測目標更新下一個週期 PC |
| **[MODIFY]** | `rtl/core/if/if_id.v` | 管線暫存器傳遞 `pred_taken` 與 `pred_target`（reset / flush / bubble 時清除為 `0`） |
| **[MODIFY]** | `rtl/core/id/id.v` | 直接傳遞 `pred_taken` 與 `pred_target` 至 `id_exe` |
| **[MODIFY]** | `rtl/core/id/id_exe.v` | 管線暫存器傳遞 `pred_taken` 與 `pred_target` 至 `exe` |
| **[MODIFY]** | `rtl/core/exe/exe.v` | 分離出 `actual_taken` / `actual_target` 與 `mispredict_o` / `correct_pc_o`，僅在誤預測時觸發清除 |
| **[MODIFY]** | `rtl/core/core_top.v` | 實體化 `bpu0`，連接 `IF -> ID -> EXE` 預測訊號與 `exe0 -> ctrl0` 誤預測恢復訊號（並移除重複 `ram_data_o` 宣告） |
| **[MODIFY]** | `rtl/core/ctrl/pipe_ctrl.v` | 移除重複的 `assign new_pc_o = jump_addr_i;` |
| **[MODIFY]** | `rtl/core/ctrl/interrupt_ctrl.v` | 修正 `pc_i - 32'h4` 位元寬度 |
| **[MODIFY]** | `rtl/core/exe/exe_type_m.v` | 移除重複的 `isType_m` 宣告 |
| **[ADD/MOD]** | `isa/`, `test_all_isa.py`, `Makefile`, `coremark/` | 補入 `rv32ui`/`rv32um` ISA 迴歸測試與 GCC 15 / Verilator 5 相容性微調 |

---

## 2. 設計方案說明與架構圖

### 架構圖

<div style="background-color: #ffffff; padding: 16px; border-radius: 8px;">

```mermaid
%%{init: {'theme': 'default', 'themeVariables': {'darkMode': false, 'background': '#ffffff', 'primaryColor': '#f6f8fa', 'primaryTextColor': '#1f2328', 'primaryBorderColor': '#57606a', 'lineColor': '#333333', 'edgeLabelBackground': '#ffffff', 'tertiaryColor': '#ffffff'}}}%%
flowchart LR
    PC["pc_reg<br/>(pc_wire, ce_wire)"] --> BPU["bpu (IF Pre-decode)<br/>B-type / JAL -> Always Taken"]
    ROM["dpram 指令埠<br/>(if_inst_o)"] -->|inst_i| BPU
    BPU -->|pred_taken, pred_target| PC
    BPU -->|pred_taken, pred_target| PIPE["if_id -> id -> id_exe"]
    PIPE --> EXE["exe + exe_type_b_j<br/>比對 actual vs pred"]
    EXE -->|mispredict_o, correct_pc_o| CTRL["pipe_ctrl<br/>(flush_jump_o, new_pc_o)"]
    CTRL -->|flush_jump_o, new_pc_o| PC
    CTRL -->|flush_jump_o| PIPE
```

</div>

### 運作機制

1. **IF 階段預先解碼（`bpu.v`）**
   - 由於指令記憶體在同一個週期即可輸出 `inst_i`，`bpu` 直接解碼 `opcode = inst_i[6:0]`：
     - **`INST_TYPE_B`** 與 **`INST_TYPE_JAL`**：於同一個週期計算 `pc_i + b_imm` 或 `pc_i + jal_imm`，輸出 `pred_taken_o = 1'b1` 與目標位址。
     - **`INST_TYPE_JALR`**：目標位址需依賴暫存器 `rs1`（在 `ID`/`EXE` 階段才取得），因此維持 `pred_taken_o = 1'b0`，交由 `EXE` 解析。
2. **PC 更新優先權（`pc_reg.v`）**
   - `!ce_o` → `` `REBOOT_ADDR ``
   - `flush_int_i | flush_jump_i` → `new_pc_i`（中斷或誤預測恢復優先權最高）
   - `stall_i[0] == `STOP` → 維持 `pc_o`
   - `pred_taken_i == 1'b1` → `pred_target_i`
   - 其他 → `pc_o + 4`
3. **EXE 誤預測判斷與恢復（`exe.v`）**

| `actual_taken` | `pred_taken_i` | `pred_target_i == actual_target` | `mispredict_o` (Flush) | `correct_pc_o` |
| :---: | :---: | :---: | :---: | :--- |
| `0`（不跳） | `0` | — | **`0`**（預測正確） | `` `ZERO `` |
| `1`（要跳） | `1` | `1` | **`0`**（預測命中，省下 2 cycles） | `` `ZERO `` |
| `1`（要跳） | `0`（或目標不同） | `0` | **`1`**（誤預測） | `actual_target` |
| `0`（不跳） | `1` | — | **`1`**（誤預測） | `inst_addr_i + 4` |

---

## 3. 測試結果

### 3.1 RISC-V ISA 迴歸測試（`test_all_isa.py`）
```bash
cd 2025_SoC_code/riscv/11.bpu
make clean && make vhdl
make -C isa
python3 test_all_isa.py
```
- 涵蓋 `rv32ui` 與 `rv32um` 共 **46 項測試**：**全部 `PASS`**（`Congratulation, All PASS...`）。

### 3.2 CoreMark 效能基準（1000 iterations）
```bash
cd 2025_SoC_code/riscv/11.bpu
make -C coremark core_main.bin
./obj_dir/Vtest_top coremark/core_main.bin
# ... (省略中間測試輸出) ...
isa/generated/rv32ui-p-lw.bin    PASS
isa/generated/rv32ui-p-lb.bin    PASS
isa/generated/rv32um-p-remu.bin    PASS
Congratulation, All PASS...
```

| 指標 | 基準版（`10.benchmark`） | 加入 BPU（`11.bpu`） | 效能變化 |
| :--- | :---: | :---: | :--- |
| **Total ticks** | `726,258,137` | **`674,549,141`** | **減少 51,708,996 cycles（約快 7.1%）** |
| **Total time (secs)** | `145` | **`134`** | **-11 secs** |
| **Iterations/Sec** | `6` | **`7`** | **+1 iter/s** |
| **驗證狀態** | PASS | **`Correct operation validated`** | CRC 一致（`0xd340`） |

* Note:
  * Total ticks - 執行完 1000 次 CoreMark 迭代所花費的總時脈週期數（Clock Cycles）
    * 來源：start_time() 與 stop_time()，讀取 Cycle 數
  * Total time (secs) - 若這顆 CPU 跑在設定的 5 MHz 時脈下，等效的虛擬執行秒數
    * 不是實際跑 Verilator 模擬器的等待時間
  * Iterations/Sec - 在 5 MHz 下，每秒能完成幾次 CoreMark 迭代
    * CoreMark 分數；分數越高越好
    * 算法：總迭代數 1000 除以換算後的秒數，一樣取整數部分
