`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Module      : sync_fifo
// Author      : Naveen Kumar R
// Description : 8-entry x 8-bit synchronous FIFO (single clock domain).
//               Wrapping read/write pointers, occupancy counter, registered
//               read data, and full/empty flags decoded from the counter.
//////////////////////////////////////////////////////////////////////////////////

module sync_fifo (
    input wire clk,
    input wire reset,

    input wire wr_en,
    input wire rd_en,

    input wire [7:0] data_in,

    output reg [7:0] data_out,
    output wire full,
    output wire empty
);

    // FIFO memory: 8 locations, 8 bits each
    reg [7:0] mem [0:7];

    // Read and write pointers
    reg [2:0] wr_ptr;
    reg [2:0] rd_ptr;

    // Number of stored data items
    reg [3:0] count;

    // Accepted operations
    wire write_accept;
    wire read_accept;

    assign full  = (count == 8);
    assign empty = (count == 0);

    assign write_accept = wr_en && !full;
    assign read_accept  = rd_en && !empty;

    // FIFO operation
    always @(posedge clk or posedge reset) begin

        if (reset) begin

            wr_ptr   <= 0;
            rd_ptr   <= 0;
            count    <= 0;
            data_out <= 0;

        end

        else begin

            // Write operation
            if (write_accept) begin

                mem[wr_ptr] <= data_in;

                wr_ptr <= wr_ptr + 1'b1;

            end

            // Read operation
            if (read_accept) begin

                data_out <= mem[rd_ptr];

                rd_ptr <= rd_ptr + 1'b1;

            end

            // Occupancy counter
            case ({write_accept, read_accept})

                2'b10: count <= count + 1'b1;

                2'b01: count <= count - 1'b1;

                2'b11: count <= count;

                2'b00: count <= count;

            endcase

        end
    end

endmodule

