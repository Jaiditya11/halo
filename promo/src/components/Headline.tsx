import React from "react";
import { C, FONT } from "../theme";
import { ramp, sp, useFrame } from "../anim";

export type Word = { t: string; accent?: boolean };

/** Editorial headline that builds word by word (spring + de-blur) and exits upward. */
export const Headline: React.FC<{
  lines: Word[][];
  start: number;
  end: number;
  size?: number;
  kicker?: string;
}> = ({ lines, start, end, size = 92, kicker }) => {
  const f = useFrame();
  if (f < start - 1 || f > end + 20) return null;
  let i = 0;
  return (
    <div style={{ position: "absolute", left: 120, top: 300, width: 640, fontFamily: FONT }}>
      {kicker && (
        <div style={{
          fontSize: 22, letterSpacing: 4, textTransform: "uppercase", color: C.gold, marginBottom: 28, fontWeight: 600,
          opacity: Math.min(ramp(f, start, start + 12), 1 - ramp(f, end, end + 10)),
          transform: `translateX(${(1 - sp(f, start)) * -30}px)`,
        }}>{kicker}</div>
      )}
      {lines.map((line, li) => (
        <div key={li} style={{ display: "flex", flexWrap: "wrap", columnGap: size * 0.26, lineHeight: 1.06 }}>
          {line.map((w) => {
            const idx = i++;
            const s = sp(f, start + 4 + idx * 4, { damping: 13, stiffness: 140 });
            const out = ramp(f, end + idx * 1.5, end + 12 + idx * 1.5);
            return (
              <span key={idx} style={{
                display: "inline-block", fontSize: size, fontWeight: 600, letterSpacing: -2.4,
                color: w.accent ? C.gold : C.cream,
                textShadow: w.accent ? `0 0 ${30 * s}px rgba(250,204,115,0.45)` : "none",
                opacity: s * (1 - out),
                filter: `blur(${(1 - s) * 10 + out * 8}px)`,
                transform: `translateY(${(1 - s) * 50 - out * 40}px) rotate(${(1 - s) * 4}deg)`,
              }}>{w.t}</span>
            );
          })}
        </div>
      ))}
    </div>
  );
};
