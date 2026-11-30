
extends Node2D

const PLAYER_SPEED := 850.0
const PLAYER_RADIUS := 22.0
const MAX_HEALTH := 3

var state := "menu"
var player_pos := Vector2.ZERO
var target_pos := Vector2.ZERO
var health := MAX_HEALTH
var score := 0
var best_score := 0

var enemies: Array = []
var bullets: Array = []
var particles: Array = []
var gems: Array = []

var spawn_timer := 0.0
var shoot_timer := 0.0
var elapsed := 0.0
var dragging := false

var font: Font


func _ready():
    font = ThemeDB.fallback_font
    best_score = int(ConfigFile.new().get_value("game", "best", 0))
    start_menu()
    set_process(true)


func start_menu():
    state = "menu"
    queue_redraw()


func start_game():
    var size = get_viewport_rect().size
    player_pos = Vector2(size.x / 2.0, size.y * 0.78)
    target_pos = player_pos

    health = MAX_HEALTH
    score = 0
    elapsed = 0.0

    enemies.clear()
    bullets.clear()
    particles.clear()
    gems.clear()

    spawn_timer = 0.0
    shoot_timer = 0.0
    dragging = false

    state = "playing"
    queue_redraw()


func _process(delta):
    if state != "playing":
        queue_redraw()
        return

    elapsed += delta
    spawn_timer += delta
    shoot_timer += delta

    var size = get_viewport_rect().size

    player_pos = player_pos.move_toward(
        target_pos,
        PLAYER_SPEED * delta
    )

    player_pos.x = clampf(player_pos.x, 25.0, size.x - 25.0)
    player_pos.y = clampf(player_pos.y, 100.0, size.y - 30.0)

    var spawn_rate = maxf(0.30, 0.95 - elapsed * 0.008)

    if spawn_timer >= spawn_rate:
        spawn_enemy()
        spawn_timer = 0.0

    if shoot_timer >= 0.38:
        shoot_enemy()
        shoot_timer = 0.0

    update_bullets(delta)
    update_enemies(delta)
    update_gems(delta)
    update_particles(delta)

    if health <= 0:
        game_over()

    queue_redraw()


func spawn_enemy():
    var size = get_viewport_rect().size

    var enemy = {
        "pos": Vector2(randf_range(35.0, size.x - 35.0), -35.0),
        "speed": randf_range(100.0, 170.0) + elapsed * 2.0,
        "radius": randf_range(17.0, 25.0),
        "hp": 1 + int(elapsed / 35.0)
    }

    enemies.append(enemy)


func shoot_enemy():
    if enemies.is_empty():
        return

    var nearest = -1
    var nearest_distance = INF

    for i in range(enemies.size()):
        var distance = player_pos.distance_to(enemies[i]["pos"])

        if distance < nearest_distance:
            nearest_distance = distance
            nearest = i

    if nearest == -1:
        return

    var direction = (
        enemies[nearest]["pos"] - player_pos
    ).normalized()

    bullets.append({
        "pos": player_pos + direction * 25.0,
        "velocity": direction * 850.0,
        "life": 1.5
    })


func update_bullets(delta):
    for i in range(bullets.size() - 1, -1, -1):
        var bullet = bullets[i]

        bullet["pos"] += bullet["velocity"] * delta
        bullet["life"] -= delta

        var hit_index = -1

        for j in range(enemies.size()):
            var enemy = enemies[j]

            if bullet["pos"].distance_to(enemy["pos"]) < enemy["radius"] + 9.0:
                hit_index = j
                break

        if hit_index >= 0:
            var enemy = enemies[hit_index]
            enemy["hp"] -= 1

            burst(bullet["pos"], Color.CYAN, 5)
            bullets.remove_at(i)

            if enemy["hp"] <= 0:
                burst(enemy["pos"], Color(1.0, 0.12, 0.55), 14)
                gems.append({"pos": enemy["pos"], "life": 10.0})
                enemies.remove_at(hit_index)
                score += 10

            continue

        if bullet["life"] <= 0:
            bullets.remove_at(i)


func update_enemies(delta):
    for i in range(enemies.size() - 1, -1, -1):
        var enemy = enemies[i]

        var direction = (
            player_pos - enemy["pos"]
        ).normalized()

        enemy["pos"] += direction * enemy["speed"] * delta

        if enemy["pos"].distance_to(player_pos) < PLAYER_RADIUS + enemy["radius"]:
            enemies.remove_at(i)
            health -= 1
            burst(player_pos, Color.RED, 20)


func update_gems(delta):
    for i in range(gems.size() - 1, -1, -1):
        var gem = gems[i]

        gem["life"] -= delta

        if gem["pos"].distance_to(player_pos) < 35.0:
            score += 5
            burst(gem["pos"], Color.YELLOW, 7)
            gems.remove_at(i)
        elif gem["life"] <= 0:
            gems.remove_at(i)


func burst(pos: Vector2, color: Color, amount: int):
    for i in range(amount):
        var angle = randf() * TAU
        var speed = randf_range(70.0, 280.0)

        particles.append({
            "pos": pos,
            "velocity": Vector2.RIGHT.rotated(angle) * speed,
            "life": randf_range(0.25, 0.65),
            "color": color
        })


func update_particles(delta):
    for i in range(particles.size() - 1, -1, -1):
        var p = particles[i]

        p["pos"] += p["velocity"] * delta
        p["velocity"] *= 0.94
        p["life"] -= delta

        if p["life"] <= 0:
            particles.remove_at(i)


func game_over():
    state = "gameover"
    dragging = false

    if score > best_score:
        best_score = score

        var save = ConfigFile.new()
        save.set_value("game", "best", best_score)
        save.save("user://save.cfg")


func _input(event):
    if event is InputEventScreenTouch:
        if event.pressed:
            handle_press(event.position)
        else:
            dragging = false

    elif event is InputEventScreenDrag:
        if dragging and state == "playing":
            target_pos = event.position

    elif event is InputEventMouseButton:
        if event.button_index == MOUSE_BUTTON_LEFT:
            if event.pressed:
                handle_press(event.position)
            else:
                dragging = false

    elif event is InputEventMouseMotion:
        if dragging and state == "playing":
            target_pos = event.position


func handle_press(pos: Vector2):
    if state != "playing":
        start_game()
        return

    dragging = true
    target_pos = pos


func draw_text_center(text: String, y: float, size: int, color: Color):
    if font == null:
        return

    var width = font.get_string_size(
        text,
        HORIZONTAL_ALIGNMENT_LEFT,
        -1,
        size
    ).x

    draw_string(
        font,
        Vector2((get_viewport_rect().size.x - width) / 2.0, y),
        text,
        HORIZONTAL_ALIGNMENT_LEFT,
        -1,
        size,
        color
    )


func _draw():
    var size = get_viewport_rect().size

    draw_rect(
        Rect2(Vector2.ZERO, size),
        Color("#080b19")
    )

    for x in range(0, int(size.x) + 1, 45):
        draw_line(
            Vector2(x, 0),
            Vector2(x, size.y),
            Color(0.0, 0.8, 1.0, 0.055),
            1.0
        )

    for y in range(0, int(size.y) + 1, 45):
        draw_line(
            Vector2(0, y),
            Vector2(size.x, y),
            Color(0.0, 0.8, 1.0, 0.055),
            1.0
        )

    if state == "menu":
        draw_text_center("NEONSURVIVOR", size.y * 0.34, 39, Color.CYAN)
        draw_text_center("SURVIVE THE DARK", size.y * 0.40, 17, Color.WHITE)
        draw_button(size.y * 0.58, "START GAME")
        draw_text_center("TAP TO BEGIN", size.y * 0.70, 16, Color.GRAY)
        return

    for enemy in enemies:
        var p: Vector2 = enemy["pos"]
        var r: float = enemy["radius"]

        draw_circle(p, r + 8.0, Color(1.0, 0.0, 0.4, 0.12))
        draw_circle(p, r, Color("#ff267c"))
        draw_circle(p, r * 0.4, Color("#ffd5ed"))

    for bullet in bullets:
        draw_circle(bullet["pos"], 10.0, Color(0.0, 1.0, 1.0, 0.2))
        draw_circle(bullet["pos"], 5.0, Color.CYAN)

    for gem in gems:
        var p: Vector2 = gem["pos"]
        draw_colored_polygon(
            PackedVector2Array([
                p + Vector2(0, -9),
                p + Vector2(9, 0),
                p + Vector2(0, 9),
                p + Vector2(-9, 0)
            ]),
            Color.YELLOW
        )

    for particle in particles:
        var p: Vector2 = particle["pos"]
        var alpha: float = clampf(particle["life"] * 2.0, 0.0, 1.0)
        var c: Color = particle["color"]
        c.a = alpha
        draw_circle(p, 3.0, c)

    draw_circle(player_pos, 32.0, Color(0.0, 0.9, 1.0, 0.12))
    draw_circle(player_pos, PLAYER_RADIUS, Color.CYAN)
    draw_circle(player_pos, 8.0, Color.WHITE)

    draw_string(font, Vector2(25, 48), "SCORE: " + str(score), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.CYAN)
    draw_string(font, Vector2(25, 82), "HP: " + str(health), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("#ff4b8c"))

    if state == "gameover":
        draw_rect(
            Rect2(Vector2.ZERO, size),
            Color(0.0, 0.0, 0.05, 0.78)
        )

        draw_text_center("GAME OVER", size.y * 0.39, 43, Color("#ff398b"))
        draw_text_center("SCORE: " + str(score), size.y * 0.46, 25, Color.WHITE)
        draw_text_center("BEST: " + str(best_score), size.y * 0.51, 20, Color.CYAN)
        draw_button(size.y * 0.59, "PLAY AGAIN")


func draw_button(y: float, text: String):
    var size = get_viewport_rect().size
    var rect = Rect2(
        Vector2(size.x / 2.0 - 125, y),
        Vector2(250, 65)
    )

    draw_rect(rect, Color(0.0, 0.8, 1.0, 0.16))
    draw_rect(rect, Color.CYAN, false, 2.0)
    draw_text_center(text, y + 42, 23, Color.WHITE)
