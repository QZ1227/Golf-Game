import pygame
import sys
import random
import math

# ==============================================================================
# 常數與設定 (移植至 MASM 時對應 .data / EQU 常數)
# ==============================================================================
SCREEN_W = 1200
SCREEN_H = 600
FPS = 60
SUB_STEPS = 4               # 每幀拆成 4 次物理步進，防止高速穿地
DT = 1.0 / (FPS * SUB_STEPS)

GRAVITY = -600.0
BALL_RADIUS = 10.0
GREEN_ROLL_DECEL = 360.0     # 果嶺切向減速度 (px/s²)
GROUND_ROLL_DECEL = 192.0    # 其他地面切向減速度 (px/s²)
SETTLE_STEPS = 12            # 連續 0.05 秒的物理子步
SETTLE_CONTACT_GAP = 0.02    # 貼地容差 (px)
SETTLE_NORMAL_SPEED = 0.5    # 法向速率上限 (px/s)
SETTLE_SPEED_SQ = 45.0       # 總速率平方上限 (px²/s²)
START_X = 160.0
START_Y = 480.0

MAX_SHOTS = 5               # 每局最多 5 桿
MIN_POWER = 150.0           # 最小發射初速 (px/s)
MAX_POWER = 1050.0          # 最大發射初速 (px/s)
POWER_SPEED = 14.0          # 每幀蓄力條增加量 (0 ~ 100)

HOLE_WIDTH = 26.0           # 球洞寬度 (左右各 13 px)
HOLE_LIP_GAP = 0.5          # 球底與洞口的接觸容差 (px)
HOLE_DEPTH = 72.0           # 洞底比果嶺低 72 px
HOLE_WALL_RESTITUTION = 0.35
HOLE_FLOOR_RESTITUTION = 0.58
HOLE_REST_SPEED = 8.0        # 洞底速度低於此值時視為完全靜止

# 遊戲狀態機常數
STATE_AIMING = 0            # 等待瞄準 (可按上下/左右鍵調角度，按住空白鍵蓄力)
STATE_CHARGING = 1          # 正在蓄力 (放開空白鍵發射)
STATE_MOVING = 2            # 球正在空中飛行或地面滾動
STATE_WIN = 3               # 進洞過關 (按 R 或 SPACE 進入下一關)
STATE_LOSE = 4              # 桿數用盡失敗 (按 R 或 SPACE 重新開始)

# 24 個發射角度的單位方向向量查找表 (cos, sin)，完整覆蓋右側至左側 (-15° ~ 195°)
# 球飛過球洞停在右側斜坡時，可完整轉向左側回擊！
# 移植至 MASM 時可直接轉為 Q12.20 定點數表格，完全免除三角函數運算
AIM_DIRS = [
    ( 0.9659, -0.2588),  #  0:  -15 deg (向右微下推桿)
    ( 1.0000,  0.0000),  #  1:    0 deg (正右水平)
    ( 0.9903,  0.1392),  #  2:    8 deg
    ( 0.9659,  0.2588),  #  3:   15 deg
    ( 0.9205,  0.3907),  #  4:   23 deg
    ( 0.8660,  0.5000),  #  5:   30 deg
    ( 0.7880,  0.6157),  #  6:   38 deg
    ( 0.7071,  0.7071),  #  7:   45 deg (預設向右 45 度)
    ( 0.6018,  0.7986),  #  8:   53 deg
    ( 0.5000,  0.8660),  #  9:   60 deg
    ( 0.3746,  0.9272),  # 10:   68 deg
    ( 0.2079,  0.9781),  # 11:   78 deg
    ( 0.0000,  1.0000),  # 12:   90 deg (正上方)
    (-0.2079,  0.9781),  # 13:  102 deg
    (-0.3746,  0.9272),  # 14:  112 deg
    (-0.5000,  0.8660),  # 15:  120 deg
    (-0.6018,  0.7986),  # 16:  127 deg
    (-0.7071,  0.7071),  # 17:  135 deg (向左 45 度回擊)
    (-0.7880,  0.6157),  # 18:  142 deg
    (-0.8660,  0.5000),  # 19:  150 deg
    (-0.9205,  0.3907),  # 20:  157 deg
    (-0.9659,  0.2588),  # 21:  165 deg
    (-1.0000,  0.0000),  # 22:  180 deg (正左水平)
    (-0.9659, -0.2588),  # 23:  195 deg (向左微下推桿)
]

# 雲朵數量與捲動邊界
NUM_CLOUDS = 4
CLOUD_MARGIN = 120.0

# 顏色定義 (R, G, B)
BLACK       = (  0,   0,   0)
WHITE       = (255, 255, 255)
CLOUD_SHADE = (232, 244, 248)
RED         = (230,  50,  50)
GREEN       = ( 40, 190,  70)
DARK_GREEN  = ( 25, 130,  45)
BLUE        = ( 50, 120, 235)
YELLOW      = (250, 210,  40)
ORANGE      = (245, 130,  30)
GRAY        = (140, 150, 160)
SKY         = (133, 249, 255)


# ==============================================================================
# 資料結構
# ==============================================================================
class Ball:
    def __init__(self):
        self.x = START_X
        self.y = START_Y
        self.radius = BALL_RADIUS
        self.vx = 0.0
        self.vy = 0.0
        self.settled_steps = 0
        self.in_hole = False
        self.hole_bounces = 0


class Cloud:
    def __init__(self, x, y, scale, speed_factor):
        self.x = x
        self.y = y
        self.scale = scale                  # 雲朵大小倍率 (1.0 ~ 1.4)
        self.speed_factor = speed_factor    # 視差速度倍率 (大雲飄較快，小雲飄較慢)


# ==============================================================================
# 雲朵初始化與風速同步更新
# ==============================================================================
def init_clouds():
    return [
        Cloud(180.0,  95.0, 1.25, 1.10),
        Cloud(520.0, 145.0, 0.90, 0.75),
        Cloud(860.0,  85.0, 1.35, 1.20),
        Cloud(1120.0, 135.0, 1.00, 0.85),
    ]


def update_clouds(clouds, wind_ax):
    """
    雲朵水平速度直接正比於風力 wind_ax：
    - wind_ax > 0 往右飄，wind_ax < 0 往左飄
    - 加上基礎微風視覺保底，即使風速很小時也能看出微幅流動方向
    """
    for c in clouds:
        # 轉換為每幀像素位移 (wind_ax 範圍 -150 ~ +150 -> 約 -3.2 ~ +3.2 px/frame)
        vx = (wind_ax * 0.02) * c.speed_factor
        c.x += vx

        # 跨越左右視窗邊界時無縫循環
        if c.x > SCREEN_W + CLOUD_MARGIN:
            c.x = -CLOUD_MARGIN
        elif c.x < -CLOUD_MARGIN:
            c.x = SCREEN_W + CLOUD_MARGIN


# ==============================================================================
# 地形與法向量生成 (只用加減乘除與開根號，無 atan/sin/cos)
# ==============================================================================
def fade_height(x):
    return x * x * (x * (-2.0) + 3.0)


def lerp_height(a, b, x):
    return a * fade_height(1.0 - x) + b * fade_height(x)


def generate_ground():
    ctrl_heights = [0.0] * 7
    for i in range(7):
        ctrl_heights[i] = 260.0 + (random.random() - 0.5) * 180.0

    # 讓第 4 與第 5 個控制點等高，確保 x = 800 ~ 1000 為平坦果嶺
    green_height = max(140.0, min(360.0, ctrl_heights[4]))
    ctrl_heights[4] = green_height
    ctrl_heights[5] = green_height

    ground_y = [0.0] * 61
    for i in range(6):
        for j in range(10):
            ground_y[i * 10 + j] = lerp_height(ctrl_heights[i], ctrl_heights[i + 1], j / 10.0)
    ground_y[60] = ctrl_heights[6]

    normals = [(0.0, 1.0)] * 60
    for i in range(60):
        dx = 20.0
        dy = ground_y[i + 1] - ground_y[i]
        length = math.sqrt(dx * dx + dy * dy)
        if length > 0.0001:
            normals[i] = (-dy / length, dx / length)
        else:
            normals[i] = (0.0, 1.0)

    hole_x = 900.0
    hole_y = green_height
    return ground_y, normals, hole_x, hole_y


# ==============================================================================
# 物理更新與法線半徑碰撞
# ==============================================================================
def step_ball_physics(ball, gravity, wind_ax, ground_y, normals, hole_x, hole_y):
    for _ in range(SUB_STEPS):
        # 1. 積分速度與位置 (重力 + 風力)
        prev_y = ball.y
        ball.vy += gravity * DT
        ball.vx += wind_ax * DT
        ball.x += ball.vx * DT
        ball.y += ball.vy * DT

        # 2. 左右邊界檢查
        if ball.x < ball.radius or ball.x >= (SCREEN_W - ball.radius):
            ball.settled_steps = 0
            return 1

        # 3. 球從洞口落入洞腔。球身需能完整通過洞口，且正在向下。
        half_opening = HOLE_WIDTH * 0.5
        inner_half_width = half_opening - ball.radius
        if not ball.in_hole:
            lip_y = hole_y + ball.radius
            crossed_lip = (prev_y >= lip_y - HOLE_LIP_GAP
                           and ball.y <= lip_y + HOLE_LIP_GAP)
            if (crossed_lip and ball.vy < 0.0
                    and abs(ball.x - hole_x) <= inner_half_width):
                ball.in_hole = True
                ball.x = max(hole_x - inner_half_width,
                             min(hole_x + inner_half_width, ball.x))
                ball.settled_steps = 0

        # 4. 洞內有兩側牆與洞底。洞底每次碰撞都會反彈並計數。
        if ball.in_hole:
            left_wall = hole_x - inner_half_width
            right_wall = hole_x + inner_half_width
            if ball.x < left_wall:
                ball.x = left_wall
                if ball.vx < 0.0:
                    ball.vx = -ball.vx * HOLE_WALL_RESTITUTION
            elif ball.x > right_wall:
                ball.x = right_wall
                if ball.vx > 0.0:
                    ball.vx = -ball.vx * HOLE_WALL_RESTITUTION

            floor_contact_y = hole_y - HOLE_DEPTH + ball.radius
            if ball.y < floor_contact_y:
                ball.y = floor_contact_y
                if ball.vy < 0.0:
                    ball.vy = -ball.vy * HOLE_FLOOR_RESTITUTION
                    ball.vx *= 0.72
                    ball.hole_bounces += 1
                    # 至少反彈兩次後，繼續模擬直到球落回洞底並停止。
                    if (ball.hole_bounces >= 2
                            and abs(ball.vx) <= HOLE_REST_SPEED
                            and abs(ball.vy) <= HOLE_REST_SPEED):
                        ball.vx = 0.0
                        ball.vy = 0.0
                        return 3
            continue

        # 5. 取得所在線段索引與插值地面高度
        seg = int(ball.x // 20.0)
        if seg < 0:
            seg = 0
        elif seg > 59:
            seg = 59

        seg_start_x = seg * 20.0
        t = (ball.x - seg_start_x) / 20.0
        surf_y = ground_y[seg] + (ground_y[seg + 1] - ground_y[seg]) * t

        nx, ny = normals[seg]
        tx, ty = ny, -nx
        dist_to_surface = (ball.y - surf_y) * ny

        # 5. 法線半徑碰撞修正
        penetrating = dist_to_surface < ball.radius
        if penetrating:
            penetration = ball.radius - dist_to_surface
            ball.x += penetration * nx
            ball.y += penetration * ny
            dist_to_surface = ball.radius

        decel = GREEN_ROLL_DECEL if 800.0 <= ball.x <= 1000.0 else GROUND_ROLL_DECEL
        if penetrating:
            vn = ball.vx * nx + ball.vy * ny

            if vn < 0.0:
                # 將速度投影到單位切線，再扣除固定速量，最多減到零。
                vt = ball.vx * tx + ball.vy * ty
                vt = math.copysign(max(0.0, abs(vt) - decel * DT), vt)

                restitution = 0.52 if vn < -35.0 else 0.0
                new_vn = -restitution * vn

                ball.vx = vt * tx + new_vn * nx
                ball.vy = vt * ty + new_vn * ny

        # 使用碰撞處理後的速度，確認球持續貼地且移動緩慢。
        normal_speed = abs(ball.vx * nx + ball.vy * ny)
        speed_sq = ball.vx * ball.vx + ball.vy * ball.vy
        tangent_accel = wind_ax * tx + gravity * ty
        if (dist_to_surface <= ball.radius + SETTLE_CONTACT_GAP
                and normal_speed <= SETTLE_NORMAL_SPEED
                and speed_sq < SETTLE_SPEED_SQ
                and abs(tangent_accel) <= decel):
            ball.settled_steps += 1
            if ball.settled_steps >= SETTLE_STEPS:
                ball.vx = 0.0
                ball.vy = 0.0
                ball.settled_steps = 0
                return 2
        else:
            ball.settled_steps = 0

    return 0


# ==============================================================================
# 純幾何渲染函式 (完全對應 Win32 DIB 畫線、矩形與圓形)
# ==============================================================================
def draw_clouds(surface, clouds):
    """每朵雲由 3 個重疊的實心圓形組成，MASM 直接複用 DrawCircle 即可繪製"""
    for c in clouds:
        cx = int(c.x)
        cy = int(c.y)
        r_mid = int(24 * c.scale)
        r_side = int(18 * c.scale)
        offset_x = int(20 * c.scale)
        offset_y = int(5 * c.scale)

        # 底部陰影圓
        pygame.draw.circle(surface, CLOUD_SHADE, (cx - offset_x, cy + offset_y + 2), r_side)
        pygame.draw.circle(surface, CLOUD_SHADE, (cx + offset_x, cy + offset_y + 2), r_side)
        pygame.draw.circle(surface, CLOUD_SHADE, (cx, cy + 2), r_mid)

        # 主體白雲圓
        pygame.draw.circle(surface, WHITE, (cx - offset_x, cy + offset_y), r_side)
        pygame.draw.circle(surface, WHITE, (cx + offset_x, cy + offset_y), r_side)
        pygame.draw.circle(surface, WHITE, (cx, cy), r_mid)


def draw_ground_and_hole(surface, ground_y, hole_x, hole_y):
    for i in range(60):
        ax = i * 20
        ay = int(SCREEN_H - ground_y[i])
        bx = (i + 1) * 20
        by = int(SCREEN_H - ground_y[i + 1])

        poly = [(ax, ay), (bx, by), (bx, SCREEN_H), (ax, SCREEN_H)]
        pygame.draw.polygon(surface, DARK_GREEN, poly)

        line_color = GREEN if (40 <= i < 50) else BLACK
        pygame.draw.line(surface, line_color, (ax, ay), (bx, by), 5)

    hx = int(hole_x)
    hy = int(SCREEN_H - hole_y)
    half_w = int(HOLE_WIDTH * 0.5)
    pygame.draw.rect(surface, BLACK, (hx - half_w, hy - 2, HOLE_WIDTH, HOLE_DEPTH + 2 - HOLE_WIDTH // 2))
    pygame.draw.circle(surface, BLACK, (hx, hy + HOLE_DEPTH - HOLE_WIDTH // 2), HOLE_WIDTH // 2)

    pole_x = hx + half_w + 4
    pygame.draw.line(surface, WHITE, (pole_x, hy), (pole_x, hy - 65), 3)
    flag_pts = [(pole_x, hy - 65), (pole_x + 28, hy - 54), (pole_x, hy - 43)]
    pygame.draw.polygon(surface, RED, flag_pts)


def draw_ball(surface, ball):
    bx = int(ball.x)
    by = int(SCREEN_H - ball.y)
    r = int(ball.radius)
    pygame.draw.circle(surface, WHITE, (bx, by), r)
    pygame.draw.circle(surface, BLACK, (bx, by), r, 2)


def draw_aim_and_power(surface, ball, dir_idx, power, is_charging):
    bx = int(ball.x)
    by = int(SCREEN_H - ball.y)
    dx, dy = AIM_DIRS[dir_idx]

    line_len = 45.0 + (power / 100.0) * 90.0 if is_charging else 65.0
    ex = int(bx + dx * line_len)
    ey = int(by - dy * line_len)

    if not is_charging:
        aim_color = BLUE
    elif power < 45.0:
        aim_color = GREEN
    elif power < 80.0:
        aim_color = ORANGE
    else:
        aim_color = RED

    pygame.draw.line(surface, aim_color, (bx, by), (ex, ey), 3)
    pygame.draw.circle(surface, aim_color, (ex, ey), 4)

    if is_charging:
        bar_w = 80
        bar_h = 10
        bar_x = bx - bar_w // 2
        bar_y = by + 20
        fill_w = int((power / 100.0) * bar_w)
        pygame.draw.rect(surface, BLACK, (bar_x - 2, bar_y - 2, bar_w + 4, bar_h + 4))
        pygame.draw.rect(surface, aim_color, (bar_x, bar_y, fill_w, bar_h))


def draw_hud(surface, shots_left, wind_ax, game_state):
    # 1. 風力指示條 (中心基準點 x = 160, y = 32)
    center_x = 160
    bar_y = 24
    max_bar_half = 110
    pygame.draw.rect(surface, WHITE, (center_x - max_bar_half - 4, bar_y - 4, max_bar_half * 2 + 8, 22))
    pygame.draw.rect(surface, BLACK, (center_x - max_bar_half - 4, bar_y - 4, max_bar_half * 2 + 8, 22), 2)

    wind_len = int((wind_ax / 160.0) * max_bar_half)
    if wind_len > 0:
        pygame.draw.rect(surface, RED, (center_x, bar_y, wind_len, 14))
    elif wind_len < 0:
        pygame.draw.rect(surface, BLUE, (center_x + wind_len, bar_y, -wind_len, 14))
    pygame.draw.line(surface, BLACK, (center_x, bar_y - 6), (center_x, bar_y + 20), 2)

    # 2. 剩餘桿數圓點 (右上角)
    for i in range(MAX_SHOTS):
        cx = 980 + i * 36
        cy = 32
        if i < shots_left:
            pygame.draw.circle(surface, YELLOW, (cx, cy), 11)
            pygame.draw.circle(surface, BLACK, (cx, cy), 11, 2)
        else:
            pygame.draw.circle(surface, GRAY, (cx, cy), 11, 2)

    # 3. 結算橫幅
    if game_state == STATE_WIN:
        pygame.draw.rect(surface, GREEN, (450, 70, 300, 44))
        pygame.draw.rect(surface, BLACK, (450, 70, 300, 44), 3)
        pygame.draw.circle(surface, YELLOW, (600, 92), 14)
        pygame.draw.circle(surface, BLACK, (600, 92), 14, 2)
    elif game_state == STATE_LOSE:
        pygame.draw.rect(surface, RED, (450, 70, 300, 44))
        pygame.draw.rect(surface, BLACK, (450, 70, 300, 44), 3)
        pygame.draw.line(surface, WHITE, (588, 80), (612, 104), 4)
        pygame.draw.line(surface, WHITE, (612, 80), (588, 104), 4)


# ==============================================================================
# 主程式初始化與遊戲迴圈
# ==============================================================================
def reset_level():
    ground_y, normals, hole_x, hole_y = generate_ground()
    ball = Ball()
    seg = int(ball.x // 20.0)
    t = (ball.x - seg * 20.0) / 20.0
    surf_y = ground_y[seg] + (ground_y[seg + 1] - ground_y[seg]) * t
    ball.y = surf_y + ball.radius / normals[seg][1]

    wind_ax = random.randint(-150, 150)
    return ground_y, normals, hole_x, hole_y, ball, wind_ax


def main():
    pygame.init()
    fps_clock = pygame.time.Clock()
    display = pygame.display.set_mode((SCREEN_W, SCREEN_H))
    pygame.display.set_caption("Golf - MASM Port Reference")

    clouds = init_clouds()
    ground_y, normals, hole_x, hole_y, ball, wind_ax = reset_level()
    shots_left = MAX_SHOTS
    dir_idx = 7                 # 預設向右 45 度
    power = 0.0
    power_dir = 1.0
    game_state = STATE_AIMING

    last_safe_x = ball.x
    last_safe_y = ball.y

    while True:
        display.fill(SKY)

        for event in pygame.event.get():
            if event.type == pygame.QUIT:
                pygame.quit()
                sys.exit()

            if event.type == pygame.KEYDOWN:
                if event.key == pygame.K_r:
                    ground_y, normals, hole_x, hole_y, ball, wind_ax = reset_level()
                    shots_left = MAX_SHOTS
                    dir_idx = 7
                    power = 0.0
                    game_state = STATE_AIMING

                elif game_state == STATE_AIMING:
                    # 支援 UP/LEFT 逆時針轉向左側，DOWN/RIGHT 順時針轉向右側
                    if event.key in (pygame.K_UP, pygame.K_LEFT):
                        dir_idx = min(len(AIM_DIRS) - 1, dir_idx + 1)
                    elif event.key in (pygame.K_DOWN, pygame.K_RIGHT):
                        dir_idx = max(0, dir_idx - 1)
                    elif event.key == pygame.K_SPACE:
                        power = 0.0
                        power_dir = 1.0
                        game_state = STATE_CHARGING

                elif game_state in (STATE_WIN, STATE_LOSE):
                    if event.key == pygame.K_SPACE:
                        ground_y, normals, hole_x, hole_y, ball, wind_ax = reset_level()
                        shots_left = MAX_SHOTS
                        dir_idx = 7
                        power = 0.0
                        game_state = STATE_AIMING

            if event.type == pygame.KEYUP:
                if event.key == pygame.K_SPACE and game_state == STATE_CHARGING:
                    last_safe_x = ball.x
                    last_safe_y = ball.y

                    launch_speed = MIN_POWER + (power / 100.0) * (MAX_POWER - MIN_POWER)
                    dx, dy = AIM_DIRS[dir_idx]
                    ball.vx = dx * launch_speed
                    ball.vy = dy * launch_speed
                    ball.settled_steps = 0

                    shots_left -= 1
                    power = 0.0
                    game_state = STATE_MOVING

        # 雲朵每幀隨當前風速移動 (所有狀態下持續飄動)
        update_clouds(clouds, wind_ax)

        if game_state == STATE_CHARGING:
            power += power_dir * (POWER_SPEED / 6.0)
            if power >= 100.0:
                power = 100.0
                power_dir = -1.0
            elif power <= 0.0:
                power = 0.0
                power_dir = 1.0

        elif game_state == STATE_MOVING:
            status = step_ball_physics(ball, GRAVITY, wind_ax, ground_y, normals, hole_x, hole_y)
            if status == 3:
                game_state = STATE_WIN
            elif status == 1:
                ball.x = last_safe_x
                ball.y = last_safe_y
                ball.vx = 0.0
                ball.vy = 0.0
                if shots_left <= 0:
                    game_state = STATE_LOSE
                else:
                    wind_ax = random.randint(-150, 150)
                    # 若球退回在球洞右側，自動把預設瞄準角度轉向左側 135 度方便回擊
                    dir_idx = 17 if ball.x > hole_x else 7
                    game_state = STATE_AIMING
            elif status == 2:
                if shots_left <= 0:
                    game_state = STATE_LOSE
                else:
                    wind_ax = random.randint(-150, 150)
                    # 球停穩時若位於球洞右側，自動貼心將瞄準線預設轉向左側 135 度
                    dir_idx = 17 if ball.x > hole_x else 7
                    game_state = STATE_AIMING

        # 畫面渲染 (先畫背景雲朵，再畫地形、球、瞄準線與 HUD)
        draw_clouds(display, clouds)
        draw_ground_and_hole(display, ground_y, hole_x, hole_y)
        draw_ball(display, ball)

        if game_state in (STATE_AIMING, STATE_CHARGING):
            draw_aim_and_power(display, ball, dir_idx, power, game_state == STATE_CHARGING)

        draw_hud(display, shots_left, wind_ax, game_state)

        fps_clock.tick(FPS)
        pygame.display.update()


if __name__ == "__main__":
    main()
