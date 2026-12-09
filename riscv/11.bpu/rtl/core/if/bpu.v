`include "defines.v"

// Branch Predictor Unit (Always Predicted Jump - IF Pre-decode)
// 組合邏輯預解碼：在 IF 階段觀察 pc_i 與 inst_i，
// 若為 B-type 或 JAL 指令，無條件預測跳轉 (pred_taken_o = 1) 並輸出目標位址。
module bpu(
    input  wire                   rst_i,
    input  wire                   ce_i,
    input  wire [`ADDR_WIDTH-1:0] pc_i,
    input  wire [`DATA_WIDTH-1:0] inst_i,

    output reg                    pred_taken_o,
    output reg  [`ADDR_WIDTH-1:0] pred_target_o
);

    wire [6:0] opcode = inst_i[6:0];

    // TODO 1: 計算 B-type 與 JAL 的符號擴展立即數 (b_imm, jal_imm)
    // 提示：可參考 rtl/core/exe/exe_type_b_j.v 第 27-28 行的位元拼接方式
    wire [`ADDR_WIDTH-1:0] b_imm   = {{20{inst_i[31]}}, inst_i[7], inst_i[30:25], inst_i[11:8], 1'b0};
    wire [`ADDR_WIDTH-1:0] jal_imm = {{12{inst_i[31]}}, inst_i[19:12], inst_i[20], inst_i[30:21], 1'b0};
    

    always @(*) begin
        if (rst_i == `RESET_ENABLE || ce_i == `CHIP_DISABLE) begin
            pred_taken_o  = 1'b0;
            pred_target_o = `ZERO;
        end else begin
            // TODO 2: 實作 Always Predicted Jump 判斷
            // - 預設：pred_taken_o = 1'b0; pred_target_o = `ZERO;
            // - 若 opcode == `INST_TYPE_B   -> pred_taken_o = 1'b1; pred_target_o = pc_i + b_imm;
            // - 若 opcode == `INST_TYPE_JAL -> pred_taken_o = 1'b1; pred_target_o = pc_i + jal_imm;
            // - 若為 `INST_TYPE_JALR 或其他指令 -> 保持 pred_taken_o = 1'b0（交由 EXE 解析）
            case (opcode)
                `INST_TYPE_B: begin
                    pred_taken_o  = 1'b1;
                    pred_target_o = pc_i + b_imm;
                end
                `INST_TYPE_JAL: begin
                    pred_taken_o  = 1'b1;
                    pred_target_o = pc_i + jal_imm;
                end
                default: begin
                    pred_taken_o  = 1'b0;
                    pred_target_o = `ZERO;
                end
            endcase
        end
    end

endmodule
