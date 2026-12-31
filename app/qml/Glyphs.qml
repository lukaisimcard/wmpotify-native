pragma Singleton
import QtQuick

// Vector icons drawn on a Canvas 2D context, so the app ships no image files.
QtObject {
    function tri(ctx, x1, y1, x2, y2, x3, y3) {
        ctx.beginPath();
        ctx.moveTo(x1, y1);
        ctx.lineTo(x2, y2);
        ctx.lineTo(x3, y3);
        ctx.closePath();
        ctx.fill();
    }

    function heartPath(ctx, w, h) {
        ctx.beginPath();
        ctx.moveTo(w * 0.5, h * 0.88);
        ctx.bezierCurveTo(w * 0.05, h * 0.58, w * 0.0, h * 0.25, w * 0.25, h * 0.14);
        ctx.bezierCurveTo(w * 0.40, h * 0.07, w * 0.5, h * 0.2, w * 0.5, h * 0.3);
        ctx.bezierCurveTo(w * 0.5, h * 0.2, w * 0.60, h * 0.07, w * 0.75, h * 0.14);
        ctx.bezierCurveTo(w * 1.0, h * 0.25, w * 0.95, h * 0.58, w * 0.5, h * 0.88);
        ctx.closePath();
    }

    function paint(ctx, g, w, h, c) {
        ctx.reset();
        ctx.fillStyle = c;
        ctx.strokeStyle = c;
        ctx.lineWidth = Math.max(1.4, w / 11);
        ctx.lineCap = "round";
        ctx.lineJoin = "round";
        switch (g) {
        case "play":
            tri(ctx, w * 0.26, h * 0.12, w * 0.26, h * 0.88, w * 0.9, h * 0.5);
            break;
        case "pause":
            ctx.fillRect(w * 0.2, h * 0.14, w * 0.2, h * 0.72);
            ctx.fillRect(w * 0.6, h * 0.14, w * 0.2, h * 0.72);
            break;
        case "stop":
            ctx.fillRect(w * 0.2, h * 0.2, w * 0.6, h * 0.6);
            break;
        case "prev":
            ctx.fillRect(w * 0.1, h * 0.2, w * 0.12, h * 0.6);
            tri(ctx, w * 0.56, h * 0.2, w * 0.56, h * 0.8, w * 0.22, h * 0.5);
            tri(ctx, w * 0.9, h * 0.2, w * 0.9, h * 0.8, w * 0.56, h * 0.5);
            break;
        case "next":
            ctx.fillRect(w * 0.78, h * 0.2, w * 0.12, h * 0.6);
            tri(ctx, w * 0.1, h * 0.2, w * 0.1, h * 0.8, w * 0.44, h * 0.5);
            tri(ctx, w * 0.44, h * 0.2, w * 0.44, h * 0.8, w * 0.78, h * 0.5);
            break;
        case "back":
            ctx.beginPath();
            ctx.moveTo(w * 0.62, h * 0.18); ctx.lineTo(w * 0.3, h * 0.5); ctx.lineTo(w * 0.62, h * 0.82);
            ctx.moveTo(w * 0.3, h * 0.5); ctx.lineTo(w * 0.9, h * 0.5);
            ctx.stroke();
            break;
        case "fwd":
            ctx.beginPath();
            ctx.moveTo(w * 0.38, h * 0.18); ctx.lineTo(w * 0.7, h * 0.5); ctx.lineTo(w * 0.38, h * 0.82);
            ctx.moveTo(w * 0.7, h * 0.5); ctx.lineTo(w * 0.1, h * 0.5);
            ctx.stroke();
            break;
        case "shuffle":
            ctx.beginPath();
            ctx.moveTo(w * 0.08, h * 0.28); ctx.bezierCurveTo(w * 0.45, h * 0.28, w * 0.5, h * 0.72, w * 0.84, h * 0.72);
            ctx.moveTo(w * 0.08, h * 0.72); ctx.bezierCurveTo(w * 0.45, h * 0.72, w * 0.5, h * 0.28, w * 0.84, h * 0.28);
            ctx.stroke();
            tri(ctx, w * 0.78, h * 0.12, w * 0.98, h * 0.28, w * 0.78, h * 0.44);
            tri(ctx, w * 0.78, h * 0.56, w * 0.98, h * 0.72, w * 0.78, h * 0.88);
            break;
        case "smartshuffle":            // shuffle arrows with a small four-point sparkle
            ctx.beginPath();
            ctx.moveTo(w * 0.08, h * 0.36); ctx.bezierCurveTo(w * 0.45, h * 0.36, w * 0.5, h * 0.78, w * 0.84, h * 0.78);
            ctx.moveTo(w * 0.08, h * 0.78); ctx.bezierCurveTo(w * 0.45, h * 0.78, w * 0.5, h * 0.36, w * 0.84, h * 0.36);
            ctx.stroke();
            tri(ctx, w * 0.78, h * 0.22, w * 0.98, h * 0.36, w * 0.78, h * 0.5);
            tri(ctx, w * 0.78, h * 0.64, w * 0.98, h * 0.78, w * 0.78, h * 0.92);
            ctx.beginPath();
            var sx = w * 0.3, sy = h * 0.13, r = h * 0.13, q = r * 0.28;
            ctx.moveTo(sx, sy - r); ctx.lineTo(sx + q, sy - q); ctx.lineTo(sx + r, sy); ctx.lineTo(sx + q, sy + q);
            ctx.lineTo(sx, sy + r); ctx.lineTo(sx - q, sy + q); ctx.lineTo(sx - r, sy); ctx.lineTo(sx - q, sy - q);
            ctx.closePath();
            ctx.fill();
            break;
        case "repeat":
        case "repeat1":
            ctx.beginPath();
            ctx.moveTo(w * 0.2, h * 0.62);
            ctx.lineTo(w * 0.2, h * 0.34); ctx.lineTo(w * 0.8, h * 0.34);
            ctx.moveTo(w * 0.8, h * 0.4);
            ctx.lineTo(w * 0.8, h * 0.68); ctx.lineTo(w * 0.2, h * 0.68);
            ctx.stroke();
            tri(ctx, w * 0.68, h * 0.18, w * 0.9, h * 0.34, w * 0.68, h * 0.5);
            tri(ctx, w * 0.32, h * 0.52, w * 0.1, h * 0.68, w * 0.32, h * 0.84);
            if (g === "repeat1") {
                ctx.font = "bold " + Math.round(h * 0.34) + "px sans-serif";
                ctx.textAlign = "center";
                ctx.fillText("1", w * 0.5, h * 0.6);
            }
            break;
        case "vol":
        case "mute":
            ctx.beginPath();
            ctx.moveTo(w * 0.08, h * 0.38); ctx.lineTo(w * 0.28, h * 0.38); ctx.lineTo(w * 0.52, h * 0.16);
            ctx.lineTo(w * 0.52, h * 0.84); ctx.lineTo(w * 0.28, h * 0.62); ctx.lineTo(w * 0.08, h * 0.62);
            ctx.closePath();
            ctx.fill();
            ctx.beginPath();
            if (g === "mute") {
                ctx.moveTo(w * 0.64, h * 0.34); ctx.lineTo(w * 0.94, h * 0.66);
                ctx.moveTo(w * 0.94, h * 0.34); ctx.lineTo(w * 0.64, h * 0.66);
            } else {
                ctx.arc(w * 0.52, h * 0.5, w * 0.2, -0.9, 0.9, false);
                ctx.moveTo(w * 0.52 + w * 0.38 * Math.cos(-0.9), h * 0.5 + w * 0.38 * Math.sin(-0.9));
                ctx.arc(w * 0.52, h * 0.5, w * 0.38, -0.9, 0.9, false);
            }
            ctx.stroke();
            break;
        case "mini":
            ctx.strokeRect(w * 0.12, h * 0.22, w * 0.76, h * 0.56);
            ctx.fillRect(w * 0.48, h * 0.5, w * 0.36, h * 0.24);
            break;
        case "full":
            ctx.beginPath();
            ctx.moveTo(w * 0.12, h * 0.38); ctx.lineTo(w * 0.12, h * 0.12); ctx.lineTo(w * 0.38, h * 0.12);
            ctx.moveTo(w * 0.62, h * 0.12); ctx.lineTo(w * 0.88, h * 0.12); ctx.lineTo(w * 0.88, h * 0.38);
            ctx.moveTo(w * 0.88, h * 0.62); ctx.lineTo(w * 0.88, h * 0.88); ctx.lineTo(w * 0.62, h * 0.88);
            ctx.moveTo(w * 0.38, h * 0.88); ctx.lineTo(w * 0.12, h * 0.88); ctx.lineTo(w * 0.12, h * 0.62);
            ctx.stroke();
            break;
        case "list":
            for (var i = 0; i < 4; i++)
                ctx.fillRect(w * 0.12, h * (0.16 + i * 0.2), w * 0.76, h * 0.1);
            break;
        case "lyrics":
            ctx.font = "bold " + Math.round(h * 0.9) + "px serif";
            ctx.textAlign = "center";
            ctx.fillText("\u266B", w * 0.5, h * 0.85);
            break;
        case "heart":
            heartPath(ctx, w, h);
            ctx.stroke();
            break;
        case "heartfull":
            heartPath(ctx, w, h);
            ctx.fill();
            break;
        case "menu":
            tri(ctx, w * 0.2, h * 0.38, w * 0.8, h * 0.38, w * 0.5, h * 0.7);
            break;
        case "search":
            ctx.beginPath();
            ctx.arc(w * 0.42, h * 0.42, w * 0.28, 0, Math.PI * 2, false);
            ctx.moveTo(w * 0.62, h * 0.62); ctx.lineTo(w * 0.9, h * 0.9);
            ctx.stroke();
            break;
        case "close":
            ctx.beginPath();
            ctx.moveTo(w * 0.2, h * 0.2); ctx.lineTo(w * 0.8, h * 0.8);
            ctx.moveTo(w * 0.8, h * 0.2); ctx.lineTo(w * 0.2, h * 0.8);
            ctx.stroke();
            break;
        case "note":
            ctx.beginPath();
            ctx.ellipse(w * 0.14, h * 0.62, w * 0.3, h * 0.24);
            ctx.fill();
            ctx.fillRect(w * 0.38, h * 0.12, w * 0.1, h * 0.62);
            ctx.beginPath();
            ctx.moveTo(w * 0.48, h * 0.12); ctx.quadraticCurveTo(w * 0.9, h * 0.2, w * 0.8, h * 0.5);
            ctx.stroke();
            break;
        case "speaker":
            ctx.beginPath();
            ctx.moveTo(w * 0.1, h * 0.36); ctx.lineTo(w * 0.32, h * 0.36); ctx.lineTo(w * 0.6, h * 0.12);
            ctx.lineTo(w * 0.6, h * 0.88); ctx.lineTo(w * 0.32, h * 0.64); ctx.lineTo(w * 0.1, h * 0.64);
            ctx.closePath();
            ctx.fill();
            ctx.beginPath();
            ctx.arc(w * 0.6, h * 0.5, w * 0.24, -0.8, 0.8, false);
            ctx.stroke();
            break;
        case "plus":
            ctx.beginPath();
            ctx.moveTo(w * 0.5, h * 0.15); ctx.lineTo(w * 0.5, h * 0.85);
            ctx.moveTo(w * 0.15, h * 0.5); ctx.lineTo(w * 0.85, h * 0.5);
            ctx.stroke();
            break;
        }
    }
}
