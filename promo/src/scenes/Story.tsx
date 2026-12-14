import React from "react";
import { AbsoluteFill, Easing, interpolate } from "remotion";
import { C, FONT } from "../theme";
import { life, ramp, sp, useFrame } from "../anim";
import { Headline } from "../components/Headline";
import { Captions, Chip, ComboBadge, Cursor, Keycap } from "../components/Bits";
import { AIApp, Dock, LeaseDoc } from "../components/Contexts";
import { typed } from "../components/QuickPanel";

const smooth = Easing.bezier(0.45, 0, 0.2, 1);
const kf = (f: number, frames: number[], values: number[]) =>
  interpolate(f, frames, values, { extrapolateLeft: "clamp", extrapolateRight: "clamp", easing: smooth });

// ---------------- The old way ----------------

export const PROBLEM_LEN = 350;

const DOC = { x: 760, y: 110, s: 0.92 };
const APP = { x: 800, y: 150, s: 0.92 };
const DOCK = { cx: 1210, y: 820 };
const AI_ICON = { x: DOCK.cx - 230 + 14 + 3 * 74 + 31, y: DOCK.y + 41 };
const NEW_CHAT = { x: APP.x + 104 * APP.s, y: APP.y + 76 * APP.s };

export const ProblemScene: React.FC = () => {
  const f = useFrame();
  const docIn = sp(f, 0, { damping: 16, stiffness: 100 });
  const dockIn = sp(f, 14, { damping: 14, stiffness: 120 });
  const appIn = f >= 40 ? sp(f, 40, { damping: 15, stiffness: 120 }) : 0;
  const appOut = ramp(f, 252, 276);
  const out = ramp(f, 336, 350);
  const seconds = Math.round(Math.min(1, Math.max(0, (f - 18) / 262)) * 48);

  return (
    <AbsoluteFill style={{ fontFamily: FONT, opacity: 1 - out }}>
      <Headline kicker="The old way" start={6} end={276}
        lines={[[{ t: "A" }, { t: "tiny" }], [{ t: "question." }], [{ t: "Five" }, { t: "steps.", accent: true }]]} size={84} />
      <Headline kicker="With Halo" start={292} end={336}
        lines={[[{ t: "There's" }, { t: "a" }], [{ t: "faster" }, { t: "way.", accent: true }]]} size={84} />

      <div style={{ position: "absolute", left: DOC.x, top: DOC.y, transformOrigin: "top left", opacity: docIn, transform: `scale(${DOC.s}) translateX(${(1 - docIn) * 200}px)` }}>
        <LeaseDoc sel={ramp(f, 6, 28)} selColor="rgba(250,204,115,0.45)" />
      </div>

      {appIn > 0 && (
        <div style={{
          position: "absolute", left: APP.x, top: APP.y, transformOrigin: "top left",
          opacity: appIn * (1 - appOut), transform: `scale(${APP.s * (0.9 + 0.1 * appIn)}) translateY(${appOut * 500}px)`,
        }}>
          <AIApp f={f} newChat={f >= 76} pasted={f >= 132 ? sp(f, 132, { damping: 9, stiffness: 180 }) : 0}
            typed={typed("what does this clause mean?", f, 150, 1.3)} waiting={f >= 196 && f < 236} answered={ramp(f, 236, 246)} />
        </div>
      )}

      {/* screenshot flash */}
      <div style={{ position: "absolute", left: DOC.x, top: DOC.y, width: 980 * DOC.s, height: 700 * DOC.s, borderRadius: 14, background: "#fff", opacity: life(f, 118, 120, 121, 130) * 0.85 }} />

      <div style={{ position: "absolute", left: DOCK.cx - 230, top: DOCK.y, opacity: dockIn * (1 - ramp(f, 256, 270)), transform: `translateY(${(1 - dockIn) * 120}px)` }}>
        <Dock aiBounce={Math.abs(Math.sin(Math.min(1, Math.max(0, (f - 36) / 18)) * Math.PI * 2)) * (f >= 36 && f < 54 ? 1 : 0)} aiOpen={f >= 40} />
      </div>

      {/* timer */}
      <div style={{
        position: "absolute", left: DOC.x, top: 56, display: "flex", alignItems: "center", gap: 12, fontSize: 24, color: C.muted,
        opacity: sp(f, 18) * (1 - ramp(f, 288, 300)),
      }}>
        <span style={{ width: 32, height: 32, borderRadius: 16, border: `3px solid ${C.gold}`, position: "relative" }}>
          <span style={{ position: "absolute", left: 12.5, top: 4, width: 3, height: 11, background: C.gold, borderRadius: 2, transformOrigin: "50% 100%", transform: `rotate(${Math.min(f, 284) * 9}deg)` }} />
        </span>
        <span style={{ fontVariantNumeric: "tabular-nums", color: C.cream, fontWeight: 600 }}>0:{String(seconds).padStart(2, "0")}</span>
        <span>for one quick question</span>
      </div>

      <Chip text="…where was I?" frame={f} start={276} end={330} x={1060} y={430} rot={-3} />
      <ComboBadge text="⌘⇧4" frame={f} at={110} x={1000} y={300} />
      <ComboBadge text="⌘Tab" frame={f} at={248} x={1200} y={300} />

      <Cursor
        x={kf(f, [18, 34, 50, 72], [1600, AI_ICON.x, AI_ICON.x, NEW_CHAT.x])}
        y={kf(f, [18, 34, 50, 72], [600, AI_ICON.y, AI_ICON.y, NEW_CHAT.y])}
        opacity={life(f, 18, 26, 100, 112)} clickAt={[36, 74]} frame={f} />

      <Captions frame={f} x={1210} y={950} caps={[
        { from: 18, to: 72, step: "1", text: "Open the AI app" },
        { from: 72, to: 114, step: "2", text: "Start a new chat" },
        { from: 114, to: 148, step: "3", text: "Screenshot it, paste it in" },
        { from: 148, to: 196, step: "4", text: "Type your question" },
        { from: 196, to: 286, step: "5", text: "Wait… then switch back" },
      ]} />
    </AbsoluteFill>
  );
};

// ---------------- The shortcut ----------------

export const HOTKEY_LEN = 100;

export const HotkeyScene: React.FC = () => {
  const f = useFrame();
  const t = sp(f, 4);
  const flash = life(f, 50, 70, 80, 100);
  return (
    <AbsoluteFill style={{ fontFamily: FONT, alignItems: "center", justifyContent: "center" }}>
      <div style={{ opacity: 1 - ramp(f, 56, 74), display: "flex", flexDirection: "column", alignItems: "center", gap: 60 }}>
        <div style={{ fontSize: 56, fontWeight: 600, color: C.cream, letterSpacing: -1.5, opacity: t, transform: `translateY(${(1 - t) * 30}px)`, filter: `blur(${(1 - t) * 8}px)` }}>
          Now, from <span style={{ color: C.gold }}>any</span> app, press
        </div>
        <div style={{ display: "flex", gap: 30 }}>
          <Keycap label="⌘" frame={f} appear={8} press={30} size={1.35} />
          <Keycap label="⇧" frame={f} appear={11} press={36} size={1.35} />
          <Keycap label="space" wide frame={f} appear={14} press={42} size={1.35} />
        </div>
      </div>
      {[42, 48, 54].map((s0) => f >= s0 && f < s0 + 40 && (
        <div key={s0} style={{
          position: "absolute", width: 600, height: 600, borderRadius: "50%", border: `3px solid ${C.gold}`,
          opacity: 1 - ramp(f, s0, s0 + 40), transform: `scale(${0.2 + ramp(f, s0, s0 + 40) * 2.2})`,
        }} />
      ))}
      <div style={{
        position: "absolute", width: 2400, height: 2400, borderRadius: "50%", opacity: flash,
        background: "radial-gradient(circle, rgba(255,240,205,0.95) 0%, rgba(252,218,143,0.6) 25%, rgba(250,204,115,0) 60%)",
        transform: `scale(${0.2 + flash})`,
      }} />
    </AbsoluteFill>
  );
};
