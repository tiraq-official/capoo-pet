import QtQuick

Item {
    id: brain

    required property var physics
    required property var watcher

    property string currentState: "idle"
    property string currentFile: ""
    property url currentSource: ""
    property int currentNativeFacing: -1
    property bool isPeekingEdge: false

    // Hard 15-20s max stay tracker for window_top
    property double windowTopStartMs: 0
    property double windowTopMaxMs: 17000

    // Click-through in gaming mode so Capoo never steals a click mid-game
    readonly property bool clickThrough: watcher.effectiveMode === "gaming"

    // Poke counter for annoyed reaction
    property int pokeCount: 0

    function setAnim(stateName) {
        currentState = stateName;
        var v = SpriteBank.pickVariant(stateName, currentFile);
        currentFile = v.file;
        currentSource = v.url;
        currentNativeFacing = v.nativeFacing;
    }

    function politeCornerX() {
        return Math.max(16, physics.screenW - physics.petW - 22);
    }

    function beginWindowTopStay() {
        windowTopStartMs = Date.now();
        windowTopMaxMs = 15000 + Math.floor(Math.random() * 5000); // 15–20s hard cap
    }

    function comeDownFromWindowTop() {
        var win = physics.attachedWindow;
        // ~45% chance to climb down the closer side border, ~55% chance to jump off!
        if (win && Math.random() < 0.45) {
            var distLeft = Math.abs(physics.petX - win.x);
            var distRight = Math.abs((physics.petX + physics.petW) - (win.x + win.w));
            var side = distLeft <= distRight ? "left" : "right";
            physics.targetBorderWin = win;
            physics.targetBorderSide = side;
            physics.targetX = side === "left"
                ? Math.max(0, win.x + 4)
                : Math.min(physics.screenW - physics.petW, win.x + win.w - physics.petW - 4);
            physics.moveIntent = "seek_descend";
            setAnim("walk");
            decisionTimer.interval = 7000;
            decisionTimer.restart();
        } else {
            physics.detachAndFall();
            setAnim("fall");
        }
    }

    function reactToContextChange() {
        if (physics.surface === "grabbed") return;
        isPeekingEdge = false;
        var mode = watcher.effectiveMode;

        if (mode === "gaming") {
            physics.sizeScale = 0.82;
            if (physics.surface !== "floor") {
                physics.surface = "floor";
                physics.attachedWindowAddr = "";
                physics.attachedWindow = null;
            }
            physics.petX = politeCornerX();
            physics.petY = physics.floorY();
            physics.moveIntent = "stop";
            setAnim(Math.random() < 0.72 ? "cheer" : "peek");
            isPeekingEdge = (currentState === "peek");
            if (isPeekingEdge) {
                physics.petX = physics.screenW - physics.petW + 4;
                physics.facing = 1;
            }
            decisionTimer.interval = 6500;
            decisionTimer.restart();
            return;
        }

        physics.sizeScale = (mode === "focus") ? 0.88 : 1.0;

        if (mode === "focus") {
            if (physics.surface === "window_left" || physics.surface === "window_right" ||
                physics.surface === "window_top" || physics.surface === "screen_left" ||
                physics.surface === "screen_right") {
                physics.detachAndFall();
                setAnim("fall");
                return;
            }
            var cx = politeCornerX();
            if (Math.abs(physics.petX - cx) > 48) {
                physics.targetX = cx;
                physics.moveIntent = "seek_corner";
                setAnim("walk");
            } else {
                pickFocusActivity();
            }
            decisionTimer.interval = 8000;
            decisionTimer.restart();
            return;
        }

        // Casual mode!
        if (watcher.musicPlaying) {
            physics.moveIntent = "stop";
            setAnim(Math.random() < 0.65 ? "dance" : "vibe");
            decisionTimer.interval = 6000;
            decisionTimer.restart();
        } else {
            decideNextAction();
        }
    }

    function pickFocusActivity() {
        physics.moveIntent = "stop";
        isPeekingEdge = false;
        physics.sizeScale = 0.88;
        physics.petX = politeCornerX();
        physics.petY = physics.floorY();

        // Nominal, calm corner activities (long 12-20s intervals so Capoo never distracts while working)
        var r = Math.random();
        if (watcher.musicPlaying && r < 0.35) {
            // Calm head-bob only (vibe1.gif, not full DJ/dance)
            currentState = "vibe";
            currentFile = "vibe1.gif";
            currentSource = SpriteBank.gifBase + "vibe1.gif";
            currentNativeFacing = 0;
        } else if (r < 0.52) {
            // Quiet book reading (study.gif)
            currentState = "study";
            currentFile = "study.gif";
            currentSource = SpriteBank.gifBase + "study.gif";
            currentNativeFacing = 0;
        } else if (r < 0.86) {
            setAnim("sleep");
        } else {
            setAnim("idle");
        }
        decisionTimer.interval = 12000 + Math.floor(Math.random() * 8000);
        decisionTimer.restart();
    }

    function decideNextAction() {
        if (physics.surface === "grabbed" || physics.surface === "air" || physics.surface === "transition") return;

        var mode = watcher.effectiveMode;
        if (mode === "gaming") {
            reactToContextChange();
            return;
        }
        if (mode === "focus") {
            var cx = politeCornerX();
            if (physics.surface !== "floor" || Math.abs(physics.petX - cx) > 48) {
                physics.targetX = cx;
                physics.moveIntent = "seek_corner";
                setAnim("walk");
            } else {
                pickFocusActivity();
            }
            return;
        }

        // ── CASUAL / MISCHIEF MODE ──────────────────────────────────────────
        isPeekingEdge = false;

        // If currently on a vertical border, climb up, climb down, or drop off
        if (physics.surface === "window_left" || physics.surface === "window_right" ||
            physics.surface === "screen_left" || physics.surface === "screen_right") {
            var rc = Math.random();
            if (rc < 0.55) {
                physics.moveIntent = "climb_up";
                setAnim("climb");
                decisionTimer.interval = 6000;
            } else if (rc < 0.85) {
                physics.moveIntent = "climb_down";
                setAnim("climb");
                decisionTimer.interval = 5000;
            } else {
                physics.detachAndFall();
                setAnim("fall");
                return;
            }
            decisionTimer.restart();
            return;
        }

        // If perched on a window top edge: enforce 15-20s hard max stay!
        if (physics.surface === "window_top") {
            if (windowTopStartMs <= 0) beginWindowTopStay();
            var elapsed = Date.now() - windowTopStartMs;
            if (elapsed >= windowTopMaxMs) {
                comeDownFromWindowTop();
                return;
            }

            var remaining = Math.max(1800, windowTopMaxMs - elapsed);
            var rw = Math.random();
            if (rw < 0.36) {
                physics.facing = Math.random() < 0.5 ? -1 : 1;
                physics.moveIntent = "walk";
                setAnim("walk");
                decisionTimer.interval = Math.min(remaining, 3200 + Math.floor(Math.random() * 2500));
            } else if (rw < 0.60) {
                physics.moveIntent = "stop";
                setAnim("mischief");
                decisionTimer.interval = Math.min(remaining, 3500 + Math.floor(Math.random() * 2000));
            } else if (rw < 0.74) {
                physics.moveIntent = "stop";
                setAnim(Math.random() < 0.5 ? "eat" : "sleep");
                decisionTimer.interval = Math.min(remaining, 3800 + Math.floor(Math.random() * 2000));
            } else {
                comeDownFromWindowTop();
                return;
            }
            decisionTimer.restart();
            return;
        }

        // Music playing in casual mode -> dance or DJ vibe!
        if (watcher.musicPlaying && Math.random() < 0.55) {
            physics.moveIntent = "stop";
            setAnim(Math.random() < 0.65 ? "dance" : "vibe");
            decisionTimer.interval = 5000 + Math.floor(Math.random() * 4500);
            decisionTimer.restart();
            return;
        }

        // On the floor in Casual mode: full variety!
        var r = Math.random();
        if (r < 0.22) {
            physics.facing = Math.random() < 0.5 ? -1 : 1;
            physics.moveIntent = "walk";
            setAnim("walk");
            decisionTimer.interval = 3500 + Math.floor(Math.random() * 4000);
        } else if (r < 0.42) {
            var win = physics.pickClimbableWindow();
            if (win) {
                var side = Math.random() < 0.5 ? "left" : "right";
                if (win.x < 24 && (win.x + win.w) < physics.screenW - 24) side = "right";
                else if ((win.x + win.w) > physics.screenW - 24 && win.x > 24) side = "left";

                physics.targetBorderWin = win;
                physics.targetBorderSide = side;
                physics.targetX = physics.borderAttachGeom(win, side).x;
                physics.moveIntent = "seek_border";
                setAnim("run");
                decisionTimer.interval = 7500;
            } else {
                physics.surface = "screen_right";
                physics.petX = physics.screenW - physics.petW + 4;
                physics.facing = 1;
                physics.moveIntent = "climb_up";
                setAnim("climb");
                decisionTimer.interval = 5000;
            }
        } else if (r < 0.56) {
            physics.moveIntent = "stop";
            setAnim("mischief");
            decisionTimer.interval = 4200 + Math.floor(Math.random() * 3200);
        } else if (r < 0.66) {
            physics.facing = Math.random() < 0.5 ? -1 : 1;
            physics.moveIntent = "run";
            setAnim("run");
            decisionTimer.interval = 2500 + Math.floor(Math.random() * 2000);
        } else if (r < 0.76) {
            physics.facing = Math.random() < 0.5 ? -1 : 1;
            physics.moveIntent = "roll";
            setAnim("roll");
            decisionTimer.interval = 2800 + Math.floor(Math.random() * 2200);
        } else if (r < 0.85) {
            physics.moveIntent = "stop";
            setAnim("eat");
            decisionTimer.interval = 4800 + Math.floor(Math.random() * 2800);
        } else if (r < 0.93) {
            physics.moveIntent = "stop";
            isPeekingEdge = true;
            physics.petX = physics.screenW - physics.petW + 4;
            physics.facing = 1;
            setAnim("peek");
            decisionTimer.interval = 4200 + Math.floor(Math.random() * 2500);
        } else {
            physics.moveIntent = "stop";
            setAnim(Math.random() < 0.5 ? "idle" : "sleep");
            decisionTimer.interval = 4500 + Math.floor(Math.random() * 3500);
        }
        decisionTimer.restart();
    }

    function handlePoke() {
        pokeCount += 1;
        pokeResetTimer.restart();
        if (pokeCount >= 3) {
            pokeCount = 0;
            physics.moveIntent = "stop";
            setAnim("annoyed");
            decisionTimer.interval = 3200;
            decisionTimer.restart();
        } else if (watcher.effectiveMode === "casual") {
            physics.moveIntent = "stop";
            setAnim(Math.random() < 0.5 ? "cheer" : "mischief");
            decisionTimer.interval = 2800;
            decisionTimer.restart();
        }
    }

    function handleGrabStart() {
        isPeekingEdge = false;
        windowTopStartMs = 0;
        physics.startGrab();
        setAnim("grab");
        decisionTimer.stop();
    }

    function handleGrabEnd(throwVx, throwVy) {
        physics.endGrab(throwVx, throwVy);
        if (physics.surface === "air") {
            setAnim("fall");
        } else if (physics.surface === "window_left" || physics.surface === "window_right") {
            physics.moveIntent = "climb_up";
            setAnim("climb");
            decisionTimer.interval = 5000;
            decisionTimer.restart();
        } else {
            decideNextAction();
        }
    }

    Connections {
        target: watcher
        function onContextChanged(mode, music) {
            brain.reactToContextChange();
        }
        function onWindowsUpdated() {
            physics.reconcileAttachedWindow();
        }
    }

    Connections {
        target: physics
        function onLanded(newSurface, hardFall) {
            if (newSurface === "window_top") {
                brain.beginWindowTopStay();
            } else {
                brain.windowTopStartMs = 0;
            }

            if (hardFall && watcher.effectiveMode !== "gaming") {
                // Bonked from a fall -> dizzy stars for ~2.2s, then back to normal!
                physics.moveIntent = "stop";
                brain.setAnim("dizzy");
                decisionTimer.interval = 2200;
                decisionTimer.restart();
                return;
            }

            if (watcher.effectiveMode === "focus") {
                var cx = brain.politeCornerX();
                if (Math.abs(physics.petX - cx) > 48) {
                    physics.targetX = cx;
                    physics.moveIntent = "seek_corner";
                    brain.setAnim("walk");
                } else {
                    brain.pickFocusActivity();
                }
            } else if (watcher.effectiveMode === "gaming") {
                brain.reactToContextChange();
            } else {
                brain.setAnim("idle");
                decisionTimer.interval = 1400;
                decisionTimer.restart();
            }
        }
        function onFellOffWindow() {
            brain.windowTopStartMs = 0;
            brain.setAnim("fall");
        }
        function onReachedCorner() {
            if (watcher.effectiveMode === "focus") {
                brain.pickFocusActivity();
            } else {
                brain.decideNextAction();
            }
        }
        function onLatchedBorder(descending) {
            brain.windowTopStartMs = 0;
            if (descending) {
                physics.moveIntent = "climb_down";
                brain.setAnim("climb");
                decisionTimer.interval = 9000;
                decisionTimer.restart();
            } else {
                physics.moveIntent = "climb_up";
                brain.setAnim("climb");
                decisionTimer.interval = 8000;
                decisionTimer.restart();
            }
        }
        function onReachedClimbTop(win) {
            if (win && physics.surface === "window_top") {
                brain.beginWindowTopStay();
                physics.moveIntent = "walk";
                brain.setAnim("walk");
                decisionTimer.interval = 4200 + Math.floor(Math.random() * 2000);
                decisionTimer.restart();
            } else {
                if (Math.random() < 0.5) {
                    physics.moveIntent = "climb_down";
                    brain.setAnim("climb");
                    decisionTimer.interval = 4500;
                    decisionTimer.restart();
                } else {
                    physics.detachAndFall();
                    brain.setAnim("fall");
                }
            }
        }
        function onReachedClimbBottom() {
            brain.windowTopStartMs = 0;
            brain.decideNextAction();
        }
        function onTransitionStarted(kind) {
            if (kind === "mantle_up" || kind === "mantle_down") {
                brain.setAnim("walk");
            } else if (kind === "leap_border") {
                brain.setAnim("run");
            }
        }
    }

    Timer {
        id: decisionTimer
        interval: 3500
        repeat: false
        onTriggered: brain.decideNextAction()
    }

    Timer {
        id: pokeResetTimer
        interval: 2200
        repeat: false
        onTriggered: brain.pokeCount = 0
    }

    Component.onCompleted: {
        setAnim("idle");
        decisionTimer.start();
    }
}
