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

    function reactToContextChange() {
        if (physics.surface === "grabbed") return;
        isPeekingEdge = false;
        var mode = watcher.effectiveMode;

        if (mode === "gaming") {
            physics.sizeScale = 0.82;
            // Tuck quietly into bottom-right corner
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
                physics.petX = physics.screenW - physics.petW + 8;
                physics.facing = 1;
            }
            decisionTimer.interval = 6500;
            decisionTimer.restart();
            return;
        }

        physics.sizeScale = 1.0;

        if (mode === "focus") {
            // Leave any window borders politely and head to the corner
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
        physics.petX = politeCornerX();
        physics.petY = physics.floorY();

        var r = Math.random();
        if (watcher.musicPlaying && r < 0.45) {
            setAnim("vibe");
        } else if (r < 0.50) {
            setAnim("study");
        } else if (r < 0.80) {
            setAnim("sleep");
        } else if (r < 0.92) {
            setAnim("idle");
        } else {
            // Brief shy peek from the right edge of the monitor
            isPeekingEdge = true;
            physics.petX = physics.screenW - physics.petW + 8;
            physics.facing = 1;
            setAnim("peek");
        }
        decisionTimer.interval = 7000 + Math.floor(Math.random() * 6000);
        decisionTimer.restart();
    }

    function decideNextAction() {
        if (physics.surface === "grabbed" || physics.surface === "air") return;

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

        // If currently climbing a vertical border, keep climbing or descend
        if (physics.surface === "window_left" || physics.surface === "window_right" ||
            physics.surface === "screen_left" || physics.surface === "screen_right") {
            if (Math.random() < 0.7) {
                physics.moveIntent = "climb_up";
                setAnim("climb");
                decisionTimer.interval = 3500 + Math.floor(Math.random() * 3000);
            } else {
                physics.moveIntent = "climb_down";
                setAnim("climb");
                decisionTimer.interval = 2800 + Math.floor(Math.random() * 2000);
            }
            decisionTimer.restart();
            return;
        }

        // Music playing in casual mode -> high chance of dancing or DJ vibing!
        if (watcher.musicPlaying && Math.random() < 0.55) {
            physics.moveIntent = "stop";
            setAnim(Math.random() < 0.65 ? "dance" : "vibe");
            decisionTimer.interval = 5000 + Math.floor(Math.random() * 4500);
            decisionTimer.restart();
            return;
        }

        // If perched on a window top edge, walk along it, cause mischief, or hop down
        if (physics.surface === "window_top") {
            var rw = Math.random();
            if (rw < 0.35) {
                physics.facing = Math.random() < 0.5 ? -1 : 1;
                physics.moveIntent = "walk";
                setAnim("walk");
                decisionTimer.interval = 3500 + Math.floor(Math.random() * 3500);
            } else if (rw < 0.60) {
                physics.moveIntent = "stop";
                setAnim("mischief");
                decisionTimer.interval = 4200 + Math.floor(Math.random() * 2800);
            } else if (rw < 0.78) {
                physics.moveIntent = "stop";
                setAnim(Math.random() < 0.5 ? "eat" : "sleep");
                decisionTimer.interval = 5000 + Math.floor(Math.random() * 3500);
            } else {
                // Hop down off the window!
                physics.detachAndFall();
                setAnim("fall");
                return;
            }
            decisionTimer.restart();
            return;
        }

        // On the floor in Casual mode: full variety!
        var r = Math.random();
        if (r < 0.22) {
            // Walk around
            physics.facing = Math.random() < 0.5 ? -1 : 1;
            physics.moveIntent = "walk";
            setAnim("walk");
            decisionTimer.interval = 3500 + Math.floor(Math.random() * 4000);
        } else if (r < 0.42) {
            // Seek a visible Hyprland window border and climb it!
            var win = physics.pickClimbableWindow();
            if (win) {
                var side = Math.random() < 0.5 ? "left" : "right";
                // Prefer a side that isn't flush with the screen edge if possible
                if (win.x < 24 && (win.x + win.w) < physics.screenW - 24) side = "right";
                else if ((win.x + win.w) > physics.screenW - 24 && win.x > 24) side = "left";

                physics.targetBorderWin = win;
                physics.targetBorderSide = side;
                physics.targetX = side === "left"
                    ? physics.clampXForBorder(win.x - physics.petW + 14)
                    : physics.clampXForBorder(win.x + win.w - 14);
                physics.moveIntent = "seek_border";
                setAnim("run");
                decisionTimer.interval = 6500;
            } else {
                // No climbable window -> climb monitor right edge!
                physics.surface = "screen_right";
                physics.petX = physics.screenW - physics.petW + 8;
                physics.facing = 1;
                physics.moveIntent = "climb_up";
                setAnim("climb");
                decisionTimer.interval = 4000;
            }
        } else if (r < 0.56) {
            // Mischief!
            physics.moveIntent = "stop";
            setAnim("mischief");
            decisionTimer.interval = 4200 + Math.floor(Math.random() * 3200);
        } else if (r < 0.66) {
            // Zoomies!
            physics.facing = Math.random() < 0.5 ? -1 : 1;
            physics.moveIntent = "run";
            setAnim("run");
            decisionTimer.interval = 2500 + Math.floor(Math.random() * 2000);
        } else if (r < 0.76) {
            // Roll across the screen!
            physics.facing = Math.random() < 0.5 ? -1 : 1;
            physics.moveIntent = "roll";
            setAnim("roll");
            decisionTimer.interval = 2800 + Math.floor(Math.random() * 2200);
        } else if (r < 0.85) {
            // Snack break
            physics.moveIntent = "stop";
            setAnim("eat");
            decisionTimer.interval = 4800 + Math.floor(Math.random() * 2800);
        } else if (r < 0.93) {
            // Peek from the right edge of the monitor
            physics.moveIntent = "stop";
            isPeekingEdge = true;
            physics.petX = physics.screenW - physics.petW + 8;
            physics.facing = 1;
            setAnim("peek");
            decisionTimer.interval = 4200 + Math.floor(Math.random() * 2500);
        } else {
            // Quick chill / nap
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
            // Small playful reaction on first/second click
            physics.moveIntent = "stop";
            setAnim(Math.random() < 0.5 ? "cheer" : "mischief");
            decisionTimer.interval = 2800;
            decisionTimer.restart();
        }
    }

    function handleGrabStart() {
        isPeekingEdge = false;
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
            decisionTimer.interval = 3500;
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
        function onLanded(newSurface) {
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
            brain.setAnim("fall");
        }
        function onReachedTarget() {
            if (physics.surface === "window_left" || physics.surface === "window_right") {
                physics.moveIntent = "climb_up";
                brain.setAnim("climb");
                decisionTimer.interval = 4000;
                decisionTimer.restart();
            } else if (watcher.effectiveMode === "focus") {
                brain.pickFocusActivity();
            } else {
                brain.decideNextAction();
            }
        }
        function onReachedClimbTop(win) {
            // Celebratory walk or mischief on top of the window he just climbed!
            if (Math.random() < 0.55) {
                physics.moveIntent = "walk";
                brain.setAnim("walk");
            } else {
                physics.moveIntent = "stop";
                brain.setAnim("mischief");
            }
            decisionTimer.interval = 4200;
            decisionTimer.restart();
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
