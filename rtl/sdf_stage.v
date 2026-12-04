// Radix-2 DIT single-delay-feedback stage.
// First D valid samples of a phase cycle emit the old delay and store u.
// Next D emit u + twiddle*v and write u - twiddle*v to the same address.
// Round each real product to nearest with ties away from zero.
// Saturate each product and the combined complex result to Q(14,11)
// before the Q(15,11) butterfly, with the receiver's default widths.
module sdf_stage #(
    parameter LOG_D=0, parameter W=15, parameter MW=14
)(
    input clk, input rst_n, input clear,
    input in_valid, input signed [W-1:0] in_re, in_im,
    output reg out_valid, output reg signed [W-1:0] out_re, out_im
);
    localparam D=1<<LOG_D;
    reg [LOG_D:0] phase;
    reg [LOG_D:0] filled;
    reg signed [W-1:0] delay_re[0:D-1], delay_im[0:D-1];
    localparam AW=(LOG_D==0)?1:LOG_D;
    localparam [LOG_D:0] DEPTH=D;
    wire [AW-1:0] address;
    wire [4:0] twiddle_index;
    // AW is at least 1, so the part select is valid even for the D=1 stage.
    assign address=(LOG_D==0)?{AW{1'b0}}:phase[AW-1:0];
    // Wiring implements the constant shift for the five-bit ROM index.
    assign twiddle_index={address,{(5-AW){1'b0}}};
    wire signed [17:0] wr,wi;
    twiddle_rom rom(twiddle_index,wr,wi);

    function signed [MW-1:0] mul_round;
        input signed [W+17:0] x;
        reg signed [W+18:0] mag;
        begin
            mag={{1{x[W+17]}},x};
            if(x<0) mag=-mag;
            mag=(mag+32768) >>> 16;
            if(x<0) mag=-mag;
            if(mag>((1<<(MW-1))-1)) mul_round=(1<<(MW-1))-1;
            else if(mag<-(1<<(MW-1))) mul_round=-(1<<(MW-1));
            else mul_round=mag[MW-1:0];
        end
    endfunction
    function signed [MW-1:0] sat_mul;
        input signed [MW:0] x;
        begin
            if(x>((1<<(MW-1))-1)) sat_mul=(1<<(MW-1))-1;
            else if(x<-(1<<(MW-1))) sat_mul=-(1<<(MW-1));
            else sat_mul=x[MW-1:0];
        end
    endfunction
    function signed [W-1:0] sat_add;
        input signed [W:0] x;
        begin
            if(x>((1<<(W-1))-1)) sat_add=(1<<(W-1))-1;
            else if(x<-(1<<(W-1))) sat_add=-(1<<(W-1));
            else sat_add=x[W-1:0];
        end
    endfunction
    wire signed [W+17:0] p_ac=in_re*wr,p_bd=in_im*wi;
    wire signed [W+17:0] p_ad=in_re*wi,p_bc=in_im*wr;
    wire signed [MW-1:0] ac=mul_round(p_ac),bd=mul_round(p_bd);
    wire signed [MW-1:0] ad=mul_round(p_ad),bc=mul_round(p_bc);
    // Extend both signed product operands by one bit for the complex sum.
    wire signed [MW:0] cr=ac-bd;
    wire signed [MW:0] ci=ad+bc;
    wire signed [MW-1:0] mr=sat_mul(cr),mi=sat_mul(ci);
    wire signed [W:0] tr={{(W+1-MW){mr[MW-1]}},mr};
    wire signed [W:0] ti={{(W+1-MW){mi[MW-1]}},mi};
    wire signed [W:0] ur={delay_re[address][W-1],delay_re[address]};
    wire signed [W:0] ui={delay_im[address][W-1],delay_im[address]};
    always @(posedge clk or negedge rst_n) begin
        if(!rst_n) begin phase<=0;filled<=0;out_valid<=0;out_re<=0;out_im<=0;end
        else if(clear) begin phase<=0;filled<=0;out_valid<=0;out_re<=0;out_im<=0;end
        else begin
            out_valid<=0;
            if(in_valid) begin
                phase<=phase+1'b1;
                if(filled<DEPTH) filled<=filled+1'b1;
                out_valid<=(filled==DEPTH);
                if(!phase[LOG_D]) begin
                    out_re<=delay_re[address];out_im<=delay_im[address];
                    delay_re[address]<=in_re;delay_im[address]<=in_im;
                end else begin
                    out_re<=sat_add(ur+tr);out_im<=sat_add(ui+ti);
                    delay_re[address]<=sat_add(ur-tr);delay_im[address]<=sat_add(ui-ti);
                end
            end
        end
    end
endmodule
