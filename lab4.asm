; Golf test-game port. MASM 6.11 / Irvine32 / Win32 DIB framebuffer.
; Controls: arrows aim, hold/release SPACE to charge/shoot, R restarts.
; Coordinates and physics use REAL4 to follow golf_test.py closely.

INCLUDE Irvine32.inc
INCLUDE GraphWin.inc

includelib WinMM.lib

mciSendStringA PROTO STDCALL,lpstrCommand:PTR BYTE,lpstrReturnString:PTR BYTE,uReturnLength:DWORD,hwndCallback:DWORD
PlaySound PROTO :PTR BYTE,:DWORD,:DWORD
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
SEGMENTS EQU 60
FPS_MS EQU 16
MSG_PAINT EQU 0Fh
MSG_DESTROY EQU 2
MSG_ERASE EQU 14h
MSG_KEYDOWN EQU 100h
MSG_KEYUP EQU 101h
MSG_QUIT EQU 12h
MSG_CLOSE EQU 10h
STATE_AIMING EQU 0
STATE_CHARGING EQU 1
STATE_MOVING EQU 2
STATE_WIN EQU 3
STATE_LOSE EQU 4
COLOR_BLACK EQU 00000000h
COLOR_WHITE EQU 00FFFFFFh
COLOR_SKY EQU 0085F9FFh
COLOR_DARKGREEN EQU 0019822Dh
COLOR_GREEN EQU 0028BE46h
COLOR_RED EQU 00E63232h
COLOR_BLUE EQU 003278EBh
COLOR_YELLOW EQU 00FAD228h
COLOR_ORANGE EQU 00F5821Eh
COLOR_GRAY EQU 008C96A0h
COLOR_CLOUDSHADE EQU 00E8F4F8h
SND_SYNC     EQU 00000000h
SND_ASYNC    EQU 00000001h
SND_LOOP     EQU 00000008h
SND_FILENAME EQU 00020000h

.data
titleText BYTE "Golf - golf_test.asm",0
initFailure BYTE "The game window could not be created.",0
classText BYTE "GolfAssemblyWindow2",0
gdiName BYTE "gdi32.dll",0
blitName BYTE "StretchDIBits",0
windowClass WNDCLASS <0,OFFSET WindowProc,0,0,0,0,0,0,0,OFFSET classText>
windowBounds RECT <0,0,SCREEN_W,SCREEN_H>
bitmapInfo DWORD 40,SCREEN_W,-SCREEN_H
           WORD 1,32
           DWORD 0,0,0,0,0,0

gravity REAL4 -1500.0
ballRadius REAL4 10.0
greenDecel REAL4 750.0
groundDecel REAL4 500.0
bounceDecel REAL4 1.0
holeX REAL4 900.0
holeDepth REAL4 72.0
holeRestSpeed REAL4 8.0
holeRestitution REAL4 0.58
wallRestitution REAL4 0.35
one REAL4 1.0
zero REAL4 0.0
half REAL4 0.5
timeStep REAL4 0.0041666667
windStep REAL4 0.0041666667
powerStep REAL4 2.3333333
tenFloat REAL4 10.0
c3 REAL4 3.0
c20 REAL4 20.0
c45 REAL4 45.0
c80 REAL4 80.0
c100 REAL4 100.0
c400 REAL4 400.0
c580 REAL4 580.0
c600 REAL4 600.0
c800 REAL4 800.0
c1000 REAL4 1000.0
c1190 REAL4 1190.0
c1320 REAL4 1320.0
c2000 REAL4 2000.0
cNeg35 REAL4 -35.0
cNeg120 REAL4 -120.0
c160 REAL4 160.0
c24 REAL4 24.0
c18 REAL4 18.0
c7 REAL4 7.0
c65 REAL4 65.0
c9 REAL4 9.0
c150 REAL4 150.0
c16 REAL4 16.0
c14 REAL4 14.0
c11 REAL4 11.0
c4 REAL4 4.0
c5 REAL4 5.0
c28 REAL4 28.0
c74 REAL4 74.0
c72 REAL4 72.0
c40 REAL4 40.0
c2 REAL4 2.0
c1 REAL4 1.0
minusOne REAL4 -1.0
c002 REAL4 0.02
c052 REAL4 0.52
c072 REAL4 0.72
c08 REAL4 0.8
c09 REAL4 0.9
c6875 REAL4 0.6875
c15 REAL4 1.5
floatTemp REAL4 ?
floatTemp2 REAL4 ?
floatTemp3 REAL4 ?
intTemp SDWORD ?
heights REAL4 7 DUP(?)
groundY REAL4 61 DUP(?)
normalX REAL4 60 DUP(?)
normalY REAL4 60 DUP(?)
ballX REAL4 ?
ballY REAL4 ?
ballVX REAL4 ?
ballVY REAL4 ?
lastSafeX REAL4 ?
lastSafeY REAL4 ?
holeY REAL4 ?
windAx REAL4 ?
gameState DWORD ?
keyValue DWORD ?
shotsLeft DWORD ?
aimIndex DWORD ?
power REAL4 ?
powerDir REAL4 ?
settledSteps DWORD ?
inHole DWORD ?
holeBounces DWORD ?
cloudX REAL4 180.0,520.0,860.0,1120.0
cloudY SDWORD 95,145,85,135
cloudSpeed REAL4 1.10,0.75,1.20,0.85
cloudScale REAL4 1.25,0.90,1.35,1.00
dirX REAL4 0.9659,1.0,0.9903,0.9659,0.9205,0.8660,0.7880,0.7071
      REAL4 0.6018,0.5000,0.3746,0.2079,0.0,-0.2079,-0.3746,-0.5000
      REAL4 -0.6018,-0.7071,-0.7880,-0.8660,-0.9205,-0.9659,-1.0,-0.9659
dirY REAL4 -0.2588,0.0,0.1392,0.2588,0.3907,0.5000,0.6157,0.7071
      REAL4 0.7986,0.8660,0.9272,0.9781,1.0,0.9781,0.9272,0.8660
      REAL4 0.7986,0.7071,0.6157,0.5000,0.3907,0.2588,0.0,-0.2588

; Shared primitive arguments. Rects are clipped by DrawRect.
rx SDWORD ?
ry SDWORD ?
rw SDWORD ?
rh SDWORD ?
rc DWORD ?
circleX SDWORD ?
circleY SDWORD ?
circleR SDWORD ?
circleColor DWORD ?
lx1 SDWORD ?
ly1 SDWORD ?
lx2 SDWORD ?
ly2 SDWORD ?
lc DWORD ?
windowHandle DWORD ?
gdiModule DWORD ?
stretchDIBits DWORD ?
gameMessage MSGStruct <>
lastFrame DWORD ?
pixels DWORD (SCREEN_W*SCREEN_H) DUP(?)

hitFile     BYTE "sounds\hit.wav",0
bounceFile  BYTE "sounds\bounce.wav",0
gameoverFile BYTE "sounds\gameover.wav",0
holeFile    BYTE "sounds\win.wav",0
openBGM BYTE 'open "sounds\bgm.wav" type mpegvideo alias bgm',0
playBGM BYTE 'play bgm repeat',0
stopBGM BYTE 'stop bgm',0
closeBGM BYTE 'close bgm',0
SND_ASYNC    EQU 00000001h
SND_LOOP     EQU 00000008h
SND_FILENAME EQU 00020000h
SND_NODEFAULT EQU 00000002h

.code

; ---------- pixel primitives ----------
DrawRect PROC USES eax ebx ecx edx edi
    LOCAL x0:SDWORD, y0:SDWORD, x1:SDWORD, y1:SDWORD, row:SDWORD
    mov eax,rx
    mov x0,eax
    mov eax,ry
    mov y0,eax
    mov eax,rx
    add eax,rw
    mov x1,eax
    mov eax,ry
    add eax,rh
    mov y1,eax
    cmp x0,0
    jge rectClipLeft
    mov x0,0
rectClipLeft:
    cmp y0,0
    jge rectClipTop
    mov y0,0
rectClipTop:
    cmp x1,SCREEN_W
    jle rectClipRight
    mov x1,SCREEN_W
rectClipRight:
    cmp y1,SCREEN_H
    jle rectRows
    mov y1,SCREEN_H
rectRows:
    mov eax,x0
    cmp eax,x1
    jge rectDone
    mov eax,y0
    mov row,eax
rectRow:
    mov eax,row
    cmp eax,y1
    jge rectDone
    imul edi,eax,SCREEN_W
    add edi,x0
    lea edi,pixels[edi*4]
    mov ecx,x1
    sub ecx,x0
    mov eax,rc
    cld
    rep stosd
    inc row
    jmp rectRow
rectDone:
    ret
DrawRect ENDP

DrawLine PROC USES eax ebx ecx edx esi edi
    LOCAL absDx:SDWORD, absDy:SDWORD, sx:SDWORD, sy:SDWORD, err:SDWORD, e2:SDWORD
    LOCAL xNow:SDWORD, yNow:SDWORD
    mov eax,lx1
    mov xNow,eax
    mov eax,ly1
    mov yNow,eax
    mov eax,lx2
    sub eax,lx1
    mov absDx,eax
    mov sx,1
    test eax,eax
    jns lineDxReady
    neg eax
    mov absDx,eax
    mov sx,-1
lineDxReady:
    mov eax,ly2
    sub eax,ly1
    mov absDy,eax
    mov sy,1
    test eax,eax
    jns lineDyReady
    neg eax
    mov absDy,eax
    mov sy,-1
lineDyReady:
    mov eax,absDx
    sub eax,absDy
    mov err,eax
lineLoop:
    mov eax,xNow
    mov rx,eax
    mov eax,yNow
    mov ry,eax
    mov rw,1
    mov rh,1
    mov eax,lc
    mov rc,eax
    call DrawRect
    mov eax,xNow
    cmp eax,lx2
    jne lineAdvance
    mov eax,yNow
    cmp eax,ly2
    je lineDone
lineAdvance:
    mov eax,err
    add eax,eax
    mov e2,eax
    mov edx,absDy
    neg edx
    cmp eax,edx
    jle lineStepY
    mov eax,absDy
    sub err,eax
    mov eax,xNow
    add eax,sx
    mov xNow,eax
lineStepY:
    mov eax,e2
    cmp eax,absDx
    jge lineLoop
    mov eax,absDx
    add err,eax
    mov eax,yNow
    add eax,sy
    mov yNow,eax
    jmp lineLoop
lineDone:
    ret
DrawLine ENDP

DrawCircle PROC USES eax ebx ecx edx esi edi
    LOCAL row:SDWORD, widthNow:SDWORD, dy2:SDWORD, r2:SDWORD
    mov eax,circleR
    imul eax,eax
    mov r2,eax
    mov eax,circleR
    neg eax
    mov row,eax
circleRow:
    mov eax,row
    cmp eax,circleR
    jg circleDone
    imul eax,eax
    mov dy2,eax
    mov eax,circleR
circleWidth:
    mov ecx,eax
    imul ecx,ecx
    add ecx,dy2
    cmp ecx,r2
    jle circlePaint
    dec eax
    jmp circleWidth
circlePaint:
    mov widthNow,eax
    mov eax,circleX
    sub eax,widthNow
    mov rx,eax
    mov eax,circleY
    add eax,row
    mov ry,eax
    mov eax,widthNow
    add eax,eax
    inc eax
    mov rw,eax
    mov rh,1
    mov eax,circleColor
    mov rc,eax
    call DrawRect
    inc row
    jmp circleRow
circleDone:
    ret
DrawCircle ENDP

; ---------- terrain and reset ----------
GenerateGround PROC USES ebx esi edi
    LOCAL span:DWORD, j:DWORD, t:REAL4, fade:REAL4, delta:REAL4, dY:REAL4, len:REAL4
    xor esi,esi
genHeights:
    mov eax,180
    call RandomRange
    add eax,170
    mov intTemp,eax
    fild intTemp
    fstp heights[esi*4]
    inc esi
    cmp esi,7
    jb genHeights
    fld heights[16]
    fstp heights[20]
    fld heights[16]
    fstp holeY
    mov span,0
    mov edi,0
genSpan:
    mov j,0
genPoint:
    ; t=j/10, f=t*t*(3-2*t), y=a+(b-a)*f
    fild j
    fdiv REAL4 PTR [tenFloat]
    fst t
    fld t
    fmul st(0),st(0)
    fld c3
    fld t
    fadd st(0),st(0)
    fsubp st(1),st(0)       ; 3-2t
    fmulp st(1),st(0)       ; t^2*(3-2t)
    fstp fade
    fstp st(0)               ; discard t left below the fade result
    mov eax,span
    fld heights[eax*4+4]
    fsub heights[eax*4]
    fmul fade
    fadd heights[eax*4]
    fstp groundY[edi*4]
    inc edi
    inc j
    cmp j,10
    jb genPoint
    inc span
    cmp span,6
    jb genSpan
    fld heights[24]
    fstp groundY[240]
    xor esi,esi
normalLoop:
    fld groundY[esi*4+4]
    fsub groundY[esi*4]
    fstp dY
    fld dY
    fmul st(0),st(0)
    fld c400
    faddp st(1),st(0)
    fsqrt
    fstp len
    fld dY
    fchs
    fdiv len
    fstp normalX[esi*4]
    fld c20
    fdiv len
    fstp normalY[esi*4]
    inc esi
    cmp esi,60
    jb normalLoop
    ret
GenerateGround ENDP

ResetBall PROC
    fld c160
    fstp ballX
    mov ballVX,0
    mov ballVY,0
    mov settledSteps,0
    mov inHole,0
    mov holeBounces,0
    ; interpolate ground at x=160: segment 8, exactly its first sample
    fld ballRadius
    fdiv normalY[32]
    fadd groundY[32]
    fstp ballY
    ret
ResetBall ENDP

RandomWind PROC
    mov eax,201
    call RandomRange
    sub eax,100
    mov intTemp,eax
    fild intTemp
    fstp windAx
    ret
RandomWind ENDP

ResetLevel PROC
    call GenerateGround
    call ResetBall
    call RandomWind
    mov shotsLeft,5
    mov aimIndex,7
    mov power,0
    fld one
    fstp powerDir
    mov gameState,STATE_AIMING
    fld ballX
    fstp lastSafeX
    fld ballY
    fstp lastSafeY
    ret
ResetLevel ENDP

; ---------- fixed frame physics ----------
BallPhysics PROC USES ebx esi edi
    LOCAL stepIndex:DWORD, segmentIndex:DWORD, surf:REAL4, nx:REAL4, ny:REAL4
    LOCAL tx:REAL4, ty:REAL4, dist:REAL4, pen:REAL4, vn:REAL4, vt:REAL4
    LOCAL decel:REAL4, speed:REAL4, tangent:REAL4, prevY:REAL4
    LOCAL leftWall:REAL4, rightWall:REAL4, floorY:REAL4
    mov stepIndex,0
physicsStep:
    fld ballY
    fstp prevY
    fld gravity
    fmul timeStep
    fadd ballVY
    fstp ballVY
    fld windAx
    fmul timeStep
    fadd ballVX
    fstp ballVX
    fld ballVX
    fmul timeStep
    fadd ballX
    fstp ballX
    fld ballVY
    fmul timeStep
    fadd ballY
    fstp ballY
    fld ballX
    fcom zero
    fstsw ax
    sahf
    fstp st(0)
    jbe physicsOut
    fld ballX
    fcom c1190
    fstsw ax
    sahf
    fstp st(0)
    jae physicsOut

    cmp inHole,0
    jne inHolePhysics
    ; enter when the falling ball bottom crosses the green lip, inside the opening.
    fld prevY
    fcom holeY
    fstsw ax
    sahf
    fstp st(0)
    jb terrainPhysics
    fld holeY
    fadd ballRadius
    fld ballY
    fcompp
    fstsw ax
    sahf
    ja terrainPhysics
    fld ballVY
    fcom zero
    fstsw ax
    sahf
    fstp st(0)
    jae terrainPhysics
    fld ballX
    fsub holeX
    fabs
    fcom c5
    fstsw ax
    sahf
    fstp st(0)
    ja terrainPhysics
    mov inHole,1
    mov settledSteps,0

inHolePhysics:
    ; narrow side walls: centers stay within holeX +/- 3 px.
    fld holeX
    fsub c3
    fstp leftWall
    fld holeX
    fadd c3
    fstp rightWall
    fld ballX
    fcom leftWall
    fstsw ax
    sahf
    fstp st(0)
    jae wallRight
    fld leftWall
    fstp ballX
    fld ballVX
    fcom zero
    fstsw ax
    sahf
    fstp st(0)
    jae wallRight
    fld ballVX
    fchs
    fmul wallRestitution
    fstp ballVX
wallRight:
    fld ballX
    fcom rightWall
    fstsw ax
    sahf
    fstp st(0)
    jbe holeFloor
    fld rightWall
    fstp ballX
    fld ballVX
    fcom zero
    fstsw ax
    sahf
    fstp st(0)
    jbe holeFloor
    fld ballVX
    fchs
    fmul wallRestitution
    fstp ballVX
holeFloor:
    fld holeY
    fsub holeDepth
    fadd ballRadius
    fstp floorY
    fld ballY
    fcom floorY
    fstsw ax
    sahf
    fstp st(0)
    jae physicsNext
    fld floorY
    fstp ballY
    fld ballVY
    fcom zero
    fstsw ax
    sahf
    fstp st(0)
    jae physicsNext
    fld ballVY
    fchs
    fmul holeRestitution
    fstp ballVY
    fld ballVX
    fmul c072
    fstp ballVX
    inc holeBounces
    cmp holeBounces,2
    jb physicsNext
    fld ballVX
    fabs
    fcom holeRestSpeed
    fstsw ax
    sahf
    fstp st(0)
    ja physicsNext
    fld ballVY
    fabs
    fcom holeRestSpeed
    fstsw ax
    sahf
    fstp st(0)
    ja physicsNext
    mov ballVX,0
    mov ballVY,0
    mov eax,3
    ret

terrainPhysics:
    ; segment index = floor(x/20), clamped to 0..59
    fld ballX
    fdiv c20
    fistp intTemp
    mov eax,intTemp
    cmp eax,0
    jge segCheckHigh
    xor eax,eax
segCheckHigh:
    cmp eax,59
    jle segStore
    mov eax,59
segStore:
    mov segmentIndex,eax
    ; surface interpolation
    fld ballX
    mov eax,segmentIndex
    imul eax,20
    mov intTemp,eax
    fild intTemp
    fsubp st(1),st(0)
    fdiv c20
    fstp floatTemp
    mov eax,segmentIndex
    fld groundY[eax*4+4]
    fsub groundY[eax*4]
    fmul floatTemp
    fadd groundY[eax*4]
    fstp surf
    fld normalX[eax*4]
    fstp nx
    fld normalY[eax*4]
    fstp ny
    ; tangent = (ny, -nx)
    fld nx
    fchs
    fstp ty
    ; signed distance = (ballY-surface)*ny
    fld ballY
    fsub surf
    fmul ny
    fst dist
    fcom ballRadius
    fstsw ax
    sahf
    fstp st(0)
    jae settleCheck
    ; position correction along normal
    fld ballRadius
    fsub dist
    fstp pen
    fld pen
    fmul nx
    fadd ballX
    fstp ballX
    fld pen
    fmul ny
    fadd ballY
    fstp ballY
    ; vn = velocity dot normal
    fld ballVX
    fmul nx
    fld ballVY
    fmul ny
    faddp st(1),st(0)
    fst vn
    fcom zero
    fstsw ax
    sahf
    fstp st(0)
    jae settleCheck
    ; vt = velocity dot tangent
    fld ballVX
    fmul ny
    fld ballVY
    fmul ty
    faddp st(1),st(0)
    fstp vt
    fld ballX
    fcom c800
    fstsw ax
    sahf
    fstp st(0)
    jb useGroundFriction
    fld ballX
    fcom c1000
    fstsw ax
    sahf
    fstp st(0)
    ja useGroundFriction
    fld greenDecel
    jmp frictionChosen
useGroundFriction:
    fld groundDecel
frictionChosen:
    fmul timeStep
    fstp decel
    fld vt
    fabs
    fcom decel
    fstsw ax
    sahf
    fstp st(0)
    jae subtractDecel
    fldz
    fstp vt
    jmp normalBounce
subtractDecel:
    fld vt
    fcom zero
    fstsw ax
    sahf
    fstp st(0)
    jb decelNeg
    fld vt
    fsub decel
    fstp vt
    jmp normalBounce
decelNeg:
    fld vt
    fadd decel
    fstp vt
normalBounce:
    fld vn
    fchs
    fmul c052
    fstp floatTemp2
    fld vn
    fcom cNeg35
    fstsw ax
    sahf
    fstp st(0)
    jb bounceUse
    fldz
    fstp floatTemp2
bounceUse:
    fld vt
    fmul ny
    fld floatTemp2
    fmul nx
    faddp st(1),st(0)
    fstp ballVX
    ;
    fld ballVX
    fmul bounceDecel
    fstp ballVX
    ;
    fld vt
    fmul ty
    fld floatTemp2
    fmul ny
    faddp st(1),st(0)
    fstp ballVY
    call PlayStop
    call PlayBounceSound
settleCheck:
    ; sleeping criterion mirrors golf_test.py (12 substeps, low speed and contact).
    fld ballY
    fsub surf
    fmul ny
    fsub ballRadius
    fabs
    fcom c002
    fstsw ax
    sahf
    fstp st(0)
    ja clearSettle
    fld ballVX
    fmul nx
    fld ballVY
    fmul ny
    faddp st(1),st(0)
    fabs
    fcom half
    fstsw ax
    sahf
    fstp st(0)
    ja clearSettle
    fld ballVX
    fmul ballVX
    fld ballVY
    fmul ballVY
    faddp st(1),st(0)
    fcom c45
    fstsw ax
    sahf
    fstp st(0)
    jae clearSettle
    inc settledSteps
    cmp settledSteps,12
    jb physicsNext
    mov ballVX,0
    mov ballVY,0
    mov eax,2
    ret
clearSettle:
    mov settledSteps,0
physicsNext:
    inc stepIndex
    cmp stepIndex,4
    jae physicsStillMoving
    jmp physicsStep
physicsStillMoving:
    xor eax,eax
    ret
physicsOut:
    mov settledSteps,0
    mov eax,1
    ret
BallPhysics ENDP

; ---------- drawing ----------
DrawClouds PROC USES esi edi
    LOCAL i:DWORD, x:SDWORD, y:SDWORD, r:SDWORD, off:SDWORD
    mov i,0
cloudLoop:
    mov eax,i
    fld cloudX[eax*4]
    fistp intTemp
    mov x,eax
    mov eax,intTemp
    mov x,eax
    mov eax,i
    mov eax,cloudY[eax*4]
    mov y,eax
    mov eax,i
    fld cloudScale[eax*4]
    fmul c24
    fistp intTemp
    mov r,eax
    mov eax,intTemp
    mov r,eax
    mov eax,i
    fld cloudScale[eax*4]
    fmul c20
    fistp intTemp
    mov eax,intTemp
    mov off,eax
    ; three shade puffs then three white puffs
    mov eax,x
    sub eax,off
    mov circleX,eax
    mov eax,y
    add eax,7
    mov circleY,eax
    mov eax,i
    fld cloudScale[eax*4]
    fmul c18
    fistp intTemp
    mov eax,intTemp
    mov circleR,eax
    mov circleColor,COLOR_CLOUDSHADE
    call DrawCircle
    mov eax,x
    add eax,off
    mov circleX,eax
    call DrawCircle
    mov eax,x
    mov circleX,eax
    mov eax,i
    fld cloudScale[eax*4]
    fmul c24
    fistp intTemp
    mov eax,intTemp
    mov circleR,eax
    call DrawCircle
    mov circleColor,COLOR_WHITE
    mov eax,y
    mov circleY,eax
    mov eax,i
    fld cloudScale[eax*4]
    fmul c18
    fistp intTemp
    mov eax,intTemp
    mov circleR,eax
    mov eax,x
    sub eax,off
    mov circleX,eax
    call DrawCircle
    mov eax,x
    add eax,off
    mov circleX,eax
    call DrawCircle
    mov eax,x
    mov circleX,eax
    mov eax,i
    fld cloudScale[eax*4]
    fmul c24
    fistp intTemp
    mov eax,intTemp
    mov circleR,eax
    call DrawCircle
    inc i
    cmp i,4
    jb cloudLoop
    ret
DrawClouds ENDP

DrawGroundHole PROC USES eax ebx ecx edx esi edi
    LOCAL x:DWORD, y:SDWORD, prevY:SDWORD
    LOCAL flagTop:SDWORD, flagRow:DWORD, flagSpan:DWORD
    mov x,0
    mov prevY,0
groundColumn:
    ; interpolate a ground sample for every screen x.
    mov eax,x
    xor edx,edx
    mov ecx,20
    div ecx
    mov esi,eax
    cmp esi,59
    jbe groundSegOK
    mov esi,59
groundSegOK:
    mov eax,x
    mov edx,0
    mov ecx,20
    div ecx
    mov intTemp,edx
    fild intTemp
    fdiv c20
    fstp floatTemp
    fld groundY[esi*4+4]
    fsub groundY[esi*4]
    fmul floatTemp
    fadd groundY[esi*4]
    fchs
    fadd c600
    fistp intTemp
    mov eax,intTemp
    mov y,eax
    mov eax,x
    mov rx,eax
    mov eax,y
    mov ry,eax
    mov rw,1
    mov eax,600
    sub eax,y
    mov rh,eax
    mov rc,COLOR_DARKGREEN
    call DrawRect
    ; five-pixel terrain stroke in the same color bands as Python.
    mov eax,x
    cmp eax,800
    jb groundStrokeBlack
    cmp eax,1000
    jae groundStrokeBlack
    mov rc,COLOR_GREEN
    jmp groundStrokeDraw
groundStrokeBlack:
    mov rc,COLOR_BLACK
groundStrokeDraw:
    mov eax,x
    mov rx,eax
    mov eax,y
    sub eax,2
    mov ry,eax
    mov rw,1
    mov rh,5
    call DrawRect
    inc x
    cmp x,1200
    jb groundColumn
    ; hole shaft: rectangle from hy-2 through hy+59, matching Pygame.
    mov rx,887
    fld holeY
    fchs
    fadd c600
    fistp intTemp
    mov eax,intTemp
    mov ry,eax
    sub ry,2
    mov rw,26
    mov rh,61
    mov rc,COLOR_BLACK
    call DrawRect
    ; rounded bowl: circle center hy+59, radius 13, so its bottom is hy+72.
    mov circleX,900
    mov eax,intTemp
    add eax,59
    mov circleY,eax
    mov circleR,13
    mov circleColor,COLOR_BLACK
    call DrawCircle
    ; flag pole and triangular flag (approximated with line strokes)
    mov lx1,917
    fld holeY
    fchs
    fadd c600
    fistp intTemp
    mov eax,intTemp
    mov ly1,eax
    sub ly1,65
    mov lx2,917
    fld holeY
    fchs
    fadd c600
    fistp intTemp
    mov eax,intTemp
    mov ly2,eax
    mov lc,COLOR_WHITE
    call DrawLine
    ; Fill the triangular flag with horizontal spans between its three vertices.
    mov eax,ly1
    mov flagTop,eax
    mov flagRow,0
flagFillLoop:
    mov eax,flagRow
    cmp eax,11
    ja flagLowerHalf
    imul eax,28
    xor edx,edx
    mov ecx,11
    div ecx
    mov flagSpan,eax
    jmp flagFillSpan
flagLowerHalf:
    mov eax,22
    sub eax,flagRow
    imul eax,28
    xor edx,edx
    mov ecx,11
    div ecx
    mov flagSpan,eax
flagFillSpan:
    mov rx,917
    mov eax,flagTop
    add eax,flagRow
    mov ry,eax
    mov eax,flagSpan
    inc eax
    mov rw,eax
    mov rh,1
    mov rc,COLOR_RED
    call DrawRect
    inc flagRow
    cmp flagRow,23
    jb flagFillLoop
    mov lx1,917
    mov eax,ly1
    mov ly1,eax
    mov lx2,945
    mov eax,ly1
    add eax,11
    mov ly2,eax
    mov lc,COLOR_RED
    call DrawLine
    mov lx1,945
    mov eax,ly2
    mov ly1,eax
    mov lx2,917
    mov eax,ly1
    add eax,11
    mov ly2,eax
    call DrawLine
    ret
DrawGroundHole ENDP

DrawBall PROC
    fld ballX
    fistp intTemp
    mov eax,intTemp
    mov circleX,eax
    fld ballY
    fchs
    fadd c600
    fistp intTemp
    mov eax,intTemp
    mov circleY,eax
    mov circleR,10
    mov circleColor,COLOR_BLACK
    call DrawCircle
    mov circleR,8
    mov circleColor,COLOR_WHITE
    call DrawCircle
    ret
DrawBall ENDP

DrawAim PROC
    LOCAL ex:SDWORD, ey:SDWORD, idx:DWORD, lineLength:SDWORD, colorNow:DWORD
    mov eax,aimIndex
    mov idx,eax
    fld ballX
    fistp intTemp
    mov lx1,eax
    mov eax,intTemp
    mov lx1,eax
    fld ballY
    fchs
    fadd c600
    fistp intTemp
    mov eax,intTemp
    mov ly1,eax
    mov eax,65
    cmp gameState,STATE_CHARGING
    jne aimLenReady
    fld power
    fmul c09
    fadd c45
    fistp intTemp
    mov eax,intTemp
aimLenReady:
    mov lineLength,eax
    mov eax,idx
    fld dirX[eax*4]
    fimul lineLength
    fistp intTemp
    mov eax,lx1
    add eax,intTemp
    mov lx2,eax
    mov eax,idx
    fld dirY[eax*4]
    fimul lineLength
    fistp intTemp
    mov eax,ly1
    sub eax,intTemp
    mov ly2,eax
    mov colorNow,COLOR_BLUE
    cmp gameState,STATE_CHARGING
    jne aimColorReady
    fld power
    fcom c45
    fstsw ax
    sahf
    fstp st(0)
    jb aimGreen
    fld power
    fcom c80
    fstsw ax
    sahf
    fstp st(0)
    jb aimOrange
    mov colorNow,COLOR_RED
    jmp aimColorReady
aimGreen:
    mov colorNow,COLOR_GREEN
    jmp aimColorReady
aimOrange:
    mov colorNow,COLOR_ORANGE
aimColorReady:
    mov eax,colorNow
    mov lc,eax
    call DrawLine
    mov eax,lx2
    mov circleX,eax
    mov eax,ly2
    mov circleY,eax
    mov circleR,4
    mov eax,colorNow
    mov circleColor,eax
    call DrawCircle
    cmp gameState,STATE_CHARGING
    jne aimDone
    fld ballX
    fistp intTemp
    mov eax,intTemp
    sub eax,40
    mov rx,eax
    fld ballY
    fchs
    fadd c580
    fistp intTemp
    mov eax,intTemp
    mov ry,eax
    mov rw,80
    mov rh,10
    mov rc,COLOR_BLACK
    sub rx,2
    sub ry,2
    add rw,4
    add rh,4
    call DrawRect
    add rx,2
    add ry,2
    sub rw,4
    sub rh,4
    fld power
    fmul c08
    fistp intTemp
    mov eax,intTemp
    mov rw,eax
    mov eax,colorNow
    mov rc,eax
    call DrawRect
aimDone:
    call PlayHitSound
    ret
DrawAim ENDP

DrawHud PROC USES ebx esi
    LOCAL i:DWORD
    mov rx,46
    mov ry,20
    mov rw,228
    mov rh,22
    mov rc,COLOR_WHITE
    call DrawRect
    fld windAx
    fmul c6875
    fistp intTemp
    mov eax,intTemp
    test eax,eax
    jz windMarker
    jns windRight
    neg eax
    mov rx,160
    sub rx,eax
    mov rc,COLOR_BLUE
    jmp windRect
windRight:
    mov rx,160
    mov rc,COLOR_RED
windRect:
    mov ry,24
    mov rw,eax
    mov rh,14
    call DrawRect
windMarker:
    mov rx,159
    mov ry,18
    mov rw,2
    mov rh,26
    mov rc,COLOR_BLACK
    call DrawRect
drawShots:
    mov i,0
shotLoop:
    mov eax,i
    imul eax,36
    add eax,980
    mov circleX,eax
    mov circleY,32
    mov circleR,11
    mov eax,i
    cmp eax,shotsLeft
    jae shotEmpty
    mov circleColor,COLOR_YELLOW
    jmp shotDraw
shotEmpty:
    mov circleColor,COLOR_GRAY
shotDraw:
    call DrawCircle
    inc i
    cmp i,5
    jb shotLoop
    cmp gameState,STATE_WIN
    jne checkLoseBanner
    mov rx,450
    mov ry,70
    mov rw,300
    mov rh,44
    mov rc,COLOR_GREEN
    call DrawRect
    mov circleX,600
    mov circleY,92
    mov circleR,14
    mov circleColor,COLOR_YELLOW
    call DrawCircle
    jmp hudDone
checkLoseBanner:
    cmp gameState,STATE_LOSE
    jne hudDone
    mov rx,450
    mov ry,70
    mov rw,300
    mov rh,44
    mov rc,COLOR_RED
    call DrawRect
    mov rx,588
    mov ry,80
    mov rw,24
    mov rh,4
    mov rc,COLOR_WHITE
    call DrawRect
hudDone:
    ret
DrawHud ENDP

UpdateClouds PROC USES esi
    LOCAL i:DWORD
    mov i,0
cloudUpdate:
    mov eax,i
    fld windAx
    fmul c002
    fmul cloudSpeed[eax*4]
    fadd cloudX[eax*4]
    fstp cloudX[eax*4]
    fld cloudX[eax*4]
    fcom c1320
    fstsw ax
    sahf
    fstp st(0)
    jbe cloudCheckLeft
    fld cNeg120
    mov eax,i
    fstp cloudX[eax*4]
    jmp cloudNext
cloudCheckLeft:
    mov eax,i
    fld cloudX[eax*4]
    fcom cNeg120
    fstsw ax
    sahf
    fstp st(0)
    jae cloudNext
    fld c1320
    mov eax,i
    fstp cloudX[eax*4]
cloudNext:
    inc i
    cmp i,4
    jb cloudUpdate
    ret
UpdateClouds ENDP

RenderFrame PROC USES edi
    cld
    mov edi,OFFSET pixels
    mov ecx,LENGTHOF pixels
    mov eax,COLOR_SKY
    rep stosd
    call DrawClouds
    call DrawGroundHole
    call DrawBall
    cmp gameState,STATE_AIMING
    je renderAim
    cmp gameState,STATE_CHARGING
    jne renderHud
renderAim:
    call DrawAim
renderHud:
    call DrawHud
    ret
RenderFrame ENDP

; ---------- input and game state ----------
HandleKeyDown PROC USES eax
    cmp keyValue,52h                    ; R: reset
    jne keyNotReset
    call ResetLevel
    ret
keyNotReset:
    cmp gameState,STATE_AIMING
    jne keyTerminal
    cmp keyValue,VK_UP
    je aimIncrease
    cmp keyValue,VK_LEFT
    je aimIncrease
    cmp keyValue,VK_DOWN
    je aimDecrease
    cmp keyValue,VK_RIGHT
    je aimDecrease
    cmp keyValue,VK_SPACE
    jne keyDone
    mov power,0
    fld one
    fstp powerDir
    mov gameState,STATE_CHARGING
    jmp keyDone
aimIncrease:
    cmp aimIndex,23
    jae keyDone
    inc aimIndex
    jmp keyDone
aimDecrease:
    cmp aimIndex,0
    jbe keyDone
    dec aimIndex
    jmp keyDone
keyTerminal:
    cmp gameState,STATE_WIN
    je terminalSpace
    cmp gameState,STATE_LOSE
    jne keyDone
terminalSpace:
    cmp keyValue,VK_SPACE
    jne keyDone
    call ResetLevel
keyDone:
    ret
HandleKeyDown ENDP

HandleKeyUp PROC USES eax ebx
    cmp keyValue,VK_SPACE
    jne keyUpDone
    cmp gameState,STATE_CHARGING
    jne keyUpDone
    fld ballX
    fstp lastSafeX
    fld ballY
    fstp lastSafeY
    ; speed = 150 + power*9
    fld power
    fmul c9
    fadd c150
    fstp floatTemp
    mov eax,aimIndex
    fld dirX[eax*4]
    fmul floatTemp
    fstp ballVX
    fld dirY[eax*4]
    fmul floatTemp
    fstp ballVY
    mov settledSteps,0
    dec shotsLeft
    mov power,0
    mov gameState,STATE_MOVING
keyUpDone:
    ret
HandleKeyUp ENDP

UpdateGame PROC USES eax ebx
    call UpdateClouds
    cmp gameState,STATE_CHARGING
    jne updateMoving
    fld powerDir
    fmul powerStep
    fadd power
    fstp power
    fld power
    fcom c100
    fstsw ax
    sahf
    fstp st(0)
    jbe powerCheckLow
    fld c100
    fstp power
    fld minusOne
    fstp powerDir
    jmp updateDone
powerCheckLow:
    fld power
    fcom zero
    fstsw ax
    sahf
    fstp st(0)
    jae updateDone
    mov power,0
    fld one
    fstp powerDir
    jmp updateDone
updateMoving:
    cmp gameState,STATE_MOVING
    jne updateDone
    call BallPhysics
    cmp eax,3
    je setWin
    cmp eax,1
    je restoreBall
    cmp eax,2
    jne updateDone
    cmp shotsLeft,0
    jle setLose
    ;call RandomWind
    fld ballX
    fcom holeX
    fstsw ax
    sahf
    fstp st(0)
    jbe defaultAimRight
    mov aimIndex,17
    jmp setAiming
defaultAimRight:
    mov aimIndex,7
setAiming:
    mov gameState,STATE_AIMING
    jmp updateDone
restoreBall:
    fld lastSafeX
    fstp ballX
    fld lastSafeY
    fstp ballY
    mov ballVX,0
    mov ballVY,0
    cmp shotsLeft,0
    jle setLose
    ;call RandomWind
    fld ballX
    fcom holeX
    fstsw ax
    sahf
    fstp st(0)
    jbe restoreAimRight
    mov aimIndex,17
    jmp setAiming
restoreAimRight:
    mov aimIndex,7
    jmp setAiming
setLose:
    mov gameState,STATE_LOSE
    call PlayLoseSound
    jmp updateDone
setWin:
    mov gameState,STATE_WIN
    call PlayHoleSound
updateDone:
    ret
UpdateGame ENDP

WindowProc PROC hwnd:DWORD, messageId:DWORD, argW:DWORD, argL:DWORD
    LOCAL paintData[64]:BYTE
    cmp messageId,MSG_KEYDOWN
    jne windowKeyUp
    test argL,40000000h
    jnz windowHandled
    mov eax,argW
    mov keyValue,eax
    call HandleKeyDown
    jmp windowHandled
windowKeyUp:
    cmp messageId,MSG_KEYUP
    jne windowPaint
    mov eax,argW
    mov keyValue,eax
    call HandleKeyUp
    jmp windowHandled
windowPaint:
    cmp messageId,MSG_PAINT
    jne windowErase
    invoke BeginPaint,hwnd,ADDR paintData
    push 00CC0020h
    push 0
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
    push eax
    call stretchDIBits
    invoke EndPaint,hwnd,ADDR paintData
    jmp windowHandled
windowErase:
    cmp messageId,MSG_ERASE
    jne windowClose
    mov eax,1
    ret
windowClose:
    cmp messageId,MSG_CLOSE
    jne windowDestroy
    invoke DestroyWindow,hwnd
    jmp windowHandled
windowDestroy:
    cmp messageId,MSG_DESTROY
    jne windowDefault
    invoke PostQuitMessage,0
windowHandled:
    xor eax,eax
    ret
windowDefault:
    invoke DefWindowProcA,hwnd,messageId,argW,argL
    ret
WindowProc ENDP

PlayBGMSound PROC

    INVOKE mciSendStringA,
        ADDR openBGM,
        0, 0, 0

    INVOKE mciSendStringA,
        ADDR playBGM,
        0, 0, 0

    ret

PlayBGMSound ENDP
PlayHitSound PROC
    INVOKE PlaySound,
        ADDR hitFile,
        0,
        SND_ASYNC OR SND_FILENAME OR SND_NODEFAULT
    ret
PlayHitSound ENDP
PlayBounceSound PROC
    INVOKE PlaySound,
        ADDR bounceFile,
        0,
        SND_ASYNC OR SND_FILENAME OR SND_NODEFAULT
    ret
PlayBounceSound ENDP
PlayStop PROC
    INVOKE PlaySound,
        0,
        0,
        0
    ret
PlayStop ENDP
PlayHoleSound PROC
    INVOKE PlaySound,
        ADDR holeFile,
        0,
        SND_ASYNC OR SND_FILENAME OR SND_NODEFAULT
    ret
PlayHoleSound ENDP
PlayLoseSound PROC
    INVOKE PlaySound,
        ADDR gameoverFile,
        0,
        SND_ASYNC OR SND_FILENAME OR SND_NODEFAULT
    ret
PlayLoseSound ENDP

InitWindow PROC
    invoke LoadLibraryA,OFFSET gdiName
    mov gdiModule,eax
    test eax,eax
    jz initDone
    invoke GetProcAddress,eax,OFFSET blitName
    mov stretchDIBits,eax
    test eax,eax
    jz initDone
    invoke GetModuleHandleA,0
    mov windowClass.hInstance,eax
    invoke LoadCursorA,0,IDC_ARROW
    mov windowClass.hCursor,eax
    invoke RegisterClassA,ADDR windowClass
    test eax,eax
    jz initDone
    invoke AdjustWindowRect,ADDR windowBounds,WS_CAPTION+WS_SYSMENU+WS_MINIMIZEBOX,0
    test eax,eax
    jz initDone
    mov ecx,windowBounds.right
    sub ecx,windowBounds.left
    mov edx,windowBounds.bottom
    sub edx,windowBounds.top
    invoke CreateWindowExA,0,OFFSET classText,OFFSET titleText,
        WS_CAPTION+WS_SYSMENU+WS_MINIMIZEBOX,CW_USEDEFAULT,CW_USEDEFAULT,
        ecx,edx,0,0,windowClass.hInstance,0
    test eax,eax
    jz initDone
initDone:
    ret
InitWindow ENDP

start PROC
    call Randomize
    call ResetLevel
    call InitWindow
    mov windowHandle,eax
    test eax,eax
    jz startupFailed
    invoke ShowWindow,windowHandle,SW_SHOW
    call PlayBGMSound
    call RenderFrame
    invoke InvalidateRect,windowHandle,0,0
    invoke UpdateWindow,windowHandle
    invoke GetTickCount
    mov lastFrame,eax
frameLoop:
    invoke PeekMessageA,OFFSET gameMessage,0,0,0,1
    test eax,eax
    jz frameSimulate
    cmp gameMessage.msgMessage,MSG_QUIT
    je gameDone
    invoke DispatchMessageA,OFFSET gameMessage
    jmp frameLoop
frameSimulate:
    call UpdateGame
    call RenderFrame
    invoke GetTickCount
    mov ecx,eax
    sub ecx,lastFrame
    cmp ecx,FPS_MS
    jae framePresent
    invoke Sleep,1
    jmp frameSimulateWait
frameSimulateWait:
    invoke GetTickCount
    mov ecx,eax
    sub ecx,lastFrame
    cmp ecx,FPS_MS
    jb frameSimulateWait
framePresent:
    mov lastFrame,eax
    invoke InvalidateRect,windowHandle,0,0
    invoke UpdateWindow,windowHandle
    jmp frameLoop
gameDone:
    invoke FreeLibrary,gdiModule
    exit
startupFailed:
    invoke MessageBoxA,0,OFFSET initFailure,OFFSET titleText,0
    invoke ExitProcess,1
start ENDP

END start