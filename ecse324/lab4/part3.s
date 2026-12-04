// ECSE 324 Lab 4, Part 3: Game of Life
// Collaborators: None
//
// All working:
// - VGA + PS/2 drivers from parts 1 and 2
// - lines, the 16x12 grid, rectangles, filling a grid cell
// - board setup and drawing
// - cursor starts at (0,0), WASD moves it (stays on the board),
//   space toggles the cell under it
// - n advances one generation
//
// The board is one byte per cell. During an update, bit 1 holds the
// next state, then everything gets shifted down into bit 0.
.global _start
_start:
        bl VGA_clear_pixelbuff_ASM
        mvn a1, #0 // converts to #ffffffff
        bl GoL_draw_grid_ASM
        bl GoL_draw_board_ASM
        bl GoL_state_update
end:
        b       end

GoL_char_buff: .word 0

// GoL game loop.
GoL_state_update:
    push {v1-v4, lr}

    mov v1, #0 // break_char = false

    // init cursor at 0,0
    mov v2, #0 // cursor_x
    mov v3, #0 // cursor_y
    ldr v4, =GoL_char_buff

    GoL_state_update_loop:

    switch:
    // poll the keyboard: read_PS2_data_ASM(&GoL_char_buff)
    mov a1, v4 // a1 = &buff
    bl read_PS2_data_ASM
    cmp a1, #0 // if returns 0 -> do nothing
    beq switch_end
    ldr a1, [v4] // load char code.

    // if (break_char) ignore this char.
    cmp v1, #0
    bne switch_end_nobreak

    case_w:
    cmp a1, #0x1d // match a1 with WKey
    bne case_a

    // y--;
    bl remove_cursor_helper
    sub v3, #1

    b switch_end_nobreak
    case_a:
    cmp a1, #0x1c
    bne case_s

    // x--;
    bl remove_cursor_helper
    sub v2, #1

    b switch_end_nobreak
    case_s:
    cmp a1, #0x1b
    bne case_d

    // y++;
    bl remove_cursor_helper
    add v3, #1

    b switch_end_nobreak
    case_d:
    cmp a1, #0x23
    bne case_space

    // x++;
    bl remove_cursor_helper
    add v2, #1

    b switch_end_nobreak
    case_space:
    cmp a1, #0x29
    bne case_n

    // toggle
    mov a1, v2 // cursor_x
    mov a2, v3 // cursor_y
    bl GoL_toggle_board_cell

    b switch_end_nobreak
    case_n:
    cmp a1, #0x31
    bne case_break_char

    // advance 1 timestep
    bl GoL_advance

    b switch_end_nobreak
    case_break_char:
    cmp a1, #0xf0
    bne switch_end_nobreak
    mov v1, #1 // break_char = true

    b switch_end
    switch_end_nobreak:
    mov v1, #0
    switch_end:
    // clamp x
    cmp v2, #0
    movlt v2, #0
    cmp v2, #16
    movge v2, #15

    // clamp y
    cmp v3, #0
    movlt v3, #0
    cmp v3, #12
    movge v3, #11

    // draw cursor
    mov a1, v2
    mov a2, v3
    bl GoL_draw_cursor_cell

    b GoL_state_update_loop

    GoL_state_update_loop_end:
    pop {v1-v4, pc}

// void GoL_advance()
// post- Advances the board one generation (pass 1 writes next states into bit 1, pass 2 shifts them into bit 0), then redraws the board.
GoL_advance:
    push {v1-v5, lr}
    mov v1, #0 // x

    GoL_advance_loop:
    cmp v1, #16
    bge GoL_advance_loop_end

    mov v2, #0 // y
    GoL_advance_inner_loop:
    cmp v2, #12
    bge GoL_advance_inner_loop_end

    // read cell state
    mov a1, v1
    mov a2, v2
    bl GoL_read_gridxy_ASM // a1 = status
    mov v3, a1 // status
    
    // count neighbours
    mov a1, v1
    mov a2, v2
    bl GoL_count_neighbours // a1 = neighbour count
    mov v4, a1 // neighbor count

    // EXECUTE RULES
    tst v3, #1 // if (status)
    beq GoL_advance_inactive
    // cell is active

    // rule 1
    cmp v4, #0
    beq apply_rule_1
    cmp v4, #1
    bne else_rule_1
    apply_rule_1:
    // next status already 0
    b end_of_rules
    else_rule_1:
    // rule 2
    cmp v4, #2
    beq apply_rule_2
    cmp v4, #3
    bne else_rule_2
    apply_rule_2:
    mov a1, v1
    mov a2, v2
    mov a3, #1
    bl GoL_set_board_next_status
    b end_of_rules
    else_rule_2:
    // rule 3
    cmp v4, #4
    bge apply_rule_3
    bne else_rule_3
    apply_rule_3:
    // next status already 0
    b end_of_rules
    else_rule_3:
    GoL_advance_inactive: // else:
    // cell is inactive
    cmp v4, #3
    beq apply_rule_4
    bne end_of_rules
    // rule 4
    apply_rule_4:
    mov a1, v1
    mov a2, v2
    mov a3, #1
    bl GoL_set_board_next_status
    b end_of_rules

    end_of_rules:
    
    add v2, #1
    b GoL_advance_inner_loop
    GoL_advance_inner_loop_end:
    add v1, #1
    b GoL_advance_loop
    GoL_advance_loop_end:


    ldr v3, =GoLBoard
    // set the next status as current status.
    // lsr the GoLBoard
    mov v1, #0
    GoL_advance_loop2:
    cmp v1, #16
    bge GoL_advance_loop2_end

    mov v2, #0
    GoL_advance_inner_loop2:
    cmp v2, #12
    bge GoL_advance_inner_loop2_end

    mov ip, #16
    mla a2, v2, ip, v1 // offset = y*16+x
    ldrb a1, [v3, a2] // state = *(base+offset)
    lsr a1, a1, #1
    strb a1, [v3, a2] // state = *(base+offset)

    add v2, #1
    b GoL_advance_inner_loop2
    GoL_advance_inner_loop2_end:
    add v1, #1
    b GoL_advance_loop2
    GoL_advance_loop2_end:

    // update board
    bl GoL_draw_board_ASM

    pop {v1-v5, pc}


// pre-- a1: x (int)
// pre-- a2: y (int)
// pre-- a3: next_status (int)
GoL_set_board_next_status:
    push {v1-v4, lr}
    ldr v1, =GoLBoard // base addr

    mov v2, a1 // x
    mov v3, a2 // y
    mov v4, a3 // next_status

    bl GoL_read_gridxy_ASM
    // board byte = cur_status | (next_status << 1)
    orr v4, a1, v4, lsl #1

    mov ip, #16
    mla a2, v3, ip, v2 // offset = y*16+x
    strb v4, [v1, a2] // GoLBoard[y][x] = byte

    pop {v1-v4, pc}

// pre-- a1: x (int)
// pre-- a2: y (int)
// post- a1: count (int)
GoL_count_neighbours:
    push {v1-v5, lr}
    
    add v1, a1, #1 // xf
    add v2, a2, #1 // yf
    mov v3, #0 // count

    sub v4, v1, #2 // x=x0
    GoL_count_neighbours_loop:
    cmp v4, v1
    bgt GoL_count_neighbours_loop_end

    sub v5, v2, #2 // y=y0
    GoL_count_neighbours_inner_loop:
    cmp v5, v2
    bgt GoL_count_neighbours_inner_loop_end

    // skip the centre cell: if (i == x && j == y) continue;
    sub ip, v1, #1
    cmp v4, ip
    bne GoL_count_neighbours_else // i != x
    sub ip, v2, #1
    cmp v5, ip
    bne GoL_count_neighbours_else // j != y
    b GoL_count_neighbours_continue // continue
    GoL_count_neighbours_else:
    
    // status = GoL_read_gridxy_ASM(x,y)
    mov a1, v4
    mov a2, v5
    bl GoL_read_gridxy_ASM
    tst a3, #1
    addne v3, v3, a1 // count += status

    GoL_count_neighbours_continue:
    add v5, v5, #1
    b GoL_count_neighbours_inner_loop
    GoL_count_neighbours_inner_loop_end:

    add v4, v4, #1
    b GoL_count_neighbours_loop
    GoL_count_neighbours_loop_end:

    mov a1, v3 // return count;
    pop {v1-v5, pc}

// void GoL_draw_cursor_cell(int x, int y)
// pre-- a1: x
// pre-- a2: y
// post- Fills cell (x, y) with the cursor colour (cursor_color_on if the cell is active, cursor_color_off if not).
cursor_color_on: .word 0xAD5E
cursor_color_off: .word 0x3334
GoL_draw_cursor_cell:
    push {v1-v2, lr}

    mov v1, a1
    mov v2, a2

    bl GoL_read_gridxy_ASM
    tst a1, #1
    ldrne a3, =cursor_color_on
    ldreq a3, =cursor_color_off
    ldr a3, [a3]
    // pre-- a1: x
    // pre-- a2: y
    // pre-- a3: char color c
    mov a1, v1
    mov a2, v2
    bl GoL_fill_gridxy_ASM // draw the cursor tile
    pop {v1-v2,pc}

// remove_cursor_helper: GoL_remove_cursor(cursor_x = v2, cursor_y = v3)
remove_cursor_helper:
    push {lr}
    mov a1, v2
    mov a2, v3
    bl GoL_remove_cursor
    pop {pc}

// pre-- a1: x
// pre-- a2: y
// post- : removed cursor from cell x,y
GoL_remove_cursor:
    push {v1-v2, lr}
    mov v1, a1
    mov v2, a2

    bl GoL_read_gridxy_ASM
    tst a1, #1 // status == 1

    mov a1, v1
    mov a2, v2
    moveq a3, #0
    mvnne a3, #0
    bl GoL_fill_gridxy_ASM
    pop {v1-v2, pc}

// void GoL_toggle_board_cell(int x, int y)
// pre-- a1: x
// pre-- a2: y
// post- If (x, y) is on the board, flips GoLBoard[y][x] and redraws the cell (white if active, black if not).
GoL_toggle_board_cell:
    cmp a1, #0
    bxlt lr
    cmp a1, #16
    bxge lr

    cmp a2, #0
    bxlt lr
    cmp a2, #12
    bxge lr

    push {v1-v5, lr}
    ldr v1, =GoLBoard // base addr
    
    mov ip, #16
    mla v2, a2, ip, a1 // offset = y*16+x
    ldrb a4, [v1, v2] // state = *(base+offset)
    eor v3, a4, #1 // v3 = !state
    cmp v3, #1
    mov a3, #0 // color = black
    mvneq a3, #0 // if (cell_on) color = white

    // pre-- a1: x
    // pre-- a2: y
    // pre-- a3: char color c
    bl GoL_fill_gridxy_ASM // redraw the cell in its new state
    strb v3, [v1, v2] // GoLBoard[y][x] = !state
    pop {v1-v5, pc}

// pre-- a1: x (int)
// pre-- a2: y (int)
// post- a1: state (bool)
// post- a3: success (bool)
GoL_read_gridxy_ASM:
    mov a3, #0 // success = false
    cmp a1, #0
    bxlt lr
    cmp a1, #16
    bxge lr

    cmp a2, #0
    bxlt lr
    cmp a2, #12
    bxge lr

    ldr a3, =GoLBoard // base addr

    mov ip, #16
    mla a2, a2, ip, a1 // offset = y*16+x
    ldrb a1, [a3, a2] // state = *(base+offset)
    and a1, a1, #1 // ensure we only read bit 0
    mov a3, #1 // success = true
    bx lr

GoLBoard: // bit 0 is current state. bit 1 is next state.
// x 0 1 2 3 4 5 6 7 8 9 a b c d e f y
.byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0 // 0
.byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0 // 1
.byte 0,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0 // 2
.byte 0,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0 // 3
.byte 0,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0 // 4
.byte 0,0,0,0,0,0,0,1,1,1,1,1,0,0,0,0 // 5
.byte 0,0,0,0,1,1,1,1,1,0,0,0,0,0,0,0 // 6
.byte 0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0 // 7
.byte 0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0 // 8
.byte 0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0 // 9
.byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0 // a
.byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0 // b

// pre-- R0: x1
// pre-- R1: y1
// pre-- R2: x2
// pre-- R3: y2
// pre-- [sp]: color c
// post- Draws a vertical or horizontal line from (x1,y1) to (x2,y2) inclusive; diagonal lines are ignored.
VGA_draw_line_ASM:
    push {r4-r9, lr}
    ldr r9, [sp, #28] // color
    mov r4, r0 // x1
    mov r5, r1 // y1
    mov r6, r2 // x2
    mov r7, r3 // y2

    // only draws straight lines.
    // if (x1 == x2)
    cmp r4, r6
    bne y1_y2

    // if (y1 > y2) swap(y1, y2);
    cmp r5, r7
    movgt r8, r5
    movgt r5, r7
    movgt r7, r8
    loop1:
    // while (y1 <= y2)
    cmp r5, r7
    bgt drawlineEnd

    mov r0, r4 // x
    mov r1, r5 // y
    mov r2, r9 // color
    bl VGA_draw_point_ASM
    add r5, r5, #1
    
    b loop1

    // else if (y1 == y2)
    y1_y2:
    cmp r5, r7
    bne drawlineEnd // else return;

    // if (x1 > x2) swap(x1, x2);
    cmp r4, r6
    movgt r8, r4
    movgt r4, r6
    movgt r6, r8
    loop2:
    cmp r4, r6
    bgt drawlineEnd

    mov r0, r4 // x
    mov r1, r5 // y
    mov r2, r9 // color
    bl VGA_draw_point_ASM
    add r4, r4, #1

    b loop2

    drawlineEnd:
    pop {r4-r9, lr}
    bx lr

// void GoL_draw_grid_ASM(short c);
// pre-- R0: color
// post- Draws the 16x12 grid lines in color c over the whole screen.
GoL_draw_grid_ASM:
    push {r4-r6, lr}
    mov r4, r0 // color
    push {r4}

    mov r5, #0 // let x = 0;
    grid_loopx:
    // while (x < 320)
    cmp r5, #320
    bgt grid_loopxEnd

    mov r0, r5
    cmp r0, #320
    moveq r0, #319 // last line goes on the right edge
    mov r1, #0
    mov r2, r0
    mov r3, #239
    bl VGA_draw_line_ASM

    add r5, #20 // x += 20
    b grid_loopx
    grid_loopxEnd:

    mov r5, #0 // let y = 0;
    grid_loopy:
    // while (y < 240)
    cmp r5, #240
    bgt grid_loopyEnd

    mov r1, r5
    cmp r1, #240
    moveq r1, #239 // last line goes on the bottom edge
    mov r0, #0
    mov r2, #319
    mov r3, r1
    bl VGA_draw_line_ASM

    add r5, #20 // y += 20
    b grid_loopy
    grid_loopyEnd:
    pop {r4}
    pop {r4-r6, pc}

// pre-- R0: x1
// pre-- R1: y1
// pre-- R2: x2
// pre-- R3: y2
// pre-- [sp]: color c
// post- Draws a rect from (x1,y1) to (x2,y2) inclusive.
VGA_draw_rect_ASM:
    push {v1-v7, lr}
    mov v1, a1 // x1
    mov v2, a2 // y1
    mov v3, a3 // x2
    mov v4, a4 // y2
    ldr v5, [sp, #32] // color 32 bytes from top of stack.

    mov v6, v1 // x_i
    rect_outerLoop:
    cmp v6, v3
    bgt rect_outerLoopEnd

    mov v7, v2 // y_i
    rect_innerLoop:
    cmp v7, v4
    bgt rect_innerLoopEnd

    mov a1, v6
    mov a2, v7
    mov a3, v5
    bl VGA_draw_point_ASM

    add v7, #1
    b rect_innerLoop
    rect_innerLoopEnd:

    add v6, #1
    b rect_outerLoop
    rect_outerLoopEnd:
    pop {v1-v7, pc}

// pre-- a1: x
// pre-- a2: y
// pre-- a3: char color c
// post- fills in a specified grid location (x, y), 0 ≤ x < 16, 0 ≤ y < 12, with color c.
GoL_fill_gridxy_ASM:
    cmp a1, #0
    bxlt lr
    cmp a1, #16
    bxge lr

    cmp a2, #0
    bxlt lr
    cmp a2, #12
    bxge lr

    push {v1-v3, lr}

    mov v1, a1 // x
    mov v2, a2 // y
    mov v3, a3 // color c
    
    mov ip, #20
    mul a1, v1, ip // x1 = x * 20
    add a3, a1, #19 // x2 = x*20 + 19
    add a1, a1, #1 // x1 = x*20 + 1 (skip the grid line)
    cmp v1, #15
    subeq a3, a3, #1 // last column: keep the right border line

    mul a2, v2, ip // y1 = y * 20
    add a4, a2, #19 // y2 = y*20 + 19
    add a2, a2, #1 // y1 = y*20 + 1
    cmp v2, #11
    subeq a4, a4, #1 // last row: keep the bottom border line

    push {v3}
    bl VGA_draw_rect_ASM
    pop {v3}

    pop {v1-v3, pc}


// void GoL_draw_board_ASM()
// post- Fills every cell (x, y) white if GoLBoard[y][x] == 1, black otherwise.
GoL_draw_board_ASM:
    push {v1-v4, lr}
    mov v2, #0 // y
    mvn v3, #0 // color
    ldr v4, =GoLBoard // base addr
    
    GoL_draw_board_outer_loop:
    cmp v2, #12
    bge GoL_draw_board_outer_loop_end

    mov v1, #0 // x
    GoL_draw_board_inner_loop:
    cmp v1, #16
    bge GoL_draw_board_inner_loop_end

    mov a1, v1 // x
    mov a2, v2 // y
    // mov a3, v3 // color
    mov ip, #16
    mla a3, v2, ip, v1 // a3 = y*16+x
    ldrb a3, [v4, a3]
    cmp a3, #1
    moveq a3, v3 // color
    movne a3, #0 // color
    bl GoL_fill_gridxy_ASM // white if active, black if not

    add v1, #1
    b GoL_draw_board_inner_loop
    GoL_draw_board_inner_loop_end:

    add v2, #1
    b GoL_draw_board_outer_loop
    GoL_draw_board_outer_loop_end:
    pop {v1-v4, pc}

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
