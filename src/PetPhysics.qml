import QtQuick

Item {
    id: phys

    // Screen dimensions bound from PanelWindow
    property real screenW: 1920
    property real screenH: 1080
    property real floorMargin: 4       // Small bottom offset above screen bottom

    // Pet visual size (uniform 180x180 canvas; Capoo's body occupies bottom ~55% of canvas)
    property real baseSize: 92
    property real sizeScale: 1.0
    readonly property real petW: Math.round(baseSize * sizeScale)
    readonly property real petH: Math.round(baseSize * sizeScale)

    // Top transparent headroom inside the 180x180 normalized sprite (~42% of petH)
    // Allowing petY down to -topHeadroom lets Capoo's feet perch on top of tiled windows
    // right under a top bar while keeping his ears 100% visible on screen!
    readonly property real topHeadroom: Math.round(petH * 0.40)

    // Position & velocity
    property real petX: 260
    property real petY: 900
    property real vx: 0
    property real vy: 0
    property int facing: 1             // -1 = left, 1 = right
    property int climbDir: -1          // -1 = climbing up, 1 = climbing down

    // Surface attachment state:
    // "floor" | "window_top" | "window_left" | "window_right" | "screen_left" | "screen_right" | "air" | "grabbed"
    property string surface: "floor"
    property string attachedWindowAddr: ""
    property var attachedWindow: null

    // Visible windows list from ContextWatcher
    property var windows: []

    // Physics tuning
    readonly property real gravity: 1850
    readonly property real walkSpeed: 105
    readonly property real runSpeed: 235
    readonly property real climbSpeed: 92
    readonly property real rollSpeed: 175

    // Movement intent set by PetBrain
    // "stop" | "walk" | "run" | "roll" | "climb_up" | "climb_down" | "seek_corner" | "seek_border"
    property string moveIntent: "stop"
    property real targetX: -1
    property var targetBorderWin: null
    property string targetBorderSide: "" // "left" | "right"

    signal landed(string newSurface)
    signal fellOffWindow()
    signal reachedCorner()
    signal latchedBorder()
    signal reachedClimbTop(var win)
    signal reachedClimbBottom()

    function floorY() {
        return Math.max(0, screenH - petH - floorMargin);
    }

    function windowTopPetY(win) {
        // Place Capoo's feet right on top of win.y, allowing transparent headroom above y=0
        return Math.max(-topHeadroom, win.y - petH + 6);
    }

    function findWindowByAddr(addr) {
        if (!addr || !windows) return null;
        for (var i = 0; i < windows.length; i++) {
            if (windows[i].address === addr) return windows[i];
        }
        return null;
    }

    // Called whenever Hyprland emits window geometry updates
    function reconcileAttachedWindow() {
        if (surface !== "window_top" && surface !== "window_left" && surface !== "window_right") {
            return;
        }
        var win = findWindowByAddr(attachedWindowAddr);
        if (!win) {
            detachAndFall();
            return;
        }
        if (attachedWindow) {
            var jumpDist = Math.abs(win.x - attachedWindow.x) + Math.abs(win.y - attachedWindow.y);
            if (jumpDist > 160) {
                detachAndFall();
                return;
            }
        }
        attachedWindow = win;
        if (surface === "window_top") {
            petY = windowTopPetY(win);
            if (petX + petW * 0.5 < win.x - 10 || petX + petW * 0.5 > win.x + win.w + 10) {
                detachAndFall();
            }
        } else if (surface === "window_left") {
            petX = clampXForBorder(win.x - petW + 4);
            petY = Math.max(windowTopPetY(win), Math.min(win.y + win.h - petH * 0.7, petY));
        } else if (surface === "window_right") {
            petX = clampXForBorder(win.x + win.w - 4);
            petY = Math.max(windowTopPetY(win), Math.min(win.y + win.h - petH * 0.7, petY));
        }
    }

    function clampXForBorder(x) {
        return Math.max(0, Math.min(screenW - petW, x));
    }

    function detachAndFall() {
        surface = "air";
        attachedWindowAddr = "";
        attachedWindow = null;
        moveIntent = "stop";
        vy = 60;
        vx = (Math.random() - 0.5) * 90;
        fellOffWindow();
    }

    function startGrab() {
        surface = "grabbed";
        attachedWindowAddr = "";
        attachedWindow = null;
        moveIntent = "stop";
        vx = 0;
        vy = 0;
    }

    function endGrab(throwVx, throwVy) {
        var latched = tryLatchNearbyBorder(petX, petY);
        if (latched) {
            vx = 0;
            vy = 0;
            landed(surface);
            return;
        }
        surface = "air";
        vx = Math.max(-750, Math.min(750, throwVx));
        vy = Math.max(-650, Math.min(650, throwVy));
    }

    function tryLatchNearbyBorder(px, py) {
        if (!windows || windows.length === 0) return false;
        var cx = px + petW * 0.5;
        var cy = py + petH * 0.5;
        var snapDist = 36;

        for (var i = 0; i < windows.length; i++) {
            var w = windows[i];
            if (w.h < petH * 1.3) continue;
            if (cy >= w.y + 12 && cy <= w.y + w.h - 12) {
                if (Math.abs((px + petW - 4) - w.x) < snapDist || Math.abs(cx - w.x) < snapDist) {
                    surface = "window_left";
                    attachedWindowAddr = w.address;
                    attachedWindow = w;
                    petX = clampXForBorder(w.x - petW + 4);
                    facing = 1;
                    return true;
                }
                if (Math.abs((px + 4) - (w.x + w.w)) < snapDist || Math.abs(cx - (w.x + w.w)) < snapDist) {
                    surface = "window_right";
                    attachedWindowAddr = w.address;
                    attachedWindow = w;
                    petX = clampXForBorder(w.x + w.w - 4);
                    facing = -1;
                    return true;
                }
            }
        }
        return false;
    }

    function pickClimbableWindow() {
        if (!windows || windows.length === 0) return null;
        var candidates = [];
        for (var i = 0; i < windows.length; i++) {
            var w = windows[i];
            if (w.h >= petH * 1.4 && w.w >= petW * 1.4 && w.fullscreen === 0) {
                candidates.push(w);
            }
        }
        if (candidates.length === 0) return null;
        return candidates[Math.floor(Math.random() * candidates.length)];
    }

    function step(dt) {
        if (surface === "grabbed") return;

        // 1. AIR / GRAVITY
        if (surface === "air") {
            var prevBottom = petY + petH;
            vy += gravity * dt;
            petX += vx * dt;
            petY += vy * dt;

            if (petX < 0) {
                petX = 0;
                vx = Math.abs(vx) * 0.45;
            } else if (petX > screenW - petW) {
                petX = screenW - petW;
                vx = -Math.abs(vx) * 0.45;
            }

            // Land on top edge of any non-fullscreen window (including tiled windows under top bar!)
            if (vy > 0 && windows && windows.length > 0) {
                var cx = petX + petW * 0.5;
                var currBottom = petY + petH;
                for (var i = 0; i < windows.length; i++) {
                    var w = windows[i];
                    if (w.fullscreen > 0) continue;
                    var surfaceY = w.y + 6;
                    if (cx >= w.x + 12 && cx <= w.x + w.w - 12 &&
                        prevBottom <= surfaceY + 18 && currBottom >= surfaceY) {
                        petY = windowTopPetY(w);
                        vx = 0;
                        vy = 0;
                        surface = "window_top";
                        attachedWindowAddr = w.address;
                        attachedWindow = w;
                        landed("window_top");
                        return;
                    }
                }
            }

            var fy = floorY();
            if (petY >= fy) {
                petY = fy;
                vx = 0;
                vy = 0;
                surface = "floor";
                attachedWindowAddr = "";
                attachedWindow = null;
                landed("floor");
            }
            return;
        }

        // 2. VERTICAL CLIMBING (window_left / window_right / screen_left / screen_right)
        if (surface === "window_left" || surface === "window_right" ||
            surface === "screen_left" || surface === "screen_right") {

            var minY = 6;
            var maxY = floorY();
            if ((surface === "window_left" || surface === "window_right") && attachedWindow) {
                minY = windowTopPetY(attachedWindow);
                maxY = Math.min(floorY(), attachedWindow.y + attachedWindow.h - petH);
            }

            if (moveIntent === "climb_up") {
                climbDir = -1;
                petY -= climbSpeed * dt;
                if (petY <= minY) {
                    petY = minY;
                    moveIntent = "stop";
                    if ((surface === "window_left" || surface === "window_right") && attachedWindow) {
                        // Hop cleanly onto the top border of the window (even tiled Firefox!)
                        var win = attachedWindow;
                        if (surface === "window_left") {
                            petX = Math.min(screenW - petW, win.x + 14);
                            facing = 1;
                        } else {
                            petX = Math.max(0, win.x + win.w - petW - 14);
                            facing = -1;
                        }
                        petY = windowTopPetY(win);
                        surface = "window_top";
                        reachedClimbTop(win);
                    } else {
                        // Reached top of screen edge: hop onto a top window if one exists, else climb down!
                        var topWin = pickClimbableWindow();
                        if (topWin) {
                            attachedWindow = topWin;
                            attachedWindowAddr = topWin.address;
                            surface = "window_top";
                            petY = windowTopPetY(topWin);
                            petX = Math.max(topWin.x + 12, Math.min(topWin.x + topWin.w - petW - 12, petX));
                            facing = petX > screenW * 0.5 ? -1 : 1;
                            reachedClimbTop(topWin);
                        } else {
                            reachedClimbTop(null);
                        }
                    }
                }
            } else if (moveIntent === "climb_down") {
                climbDir = 1;
                petY += climbSpeed * dt;
                if (petY >= maxY) {
                    petY = maxY;
                    moveIntent = "stop";
                    surface = "floor";
                    attachedWindowAddr = "";
                    attachedWindow = null;
                    petY = floorY();
                    reachedClimbBottom();
                }
            }
            return;
        }

        // 3. HORIZONTAL MOVEMENT (floor or window_top)
        var minX = 0;
        var maxX = screenW - petW;
        if (surface === "window_top" && attachedWindow) {
            minX = Math.max(0, attachedWindow.x - 6);
            maxX = Math.min(screenW - petW, attachedWindow.x + attachedWindow.w - petW + 6);
            petY = windowTopPetY(attachedWindow);
        } else {
            petY = floorY();
        }

        if (moveIntent === "seek_corner" || moveIntent === "seek_border") {
            if (targetX < 0) {
                moveIntent = "stop";
                reachedCorner();
                return;
            }
            var dx = targetX - petX;
            if (Math.abs(dx) <= 12) {
                petX = Math.max(minX, Math.min(maxX, targetX));
                var wasBorder = (moveIntent === "seek_border");
                moveIntent = "stop";
                if (wasBorder && targetBorderWin) {
                    attachedWindow = targetBorderWin;
                    attachedWindowAddr = targetBorderWin.address;
                    if (targetBorderSide === "left") {
                        surface = "window_left";
                        petX = clampXForBorder(targetBorderWin.x - petW + 4);
                        facing = 1;
                    } else {
                        surface = "window_right";
                        petX = clampXForBorder(targetBorderWin.x + targetBorderWin.w - 4);
                        facing = -1;
                    }
                    petY = Math.min(floorY(), Math.max(windowTopPetY(targetBorderWin) + 24, targetBorderWin.y + targetBorderWin.h - petH));
                    targetBorderWin = null;
                    latchedBorder();
                } else {
                    reachedCorner();
                }
            } else {
                facing = dx > 0 ? 1 : -1;
                var sp = Math.abs(dx) > 360 ? runSpeed * 0.85 : walkSpeed * 1.25;
                petX += facing * sp * dt;
                if (surface === "window_top" && (petX < minX || petX > maxX)) {
                    detachAndFall();
                }
            }
            return;
        }

        var speed = 0;
        if (moveIntent === "walk") speed = walkSpeed;
        else if (moveIntent === "run") speed = runSpeed;
        else if (moveIntent === "roll") speed = rollSpeed;

        if (speed > 0) {
            petX += facing * speed * dt;
            if (petX <= minX) {
                petX = minX;
                facing = 1;
            } else if (petX >= maxX) {
                petX = maxX;
                facing = -1;
            }
        }
    }
}
