import React from "react";
import { AbsoluteFill, random, useCurrentFrame } from "remotion";
import { C } from "../theme";

/** Espresso backdrop: drifting gold glows, floating light motes and a vignette. */
export const Backdrop: React.FC<{ intensity?: number; offset?: number }> = ({ intensity = 1, offset = 0 }) => {
  const f = useCurrentFrame() + offset;
  const blobs = [
    { x: 0.78, y: 0.42, r: 760, a: 0.13, sx: 0.00021, sy: 0.00017, ph: 0 },
    { x: 0.18, y: 0.78, r: 620, a: 0.07, sx: 0.00017, sy: 0.00023, ph: 2 },
    { x: 0.5, y: 0.05, r: 540, a: 0.06, sx: 0.00025, sy: 0.00013, ph: 4 },
  ];
  const motes = Array.from({ length: 46 }, (_, i) => {
    const x0 = random(`mx${i}`) * 1920;
    const y0 = random(`my${i}`) * 1080;
    const speed = 0.15 + random(`ms${i}`) * 0.45;
    const size = 1.5 + random(`mz${i}`) * 3.5;
    const tw = 0.35 + 0.65 * Math.abs(Math.sin(f * (0.02 + random(`mt${i}`) * 0.05) + i));
    const y = (((y0 - f * speed) % 1180) + 1180) % 1180 - 50;
    const x = x0 + Math.sin(f * 0.012 + i) * 24;
    return { x, y, size, o: tw * (0.25 + random(`mo${i}`) * 0.55) };
  });

  return (
    <AbsoluteFill style={{ background: `radial-gradient(120% 90% at 50% 40%, ${C.bg2} 0%, ${C.bg} 70%)`, overflow: "hidden" }}>
      {blobs.map((b, i) => (
        <div key={i} style={{
          position: "absolute",
          left: b.x * 1920 + Math.sin(f * b.sx * 60 + b.ph) * 120 - b.r,
          top: b.y * 1080 + Math.cos(f * b.sy * 60 + b.ph) * 90 - b.r,
          width: b.r * 2, height: b.r * 2, borderRadius: "50%",
          background: `radial-gradient(circle, rgba(250,204,115,${b.a * intensity}) 0%, rgba(250,204,115,0) 65%)`,
        }} />
      ))}
      {motes.map((m, i) => (
        <div key={i} style={{
          position: "absolute", left: m.x, top: m.y, width: m.size, height: m.size, borderRadius: "50%",
          background: C.goldLight, opacity: m.o * intensity, boxShadow: `0 0 ${m.size * 4}px ${C.gold}`,
        }} />
      ))}
      <AbsoluteFill style={{ background: "radial-gradient(130% 100% at 50% 50%, rgba(0,0,0,0) 55%, rgba(0,0,0,0.55) 100%)" }} />
    </AbsoluteFill>
  );
};
