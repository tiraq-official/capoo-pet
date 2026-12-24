import QtQuick

Item {
    id: phys

    // Screen dimensions bound from PanelWindow
    property real screenW: 1920
    property real screenH: 1080
    property real floorMargin: 4       // Small bottom offset above screen bottom

    // Pet visual size
    property real baseSize: 96
    property real sizeScale: 1.0
    readonly property real petW: Math.round(baseSize * sizeScale)
    readonly property real petH: Math.round(baseSize * sizeScale)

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
    readonly property real climbSpeed: 88
    readonly property real rollSpeed: 175

    // Movement intent set by PetBrain
    property string moveIntent: "stop"  // "stop" | "walk" | "run" | "roll" | "climb_up" | "climb_down" | "seek_corner" | "seek_border"
    property real targetX: -1
    property var targetBorderWin: null
    property string targetBorderSide: "" // "left" | "right"

    signal landed(string newSurface)
    signal fellOffWindow()
    signal reachedTarget()
    signal reachedClimbTop(var win)

    function floorY() {
        return Math.max(0, screenH - petH - floorMargin);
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
            // Window closed or switched workspace -> Capoo loses grip and falls!
            detachAndFall();
            return;
        }
        // Check if window was yanked far away abruptly
        if (attachedWindow) {
            var jumpDist = Math.abs(win.x - attachedWindow.x) + Math.abs(win.y - attachedWindow.y);
            if (jumpDist > 160) {
                detachAndFall();
                return;
            }
        }
        attachedWindow = win;
        // Keep glued smoothly to updated border coordinates
        if (surface === "window_top") {
            petY = Math.max(0, win.y - petH + 6);
            if (petX + petW * 0.5 < win.x || petX + petW * 0.5 > win.x + win.w) {
                detachAndFall();
            }
        } else if (surface === "window_left") {
            petX = clampXForBorder(win.x - petW + 14);
            petY = Math.max(win.y - petH * 0.3, Math.min(win.y + win.h - petH * 0.7, petY));
        } else if (surface === "window_right") {
            petX = clampXForBorder(win.x + win.w - 14);
            petY = Math.max(win.y - petH * 0.3, Math.min(win.y + win.h - petH * 0.7, petY));
        }
    }

    function clampXForBorder(x) {
        return Math.max(0, Math.min(screenW - petW, x));
    }

    function detachAndFall() {
        surface = "air";
        attachedWindowAddr = "";
        attachedWindow = null;
        vy = 60;
        vx = (Math.random() - 0.5) * 90;
        fellOffWindow();
    }

    function startGrab() {
        surface = "grabbed";
        attachedWindowAddr = "";
        attachedWindow = null;
        vx = 0;
        vy = 0;
    }

    function endGrab(throwVx, throwVy) {
        // Check if dropped right next to a vertical window border -> latch on!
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
            if (w.h < petH * 1.4) continue;
            if (cy >= w.y + 12 && cy <= w.y + w.h - 12) {
                // Near left border of window
                if (Math.abs((px + petW - 14) - w.x) < snapDist || Math.abs(cx - w.x) < snapDist) {
                    surface = "window_left";
                    attachedWindowAddr = w.address;
                    attachedWindow = w;
                    petX = clampXForBorder(w.x - petW + 14);
                    facing = 1; // Feet cling toward the right (window's left border)
                    return true;
                }
                // Near right border of window
                if (Math.abs((px + 14) - (w.x + w.w)) < snapDist || Math.abs(cx - (w.x + w.w)) < snapDist) {
                    surface = "window_right";
                    attachedWindowAddr = w.address;
                    attachedWindow = w;
                    petX = clampXForBorder(w.x + w.w - 14);
                    facing = -1; // Feet cling toward the left (window's right border)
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
            if (w.h >= petH * 1.6 && w.w >= petW * 1.5 && w.fullscreen === 0) {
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

            // Bounce softly off screen left/right walls
            if (petX < 0) {
                petX = 0;
                vx = Math.abs(vx) * 0.45;
            } else if (petX > screenW - petW) {
                petX = screenW - petW;
                vx = -Math.abs(vx) * 0.45;
            }

            // Check landing on top edge of a visible window (only when falling downward)
            if (vy > 0 && windows && windows.length > 0) {
                var cx = petX + petW * 0.5;
                var currBottom = petY + petH;
                for (var i = 0; i < windows.length; i++) {
                    var w = windows[i];
                    if (w.fullscreen > 0 || w.y < petH * 0.65) continue;
                    var surfaceY = w.y + 6;
                    if (cx >= w.x + 12 && cx <= w.x + w.w - 12 &&
                        prevBottom <= surfaceY + 14 && currBottom >= surfaceY) {
                        petY = Math.max(0, w.y - petH + 6);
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

            // Land on screen floor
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

            var minY = 20;
            var maxY = floorY();
            if ((surface === "window_left" || surface === "window_right") && attachedWindow) {
                minY = Math.max(8, attachedWindow.y - petH + 6);
                maxY = Math.min(floorY(), attachedWindow.y + attachedWindow.h - petH);
            }

            if (moveIntent === "climb_up") {
                climbDir = -1;
                petY -= climbSpeed * dt;
                if (petY <= minY) {
                    petY = minY;
                    if ((surface === "window_left" || surface === "window_right") && attachedWindow && attachedWindow.y >= petH * 0.65) {
                        // Hop cleanly onto the top edge of the window!
                        var win = attachedWindow;
                        if (surface === "window_left") {
                            petX = Math.min(screenW - petW, win.x + 12);
                            facing = 1;
                        } else {
                            petX = Math.max(0, win.x + win.w - petW - 12);
                            facing = -1;
                        }
                        petY = Math.max(0, win.y - petH + 6);
                        surface = "window_top";
                        reachedClimbTop(win);
                    } else {
                        reachedTarget();
                    }
                }
            } else if (moveIntent === "climb_down") {
                climbDir = 1;
                petY += climbSpeed * dt;
                if (petY >= maxY) {
                    petY = maxY;
                    if (petY >= floorY() - 8) {
                        surface = "floor";
                        attachedWindowAddr = "";
                        attachedWindow = null;
                    }
                    reachedTarget();
                }
            }
            return;
        }

        // 3. HORIZONTAL MOVEMENT (floor or window_top)
        var minX = 0;
        var maxX = screenW - petW;
        if (surface === "window_top" && attachedWindow) {
            minX = Math.max(0, attachedWindow.x - 8);
            maxX = Math.min(screenW - petW, attachedWindow.x + attachedWindow.w - petW + 8);
            petY = Math.max(0, attachedWindow.y - petH + 6);
        } else {
            petY = floorY();
        }

        if (moveIntent === "seek_corner" || moveIntent === "seek_border") {
            if (targetX < 0) {
                reachedTarget();
                return;
            }
            var dx = targetX - petX;
            if (Math.abs(dx) <= 10) {
                petX = Math.max(minX, Math.min(maxX, targetX));
                if (moveIntent === "seek_border" && targetBorderWin) {
                    // Latch onto the target window border!
                    attachedWindow = targetBorderWin;
                    attachedWindowAddr = targetBorderWin.address;
                    if (targetBorderSide === "left") {
                        surface = "window_left";
                        petX = clampXForBorder(targetBorderWin.x - petW + 14);
                        facing = 1;
                    } else {
                        surface = "window_right";
                        petX = clampXForBorder(targetBorderWin.x + targetBorderWin.w - 14);
                        facing = -1;
                    }
                    petY = Math.min(floorY(), Math.max(targetBorderWin.y, targetBorderWin.y + targetBorderWin.h - petH));
                    targetBorderWin = null;
                }
                reachedTarget();
            } else {
                facing = dx > 0 ? 1 : -1;
                var sp = Math.abs(dx) > 360 ? runSpeed * 0.85 : walkSpeed * 1.25;
                petX += facing * sp * dt;
                if (surface === "window_top" && (petX < minX || petX > maxX)) {
                    // Step off window top to reach target on floor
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
