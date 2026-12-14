import { createContext, useContext } from "react";
import { interpolate, spring, Easing, useCurrentFrame } from "remotion";

/** Per-scene playback speed: < 1 slows a scene down. */
export const SpeedContext = createContext(1);
export const useFrame = () => useCurrentFrame() * useContext(SpeedContext);

export const FPS = 30;

/** 0→1 spring starting at `start`. */
export const sp = (frame: number, start: number, opts: { damping?: number; stiffness?: number; mass?: number } = {}) =>
  spring({ frame: frame - start, fps: FPS, config: { damping: opts.damping ?? 14, stiffness: opts.stiffness ?? 120, mass: opts.mass ?? 0.9 } });

/** Clamped linear ramp a→b mapped to 0→1, with easing. */
export const ramp = (frame: number, a: number, b: number, ease = Easing.bezier(0.33, 0, 0.2, 1)) =>
  interpolate(frame, [a, b], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp", easing: ease });

export const mix = (t: number, from: number, to: number) => from + (to - from) * t;

/** Visible window: fades in over [inA,inB], out over [outA,outB]. */
export const life = (frame: number, inA: number, inB: number, outA: number, outB: number) =>
  Math.min(ramp(frame, inA, inB), 1 - ramp(frame, outA, outB));
