import pygame
import sys
import random
import math

class Ball:
    def __init__(self):
        self.x = 300
        self.y = 500
        self.radius = 10
        self.vx = 0
        self.vy = 0

def generate_ground():
    ground = []
    heights = []
    slopes = []

    for _ in range(7):
        heights.append(300 + (random.random() - 0.5) * 200)
        #slopes.append((random.random() - 0.5) * 2)

    for i in range(6):
        for j in range(10):
            height = lerp_height(heights[i], heights[i + 1], j / 10)
            #height += 20 * lerp_slope(slopes[i], slopes[i + 1], j / 10)
            ground.append((200.0 * i + 20.0 * j, height))
    ground.append((1200.0, heights[6]))

    slopes.append(0.0)
    for i in range(60):
        slopes.append(math.atan(20 / (ground[i][1] - ground[i + 1][1])))

    return ground, slopes

def fade_height(x):
    return x * x * (x * (-2) + 3)

def fade_slope(x):
    return x * x * x * (x * (x * 6 - 15) + 10)

def lerp_height(a, b, x):
    return a * fade_height(1 - x) + b * fade_height(x)

def lerp_slope(a, b, x):
    return a * x * fade_slope(1 - x) + b * (x - 1) * fade_slope(x)

def draw_groud(ground):
    for i in range(60):
        ax = ground[i][0]
        ay = 600 - ground[i][1]
        bx = ground[i + 1][0]
        by = 600 - ground[i + 1][1]
        pygame.draw.line(DISPLAY, BLACK, (ax, ay), (bx, by), 5)


def ball_move(ball, gravity, ground, slopes):
    ball.vy += gravity / 60
    ball.x += ball.vx / 60
    ball.y += ball.vy / 60
    if ball.x < 0 or ball.x >= 1200:
        return False
    index = int(ball.x // 20) + 1
    if(ground[index][1] > ball.y):
        ball.y = ground[index - 1][1] + (ground[index][1] - ground[index - 1][1]) * (ball.x - 20 * (index - 1))/20
        vertical_vx = math.cos(slopes[index]) * (math.cos(slopes[index]) * ball.vx + math.sin(slopes[index]) * ball.vy)
        vertical_vy = math.sin(slopes[index]) * (math.cos(slopes[index]) * ball.vx + math.sin(slopes[index]) * ball.vy)
        parallel_vx = ball.vx - vertical_vx
        parallel_vy = ball.vy - vertical_vy
        slow = min(2, math.sqrt(parallel_vx * parallel_vx + parallel_vy * parallel_vy))
        parallel_vx -= slow * parallel_vx / math.sqrt(parallel_vx * parallel_vx + parallel_vy * parallel_vy)
        parallel_vy -= slow * parallel_vy / math.sqrt(parallel_vx * parallel_vx + parallel_vy * parallel_vy)
        ball.vx = -0.5 * vertical_vx + parallel_vx
        ball.vy = -0.5 * vertical_vy + parallel_vy
    return True

def draw_ball(ball):
    pygame.draw.circle(DISPLAY, BLACK, (ball.x, 600 - ball.y), ball.radius)

pygame.init()
FPS = 60
fpsClock = pygame.time.Clock()

DISPLAY = pygame.display.set_mode((1200,600))
pygame.display.set_caption("Golf")

BLACK = (  0,   0,   0)
WHITE = (255, 255, 255)
RED   = (255,   0,   0)
GREEN = (  0, 255,   0)
BLUE  = (  0,   0, 255)
SKY   = (133, 249, 255)

ground, slopes = generate_ground()
gravity = -600.0

ball = Ball()

while True:
    DISPLAY.fill(SKY)

    for event in pygame.event.get():
        if event.type == pygame.QUIT:
            pygame.quit()
            sys.exit()

        if event.type == pygame.KEYDOWN:
            if event.key == pygame.K_SPACE:
                ball = Ball()
                ground, slopes = generate_ground()

    if not ball_move(ball, gravity, ground, slopes):
        ball = Ball()
        ground, slopes = generate_ground()
        continue
        
    draw_groud(ground)
    draw_ball(ball)

    fpsClock.tick(FPS)

    pygame.display.update()