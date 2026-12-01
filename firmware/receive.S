.syntax unified
.thumb
.section .receive,"ax",%progbits
.global receive
.thumb_func
receive:
    ldr r0, =0x10016e9d
    mov r1, r5
    bl commit_snapshot
    cbnz r0, refreshed
    ldr r1, =0x10016e9c
    mov r4, r1
    ldrb r0, [r1]
    add.w r6, r4, #0x21
    ldr pc, =0x100036dd
refreshed:
    ldr pc, =0x10003731
