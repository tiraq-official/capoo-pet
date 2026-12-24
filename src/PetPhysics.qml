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

    // Transparent headroom at top of the 180x180 sprite (~40% of petH)
    readonly property real topHeadroom: Math.round(petH * 0.40)

    // Position, velocity & dynamic sprite tilt/rotation
    property real petX: 260
    property real petY: 900
    property real vx: 0
    property real vy: 0
    property real fallStartY: 900
    property real spriteAngle: 0
    property real spriteScaleX: 1.0
    property real spriteScaleY: 1.0
    property int facing: 1             // -1 = left, 1 = right
    property int climbDir: -1          // -1 = climbing up, 1 = climbing down

    // Surface attachment state:
    // "floor" | "window_top" | "window_left" | "window_right" | "screen_left" | "screen_right" | "air" | "grabbed" | "transition"
    property string surface: "floor"
    property string attachedWindowAddr: ""
    property var attachedWindow: null

    // Smooth curved transition state (mantle_up | mantle_down | leap_border)
    property string transKind: ""
    property real transT: 0
    property real transDur: 0.38
    property real transStartX: 0
    property real transStartY: 0
    property real transEndX: 0
    property real transEndY: 0
    property real transArcX: 0
    property real transArcHeight: 24
    property real transStartAngle: 0
    property real transEndAngle: 0
    property string transEndSurface: ""
    property int transEndFacing: 1
    property var transWin: null

    // Visible windows list from ContextWatcher
    property var windows: []

    // Physics tuning
    readonly property real gravity: 1850
    readonly property real walkSpeed: 105
    readonly property real runSpeed: 235
    readonly property real climbSpeed: 92
    readonly property real rollSpeed: 175

    // Movement intent set by PetBrain:
    // "stop" | "walk" | "run" | "roll" | "climb_up" | "climb_down" | "seek_corner" | "seek_border" | "seek_descend"
    property string moveIntent: "stop"
    property real targetX: -1
    property var targetBorderWin: null
    property string targetBorderSide: "" // "left" | "right"

    signal landed(string newSurface, bool hardFall)
    signal fellOffWindow()
    signal reachedCorner()
    signal latchedBorder(bool descending)
    signal reachedClimbTop(var win)
    signal reachedClimbBottom()
    signal transitionStarted(string kind)

    function floorY() {
        return Math.max(0, screenH - petH - floorMargin);
    }

    function windowTopPetY(win) {
        return Math.max(-topHeadroom, win.y - petH + 6);
    }

    // Compute exact { x, facing } so Capoo's 6 feet in climb.gif cling PIXEL-FLUSH to the border!
    function borderAttachGeom(win, side) {
        var bodyW = petW * 0.55;
        if (side === "left") {
            if (win.x >= bodyW) {
                return { x: win.x - petW + 2, facing: 1 };
            }
            return { x: Math.max(0, win.x - 2), facing: -1 };
        } else {
            if (win.x + win.w <= screenW - bodyW) {
                return { x: win.x + win.w - 2, facing: -1 };
            }
            return { x: Math.min(screenW - petW, win.x + win.w - petW + 2), facing: 1 };
        }
    }

    function applyWindowBorderAttach(win, side) {
        var g = borderAttachGeom(win, side);
        attachedWindow = win;
        attachedWindowAddr = win.address;
        surface = (side === "left") ? "window_left" : "window_right";
        petX = g.x;
        facing = g.facing;
        spriteAngle = 0;
        spriteScaleX = 1.0;
        spriteScaleY = 1.0;
    }

    function startArcTransition(kind, endX, endY, arcH, dur, startAng, endAng, endSurf, endFac, win, arcX) {
        transKind = kind;
        transT = 0;
        transDur = dur;
        transStartX = petX;
        transStartY = petY;
        transEndX = endX;
        transEndY = endY;
        transArcX = (arcX !== undefined) ? arcX : 0;
        transArcHeight = arcH;
        transStartAngle = startAng;
        transEndAngle = endAng;
        transEndSurface = endSurf;
        transEndFacing = endFac;
        transWin = win;

        surface = "transition";
        moveIntent = "stop";
        vx = 0;
        vy = 0;
        spriteAngle = startAng;
        spriteScaleX = 1.0;
        spriteScaleY = 1.0;
        transitionStarted(kind);
    }

    function findWindowByAddr(addr) {
        if (!addr || !windows) return null;
        for (var i = 0; i < windows.length; i++) {
            if (windows[i].address === addr) return windows[i];
        }
        return null;
    }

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
            var gl = borderAttachGeom(win, "left");
            petX = gl.x;
            facing = gl.facing;
            petY = Math.max(windowTopPetY(win), Math.min(win.y + win.h - petH * 0.7, petY));
        } else if (surface === "window_right") {
            var gr = borderAttachGeom(win, "right");
            petX = gr.x;
            facing = gr.facing;
            petY = Math.max(windowTopPetY(win), Math.min(win.y + win.h - petH * 0.7, petY));
        }
    }

    function detachAndFall() {
        surface = "air";
        attachedWindowAddr = "";
        attachedWindow = null;
        moveIntent = "stop";
        spriteAngle = 0;
        spriteScaleX = 1.0;
        spriteScaleY = 1.0;
        fallStartY = petY;
        vy = 60;
        vx = (Math.random() - 0.5) * 90;
        fellOffWindow();
    }

    function startGrab() {
        surface = "grabbed";
        attachedWindowAddr = "";
        attachedWindow = null;
        moveIntent = "stop";
        spriteAngle = 0;
        spriteScaleX = 1.0;
        spriteScaleY = 1.0;
        vx = 0;
        vy = 0;
    }

    function endGrab(throwVx, throwVy) {
        var latched = tryLatchNearbyBorder(petX, petY);
        if (latched) {
            vx = 0;
            vy = 0;
            landed(surface, false);
            return;
        }
        surface = "air";
        fallStartY = petY;
        vx = Math.max(-750, Math.min(750, throwVx));
        vy = Math.max(-650, Math.min(650, throwVy));
    }

    function tryLatchNearbyBorder(px, py) {
        if (!windows || windows.length === 0) return false;
        var cx = px + petW * 0.5;
        var cy = py + petH * 0.5;
        var snapDist = 40;

        for (var i = 0; i < windows.length; i++) {
            var w = windows[i];
            if (w.h < petH * 1.3) continue;
            if (cy >= w.y + 12 && cy <= w.y + w.h - 12) {
                if (Math.abs(px - w.x) < snapDist || Math.abs(cx - w.x) < snapDist) {
                    applyWindowBorderAttach(w, "left");
                    return true;
                }
                if (Math.abs((px + petW) - (w.x + w.w)) < snapDist || Math.abs(cx - (w.x + w.w)) < snapDist) {
                    applyWindowBorderAttach(w, "right");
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

        // 0. BOUNCY SPRING-JUMP / LEAP ARC TRANSITION
        if (surface === "transition") {
            transT = Math.min(1.0, transT + dt / Math.max(0.05, transDur));

            if (transKind === "spring_up" || transKind === "spring_down") {
                var jumpDir = (transEndX >= transStartX) ? 1 : -1;
                if (transT < 0.22) {
                    // Phase 1: Coil / crouch anticipation like a spring
                    var c = Math.sin((transT / 0.22) * Math.PI * 0.5);
                    petX = transStartX;
                    petY = transStartY;
                    spriteScaleX = 1.0 + 0.26 * c;
                    spriteScaleY = 1.0 - 0.28 * c;
                    spriteAngle = -jumpDir * 8.0 * c;
                } else if (transT < 0.84) {
                    // Phase 2: Spring launch & parabolic arc onto target surface
                    var a = (transT - 0.22) / 0.62;
                    var ux = 1.0 - Math.pow(1.0 - a, 1.55);
                    var arc = 4.0 * a * (1.0 - a);
                    petX = transStartX + (transEndX - transStartX) * ux;
                    petY = Math.max(-topHeadroom, transStartY + (transEndY - transStartY) * a - arc * transArcHeight);

                    // Cartoon stretch on takeoff, round at apex, slight stretch before landing
                    var stretch = Math.sin(a * Math.PI);
                    if (a < 0.45) {
                        var st = 1.0 - (a / 0.45);
                        spriteScaleX = 1.0 - 0.16 * st;
                        spriteScaleY = 1.0 + 0.22 * st;
                    } else {
                        spriteScaleX = 1.0 - 0.06 * (1.0 - stretch);
                        spriteScaleY = 1.0 + 0.08 * (1.0 - stretch);
                    }
                    spriteAngle = jumpDir * (14.0 * (1.0 - 2.0 * a));
                } else {
                    // Phase 3: Soft elastic landing squash-and-rebound
                    var q = (transT - 0.84) / 0.16;
                    var sq = Math.sin(q * Math.PI);
                    petX = transEndX;
                    petY = transEndY;
                    spriteScaleX = 1.0 + 0.22 * sq;
                    spriteScaleY = 1.0 - 0.22 * sq;
                    spriteAngle = 0;
                }
            } else {
                // Smoothstep arc for leap_border
                var u = transT * transT * (3.0 - 2.0 * transT);
                var s = Math.sin(transT * Math.PI);
                petX = transStartX + (transEndX - transStartX) * u + s * transArcX;
                petY = Math.max(-topHeadroom, transStartY + (transEndY - transStartY) * u - s * transArcHeight);
                spriteAngle = transStartAngle + (transEndAngle - transStartAngle) * u;
                spriteScaleX = 1.0 - 0.08 * s;
                spriteScaleY = 1.0 + 0.10 * s;
            }

            if (transT >= 1.0) {
                petX = transEndX;
                petY = transEndY;
                spriteAngle = 0;
                spriteScaleX = 1.0;
                spriteScaleY = 1.0;
                facing = transEndFacing;
                surface = transEndSurface;
                if (transWin) {
                    attachedWindow = transWin;
                    attachedWindowAddr = transWin.address;
                }
                var doneKind = transKind;
                var doneWin = transWin;
                transKind = "";
                transWin = null;

                if (doneKind === "spring_up") {
                    reachedClimbTop(doneWin);
                } else if (doneKind === "spring_down") {
                    latchedBorder(true);
                } else if (doneKind === "leap_border") {
                    latchedBorder(false);
                }
            }
            return;
        }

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

            if (vy > 0 && windows && windows.length > 0) {
                var cx = petX + petW * 0.5;
                var currBottom = petY + petH;
                for (var i = 0; i < windows.length; i++) {
                    var w = windows[i];
                    if (w.fullscreen > 0) continue;
                    var surfaceY = w.y + 6;
                    if (cx >= w.x + 12 && cx <= w.x + w.w - 12 &&
                        prevBottom <= surfaceY + 18 && currBottom >= surfaceY) {
                        var impactVyW = vy;
                        var dropDistW = petY - fallStartY;
                        petY = windowTopPetY(w);
                        vx = 0;
                        vy = 0;
                        surface = "window_top";
                        attachedWindowAddr = w.address;
                        attachedWindow = w;
                        landed("window_top", impactVyW > 480 || dropDistW > 170);
                        return;
                    }
                }
            }

            var fy = floorY();
            if (petY >= fy) {
                var impactVy = vy;
                var dropDist = fy - fallStartY;
                petY = fy;
                vx = 0;
                vy = 0;
                surface = "floor";
                attachedWindowAddr = "";
                attachedWindow = null;
                landed("floor", impactVy > 480 || dropDist > 170);
            }
            return;
        }

        // 2. VERTICAL CLIMBING
        if (surface === "window_left" || surface === "window_right" ||
            surface === "screen_left" || surface === "screen_right") {

            var minY = 6;
            var maxY = floorY();
            if ((surface === "window_left" || surface === "window_right") && attachedWindow) {
                // Trigger corner crawl right when caterpillar Capoo's head reaches the window's top corner
                minY = Math.max(-topHeadroom, attachedWindow.y - petH * 0.08);
                maxY = Math.min(floorY(), attachedWindow.y + attachedWindow.h - petH);
            }

            if (moveIntent === "climb_up") {
                climbDir = -1;
                petY -= climbSpeed * dt;
                if (petY <= minY) {
                    petY = minY;
                    moveIntent = "stop";
                    if ((surface === "window_left" || surface === "window_right") && attachedWindow) {
                        // Bouncy cartoon spring-jump off the corner right onto the top bar!
                        var win = attachedWindow;
                        var fromLeft = (surface === "window_left");
                        var endX = fromLeft
                            ? Math.min(screenW - petW, win.x + 22)
                            : Math.max(0, win.x + win.w - petW - 22);
                        var endY = windowTopPetY(win);
                        var endFac = fromLeft ? 1 : -1;
                        // Align compact jump sprite right at the corner where caterpillar's head reached
                        petY = Math.max(-topHeadroom, win.y - petH * 0.42);
                        facing = endFac;
                        startArcTransition("spring_up", endX, endY, 42, 0.48, 0, 0, "window_top", endFac, win, 0);
                    } else {
                        var topWin = pickClimbableWindow();
                        if (topWin) {
                            var endX2 = Math.max(topWin.x + 12, Math.min(topWin.x + topWin.w - petW - 12, petX));
                            var endY2 = windowTopPetY(topWin);
                            var endFac2 = petX > screenW * 0.5 ? -1 : 1;
                            facing = endFac2;
                            startArcTransition("spring_up", endX2, endY2, 38, 0.46, 0, 0, "window_top", endFac2, topWin, 0);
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
                    if (petY < floorY() - 20) {
                        // Reached bottom of a floating window -> drop gently to floor
                        detachAndFall();
                    } else {
                        surface = "floor";
                        attachedWindowAddr = "";
                        attachedWindow = null;
                        petY = floorY();
                        reachedClimbBottom();
                    }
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

        if (moveIntent === "seek_corner" || moveIntent === "seek_border" || moveIntent === "seek_descend") {
            if (targetX < 0) {
                moveIntent = "stop";
                reachedCorner();
                return;
            }
            var dx = targetX - petX;
            if (Math.abs(dx) <= 14) {
                petX = Math.max(minX, Math.min(maxX, targetX));
                var intentWas = moveIntent;
                moveIntent = "stop";
                if ((intentWas === "seek_border" || intentWas === "seek_descend") && targetBorderWin) {
                    var winRef = targetBorderWin;
                    var sideRef = targetBorderSide;
                    var g = borderAttachGeom(winRef, sideRef);
                    var endSurf = (sideRef === "left") ? "window_left" : "window_right";
                    targetBorderWin = null;

                    if (intentWas === "seek_descend") {
                        // Bouncy spring-hop off the top bar cleanly onto the vertical border!
                        var endYDesc = Math.max(windowTopPetY(winRef) + 26, winRef.y + 8);
                        facing = (sideRef === "left") ? -1 : 1;
                        climbDir = 1;
                        startArcTransition("spring_down", g.x, endYDesc, 26, 0.42, 0, 0, endSurf, g.facing, winRef, 0);
                    } else {
                        var endYClimb = Math.min(floorY(), Math.max(windowTopPetY(winRef) + 24, winRef.y + winRef.h - petH));
                        if (Math.abs(petY - endYClimb) > 28) {
                            // Floating window above floor -> leap smoothly up onto its border!
                            facing = g.facing;
                            var leapDur = Math.min(0.45, Math.max(0.24, Math.abs(petY - endYClimb) / 900.0));
                            startArcTransition("leap_border", g.x, endYClimb, 30, leapDur, 0, g.facing > 0 ? -25 : 25, endSurf, g.facing, winRef);
                        } else {
                            applyWindowBorderAttach(winRef, sideRef);
                            petY = endYClimb;
                            latchedBorder(false);
                        }
                    }
                } else {
                    reachedCorner();
                }
            } else {
                facing = dx > 0 ? 1 : -1;
                var sp = Math.abs(dx) > 360 ? runSpeed * 0.85 : walkSpeed * 1.25;
                petX += facing * sp * dt;
                if (surface === "window_top" && moveIntent !== "seek_descend" && (petX < minX || petX > maxX)) {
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
