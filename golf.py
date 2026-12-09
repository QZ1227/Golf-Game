# 目前的功能         ：生成地形、球的移動和碰撞(包括風)
# 需要加入的功能     ：控制球、一局有幾次機會
# 有也行沒有也行的功能：根據風速大小移動的雲(到底要這個幹嘛)、
#                    水池(球掉進去就要放回起點)、
#                    沙坑(碰撞後反彈速度極小，在沙坑擊打球的力量也極小)   (不是我們根本來不及做這麼多，還有打的必要嗎)

import pygame
import sys
import random
import math

# 球
class Ball:
    def __init__(self):
        self.x = 300
        self.y = 500
        self.radius = 10
        self.vx = 0
        self.vy = 0

# 生成連續且自然的地形，分為6段，每段又分10小段，所以只存了61個(x, y)在ground裡
# 其實也可以把每個x對應的y都算好存進ground，後續就不用重算
def generate_ground():
    ground = []     # 這裡ground的每一項存的是(x, y)，所以是二維陣列
    heights = []
    slopes = []

    for _ in range(7):
        heights.append(300 + (random.random() - 0.5) * 200)

    for i in range(6):
        for j in range(10):
            height = lerp_height(heights[i], heights[i + 1], j / 10)
            ground.append((200.0 * i + 20.0 * j, height))
    ground.append((1200.0, heights[6]))

    slopes.append(0.0)
    for i in range(60):
        # 這裡把斜率用arctan()轉成角度存起來
        slopes.append(math.atan(20 / (ground[i][1] - ground[i + 1][1])))

    return ground, slopes

# 神秘的函數
def fade_height(x):
    return x * x * (x * (-2) + 3)

# 另一個神祕函數
def lerp_height(a, b, x):
    return a * fade_height(1 - x) + b * fade_height(x)

# 畫出地表曲線
def draw_groud(ground):
    for i in range(60):
        ax = ground[i][0]
        ay = 600 - ground[i][1]
        bx = ground[i + 1][0]
        by = 600 - ground[i + 1][1]
        pygame.draw.line(DISPLAY, BLACK, (ax, ay), (bx, by), 5)

# 球的移動、碰撞邏輯
def ball_move(ball, gravity, ground, slopes):
    # 先移動
    ball.vy += gravity / 60
    ball.x += ball.vx / 60
    ball.y += ball.vy / 60

    # 超出邊界就回傳false，避免越界存取陣列
    if ball.x < 0 or ball.x >= 1200:
        return False

    # 計算球在哪一個區間
    index = int(ball.x // 20) + 1

    # 發生碰撞，現在是用y和此區間的最大值比較，改成球心與直線的距離比較好
    if(ground[index][1] > ball.y):
        ball.y = ground[index - 1][1] + (ground[index][1] - ground[index - 1][1]) * (ball.x - 20 * (index - 1))/20

        # 用投影矩陣的方式找出垂直於切線的速度分量
        vertical_vx = math.cos(slopes[index]) * (math.cos(slopes[index]) * ball.vx + math.sin(slopes[index]) * ball.vy)
        vertical_vy = math.sin(slopes[index]) * (math.cos(slopes[index]) * ball.vx + math.sin(slopes[index]) * ball.vy)

        # 平行分量
        parallel_vx = ball.vx - vertical_vx
        parallel_vy = ball.vy - vertical_vy

        # slow是磨擦力造成的減速，名字取的不太好。數值2可以再調
        slow = min(2, math.sqrt(parallel_vx * parallel_vx + parallel_vy * parallel_vy))

        # 減去slow，也就是摩擦力造成的減速
        parallel_vx -= slow * parallel_vx / math.sqrt(parallel_vx * parallel_vx + parallel_vy * parallel_vy)
        parallel_vy -= slow * parallel_vy / math.sqrt(parallel_vx * parallel_vx + parallel_vy * parallel_vy)

        # 將垂直分量x0.5，模擬碰撞造成的能量損失，再加上平行分量，成為新速度
        ball.vx = -0.5 * vertical_vx + parallel_vx
        ball.vy = -0.5 * vertical_vy + parallel_vy
    return True

# 就是畫圓
def draw_ball(ball):
    pygame.draw.circle(DISPLAY, BLACK, (ball.x, 600 - ball.y), ball.radius)

# FPS控制
pygame.init()
FPS = 60
fpsClock = pygame.time.Clock()

# 視窗
DISPLAY = pygame.display.set_mode((1200,600))
pygame.display.set_caption("Golf")

# 一些顏色
BLACK = (  0,   0,   0)
WHITE = (255, 255, 255)
RED   = (255,   0,   0)
GREEN = (  0, 255,   0)
BLUE  = (  0,   0, 255)
SKY   = (133, 249, 255)

# 重力加速度
gravity = -600.0

# 地形、球初始化
ground, slopes = generate_ground()
ball = Ball()

# 遊戲主迴圈
while True:
    # 畫面刷新
    DISPLAY.fill(SKY)

    # 讀取鍵盤輸入
    for event in pygame.event.get():
        if event.type == pygame.QUIT:
            pygame.quit()
            sys.exit()

        if event.type == pygame.KEYDOWN:
            if event.key == pygame.K_SPACE:
                ball = Ball()
                ground, slopes = generate_ground()

    # 如果球跑到視窗外，就重新放球
    if not ball_move(ball, gravity, ground, slopes):
        ball = Ball()

    # 畫面渲染，尚未刷新畫面
    draw_groud(ground)
    draw_ball(ball)

    # 等待直到1幀的時間過去，asm的寫法可能會不一樣
    fpsClock.tick(FPS)

    # 實際刷新畫面
    pygame.display.update()