import React from "react";
import { C, FONT } from "../theme";
import { ramp, sp } from "../anim";
import { Arrow } from "./Icons";

/** A physical keycap that springs in and depresses when pressed. */
export const Keycap: React.FC<{ label: string; wide?: boolean; frame: number; appear: number; press: number; size?: number }> = ({
  label, wide, frame, appear, press, size = 1,
}) => {
  const a = sp(frame, appear, { damping: 11, stiffness: 160 });
  const down = frame >= press ? Math.max(0, 1 - (frame - press) / 7) : 0; // quick press + release
  const lit = frame >= press ? Math.max(0, 1 - (frame - press) / 24) : 0;
  return (
    <div style={{
      width: (wide ? 210 : 96) * size, height: 96 * size, borderRadius: 18 * size, fontFamily: FONT,
      display: "grid", placeItems: "center", fontSize: (wide ? 28 : 42) * size, fontWeight: 500,
      color: lit > 0 ? C.bg : C.cream,
      background: lit > 0 ? `linear-gradient(180deg, ${C.goldLight}, ${C.goldDeep})` : "linear-gradient(180deg, #3A322C, #2A241F)",
      boxShadow: `0 ${(10 - down * 8) * size}px 0 ${lit > 0 ? "#9C6A26" : "#15110E"}, 0 ${18 * size}px ${40 * size}px rgba(0,0,0,0.5), 0 0 ${60 * lit * size}px rgba(250,204,115,${0.7 * lit}), inset 0 1px 0 rgba(255,255,255,0.12)`,
      transform: `translateY(${(1 - a) * 80 + down * 8 * size}px) scale(${0.6 + 0.4 * a})`,
      opacity: a,
    }}>{label}</div>
  );
};

/** Small floating "what?" chip with a bob. */
export const Chip: React.FC<{ text: string; frame: number; start: number; end: number; x: number; y: number; rot?: number; emoji?: string }> = ({
  text, frame, start, end, x, y, rot = 0, emoji = "?",
}) => {
  const a = sp(frame, start, { damping: 10, stiffness: 170 });
  const out = ramp(frame, end, end + 10);
  if (frame < start) return null;
  return (
    <div style={{
      position: "absolute", left: x, top: y + Math.sin((frame - start) * 0.07) * 8, fontFamily: FONT,
      display: "flex", alignItems: "center", gap: 10, padding: "12px 18px", borderRadius: 40,
      background: "rgba(36,29,24,0.92)", border: "1px solid rgba(250,204,115,0.3)", color: C.cream, fontSize: 21,
      boxShadow: "0 18px 40px rgba(0,0,0,0.45)", whiteSpace: "nowrap",
      opacity: a * (1 - out), transform: `scale(${0.3 + 0.7 * a - out * 0.2}) rotate(${rot * a}deg)`,
    }}>
      <span style={{ width: 26, height: 26, borderRadius: 13, display: "grid", placeItems: "center", background: C.gold, color: C.bg, fontWeight: 700, fontSize: 16 }}>{emoji}</span>
      {text}
    </div>
  );
};

/** Gold pill feature tag. */
export const Tag: React.FC<{ text: string; frame: number; start: number; end: number }> = ({ text, frame, start, end }) => {
  const a = sp(frame, start, { damping: 12, stiffness: 150 });
  const out = ramp(frame, end, end + 10);
  return (
    <div style={{
      display: "inline-flex", alignItems: "center", gap: 10, padding: "12px 20px", borderRadius: 40, fontFamily: FONT,
      background: "rgba(250,204,115,0.1)", border: "1px solid rgba(250,204,115,0.35)", color: C.goldLight, fontSize: 22,
      opacity: a * (1 - out), transform: `translateX(${(1 - a) * -80}px)`, filter: `blur(${(1 - a) * 6}px)`,
    }}>
      <span style={{ width: 8, height: 8, borderRadius: 4, background: C.gold, boxShadow: `0 0 10px ${C.gold}` }} />
      {text}
    </div>
  );
};

/** Mouse cursor with a click ripple. */
export const Cursor: React.FC<{ x: number; y: number; opacity: number; clickAt: number[]; frame: number }> = ({ x, y, opacity, clickAt, frame }) => {
  const click = clickAt.map((c) => frame - c).filter((d) => d >= 0 && d < 18)[0];
  const press = click !== undefined && click < 6 ? 0.85 : 1;
  return (
    <div style={{ position: "absolute", left: x, top: y, opacity, pointerEvents: "none", zIndex: 50 }}>
      {click !== undefined && (
        <div style={{
          position: "absolute", left: -30, top: -30, width: 60, height: 60, borderRadius: 30,
          border: `3px solid ${C.gold}`, opacity: 1 - click / 18, transform: `scale(${0.3 + click / 10})`,
        }} />
      )}
      <div style={{ transform: `scale(${press})`, transformOrigin: "top left", filter: "drop-shadow(0 4px 6px rgba(0,0,0,0.4))" }}>
        <Arrow size={30} />
      </div>
    </div>
  );
};

/** Small key-combo badge that pops near the cursor. */
export const ComboBadge: React.FC<{ text: string; frame: number; at: number; x: number; y: number }> = ({ text, frame, at, x, y }) => {
  if (frame < at || frame > at + 34) return null;
  const a = sp(frame, at, { damping: 10, stiffness: 200 });
  const out = ramp(frame, at + 22, at + 34);
  return (
    <div style={{
      position: "absolute", left: x, top: y - (frame - at) * 0.6, fontFamily: FONT, zIndex: 60,
      padding: "8px 14px", borderRadius: 10, background: C.gold, color: C.bg, fontWeight: 700, fontSize: 22,
      boxShadow: `0 10px 30px rgba(250,204,115,0.45)`, opacity: a * (1 - out), transform: `scale(${0.4 + 0.6 * a})`,
    }}>{text}</div>
  );
};

export type Cap = { from: number; to: number; text: string; step?: string };

/** Caption pill under the stage describing what is happening right now. */
export const Captions: React.FC<{ caps: Cap[]; frame: number; x: number; y: number }> = ({ caps, frame, x, y }) => (
  <>
    {caps.map((c, i) => {
      if (frame < c.from || frame > c.to) return null;
      const a = sp(frame, c.from, { damping: 14, stiffness: 160 });
      const out = ramp(frame, c.to - 8, c.to);
      return (
        <div key={i} style={{
          position: "absolute", left: x, top: y, transform: `translateX(-50%) translateY(${(1 - a) * 16}px)`, opacity: a * (1 - out),
          display: "flex", alignItems: "center", gap: 12, padding: "12px 22px", borderRadius: 40, whiteSpace: "nowrap",
          background: "rgba(20,16,13,0.88)", border: "1px solid rgba(250,204,115,0.25)", fontFamily: FONT, fontSize: 24, color: C.cream,
          boxShadow: "0 16px 40px rgba(0,0,0,0.45)", zIndex: 70,
        }}>
          {c.step && <span style={{ fontSize: 15, fontWeight: 700, color: C.bg, background: C.gold, borderRadius: 20, padding: "3px 10px" }}>{c.step}</span>}
          {c.text}
        </div>
      );
    })}
  </>
);
