# 組合語言期末專題書面報告｜Golf

| 欄位 | 內容 |
| --- | --- |
| 組員姓名／學號 | [待確認組員] |
| 正式原始碼與執行檔 | `golf.asm`、`golf.exe` |
| 繳交截止 | 2026-12-22 12:30（台灣時間） |

## 1. 專題簡介與目標

Golf 是一款單洞高爾夫遊戲。玩家觀察地形和風向，在五桿內以不同角度與力道將球打進右側球洞。專題從 Python 原型出發，在 32-bit x86 組合語言中實作鍵盤事件、狀態轉移、浮點物理、像素繪圖與音效。遊戲將風力同時用於球的水平加速度與雲朵視差，讓玩家能從畫面預判擊球後的偏移。

## 2. 系統環境與工具鏈

| 項目 | 專題配置 |
| --- | --- |
| 平台與 ABI | Windows、IA-32、Win32 STDCALL。由 `Irvine32.inc` 引入 `SmallWin.inc`，其中設定 `.386`、`.MODEL flat, stdcall`、`.STACK 4096` |
| 組譯與連結 | MASM 6.11、Microsoft Incremental Linker 5.10.7303。建置入口為 `start`，輸出為 Win32 console subsystem 的視窗程式 |
| 靜態連結 | `Kernel32.lib`、`Irvine32.lib`、`user32.lib`。Irvine32 提供 `Randomize`、`RandomRange` 等介面 |
| 執行期載入 | 以 `LoadLibraryA` 和 `GetProcAddress` 取得 `gdi32.dll` 的 `StretchDIBits`，以及 `winmm.dll` 的音效與計時函式 |
| Python 參考 | `golf_test.py` 使用 Python 與 Pygame，保留遊戲設計參考 |

在專案根目錄執行 `make.bat` 可建置預設目標 `golf`。建置命令使用 `ML /c /coff /Zi` 與 `LINK /INCREMENTAL:no /debug /subsystem:console /entry:start`。

## 3. 遊戲功能與操作說明

| 操作 | 結果 |
| --- | --- |
| ↑／←、↓／→ | 瞄準時遞增或遞減方向索引，索引限制在 0–23 |
| 按下並持續按住空白鍵 | 進入蓄力。蓄力值在 0 到 100 間往返，每次畫面更新增減約 2.3333333 |
| 放開空白鍵 | 以 `150 + 9 × power` px/s 沿所選方向擊球，扣一桿 |
| R | 重新產生地形與風力，恢復五桿 |
| 勝利或失敗畫面按空白鍵 | 開始新一局 |

狀態依序包含 `STATE_AIMING`、`STATE_CHARGING`、`STATE_MOVING`、`STATE_WIN`、`STATE_LOSE`。球停穩時，有剩餘桿數便回到瞄準。越界則回復到該桿起點，再依剩餘桿數決定瞄準或失敗。球洞內靜止判定優先於剩餘桿數，因此最後一桿成功進洞仍可獲勝。重新瞄準時，球位於球洞右側會預設向左擊球。

左上 HUD 顯示帶方向的風力條，右上五個圓點顯示剩餘桿數。蓄力時，瞄準線與蓄力條隨力道變色。勝利與失敗分別使用綠色和紅色橫幅。擊球、明顯落地反彈、勝利與失敗各有對應音效，程式另設計了循環背景音樂。

## 4. 系統架構與資料結構設計

主迴圈以單執行緒處理事件、模擬和繪圖。以下流程以純文字呈現，匯出 PDF 時可直接保留。

```text
start → LoadWinMM / 計時設定 → Randomize → ResetLevel → InitWindow
  → ShowWindow → PlayBGMSound → 初次繪圖與顯示
  → PeekMessageA
      ├─ 有事件 → DispatchMessageA → WindowProc → 繼續處理事件
      │              MSG_KEYDOWN / MSG_KEYUP → 鍵盤處理
      │              MSG_QUIT 由主迴圈接收 → 釋放資源並結束
      └─ 無事件 → UpdateGame → 移動時呼叫 BallPhysics
                  → RenderFrame → 等待畫面間隔
                  → InvalidateRect / UpdateWindow
                  → WindowProc (MSG_PAINT) → StretchDIBits → 下一幀
```

`GetFrameTime` 優先使用 `timeGetTime`，無可用入口時改用 `GetTickCount`。主迴圈以 16 ms 為畫面間隔下限。物理每次更新採四個約 1/240 秒的固定子步，程式不會依實際落後時間補做額外子步。

| 區段 | 變數與型別 | 用途 |
| --- | --- | --- |
| `.data` | `gravity`、`ballRadius`、`timeStep`、`greenDecel`、`groundDecel`，`REAL4` | 物理常數 |
| `.data` | `ballX`、`ballY`、`ballVX`、`ballVY`、`lastSafeX`、`lastSafeY`，`REAL4` | 即時座標與速度，以及越界復位座標 |
| `.data` | `heights[7]`、`groundY[61]`、`normalX[60]`、`normalY[60]`，`REAL4` | 控制點、取樣高度與單位法線 |
| `.data` | `holeX`、`holeY`、`windAx`、`power`、`powerDir`，`REAL4` | 洞口座標、水平風力與蓄力 |
| `.data` | `gameState`、`shotsLeft`、`aimIndex`、`settledSteps`、`inHole`、`holeBounces`，`DWORD` | 狀態機、停球計數與洞內狀態 |
| `.data` | `dirX[24]`、`dirY[24]`、`cloudX[4]`、`cloudSpeed[4]`、`cloudScale[4]`，`REAL4`。 `cloudY[4]` 為 `SDWORD` | 方向向量查找表與四朵雲的位置及視差 |
| `.data` | `pixels[720000]`、`backgroundPixels[720000]`，`DWORD` | 每個緩衝區 2,880,000 位元組，分別存放目前畫面與靜態背景 |
| `.data` | `bitmapInfo`、`windowClass`、`gameMessage`、DLL 句柄與函式指標 | 視窗繪圖和事件資料。原始碼把以 `?` 宣告的成員也放在 `.data`，未另設 `.data?` |

## 5. 核心模組與主要函式說明

下表的輸入與輸出包含暫存器、Win32 堆疊參數和共享資料。Git 紀錄不足以建立實際分工，待組員核對。

| PROC | 輸入、輸出與呼叫關係 | 組員分工 |
| --- | --- | --- |
| `start`、`InitWindow` | `start` 初始化並管理迴圈。 `InitWindow` 讀取視窗設定，載入 GDI32、註冊類別並建立視窗，`EAX` 回傳 HWND，失敗為 0 | [待確認組員] |
| `WindowProc` | Win32 傳入 HWND、訊息、WPARAM、LPARAM，`EAX` 回傳 LRESULT。轉派按鍵，或從 `pixels` 繪製視窗 | [待確認組員] |
| `HandleKeyDown`、`HandleKeyUp` | 從 `keyValue` 讀虛擬鍵值，配合 `gameState` 更新狀態。前者可呼叫 `ResetLevel`，後者寫入起點、球速與桿數並呼叫 `PlayWaveSound` | [待確認組員] |
| `GenerateGround` | 呼叫 Irvine32 的 `RandomRange`，寫入 `heights`、`groundY`、`normalX`、`normalY` 與 `holeY` | [待確認組員] |
| `ResetLevel`、`ResetBall`、`RandomWind` | `ResetLevel` 呼叫 `GenerateGround`、`ResetBall`、`RandomWind` 與 `BuildBackground`。起球中心 X 為 160，高度為取樣點 8 加上半徑除以法線 Y 分量。風力為 −100 至 100 的整數，存入 `windAx` | [待確認組員] |
| `UpdateGame`、`UpdateClouds` | 讀狀態、風力與桿數，更新雲朵和蓄力。移動時呼叫 `BallPhysics`，依結果轉移狀態並觸發事件音效 | [待確認組員] |
| `BallPhysics` | 讀寫球、地形、風力與洞內狀態。 `EAX` 為 0 持續移動、1 越界、2 地面停穩、3 洞內停穩。較大反彈呼叫 `PlayWaveSound` | [待確認組員] |
| `BuildBackground`、`RenderFrame` | `BuildBackground` 呼叫 `DrawGroundHole` 後快取背景。 `RenderFrame` 複製背景，再呼叫 `DrawClouds`、`DrawBall`、適用時呼叫 `DrawAim`，最後呼叫 `DrawHud` | [待確認組員] |
| `DrawRect`、`DrawLine`、`DrawCircle` | 以 `rx/ry/rw/rh/rc`、`lx1/ly1/lx2/ly2/lc` 或 `circleX/circleY/circleR/circleColor` 傳入圖元，裁切後寫入 `pixels`。 `DrawLine` 透過 `DrawRect` 寫像素 | [待確認組員] |
| `LoadWinMM`、`GetFrameTime` | 前者寫入 WinMM 模組和函式指標。後者以 `EAX` 回傳毫秒計時值 | [待確認組員] |
| `PlayBGMSound`、`PlayWaveSound` | 前者使用資料段的 MCI 命令。後者以 `EAX` 接收 WAV 路徑，透過 `PlaySoundA` 非同步提交播放，呼叫端未使用 API 回傳值 | [待確認組員] |

## 6. 技術難點與解決方案

### 6.1 x87、地形與碰撞

`GenerateGround` 產生七個 170 到 349 的整數高度，再轉成 `REAL4`。第五與第六個控制點設為同高，使 X=800–1000 成為平坦果嶺。每 200 px 的控制點區間取十個樣本，最後補上 X=1200 的端點。取樣採用平滑內插 `f(t)=t²(3−2t)`、`y=a+(b−a)f(t)`，物理更新再於相鄰取樣點間做線性內插。單位法線以 `(-dy, 20) / √(400+dy²)` 求得。

x87 的 `FLD/FILD` 將單精度值或整數送上 FPU 暫存器堆疊，`FSQRT` 計算長度，`FSTP/FISTP` 存回並彈出堆疊。比較使用 `FCOM` 與 `FPU_STATUS` 巨集，透過 `FSTSW AX`、`SAHF` 將比較結果交給條件跳轉。狀態存回 `REAL4` 時會量化為單精度。線段索引使用 `FISTP`，受 x87 控制字的捨入模式影響。在通常的最接近捨入模式下，這段實作與原始註解的 `floor(x/20)` 有差異，靠近線段中點時可能先用到下一段的法線。

每個物理子步先施加 −1500 px/s² 的垂直重力與 `windAx`，再以更新後的速度積分位置。球半徑為 10 px，`ballX <= 0` 或 `ballX >= 1190` 回傳越界。以地面法線向上為正，球心到線段延長線的有號距離為 `d = (ballY − surfaceY) × ny`。若 `d < r`，位置沿法線推回 `(r − d) × (nx, ny)`。四次子步縮短單次位移，降低穿隧風險。

速度分解為法向 `vn = v·n` 與切向 `vt = v·(ny, −nx)`。當 `vn < 0`，每次從切向速率扣掉 `a × timeStep`，保留方向並以零為下限。果嶺減速度為 750 px/s²，其他地面為 500 px/s²。只有 `vn < −35` 時，法向速度才反轉並乘上 0.40，也會播放反彈音效。地面停穩要求連續 12 個子步的接觸誤差不超過 0.02 px、法向速率不超過 0.5 px/s，且總速率平方小於 45。組語版此處未加入 Python 版的切向加速度條件。

### 6.2 球洞與方向查表

球洞位於 X=900、深度 72 px。進洞時要求前一子步球心不低於 `holeY`、本子步球心不高於 `holeY + ballRadius`、垂直速度向下，且水平偏移至多 5 px。進洞後，球心被限制在洞中心左右各 3 px。碰觸洞壁時水平速度反轉並乘 0.35，碰觸洞底時垂直速度反轉並乘 0.58，水平速度乘 0.72。至少碰底兩次後，兩軸速率皆不超過 8 px/s 時才回傳勝利。

`dirX`、`dirY` 是同索引的 24 組方向分量，涵蓋約 −15° 至 195°。瞄準線與發射使用同一組向量，因此每幀繪圖與擊球都可直接查表。

### 6.3 DIB 軟體光柵化與 Win32 輸入

畫面為 1200×600 的 32-bit top-down DIB。標頭負高度使第一列像素對應畫面頂端，物理畫面轉換為 `screenY = 600 − worldY`。 `DrawRect` 逐列裁切與填色，`DrawLine` 使用 Bresenham 整數步進，`DrawCircle` 依 `dx²+dy²≤r²` 計算每列的實心跨度。靜態天空、地形和球洞只在重開局時生成。每幀以 `rep movsd` 複製背景，再疊上雲、球、瞄準和 HUD。 `MSG_PAINT` 時以 `StretchDIBits` 一次送出畫面，`MSG_ERASE` 回傳 1 以省去額外背景清除，減少閃爍。

`MSG_KEYDOWN` 檢查 LPARAM 的 bit 30。該位元為 1 表示按鍵在訊息前已按下，程式因此略過重複的按下事件。蓄力由畫面更新累加，所以按住空白鍵只需一次按下事件，放開時由 `MSG_KEYUP` 執行一桿。

### 6.4 背景音樂與事件音效

`PlayBGMSound` 以 `mciSendStringA` 開啟 `sounds\bgm.wav`，指定裝置型別 `mpegvideo` 與別名 `bgm`，再送出 `play bgm repeat`。短音效由 `PlayWaveSound` 呼叫 `PlaySoundA`，旗標為 `SND_ASYNC | SND_FILENAME | SND_NODEFAULT`，分別播放 `sounds\hit.wav`、`sounds\bounce.wav`、`sounds\win.wav`、`sounds\gameover.wav`。背景音樂與事件音效走不同 API，讓程式能獨立提交事件音效。背景音樂的相容性實測列於下一節。

## 7. 測試結果與版本驗證

### 7.1 驗證紀錄

| 主題 | 實測結果 |
| --- | --- |
| 組譯、連結與發布檔對照 | MASM 6.11 和 LINK 5.10.7303 在暫存路徑重建，輸出 0 錯誤、0 警告。既有 `golf.exe` 與重建檔皆為 IA-32 PE，`.text` 區段位元組一致 |
| 組語物理 | 暫存測試入口直接呼叫正式 `BallPhysics`。左越界、右臨界、飛過洞口、洞口範圍外、向上掠過、落洞後靜止、平地停穩共 7 案全過 |
| 現有執行檔互動 | 確認 1200×600 用戶區、空白鍵蓄力放開後扣桿、bit 30 的重複 R 事件被忽略、正常 R 恢復桿數並重建地形、關閉後正常結束 |
| 短音效 | 五個資源皆有 RIFF/WAVE 檔頭。另以 WinMM API 提交四個短音效，`PlaySoundA` 皆回傳成功。此檢查涵蓋 API 接受播放請求 |
| 背景音樂 | 32-bit 測試以正式程式的相同命令呼叫 MCI，`open` 回傳 277（MCI 初始化問題）。另一次使用 `waveaudio` 的診斷可開啟同一檔案。正式版的循環播放須在展示機驗證 |

### 7.2 版本演進

| 版本 | 主要差異 |
| --- | --- |
| `golf.py`、`golf_v1.py`、`lab1.asm` | Python 原型示範生成地形、落球與反彈。組語基礎版採 Q12.20 定點數、每幀一次物理更新與 DIB，空白鍵重建球和地形 |
| `lab2.asm`、`lab3.asm` | 採 x87 與 `REAL4`，已有四次子步、24 方向表、蓄力、桿數與洞內物理。 `lab2.asm` 重力為 −600，`lab3.asm` 改為 −1500 px/s² |
| `lab4.asm`、`golf.asm` | 原始碼逐位元組一致，加入靜態背景快取、WinMM 音效與計時。 `make.bat` 預設目標為 `golf`。兩個同名配對的執行檔 SHA-256 不同，正式驗證以 `golf.exe` 為準 |
| `golf_test.py` | 目前保留 Pygame 參考版，採 −600 px/s² 重力、果嶺 360 與其他地面 192 px/s² 減速度，並含沿坡加速度停球條件。正式組語版採自己的參數與條件，故兩者軌跡不能直接當作逐幀回歸基準 |

## 8. 心得與未來展望

從 Python 移植到 MASM 時，明確配置球狀態、緩衝區與副程式介面，有助於用固定案例單獨檢查碰撞或狀態轉移。地形法線與發射方向向量皆能事先計算，搭配背景快取，讓每幀的工作集中在球與動態畫面。播放回傳值也屬於驗證的一環。視窗能啟動且遊戲能操作，仍須檢查各項音訊呼叫的結果。

後續可統一線段索引的捨入規則，補充相鄰斜率交界與斜坡停球測資。音效部分可檢查 MCI 回傳碼並實測相容的 WAV 裝置型別。若要讓不同更新速度下的遊戲行為更一致，可用累積時間驅動固定物理步長，再以獨立的繪圖更新呈現結果。
