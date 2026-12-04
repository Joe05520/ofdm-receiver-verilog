// CP acquisition accumulates in sequence, with M=40 symbols by default and 80 phases.
// A 64-sample delay forms a*conj(b) and |b|^2 with the newer sample b.
// Round and saturate six real products to Q(8,7), then saturate the
// complex components and energy again before storing the product.
// Four UPDATE clocks each write up to four Q(13,7) accumulators.
// Each addition saturates. in_ready is low during UPDATE.
module cp_sync #(parameter M=40)(
    input clk,input rst_n,input clear,
    input in_valid,output in_ready,input signed [17:0] in_re,in_im,
    output reg locked,output reg [6:0] peak,
    output reg debug_valid,output reg [11:0] debug_start,
    output reg signed [12:0] debug_re,debug_im,debug_energy,
    output [2:0] state_debug
);
    localparam [2:0] LOAD=3'd0,UPDATE=3'd1,CALC=3'd2,CROSS_LEFT=3'd3,
                     SELECT=3'd4,LOCKED=3'd5,CROSS_RIGHT=3'd6;
    reg [2:0] state;
    reg [11:0] sample_count,product_index;
    reg [6:0] product_phase,next_phase;
    reg [1:0] tap_group;
    reg signed [17:0] delay_re[0:63],delay_im[0:63];
    reg signed [12:0] acc_re0[0:19],acc_im0[0:19],acc_energy0[0:19];
    reg signed [12:0] acc_re1[0:19],acc_im1[0:19],acc_energy1[0:19];
    reg signed [12:0] acc_re2[0:19],acc_im2[0:19],acc_energy2[0:19];
    reg signed [12:0] acc_re3[0:19],acc_im3[0:19],acc_energy3[0:19];
    reg signed [7:0] prod_re,prod_im,prod_energy;
    integer n;
    function signed [7:0] product_round;
        input signed [35:0] x;
        reg signed [36:0] mag;
        begin
            mag={x[35],x};if(x<0)mag=-mag;
            mag=(mag+1048576)>>>21;if(x<0)mag=-mag;
            if(mag>127)product_round=127;
            else if(mag< -128)product_round=-128;
            else product_round=mag[7:0];
        end
    endfunction
    function signed [7:0] product_sat;
        input signed [8:0] x;
        begin
            if(x>127)product_sat=127;
            else if(x< -128)product_sat=-128;
            else product_sat=x[7:0];
        end
    endfunction
    function signed [12:0] accumulate;
        input signed [12:0] previous;
        input signed [7:0] product;
        reg signed [13:0] sum;
        begin
            sum={previous[12],previous}+{{6{product[7]}},product};
            if(sum>4095)accumulate=4095;
            else if(sum< -4096)accumulate=-4096;
            else accumulate=sum[12:0];
        end
    endfunction
    wire signed [35:0] ac_full=delay_re[sample_count[5:0]]*in_re;
    wire signed [35:0] bd_full=delay_im[sample_count[5:0]]*in_im;
    wire signed [35:0] bc_full=delay_im[sample_count[5:0]]*in_re;
    wire signed [35:0] ad_full=delay_re[sample_count[5:0]]*in_im;
    wire signed [35:0] ii_full=in_re*in_re,qq_full=in_im*in_im;
    wire signed [7:0] ac=product_round(ac_full),bd=product_round(bd_full);
    wire signed [7:0] bc=product_round(bc_full),ad=product_round(ad_full);
    wire signed [7:0] ii=product_round(ii_full),qq=product_round(qq_full);
    // The signed 9-bit result extends both signed 8-bit operands before arithmetic.
    wire signed [8:0] re_sum=ac+bd;
    wire signed [8:0] im_sum=bc-ad;
    wire signed [8:0] en_sum=ii+qq;
    localparam [11:0] SAMPLE_LIMIT=M*80+79;
    localparam [9:0] FINAL_WINDOW_ROW=M*20;
    wire [1:0] phase_bank=product_phase[1:0];
    wire [4:0] phase_row=product_phase[6:2];
    wire [4:0] group_row={3'd0,tap_group};
    // Four adjacent taps touch different banks. A bank greater than the
    // product phase's bank borrows one row when its tap is subtracted.
    wire [4:0] same_row=(phase_row>=group_row)?phase_row-group_row:phase_row+5'd20-group_row;
    wire [4:0] previous_row=(same_row==0)?5'd19:same_row-1'b1;
    wire prior1=(phase_bank==2'd0);
    wire prior2=(phase_bank<2'd2);
    wire prior3=(phase_bank<2'd3);
    wire [4:0] row0=same_row;
    wire [4:0] row1=prior1?previous_row:same_row;
    wire [4:0] row2=prior2?previous_row:same_row;
    wire [4:0] row3=prior3?previous_row:same_row;

    // The absolute row guards reject both negative windows and those at
    // or above M*80. An unsigned underflow exceeds FINAL_WINDOW_ROW.
    wire [9:0] window_base=product_index[11:2]-{8'd0,tap_group};
    wire valid_same=(window_base<FINAL_WINDOW_ROW);
    wire valid_previous=(window_base!=0)&&(window_base<=FINAL_WINDOW_ROW);
    wire valid0=valid_same;
    wire valid1=prior1?valid_previous:valid_same;
    wire valid2=prior2?valid_previous:valid_same;
    wire valid3=prior3?valid_previous:valid_same;
    wire [1:0] debug_bank=phase_bank+2'd1;
    wire valid_debug=prior3?valid_previous:valid_same;

    reg [6:0] candidate;
    wire updating=(state==UPDATE);
    wire [4:0] scan_row=candidate[6:2];
    // The peak scan reuses the bank read ports after the last update.
    wire [4:0] addr0=updating?row0:scan_row;
    wire [4:0] addr1=updating?row1:scan_row;
    wire [4:0] addr2=updating?row2:scan_row;
    wire [4:0] addr3=updating?row3:scan_row;
    wire signed [12:0] re0=acc_re0[addr0],im0=acc_im0[addr0],energy0=acc_energy0[addr0];
    wire signed [12:0] re1=acc_re1[addr1],im1=acc_im1[addr1],energy1=acc_energy1[addr1];
    wire signed [12:0] re2=acc_re2[addr2],im2=acc_im2[addr2],energy2=acc_energy2[addr2];
    wire signed [12:0] re3=acc_re3[addr3],im3=acc_im3[addr3],energy3=acc_energy3[addr3];
    wire signed [12:0] next_re0=accumulate(re0,prod_re),next_im0=accumulate(im0,prod_im),next_energy0=accumulate(energy0,prod_energy);
    wire signed [12:0] next_re1=accumulate(re1,prod_re),next_im1=accumulate(im1,prod_im),next_energy1=accumulate(energy1,prod_energy);
    wire signed [12:0] next_re2=accumulate(re2,prod_re),next_im2=accumulate(im2,prod_im),next_energy2=accumulate(energy2,prod_energy);
    wire signed [12:0] next_re3=accumulate(re3,prod_re),next_im3=accumulate(im3,prod_im),next_energy3=accumulate(energy3,prod_energy);
    reg signed [12:0] scan_re,scan_im,scan_energy;
    always @* begin
        case(candidate[1:0])
            2'd0: begin scan_re=re0;scan_im=im0;scan_energy=energy0;end
            2'd1: begin scan_re=re1;scan_im=im1;scan_energy=energy1;end
            2'd2: begin scan_re=re2;scan_im=im2;scan_energy=energy2;end
            default: begin scan_re=re3;scan_im=im3;scan_energy=energy3;end
        endcase
    end
    wire signed [25:0] rr=scan_re*scan_re;
    wire signed [25:0] jj=scan_im*scan_im;
    wire signed [25:0] ee=scan_energy*scan_energy;
    reg [26:0] cand_num,best_num;
    reg [25:0] cand_den,best_den;
    reg [52:0] left_product,right_product;
    // Select the operands before multiplying to share one unsigned 27 x 26 multiplier.
    wire cross_right=(state==CROSS_RIGHT);
    wire [26:0] cross_num=cross_right?best_num:cand_num;
    wire [25:0] cross_den=cross_right?cand_den:best_den;
    wire [52:0] cross_product=cross_num*cross_den;
    wire wins=(cand_den!=0)&&((best_den==0)||(left_product>right_product));
    assign in_ready=(state==LOAD)&&!clear;
    assign state_debug=state;
    always @(posedge clk or negedge rst_n)begin
        if(!rst_n)begin
            state<=LOAD;sample_count<=0;product_index<=0;product_phase<=0;next_phase<=0;tap_group<=0;
            locked<=0;peak<=0;candidate<=0;best_num<=0;best_den<=0;cand_num<=0;cand_den<=0;
            left_product<=0;right_product<=0;prod_re<=0;prod_im<=0;prod_energy<=0;
            debug_valid<=0;debug_start<=0;debug_re<=0;debug_im<=0;debug_energy<=0;
            for(n=0;n<20;n=n+1)begin
                acc_re0[n]<=0;acc_im0[n]<=0;acc_energy0[n]<=0;
                acc_re1[n]<=0;acc_im1[n]<=0;acc_energy1[n]<=0;
                acc_re2[n]<=0;acc_im2[n]<=0;acc_energy2[n]<=0;
                acc_re3[n]<=0;acc_im3[n]<=0;acc_energy3[n]<=0;
            end
        end else if(clear)begin
            state<=LOAD;sample_count<=0;product_index<=0;product_phase<=0;next_phase<=0;tap_group<=0;
            locked<=0;peak<=0;candidate<=0;best_num<=0;best_den<=0;debug_valid<=0;
            for(n=0;n<20;n=n+1)begin
                acc_re0[n]<=0;acc_im0[n]<=0;acc_energy0[n]<=0;
                acc_re1[n]<=0;acc_im1[n]<=0;acc_energy1[n]<=0;
                acc_re2[n]<=0;acc_im2[n]<=0;acc_energy2[n]<=0;
                acc_re3[n]<=0;acc_im3[n]<=0;acc_energy3[n]<=0;
            end
        end else begin
            debug_valid<=0;
            case(state)
                LOAD:if(in_valid)begin
                    delay_re[sample_count[5:0]]<=in_re;delay_im[sample_count[5:0]]<=in_im;
                    sample_count<=sample_count+1'b1;
                    if(sample_count>=64)begin
                        prod_re<=product_sat(re_sum);prod_im<=product_sat(im_sum);prod_energy<=product_sat(en_sum);
                        product_index<=sample_count-12'd64;product_phase<=next_phase;
                        next_phase<=(next_phase==79)?7'd0:next_phase+1'b1;
                        tap_group<=0;state<=UPDATE;
                    end
                end
                UPDATE:begin
                    if(valid0)begin acc_re0[addr0]<=next_re0;acc_im0[addr0]<=next_im0;acc_energy0[addr0]<=next_energy0;end
                    if(valid1)begin acc_re1[addr1]<=next_re1;acc_im1[addr1]<=next_im1;acc_energy1[addr1]<=next_energy1;end
                    if(valid2)begin acc_re2[addr2]<=next_re2;acc_im2[addr2]<=next_im2;acc_energy2[addr2]<=next_energy2;end
                    if(valid3)begin acc_re3[addr3]<=next_re3;acc_im3[addr3]<=next_im3;acc_energy3[addr3]<=next_energy3;end
                    tap_group<=tap_group+1'b1;
                    if(tap_group==2'd3)begin
                        // Tap 15 uses (phase_bank+1) mod 4 and its updated value.
                        if(valid_debug)begin
                            debug_valid<=1;debug_start<=product_index-12'd15;
                            case(debug_bank)
                                2'd0: begin debug_re<=next_re0;debug_im<=next_im0;debug_energy<=next_energy0;end
                                2'd1: begin debug_re<=next_re1;debug_im<=next_im1;debug_energy<=next_energy1;end
                                2'd2: begin debug_re<=next_re2;debug_im<=next_im2;debug_energy<=next_energy2;end
                                default: begin debug_re<=next_re3;debug_im<=next_im3;debug_energy<=next_energy3;end
                            endcase
                        end
                        if(sample_count==SAMPLE_LIMIT)begin candidate<=0;state<=CALC;end
                        else state<=LOAD;
                    end
                end
                CALC:begin
                    cand_num<={1'b0,rr}+{1'b0,jj};
                    cand_den<=scan_energy>0?ee:26'd0;
                    state<=CROSS_LEFT;
                end
                CROSS_LEFT:begin
                    left_product<=cross_product;
                    state<=CROSS_RIGHT;
                end
                CROSS_RIGHT:begin
                    right_product<=cross_product;
                    state<=SELECT;
                end
                SELECT:begin
                    if(wins)begin best_num<=cand_num;best_den<=cand_den;peak<=candidate;end
                    if(candidate==79)begin locked<=1;state<=LOCKED;end
                    else begin candidate<=candidate+1'b1;state<=CALC;end
                end
                LOCKED:;
                default:state<=LOAD;
            endcase
        end
    end
endmodule
