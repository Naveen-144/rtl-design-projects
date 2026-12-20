`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name : async_fifo
// Description : 8-entry x 8-bit asynchronous FIFO (Verilog-2001)
//               - Separate write clock (wr_clk) and read clock (rd_clk)
//               - Binary pointers for addressing, Gray-coded pointers for CDC
//               - Two-flop synchronizers for the Gray pointers
//               - Registered full (write domain) and empty (read domain) flags
//               - Registered read data (data_out), same behaviour as sync_fifo
//               - Active-high asynchronous reset (shared by both domains)
//////////////////////////////////////////////////////////////////////////////////

module async_fifo (
    input  wire       reset,      // active-high, asynchronous

    // Write domain
    input  wire       wr_clk,
    input  wire       wr_en,
    input  wire [7:0] data_in,
    output reg        full,

    // Read domain
    input  wire       rd_clk,
    input  wire       rd_en,
    output reg  [7:0] data_out,
    output reg        empty
);

    // FIFO memory: 8 locations, 8 bits each
    reg [7:0] mem [0:7];

    // Pointers are 4 bits: 3 address bits + 1 wrap bit
    reg [3:0] wr_bin,  wr_gray;     // write domain
    reg [3:0] rd_bin,  rd_gray;     // read domain

    // Synchronizers
    reg [3:0] rd_gray_w1, rd_gray_w2;   // read pointer  -> write domain
    reg [3:0] wr_gray_r1, wr_gray_r2;   // write pointer -> read domain

    // ------------------------------------------------------------
    // Write-domain next-state logic
    // ------------------------------------------------------------
    wire       write_accept = wr_en && !full;
    wire [3:0] wr_bin_next  = wr_bin + {3'b000, write_accept};
    wire [3:0] wr_gray_next = (wr_bin_next >> 1) ^ wr_bin_next;

    // Full: next write Gray pointer equals synchronized read Gray pointer
    // with the two MSBs inverted
    wire full_next = (wr_gray_next == {~rd_gray_w2[3:2], rd_gray_w2[1:0]});

    // ------------------------------------------------------------
    // Read-domain next-state logic
    // ------------------------------------------------------------
    wire       read_accept  = rd_en && !empty;
    wire [3:0] rd_bin_next  = rd_bin + {3'b000, read_accept};
    wire [3:0] rd_gray_next = (rd_bin_next >> 1) ^ rd_bin_next;

    // Empty: next read Gray pointer equals synchronized write Gray pointer
    wire empty_next = (rd_gray_next == wr_gray_r2);

    // ------------------------------------------------------------
    // Write domain
    // ------------------------------------------------------------
    always @(posedge wr_clk or posedge reset) begin
        if (reset) begin
            wr_bin  <= 4'b0000;
            wr_gray <= 4'b0000;
            full    <= 1'b0;
        end
        else begin
            wr_bin  <= wr_bin_next;
            wr_gray <= wr_gray_next;
            full    <= full_next;

            if (write_accept)
                mem[wr_bin[2:0]] <= data_in;
        end
    end

    // Read pointer synchronized into the write domain
    always @(posedge wr_clk or posedge reset) begin
        if (reset) begin
            rd_gray_w1 <= 4'b0000;
            rd_gray_w2 <= 4'b0000;
        end
        else begin
            rd_gray_w1 <= rd_gray;
            rd_gray_w2 <= rd_gray_w1;
        end
    end

    // ------------------------------------------------------------
    // Read domain
    // ------------------------------------------------------------
    always @(posedge rd_clk or posedge reset) begin
        if (reset) begin
            rd_bin   <= 4'b0000;
            rd_gray  <= 4'b0000;
            empty    <= 1'b1;
            data_out <= 8'h00;
        end
        else begin
            rd_bin  <= rd_bin_next;
            rd_gray <= rd_gray_next;
            empty   <= empty_next;

            if (read_accept)
                data_out <= mem[rd_bin[2:0]];
        end
    end

    // Write pointer synchronized into the read domain
    always @(posedge rd_clk or posedge reset) begin
        if (reset) begin
            wr_gray_r1 <= 4'b0000;
            wr_gray_r2 <= 4'b0000;
        end
        else begin
            wr_gray_r1 <= wr_gray;
            wr_gray_r2 <= wr_gray_r1;
        end
    end

endmodule