// 64-point unscaled FFT with natural-order input and output.
// Two 64-sample complex banks write in bit-reversed order and read sequentially.
// The six SDF feedback delays hold 1, 2, 4, 8, 16 and 32 complex samples.
// Feed 64 samples and 63 valid zeros. Release the read bank on bin 63.
module fft64_sdf(
    input clk,input rst_n,input clear,
    input in_valid,output in_ready,input signed [17:0] in_re,in_im,
    output out_valid,output signed [14:0] out_re,out_im,
    output [5:0] out_index,output reg done,output [1:0] state_debug
);
    localparam [1:0] WAIT_FRAME=2'd0,ARM=2'd1,RUN=2'd2,DRAIN=2'd3;
    reg [1:0] state;
    reg [5:0] capture_count,result_count;
    reg [6:0] feed_count;
    reg write_bank,read_bank;
    reg [1:0] bank_full;
    reg signed [14:0] bank_re[0:127],bank_im[0:127];
    wire [5:0] reverse_index={capture_count[0],capture_count[1],capture_count[2],capture_count[3],capture_count[4],capture_count[5]};
    wire [6:0] write_address={write_bank,reverse_index};
    wire [6:0] read_address={read_bank,feed_count[5:0]};
    wire capture_sample=in_valid&&in_ready;
    wire bank_filled=capture_sample&&(capture_count==6'd63);
    wire next_read_bank=~read_bank;
    wire frame_finishes=out_valid&&(result_count==6'd63);
    function signed [14:0] input_round;
        input signed [17:0] x;
        reg signed [18:0] m;
        begin
            m={x[17],x};if(x<0)m=-m;m=(m+4)>>>3;if(x<0)m=-m;
            if(m>16383)input_round=16383;
            else if(m< -16384)input_round=-16384;
            else input_round=m[14:0];
        end
    endfunction
    wire signed [14:0] rounded_re,rounded_im;
    wire stage_clear;
    wire v0,v1,v2,v3,v4,v5,v6;
    wire signed [14:0] r0,r1,r2,r3,r4,r5,r6;
    wire signed [14:0] i0,i1,i2,i3,i4,i5,i6;

    assign rounded_re=input_round(in_re);
    assign rounded_im=input_round(in_im);
    assign stage_clear=clear || state==ARM;
    assign v0=state==RUN;
    assign r0=feed_count<64?bank_re[read_address]:15'sd0;
    assign i0=feed_count<64?bank_im[read_address]:15'sd0;

    sdf_stage #(.LOG_D(0)) stage1(.clk(clk),.rst_n(rst_n),.clear(stage_clear),
        .in_valid(v0),.in_re(r0),.in_im(i0),.out_valid(v1),.out_re(r1),.out_im(i1));
    sdf_stage #(.LOG_D(1)) stage2(.clk(clk),.rst_n(rst_n),.clear(stage_clear),
        .in_valid(v1),.in_re(r1),.in_im(i1),.out_valid(v2),.out_re(r2),.out_im(i2));
    sdf_stage #(.LOG_D(2)) stage3(.clk(clk),.rst_n(rst_n),.clear(stage_clear),
        .in_valid(v2),.in_re(r2),.in_im(i2),.out_valid(v3),.out_re(r3),.out_im(i3));
    sdf_stage #(.LOG_D(3)) stage4(.clk(clk),.rst_n(rst_n),.clear(stage_clear),
        .in_valid(v3),.in_re(r3),.in_im(i3),.out_valid(v4),.out_re(r4),.out_im(i4));
    sdf_stage #(.LOG_D(4)) stage5(.clk(clk),.rst_n(rst_n),.clear(stage_clear),
        .in_valid(v4),.in_re(r4),.in_im(i4),.out_valid(v5),.out_re(r5),.out_im(i5));
    sdf_stage #(.LOG_D(5)) stage6(.clk(clk),.rst_n(rst_n),.clear(stage_clear),
        .in_valid(v5),.in_re(r5),.in_im(i5),.out_valid(v6),.out_re(r6),.out_im(i6));
    assign in_ready=!bank_full[write_bank]&&!clear;
    assign out_valid=v6 && (state==RUN || state==DRAIN);
    assign out_re=r6;assign out_im=i6;assign out_index=result_count;
    assign state_debug=state;
    always @(posedge clk or negedge rst_n)begin
        if(!rst_n)begin
            state<=WAIT_FRAME;capture_count<=0;feed_count<=0;result_count<=0;done<=0;
            write_bank<=0;read_bank<=0;bank_full<=0;
        end else if(clear)begin
            state<=WAIT_FRAME;capture_count<=0;feed_count<=0;result_count<=0;done<=0;
            write_bank<=0;read_bank<=0;bank_full<=0;
        end
        else begin
            done<=0;
            if(capture_sample)begin
                bank_re[write_address]<=rounded_re;
                bank_im[write_address]<=rounded_im;
                capture_count<=capture_count+1'b1;
                if(bank_filled)begin
                    bank_full[write_bank]<=1'b1;
                    write_bank<=~write_bank;
                end
            end
            case(state)
                WAIT_FRAME:if(bank_filled)state<=ARM;
                ARM:begin feed_count<=0;result_count<=0;state<=RUN;end
                RUN:begin feed_count<=feed_count+1'b1;if(feed_count==126)state<=DRAIN;end
                DRAIN:;
            endcase
            if(out_valid)result_count<=result_count+1'b1;
            if(frame_finishes)begin
                done<=1;
                bank_full[read_bank]<=1'b0;
                read_bank<=next_read_bank;
                // The other bank can complete on this very clock edge.
                if(bank_full[next_read_bank]||bank_filled)state<=ARM;
                else state<=WAIT_FRAME;
            end
        end
    end
endmodule
