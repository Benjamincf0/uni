.global _start
_start:
        bl      draw_test_screen
end:
        b       end
@ TODO: Insert VGA driver functions here.

.equ VGA_PIXEL_ADDR, 0xc8000000
.equ VGA_CHAR_ADDR, 0xc9000000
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
        push {r4, r5, lr, r6}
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
        pop {r4, r5, lr, r6}
        bx lr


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
        push {r4, r5, lr, r6}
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
        pop {r4, r5, lr, r6}
        bx lr
        
draw_test_screen:
        push    {r4, r5, r6, r7, r8, r9, r10, lr}
        bl      VGA_clear_pixelbuff_ASM
        bl      VGA_clear_charbuff_ASM
        mov     r6, #0
        ldr     r10, .draw_test_screen_L8
        ldr     r9, .draw_test_screen_L8+4
        ldr     r8, .draw_test_screen_L8+8
        b       .draw_test_screen_L2
.draw_test_screen_L7:
        add     r6, r6, #1
        cmp     r6, #320
        beq     .draw_test_screen_L4
.draw_test_screen_L2:
        smull   r3, r7, r10, r6
        asr     r3, r6, #31
        rsb     r7, r3, r7, asr #2
        lsl     r7, r7, #5
        lsl     r5, r6, #5
        mov     r4, #0
.draw_test_screen_L3:
        smull   r3, r2, r9, r5
        add     r3, r2, r5
        asr     r2, r5, #31
        rsb     r2, r2, r3, asr #9
        orr     r2, r7, r2, lsl #11
        lsl     r3, r4, #5
        smull   r0, r1, r8, r3
        add     r1, r1, r3
        asr     r3, r3, #31
        rsb     r3, r3, r1, asr #7
        orr     r2, r2, r3
        mov     r1, r4
        mov     r0, r6
        bl      VGA_draw_point_ASM
        add     r4, r4, #1
        add     r5, r5, #32
        cmp     r4, #240
        bne     .draw_test_screen_L3
        b       .draw_test_screen_L7
.draw_test_screen_L4:
        mov     r2, #72
        mov     r1, #5
        mov     r0, #20
        bl      VGA_write_char_ASM
        mov     r2, #101
        mov     r1, #5
        mov     r0, #21
        bl      VGA_write_char_ASM
        mov     r2, #108
        mov     r1, #5
        mov     r0, #22
        bl      VGA_write_char_ASM
        mov     r2, #108
        mov     r1, #5
        mov     r0, #23
        bl      VGA_write_char_ASM
        mov     r2, #111
        mov     r1, #5
        mov     r0, #24
        bl      VGA_write_char_ASM
        mov     r2, #32
        mov     r1, #5
        mov     r0, #25
        bl      VGA_write_char_ASM
        mov     r2, #87
        mov     r1, #5
        mov     r0, #26
        bl      VGA_write_char_ASM
        mov     r2, #111
        mov     r1, #5
        mov     r0, #27
        bl      VGA_write_char_ASM
        mov     r2, #114
        mov     r1, #5
        mov     r0, #28
        bl      VGA_write_char_ASM
        mov     r2, #108
        mov     r1, #5
        mov     r0, #29
        bl      VGA_write_char_ASM
        mov     r2, #100
        mov     r1, #5
        mov     r0, #30
        bl      VGA_write_char_ASM
        mov     r2, #33
        mov     r1, #5
        mov     r0, #31
        bl      VGA_write_char_ASM
        pop     {r4, r5, r6, r7, r8, r9, r10, pc}
.draw_test_screen_L8:
        .word   1717986919
        .word   -368140053
        .word   -2004318071
