// The input advances on in_valid && in_ready. Hold pending data while stalled.
// After acquisition, align to the next complete FFT window.
// The sink accepts each of 64 natural-order bins and its 2 or 4 decoded bits.
// start flushes active and queued frames, latches mode, and reacquires timing.
module ofdm_receiver # (parameter SYNC_SYMBOLS=40)(
    input clk,input rst_n,input start,input mode_16qam,
    input in_valid,output in_ready,input signed [17:0] in_re,in_im,
    output sync_locked,output [6:0] sync_peak,
    output fft_valid,output signed [14:0] fft_re,fft_im,output [5:0] fft_index,
    output bit_valid,output [3:0] bit_data,output [2:0] bit_count,
    output frame_done,output reg [2:0] state_debug,
    output sync_debug_valid,output [11:0] sync_debug_start,
    output signed [12:0] sync_debug_re,sync_debug_im,sync_debug_energy
);
    localparam ACQUIRE=0,ALIGN=1,CAPTURE=2;
    reg mode_reg;
    reg [6:0] sample_phase;
    reg [5:0] capture_count;
    wire sync_ready,fft_ready;
    wire [2:0] unused_sync_state;
    wire [1:0] unused_fft_state;
    wire [6:0] useful_phase=(sync_peak>=7'd64)?sync_peak-7'd64:sync_peak+7'd16;
    wire take_first=(state_debug==ALIGN)&&(sample_phase==useful_phase);
    wire feed_fft=(state_debug==CAPTURE)||take_first;
    // CP samples can be discarded while both FFT banks are occupied. The
    // first useful sample waits at its phase until the FFT can accept it.
    assign in_ready=!start&&((state_debug==ACQUIRE)?sync_ready:
                    ((state_debug==ALIGN||state_debug==CAPTURE)&&(!feed_fft||fft_ready)));
    cp_sync #(.M(SYNC_SYMBOLS)) timing(
        clk,rst_n,start,in_valid&&(state_debug==ACQUIRE),sync_ready,in_re,in_im,
        sync_locked,sync_peak,sync_debug_valid,sync_debug_start,
        sync_debug_re,sync_debug_im,sync_debug_energy,unused_sync_state);
    fft64_sdf fft(clk,rst_n,start,in_valid&&feed_fft,fft_ready,in_re,in_im,
                  fft_valid,fft_re,fft_im,fft_index,frame_done,unused_fft_state);
    qam_demapper decisions(mode_reg,fft_re,fft_im,bit_data,bit_count);
    assign bit_valid=fft_valid;
    always @(posedge clk or negedge rst_n)begin
        if(!rst_n)begin state_debug<=ACQUIRE;sample_phase<=0;capture_count<=0;mode_reg<=0;end
        else if(start)begin state_debug<=ACQUIRE;sample_phase<=0;capture_count<=0;mode_reg<=mode_16qam;end
        else begin
            if(in_valid&&in_ready)sample_phase<=(sample_phase==79)?7'd0:sample_phase+1'b1;
            case(state_debug)
                ACQUIRE:if(sync_locked)state_debug<=ALIGN;
                ALIGN:if(in_valid&&in_ready&&take_first)begin capture_count<=1;state_debug<=CAPTURE;end
                CAPTURE:if(in_valid&&in_ready)begin
                    capture_count<=capture_count+1'b1;
                    if(capture_count==63)state_debug<=ALIGN;
                end
                default:state_debug<=ACQUIRE;
            endcase
        end
    end
endmodule
