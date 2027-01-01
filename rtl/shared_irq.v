`timescale 1ns/1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Project author
// Create Date: 11/18/2026 07:02:44 PM
// Design Name: Electric Vehicle Interrupt Manager
// Module Name: shared_irq
// Description: Tracks three event sources and signals uBee through one IRQ line.
//              Software reads and clears pending events over AXI4-Lite.
//////////////////////////////////////////////////////////////////////////////////

module shared_irq (
    input wire s_axi_aclk,
    input wire s_axi_aresetn,

    input wire [2:0] event_i,
    output wire irq_o,

    input wire [11:0] s_axi_awaddr,
    input wire s_axi_awvalid,
    output wire s_axi_awready,
    
    input wire [31:0] s_axi_wdata,
    input wire [3:0] s_axi_wstrb,
    input wire s_axi_wvalid,
    output wire s_axi_wready,
    
    output reg [1:0] s_axi_bresp,
    output reg s_axi_bvalid,
    input wire s_axi_bready,
    
    input wire [11:0] s_axi_araddr,
    input wire s_axi_arvalid,
    output wire s_axi_arready,
    
    output reg [31:0] s_axi_rdata,
    output reg [1:0] s_axi_rresp,
    output reg s_axi_rvalid,
    input wire s_axi_rready
);

    // Read PENDING to check events. Write ones to ACK to clear selected bits.
    localparam [11:0] PENDING_OFFSET = 12'h000;
    localparam [11:0] ACK_OFFSET     = 12'h004;
    localparam [1:0] OKAY = 2'b00, SLVERR = 2'b10;

    reg [2:0] pending;
    reg [11:0] write_address;
    reg address_received, data_received;
    reg [2:0] write_mask;

    // The write address and data may arrive in different cycles.
    assign s_axi_awready = s_axi_aresetn && !address_received && !s_axi_bvalid;
    assign s_axi_wready  = s_axi_aresetn && !data_received && !s_axi_bvalid;
    wire write_commit = address_received && data_received && !s_axi_bvalid;
    wire [2:0] ack_mask = (write_commit && write_address == ACK_OFFSET)
                        ? write_mask : 3'b000;

    // Capture the address and mask, then return the write response.
    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            address_received <= 1'b0;
            data_received    <= 1'b0;
            write_address    <= 12'b0;
            write_mask       <= 3'b0;
            s_axi_bvalid     <= 1'b0;
            s_axi_bresp      <= OKAY;
        end else begin
            if (s_axi_awready && s_axi_awvalid) begin
                write_address    <= s_axi_awaddr;
                address_received <= 1'b1;
            end
            if (s_axi_wready && s_axi_wvalid) begin
                write_mask    <= s_axi_wstrb[0] ? s_axi_wdata[2:0] : 3'b0;
                data_received <= 1'b1;
            end

            if (write_commit) begin
                address_received <= 1'b0;
                data_received    <= 1'b0;
                s_axi_bvalid     <= 1'b1;
                s_axi_bresp      <= (write_address == ACK_OFFSET) ? OKAY : SLVERR;
            end else if (s_axi_bvalid && s_axi_bready) begin
                s_axi_bvalid <= 1'b0;
            end
        end
    end

    // Capture PENDING on a read and hold the response until accepted.
    assign s_axi_arready = s_axi_aresetn && !s_axi_rvalid;

    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            s_axi_rdata  <= 32'b0;
            s_axi_rresp  <= OKAY;
            s_axi_rvalid <= 1'b0;
        end else if (s_axi_arready && s_axi_arvalid) begin
            s_axi_rvalid <= 1'b1;
            if (s_axi_araddr == PENDING_OFFSET) begin
                s_axi_rdata <= {29'b0, pending};
                s_axi_rresp <= OKAY;
            end else begin
                s_axi_rdata <= 32'b0;
                s_axi_rresp <= SLVERR;
            end
        end else if (s_axi_rvalid && s_axi_rready) begin
            s_axi_rvalid <= 1'b0;
        end
    end

    // Each event input is a one-cycle pulse synchronous to s_axi_aclk.
    // A new event takes priority over clearing the same bit.
    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn)
            pending <= 3'b000;
        else
            pending <= (pending & ~ack_mask) | event_i;
    end

    // Assert the shared IRQ while any event is pending.
    assign irq_o = |pending;

endmodule