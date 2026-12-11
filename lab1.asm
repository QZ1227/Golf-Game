; Golf - hand-written IA-32 port of golf.py.
; Irvine32.inc includes SmallWin.inc, which supplies these directives:
;     .386
;     .model flat, stdcall
;     .stack 4096
; Data: signed Q12.20 ball position/velocity, 7 terrain heights, 61 samples,
; and 60 unit normals. X coordinates are implicit multiples of 20 pixels.
; The DWORD framebuffer is top-down, one 32-bit BGR pixel per entry.
; EAX carries results, EDX:EAX holds wide products, ECX holds divisors.
; EBX, ESI and EDI hold indices, vector components or pixel pointers and
; are preserved across calls. Win32 volatile registers are EAX/ECX/EDX.
; Flow: start -> window/events -> BallMove -> RenderFrame -> WindowProc.
; BallMove calls ResolveCollision for interpolation, projection and friction.

INCLUDE Irvine32.inc
INCLUDE GraphWin.inc

PeekMessageA PROTO :DWORD,:DWORD,:DWORD,:DWORD,:DWORD
AdjustWindowRect PROTO :DWORD,:DWORD,:DWORD
InvalidateRect PROTO :DWORD,:DWORD,:DWORD
BeginPaint PROTO :DWORD,:DWORD
EndPaint PROTO :DWORD,:DWORD
DestroyWindow PROTO :DWORD
LoadLibraryA PROTO :DWORD
GetProcAddress PROTO :DWORD,:DWORD
FreeLibrary PROTO :DWORD
WindowProc PROTO :DWORD,:DWORD,:DWORD,:DWORD

SCREEN_W EQU 1200
SCREEN_H EQU 600
FRACTION_BITS EQU 20
ONE EQU 1 SHL FRACTION_BITS
STEP_X EQU 20
SEGMENTS EQU SCREEN_W / STEP_X
SKY_PIXEL EQU 0085F9FFh
WINDOW_STYLE EQU WS_CAPTION + WS_SYSMENU + WS_MINIMIZEBOX
FRAME_MS EQU 1000 / 60
MSG_PAINT EQU 0Fh
MSG_DESTROY EQU 2
MSG_ERASE EQU 14h
MSG_KEYDOWN EQU 100h
MSG_QUIT EQU 12h

.data
titleText BYTE "Golf",0
classText BYTE "GolfAssemblyWindow",0
gdiName BYTE "gdi32.dll",0
blitName BYTE "StretchDIBits",0
windowClass WNDCLASS <0, OFFSET WindowProc, 0, 0, 0, 0, 0, 0, 0, OFFSET classText>
windowBounds RECT <0,0,SCREEN_W,SCREEN_H>
; BITMAPINFOHEADER (BI_RGB, no palette for 32-bit pixels).
bitmapInfo DWORD 40, SCREEN_W, -SCREEN_H
           WORD 1,32
           DWORD 0,0,0,0,0,0

.data?
ballX SDWORD ?
ballY SDWORD ?
ballVX SDWORD ?
ballVY SDWORD ?
heights SDWORD 7 DUP (?)
groundY SDWORD (SEGMENTS+1) DUP (?)
normalX SDWORD SEGMENTS DUP (?)
normalY SDWORD SEGMENTS DUP (?)
pixels DWORD (SCREEN_W*SCREEN_H) DUP (?)
windowHandle DWORD ?
gdiModule DWORD ?
stretchDIBits DWORD ?
gameMessage MSGStruct <>
lastFrame DWORD ?

.code

; -----------------------------------------------------------------------
; FixedMul - signed Q12.20 product, rounded down.
; In: EAX and EDX are Q12.20 operands. Out: EAX is Q12.20.
; Clobbers: EAX, EDX, flags.
FixedMul PROC
    imul edx
    shrd eax, edx, FRACTION_BITS
    ret
FixedMul ENDP

; -----------------------------------------------------------------------
; VectorLength - floor(sqrt(x*x + y*y)) in the input scale.
; In: EAX=x, EDX=y. Out: EAX=length.
; Clobbers: EAX, ECX, EDX, flags.
VectorLength PROC USES ebx esi edi
    LOCAL sumLow:DWORD, sumHigh:DWORD
    mov ecx, edx
    imul eax
    mov sumLow, eax
    mov sumHigh, edx
    mov eax, ecx
    imul eax
    add sumLow, eax
    adc sumHigh, edx

    ; Try each result bit from high to low, retaining squares <= sum.
    xor edi, edi
    mov ebx, 40000000h
tryBit:
    mov esi, edi
    or esi, ebx
    mov eax, esi
    mul esi
    cmp edx, sumHigh
    ja nextBit
    jb keepBit
    cmp eax, sumLow
    ja nextBit
keepBit:
    mov edi, esi
nextBit:
    shr ebx, 1
    jnz tryBit
    mov eax, edi
    ret
VectorLength ENDP

; -----------------------------------------------------------------------
; ResetBall - Python Ball() initial center and zero speed.
; In: none. Out: ballX, ballY, ballVX and ballVY initialized.
; Clobbers: none.
ResetBall PROC
    mov ballX, 300*ONE
    mov ballY, 500*ONE
    mov ballVX, 0
    mov ballVY, 0
    ret
ResetBall ENDP

; -----------------------------------------------------------------------
; GenerateGround - sample heights, interpolate and cache unit normals.
; In: seeded Irvine32 RNG. Out: heights, groundY, normalX and normalY.
; Clobbers: EAX, ECX, EDX, flags.
GenerateGround PROC USES ebx esi edi
    LOCAL weight:DWORD

    ; Python: for _ in range(7), uniform height in [200,400).
    xor esi, esi
sampleHeight:
    mov eax, 200*ONE
    push esi
    call RandomRange
    pop esi
    add eax, 200*ONE
    mov heights[esi*4], eax
    inc esi
    cmp esi, LENGTHOF heights
    jb sampleHeight

    ; Python: j=0..9 for each span. fade(j/10)=j*j*(30-2*j)/1000.
    ; lerp(a,b,t) = a+(b-a)*fade(t), since fade(1-t)=1-fade(t).
    xor esi, esi
    xor edi, edi
interpolateSpan:
    xor ebx, ebx
interpolatePoint:
    mov eax, ebx
    imul eax, ebx
    mov ecx, 30
    sub ecx, ebx
    sub ecx, ebx
    imul ecx, eax
    mov eax, heights[esi*4+4]
    sub eax, heights[esi*4]
    imul ecx
    mov ecx, 1000
    idiv ecx
    add eax, heights[esi*4]
    mov groundY[edi*4], eax
    inc edi
    inc ebx
    cmp ebx, 10
    jb interpolatePoint
    inc esi
    cmp esi, 6
    jb interpolateSpan
    mov eax, heights[esi*4]
    mov groundY[edi*4], eax

    ; atan(20/d) yields the projection onto (d,20), up to sign.
    ; The projection is unchanged by that sign, and d=0 has a limit.
    xor esi, esi
cacheNormal:
    mov edi, groundY[esi*4]
    sub edi, groundY[esi*4+4]
    mov eax, edi
    mov edx, STEP_X*ONE
    call VectorLength
    mov weight, eax

    mov eax, edi
    mov ecx, ONE
    imul ecx
    idiv weight
    mov normalX[esi*4], eax
    mov eax, STEP_X*ONE
    imul ecx
    idiv weight
    mov normalY[esi*4], eax
    inc esi
    cmp esi, SEGMENTS
    jb cacheNormal
    ret
GenerateGround ENDP

; -----------------------------------------------------------------------
; ResolveCollision - snap to the segment and update both velocity axes.
; In: ESI=zero-based segment index from BallMove, live ball state.
; Out: ballY, ballVX and ballVY updated.
; Clobbers: EAX, ECX, EDX, flags.
ResolveCollision PROC USES ebx edi
    LOCAL verticalX:SDWORD, verticalY:SDWORD
    LOCAL parallelX:SDWORD, parallelY:SDWORD
    LOCAL slowdown:SDWORD

    ; Python: interpolate between ground[index-1] and ground[index].
    mov ecx, esi
    imul ecx, STEP_X*ONE
    neg ecx
    add ecx, ballX
    mov eax, groundY[esi*4+4]
    sub eax, groundY[esi*4]
    imul ecx
    mov ecx, STEP_X*ONE
    idiv ecx
    add eax, groundY[esi*4]
    mov ballY, eax

    ; Project velocity onto the precomputed unit normal.
    mov eax, ballVX
    mov edx, normalX[esi*4]
    call FixedMul
    mov ebx, eax
    mov eax, ballVY
    mov edx, normalY[esi*4]
    call FixedMul
    add ebx, eax
    mov eax, ebx
    mov edx, normalX[esi*4]
    call FixedMul
    mov verticalX, eax
    mov ecx, ballVX
    sub ecx, eax
    mov parallelX, ecx
    mov eax, ebx
    mov edx, normalY[esi*4]
    call FixedMul
    mov verticalY, eax
    mov ecx, ballVY
    sub ecx, eax
    mov parallelY, ecx

    ; Python: slow=min(2, length), then reduce X first.
    mov eax, parallelX
    mov edx, parallelY
    call VectorLength
    test eax, eax
    jz reflect
    mov edi, eax
    cmp eax, 2*ONE
    jbe storeSlow
    mov eax, 2*ONE
storeSlow:
    mov slowdown, eax
    imul parallelX
    idiv edi
    sub parallelX, eax

    ; Python's second denominator uses the already updated parallel X.
    mov eax, parallelX
    mov edx, parallelY
    call VectorLength
    test eax, eax
    jz reflect
    mov edi, eax
    mov eax, slowdown
    imul parallelY
    idiv edi
    sub parallelY, eax
reflect:
    ; Python: parallel - 0.5*vertical, independently on each axis.
    mov eax, verticalX
    sar eax, 1
    neg eax
    add eax, parallelX
    mov ballVX, eax
    mov eax, verticalY
    sar eax, 1
    neg eax
    add eax, parallelY
    mov ballVY, eax
    ret
ResolveCollision ENDP

; -----------------------------------------------------------------------
; BallMove - one Python ball_move step; caller handles a false result.
; In: ball state and terrain arrays. Out: EAX=1 in bounds, 0 out of bounds.
; Clobbers: EAX, ECX, EDX, flags.
BallMove PROC USES esi
    sub ballVY, 10*ONE            ; gravity / 60
    mov ecx, 60
    mov eax, ballVX
    cdq
    idiv ecx
    add ballX, eax
    mov eax, ballVY
    cdq
    idiv ecx
    add ballY, eax

    ; Python: return False if x < 0 or x >= 1200, before indexing.
    mov eax, ballX
    cmp eax, SCREEN_W*ONE
    jae outsideCourse            ; unsigned comparison also catches x < 0
    xor edx, edx
    mov ecx, STEP_X*ONE
    div ecx
    mov esi, eax
    mov eax, groundY[esi*4+4]
    cmp eax, ballY
    jle inBounds                 ; strict right-sample height test
    call ResolveCollision
inBounds:
    mov eax, 1
    ret
outsideCourse:
    xor eax, eax
    ret
BallMove ENDP

; -----------------------------------------------------------------------
; DrawSpan - paint one horizontal inclusive black run, clipped to view.
; In: EAX=first X, EDX=last X, ECX=screen Y. Out: framebuffer updated.
; Clobbers: EAX, ECX, EDX, flags.
DrawSpan PROC USES edi
    cmp ecx, SCREEN_H
    jae spanDone
    cmp edx, 0
    jl spanDone
    cmp eax, SCREEN_W
    jge spanDone
    test eax, eax
    jns clipRight
    xor eax, eax
clipRight:
    cmp edx, SCREEN_W-1
    jle writeSpan
    mov edx, SCREEN_W-1
writeSpan:
    imul edi, ecx, SCREEN_W
    add edi, eax
    lea edi, pixels[edi*4]
    sub edx, eax
    lea ecx, [edx+1]
    xor eax, eax
    cld
    rep stosd
spanDone:
    ret
DrawSpan ENDP

; -----------------------------------------------------------------------
; DrawGround - render all 60 five-pixel terrain segments.
; In: groundY, implicit X coordinates. Out: framebuffer updated.
; Clobbers: EAX, ECX, EDX, flags.
DrawGround PROC USES ebx esi edi
    LOCAL xPixel:SDWORD, yPixel:SDWORD, endX:SDWORD, endY:SDWORD
    LOCAL deltaY:SDWORD, stepY:SDWORD, lineError:SDWORD
    LOCAL steep:DWORD

    xor esi, esi
segmentLoop:
    ; Convert each endpoint to screen coordinates before rasterizing.
    mov eax, SCREEN_H*ONE
    sub eax, groundY[esi*4]
    shr eax, FRACTION_BITS
    mov yPixel, eax
    mov edx, SCREEN_H*ONE
    sub edx, groundY[esi*4+4]
    shr edx, FRACTION_BITS
    mov endY, edx
    sub edx, eax
    mov stepY, 1
    jns storeDelta
    neg edx
    mov stepY, -1
storeDelta:
    mov deltaY, edx
    mov steep, 0
    cmp edx, STEP_X
    jbe initLine
    mov steep, 1
initLine:
    imul eax, esi, STEP_X
    mov xPixel, eax
    add eax, STEP_X
    mov endX, eax
    mov lineError, 20
    sub lineError, edx

linePixel:
    ; Width 5 extends along the minor axis of the segment.
    cmp steep, 0
    je verticalWidth
    mov eax, xPixel
    lea edx, [eax+2]
    sub eax, 2
    mov ecx, yPixel
    call DrawSpan
    jmp advanceLine
verticalWidth:
    mov edi, yPixel
    sub edi, 2
    mov ebx, 5
widthLoop:
    mov eax, xPixel
    mov edx, eax
    mov ecx, edi
    call DrawSpan
    inc edi
    dec ebx
    jnz widthLoop

advanceLine:
    ; Bresenham advance. Both endpoints are drawn.
    mov eax, xPixel
    cmp eax, endX
    jne lineStep
    mov eax, endY
    cmp eax, yPixel
    je nextSegment
lineStep:
    mov eax, lineError
    add eax, eax
    mov edx, deltaY
    neg edx
    cmp eax, edx
    jle stepLineY
    mov edx, deltaY
    sub lineError, edx
    inc xPixel
stepLineY:
    cmp eax, STEP_X
    jge linePixel
    add lineError, STEP_X
    mov edx, stepY
    add yPixel, edx
    jmp linePixel
nextSegment:
    inc esi
    cmp esi, SEGMENTS
    jb segmentLoop
    ret
DrawGround ENDP

; -----------------------------------------------------------------------
; DrawBall - fill a black disk of radius 10 at the ball center.
; In: ballX and ballY. Out: framebuffer updated.
; Clobbers: EAX, ECX, EDX, flags.
DrawBall PROC USES ebx esi edi
    mov edi, ballX
    sar edi, FRACTION_BITS
    mov esi, SCREEN_H*ONE
    sub esi, ballY
    ; Signed truncation matches int(screenY) when above the window.
    jns ballScreenY
    add esi, ONE-1
ballScreenY:
    sar esi, FRACTION_BITS
    mov ebx, -10
diskRow:
    mov eax, ebx
    imul eax, ebx
    mov edx, 100
    sub edx, eax
    ; Find the widest span whose endpoints are within radius squared.
    mov eax, 10
diskWidth:
    mov ecx, eax
    imul ecx, ecx
    cmp ecx, edx
    jbe paintDiskRow
    dec eax
    jmp diskWidth
paintDiskRow:
    lea edx, [edi+eax]
    neg eax
    add eax, edi
    lea ecx, [esi+ebx]
    call DrawSpan
    inc ebx
    cmp ebx, 10
    jle diskRow
    ret
DrawBall ENDP

; -----------------------------------------------------------------------
; RenderFrame - clear to sky blue, draw terrain, then draw the ball.
; In: terrain and ball state. Out: complete framebuffer.
; Clobbers: EAX, ECX, EDX, flags.
RenderFrame PROC USES edi
    cld
    mov edi, OFFSET pixels
    mov ecx, LENGTHOF pixels
    mov eax, SKY_PIXEL
    rep stosd
    call DrawGround
    call DrawBall
    ret
RenderFrame ENDP

; -----------------------------------------------------------------------
; WindowProc - map Win32 events to Pygame close, Space and screen update.
; In: Win32 HWND, message ID, WPARAM and LPARAM. Out: LRESULT in EAX.
; Clobbers: EAX, ECX, EDX, flags.
WindowProc PROC hwnd:DWORD, messageId:DWORD, argW:DWORD, argL:DWORD
    LOCAL paintData[64]:BYTE
    cmp messageId, MSG_KEYDOWN
    jne handlePaint
    cmp argW, VK_SPACE
    jne defaultMessage
    test argL, 40000000h          ; ignore OS autorepeat, as Pygame defaults to
    jnz handled
    call ResetBall
    call GenerateGround
    jmp handled

handlePaint:
    cmp messageId, MSG_PAINT
    jne handleErase
    invoke BeginPaint, hwnd, ADDR paintData
    ; StretchDIBits uses STDCALL. Resolve from GDI32 at runtime so the
    ; lab's specified three import libraries remain sufficient.
    push 00CC0020h               ; SRCCOPY
    push 0                       ; DIB_RGB_COLORS
    push OFFSET bitmapInfo
    push OFFSET pixels
    push SCREEN_H
    push SCREEN_W
    push 0
    push 0
    push SCREEN_H
    push SCREEN_W
    push 0
    push 0
    push eax                     ; paint HDC
    call stretchDIBits
    invoke EndPaint, hwnd, ADDR paintData
    jmp handled

handleErase:
    cmp messageId, MSG_ERASE
    jne handleClose
    mov eax, 1                   ; the complete DIB replaces the background
    ret
handleClose:
    cmp messageId, WM_CLOSE
    jne handleDestroy
    invoke DestroyWindow, hwnd
    jmp handled
handleDestroy:
    cmp messageId, MSG_DESTROY
    jne defaultMessage
    invoke PostQuitMessage, 0
handled:
    xor eax, eax
    ret
defaultMessage:
    invoke DefWindowProcA, hwnd, messageId, argW, argL
    ret
WindowProc ENDP

; -----------------------------------------------------------------------
; InitWindow - load the blitter and create a fixed-size Golf client area.
; In: program resources and initial framebuffer. Out: EAX=HWND or zero.
; Clobbers: EAX, ECX, EDX, flags.
InitWindow PROC
    invoke LoadLibraryA, OFFSET gdiName
    mov gdiModule, eax
    test eax, eax
    jz initDone
    invoke GetProcAddress, eax, OFFSET blitName
    mov stretchDIBits, eax
    test eax, eax
    jz initDone
    invoke GetModuleHandleA, 0
    mov windowClass.hInstance, eax
    invoke LoadCursorA, 0, IDC_ARROW
    mov windowClass.hCursor, eax
    invoke RegisterClassA, ADDR windowClass
    test eax, eax
    jz initDone
    invoke AdjustWindowRect, ADDR windowBounds, WINDOW_STYLE, 0
    test eax, eax
    jz initDone
    mov ecx, windowBounds.right
    sub ecx, windowBounds.left
    mov edx, windowBounds.bottom
    sub edx, windowBounds.top
    invoke CreateWindowExA, 0, OFFSET classText, OFFSET titleText, WINDOW_STYLE,
                           CW_USEDEFAULT, CW_USEDEFAULT, ecx, edx, 0, 0,
                           windowClass.hInstance, 0
initDone:
    ret
InitWindow ENDP

; -----------------------------------------------------------------------
; start - initialize and run the event, physics, render and display loop.
; In: Win32 process entry. Out: exits with code 0 on close, 1 on failure.
; Clobbers: EAX, ECX, EDX, flags; does not return.
start PROC
    call Randomize
    call ResetBall
    call GenerateGround
    call RenderFrame
    call InitWindow
    mov windowHandle, eax
    test eax, eax
    jz startupFailed
    invoke ShowWindow, windowHandle, SW_SHOW
    invoke GetTickCount
    mov lastFrame, eax

frameLoop:
    ; Python: drain pygame.event.get() before advancing the simulation.
    invoke PeekMessageA, OFFSET gameMessage, 0, 0, 0, 1
    test eax, eax
    jz simulate
    cmp gameMessage.msgMessage, MSG_QUIT
    je gameDone
    invoke DispatchMessageA, OFFSET gameMessage
    jmp frameLoop

simulate:
    call BallMove
    test eax, eax
    jnz render
    call ResetBall               ; only the ball is reset out of bounds
render:
    call RenderFrame
    ; Python tick(60): wait only for the remaining frame interval.
waitFrame:
    invoke GetTickCount
    mov ecx, eax
    sub ecx, lastFrame
    cmp ecx, FRAME_MS
    jae present
    invoke Sleep, 1
    jmp waitFrame
present:
    mov lastFrame, eax
    invoke InvalidateRect, windowHandle, 0, 0
    invoke UpdateWindow, windowHandle
    jmp frameLoop

gameDone:
    invoke FreeLibrary, gdiModule
    exit
startupFailed:
    invoke ExitProcess, 1
start ENDP

END start

