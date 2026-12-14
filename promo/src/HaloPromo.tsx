import React from "react";
import { AbsoluteFill, Easing, Sequence, useCurrentFrame } from "remotion";
import { C, FONT } from "./theme";
import { ramp, sp, SpeedContext, useFrame } from "./anim";
import { Backdrop } from "./components/Backdrop";
import { Keycap } from "./components/Bits";
import { ConnectScene, INTRO as CONNECT_LEN } from "./components/ConnectScene";
import { HOTKEY_LEN, HotkeyScene, PROBLEM_LEN, ProblemScene } from "./scenes/Story";
import { EXPLAIN_LEN, SceneExplain, SceneSummary, SceneTone, SUMMARY_LEN, TONE_LEN } from "./scenes/UseCases";

const OVERLAP = 12;
const END_LEN = 130;
// [scene, length in scene frames, speed]
const SCENES: [React.FC, number, number][] = [
  [ProblemScene, PROBLEM_LEN, 1],
  [ConnectScene, CONNECT_LEN, 0.85],
  [HotkeyScene, HOTKEY_LEN, 1],
  [SceneExplain, EXPLAIN_LEN, 1],
  [SceneTone, TONE_LEN, 1],
  [SceneSummary, SUMMARY_LEN, 1],
  [() => <EndCard />, END_LEN, 1],
];
const lens = SCENES.map(([, len, speed]) => Math.ceil(len / speed));
const starts = lens.reduce<number[]>((acc, _, i) => [...acc, i === 0 ? 0 : acc[i - 1] + lens[i - 1] - OVERLAP], []);
export const DURATION = starts[starts.length - 1] + END_LEN;
const END_START = starts[starts.length - 1];

export const HaloPromo: React.FC = () => {
  const f = useCurrentFrame();
  return (
    <AbsoluteFill style={{ background: C.bg }}>
      <Backdrop intensity={1 + 0.9 * ramp(f, END_START, END_START + 45)} />
      {SCENES.map(([Scene, , speed], i) => (
        <Sequence key={i} from={starts[i]} durationInFrames={lens[i]}>
          <SpeedContext.Provider value={speed}><Scene /></SpeedContext.Provider>
        </Sequence>
      ))}
    </AbsoluteFill>
  );
};

const EndCard: React.FC = () => {
  const f = useFrame();
  const appear = ramp(f, 0, 20);
  const tile = sp(f, 10, { damping: 11, stiffness: 110 });
  const draw = ramp(f, 20, 63, Easing.bezier(0.6, 0, 0.2, 1));
  const r = 62;
  const circ = 2 * Math.PI * r;
  return (
    <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", opacity: appear, fontFamily: FONT }}>
      <div style={{
        position: "absolute", width: 2200, height: 2200, borderRadius: "50%", opacity: 0.55 * ramp(f, 5, 45),
        background: "repeating-conic-gradient(from 0deg, rgba(252,218,143,0.10) 0deg 6deg, rgba(252,218,143,0) 6deg 18deg)",
        transform: `rotate(${f * 0.12}deg)`,
        maskImage: "radial-gradient(circle, black 0%, transparent 55%)", WebkitMaskImage: "radial-gradient(circle, black 0%, transparent 55%)",
      }} />
      <div style={{ position: "absolute", width: 900, height: 900, borderRadius: "50%", background: "radial-gradient(circle, rgba(250,204,115,0.22) 0%, rgba(250,204,115,0) 60%)", transform: `scale(${0.6 + 0.5 * draw})` }} />
      <div style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 34, marginTop: -40 }}>
        <div style={{
          width: 230, height: 230, borderRadius: 52, display: "grid", placeItems: "center", background: "linear-gradient(180deg, #2A221C 0%, #17120F 100%)",
          boxShadow: `0 40px 80px rgba(0,0,0,0.6), 0 0 0 1px rgba(255,255,255,0.08), 0 0 ${120 * draw}px rgba(250,204,115,${0.35 * draw})`,
          transform: `scale(${0.4 + 0.6 * tile}) rotate(${(1 - tile) * -12}deg)`, opacity: tile,
        }}>
          <svg width={160} height={160} viewBox="0 0 160 160" style={{ transform: "rotate(-90deg)", filter: `drop-shadow(0 0 ${18 * draw}px rgba(250,204,115,0.8))` }}>
            <defs><linearGradient id="ringg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stopColor={C.goldLight} /><stop offset="1" stopColor={C.goldDeep} /></linearGradient></defs>
            <circle cx="80" cy="80" r={r} fill="none" stroke="url(#ringg)" strokeWidth="18" strokeLinecap="round" strokeDasharray={circ} strokeDashoffset={circ * (1 - draw)} />
          </svg>
        </div>
        <div style={{ display: "flex", fontSize: 128, fontWeight: 650, letterSpacing: -4, color: C.cream, height: 140 }}>
          {"Halo".split("").map((ch, i) => {
            const s = sp(f, 47 + i * 4, { damping: 12, stiffness: 150 });
            return <span key={i} style={{ display: "inline-block", opacity: s, transform: `translateY(${(1 - s) * 60}px)`, filter: `blur(${(1 - s) * 10}px)` }}>{ch}</span>;
          })}
        </div>
        <div style={{ fontSize: 34, color: C.muted, marginTop: -18, opacity: sp(f, 70), transform: `translateY(${(1 - sp(f, 70)) * 20}px)` }}>
          Your <span style={{ color: C.gold }}>Claude</span>, always within reach.
        </div>
        <div style={{ display: "flex", gap: 14, marginTop: 6 }}>
          <Keycap label="⌘" frame={f} appear={83} press={99} size={0.6} />
          <Keycap label="⇧" frame={f} appear={86} press={103} size={0.6} />
          <Keycap label="space" wide frame={f} appear={89} press={107} size={0.6} />
        </div>
      </div>
    </AbsoluteFill>
  );
};
