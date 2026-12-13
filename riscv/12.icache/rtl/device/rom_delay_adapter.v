`include "defines.v"

// Multi-cycle ROM Latency Adapter
// 插在 icache 與 dpram (data_ram0) 指令埠之間，模擬慢速指令記憶體的讀取延遲。
// 握手規範：
//   - 當處於 IDLE 且收到 req_i == 1 時，鎖存 addr_i 並進入 WAIT 狀態計數。
//   - 計數滿 READ_LATENCY 個週期後，拉高 ready_o = 1 一個週期並輸出 dpram_data_i。
module rom_delay_adapter #(
    parameter READ_LATENCY = 4
)(
    input  wire                   clk_i,
    input  wire                   rst_i,

    // From icache (or core_top)
    input  wire                   req_i,
    input  wire [`ADDR_WIDTH-1:0] addr_i,
    output reg                    ready_o,
    output reg  [`DATA_WIDTH-1:0] rdata_o,

    // To dpram (data_ram0 instruction port)
    output wire                   dpram_ce_o,
    output wire [`ADDR_WIDTH-1:0] dpram_addr_o,
    input  wire [`DATA_WIDTH-1:0] dpram_data_i
);

    localparam S_IDLE = 1'b0;
    localparam S_WAIT = 1'b1;

    reg state;
    reg [`ADDR_WIDTH-1:0] addr_latched;
    reg [3:0] wait_cnt;

    // TODO 1: 驅動 dpram 指令埠
    // 提示：當處於 S_WAIT 時，將 dpram_ce_o 設為 1'b1，dpram_addr_o 設為 addr_latched
    assign dpram_ce_o   = (state == S_WAIT) ? 1'b1 : 1'b0;
    assign dpram_addr_o = (state == S_WAIT) ? addr_latched : `ZERO;

    always @(posedge clk_i) begin
        if (rst_i == `RESET_ENABLE) begin
            state        <= S_IDLE;
            addr_latched <= `ZERO;
            wait_cnt     <= 4'd0;
            ready_o      <= 1'b0;
            rdata_o      <= `ZERO;
        end else begin
            // 預設 ready_o 只拉高一個週期
            ready_o <= 1'b0;

            case (state)
                S_IDLE: begin
                    // TODO 2: 若收到 req_i == 1'b1
                    // - 鎖存 addr_latched <= addr_i
                    // - 重置 wait_cnt <= 4'd0
                    // - 切換到 S_WAIT
                    
                end

                S_WAIT: begin
                    // TODO 3: 計數延遲週期
                    // - 若 wait_cnt == READ_LATENCY - 1 (注意若 READ_LATENCY == 1 的情況):
                    //     ready_o <= 1'b1;
                    //     rdata_o <= dpram_data_i;
                    //     state   <= S_IDLE;
                    // - 否則:
                    //     wait_cnt <= wait_cnt + 4'd1;
                end
            endcase
        end
    end

endmodule
