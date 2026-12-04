.global _start
_start:
        bl      input_loop
end:
        b       end

// VGA driver functions
.equ VGA_PIXEL_ADDR, 0xc8000000
// void VGA_draw_point_ASM(int x, int y, short c);
// pre-- R0: x coordinate
// pre-- R1: y coordinate
// pre-- R2: color (first 16 bits)
// post- If (x, y) is in bounds, the pixel at (x, y) is set to that color.
VGA_draw_point_ASM:
        // 0 <= x < 320
        cmp r0, #0
        bxlt lr
        cmp r0, #320
        bxge lr

        // 0 <= y < 240
        cmp r1, #0
        bxlt lr
        cmp r1, #240
        bxge lr

        // addr = base_addr + 1024*y + 2*x
        lsl r0, r0, #1
        lsl r1, r1, #10
        ldr r3, =VGA_PIXEL_ADDR

        add r3, r3, r1
        add r3, r3, r0

        strh r2, [r3]
        bx lr

// void VGA_clear_pixelbuff_ASM();
// post- Sets each pixel to 0
VGA_clear_pixelbuff_ASM:
        // iterate and paint each pixel black.
        push {r4-r6, lr}
        mov r2, #0 // color=black

        mov r5, #0 // y
        outerLoop2: // while (y < 240)
        cmp r5, #240
        bge outerLoopEnd2

        mov r4, #0 // x
        innerLoop2: // while (x < 320)
        cmp r4, #320
        bge innerLoopEnd2

        mov r0, r4 // pass x
        mov r1, r5 // pass y
        bl VGA_draw_point_ASM

        add r4, r4, #1 // x++;
        b innerLoop2

        innerLoopEnd2:
        add r5, r5, #1 // y++;
        b outerLoop2
        outerLoopEnd2:
        pop {r4-r6, lr}
        bx lr


.equ VGA_CHAR_ADDR, 0xc9000000
// void VGA_write_char_ASM(int x, int y, char c);
// pre-- R0: x coordinate
// pre-- R1: y coordinate
// pre-- R2: char in ASCII
// post- If (x, y) is in bounds, the char at (x, y) is set to that ASCII.
VGA_write_char_ASM:
        // 0 <= x < 80
        cmp r0, #0
        bxlt lr
        cmp r0, #80
        bxge lr

        // 0 <= y < 60
        cmp r1, #0
        bxlt lr
        cmp r1, #60
        bxge lr

        // addr = base_addr | (2^7)*y | x
        lsl r1, r1, #7
        ldr r3, =VGA_CHAR_ADDR

        orr r3, r3, r1
        orr r3, r3, r0

        strb r2, [r3]
        bx lr

// void VGA_clear_charbuff_ASM();
VGA_clear_charbuff_ASM:
        // iterate and paint each char black.
        push {r4-r6, lr}
        mov r2, #0 // color=black

        mov r5, #0 // y
        outerLoop: // while (y < 60)
        cmp r5, #60
        bge outerLoopEnd

        mov r4, #0 // x
        innerLoop: // while (x < 80)
        cmp r4, #80
        bge innerLoopEnd

        mov r0, r4 // pass x
        mov r1, r5 // pass y
        bl VGA_write_char_ASM

        add r4, r4, #1 // x++;
        b innerLoop

        innerLoopEnd:
        add r5, r5, #1 // y++;
        b outerLoop
        outerLoopEnd:
        pop {r4-r6, lr}
        bx lr
// end of vga display driver

// DE1-SoC keyboard driver functions
.equ KBRD_ADDR, 0xff200100
// int read_PS2_data_ASM(char *data);
// pre-- R0: char* data
// post- If RVALID is set, *data = the next byte from the PS/2 FIFO and R0 = 1; otherwise R0 = 0.
read_PS2_data_ASM:
        // check RVALID
        ldr r1, =KBRD_ADDR
        ldr r1, [r1]

        // extract RVALID which is bit 15.
        tst r1, #0x8000

        // if (RVALID=0) return 0;
        moveq r0, #0
        bxeq lr

        // else
        // store first 8 bits (1 byte)
        strb r1, [r0] // char -> data*
        mov r0, #1
        bx lr


// end of keyboard driver

write_hex_digit:
        push    {r4, lr}
        cmp     r2, #9
        addhi   r2, r2, #55
        addls   r2, r2, #48
        and     r2, r2, #255
        bl      VGA_write_char_ASM
        pop     {r4, pc}
write_byte:
        push    {r4, r5, r6, lr}
        mov     r5, r0
        mov     r6, r1
        mov     r4, r2
        lsr     r2, r2, #4
        bl      write_hex_digit
        and     r2, r4, #15
        mov     r1, r6
        add     r0, r5, #1
        bl      write_hex_digit
        pop     {r4, r5, r6, pc}
input_loop:
        push    {r4, r5, lr}
        sub     sp, sp, #12
        bl      VGA_clear_pixelbuff_ASM
        bl      VGA_clear_charbuff_ASM
        mov     r4, #0
        mov     r5, r4
        b       .input_loop_L9
.input_loop_L13:
        ldrb    r2, [sp, #7]
        mov     r1, r4
        mov     r0, r5
        bl      write_byte
        add     r5, r5, #3
        cmp     r5, #79
        addgt   r4, r4, #1
        movgt   r5, #0
.input_loop_L8:
        cmp     r4, #59
        bgt     .input_loop_L12
.input_loop_L9:
        add     r0, sp, #7
        bl      read_PS2_data_ASM
        cmp     r0, #0
        beq     .input_loop_L8
        b       .input_loop_L13
.input_loop_L12:
        add     sp, sp, #12
        pop     {r4, r5, pc}

