import React from "react";
import { AbsoluteFill, Easing, interpolate} from "remotion";
import { C, FONT } from "../theme";
import { life, ramp, sp, useFrame } from "../anim";
import { Headline } from "./Headline";
import { Cursor } from "./Bits";
import { HaloMark } from "./QuickPanel";
import { Close, Compose, History, Lock, Sparkle } from "./Icons";

export const INTRO = 185;

const PANEL = { x: 1180, y: 200, w: 560, h: 680 };
const AUTH = { x: 760, y: 330, w: 400, h: 280 };
const LOGIN_BTN = { x: PANEL.x + 40 + 115, y: PANEL.y + 420 + 22 };
const AUTH_BTN = { x: AUTH.x + 200, y: AUTH.y + 224 };
const CLICK_LOGIN = 55;
const CLICK_AUTH = 91;
const CONNECTED = 105;

const smooth = Easing.bezier(0.45, 0, 0.2, 1);
const kf = (f: number, frames: number[], values: number[]) =>
  interpolate(f, frames, values, { extrapolateLeft: "clamp", extrapolateRight: "clamp", easing: smooth });

const Dots: React.FC<{ f: number; color?: string }> = ({ f, color = C.gold }) => (
  <span style={{ display: "inline-flex", gap: 4 }}>
    {[0, 1, 2].map((i) => (
      <span key={i} style={{ width: 6, height: 6, borderRadius: 3, background: color, opacity: 0.25 + 0.75 * Math.abs(Math.sin(f * 0.18 - i * 0.6)) }} />
    ))}
  </span>
);

const Label: React.FC<{ children: React.ReactNode; top: number }> = ({ children, top }) => (
  <div style={{ position: "absolute", left: 28, top, fontSize: 13, letterSpacing: 1.6, fontWeight: 650, color: C.faint }}>{children}</div>
);

const Bar: React.FC<{ label: string; value: number; top: number; f: number; start: number }> = ({ label, value, top, f, start }) => {
  const t = ramp(f, start, start + 30);
  return (
    <div style={{ position: "absolute", left: 28, right: 28, top, opacity: ramp(f, start - 6, start + 8) }}>
      <div style={{ display: "flex", justifyContent: "space-between", fontSize: 15, color: C.muted, marginBottom: 8 }}>
        <span>{label}</span><span style={{ color: C.cream }}>{Math.round(value * t * 100)}%</span>
      </div>
      <div style={{ height: 7, borderRadius: 4, background: "rgba(255,255,255,0.08)" }}>
        <div style={{ width: `${Math.max(2, value * t * 100)}%`, height: "100%", borderRadius: 4, background: `linear-gradient(90deg, ${C.goldDeep}, ${C.gold})`, boxShadow: `0 0 12px rgba(250,204,115,0.5)` }} />
      </div>
    </div>
  );
};

export const ConnectScene: React.FC = () => {
  const f = useFrame();
  const out = ramp(f, 166, 185);
  const panelIn = sp(f, 10, { damping: 14, stiffness: 95 });
  const pending = f >= CLICK_LOGIN && f < CONNECTED;
  const connected = f >= CONNECTED;
  const c = sp(f, CONNECTED, { damping: 11, stiffness: 160 });
  const btnPress = life(f, CLICK_LOGIN, CLICK_LOGIN + 3, CLICK_LOGIN + 4, CLICK_LOGIN + 10);

  const authIn = f >= CLICK_LOGIN + 6 ? sp(f, CLICK_LOGIN + 6, { damping: 13, stiffness: 130 }) : 0;
  const authOut = ramp(f, CONNECTED + 14, CONNECTED + 28);
  const authDone = f >= CLICK_AUTH + 4;
  const authPress = life(f, CLICK_AUTH, CLICK_AUTH + 3, CLICK_AUTH + 4, CLICK_AUTH + 10);

  const cursorX = kf(f, [14, 49, 65, 87, 115, 140], [1560, LOGIN_BTN.x, LOGIN_BTN.x, AUTH_BTN.x, AUTH_BTN.x, 1060]);
  const cursorY = kf(f, [14, 49, 65, 87, 115, 140], [1040, LOGIN_BTN.y, LOGIN_BTN.y, AUTH_BTN.y, AUTH_BTN.y, 960]);
  const cursorOpacity = life(f, 14, 24, 125, 141);

  const dotColor = connected ? "#5BD38A" : pending ? C.gold : "rgba(239,232,222,0.3)";

  return (
    <AbsoluteFill style={{ fontFamily: FONT, overflow: "hidden" }}>

      <div style={{ opacity: 1 - out, filter: `blur(${out * 10}px)` }}>
        <Headline kicker="Set up once" start={6} end={92}
          lines={[[{ t: "Sign" }, { t: "in" }, { t: "with" }], [{ t: "your" }, { t: "Claude.", accent: true }]]} />
        <Headline kicker="Your plan, your account" start={104} end={166}
          lines={[[{ t: "No" }, { t: "API" }, { t: "keys." }], [{ t: "No" }, { t: "new" }, { t: "bill.", accent: true }]]} />

        {/* Glow behind panel on connect */}
        <div style={{
          position: "absolute", left: PANEL.x + PANEL.w / 2 - 520, top: PANEL.y + 330 - 520, width: 1040, height: 1040, borderRadius: "50%",
          background: "radial-gradient(circle, rgba(91,211,138,0.16) 0%, rgba(250,204,115,0.12) 30%, rgba(250,204,115,0) 62%)",
          opacity: life(f, CONNECTED, CONNECTED + 8, 150, 180), transform: `scale(${0.6 + 0.6 * c})`,
        }} />

        {/* Halo panel showing Settings */}
        <div style={{
          position: "absolute", left: PANEL.x, top: PANEL.y, width: PANEL.w, height: PANEL.h, borderRadius: 22, overflow: "hidden",
          background: "linear-gradient(180deg, #241D18 0%, #1B1612 100%)", color: C.cream,
          boxShadow: "0 50px 120px rgba(0,0,0,0.65), 0 0 0 1px rgba(255,255,255,0.09)",
          opacity: panelIn, transform: `translateY(${(1 - panelIn) * 120}px) scale(${0.9 + 0.1 * panelIn})`, filter: `blur(${(1 - panelIn) * 12}px)`,
        }}>
          <div style={{ height: 58, display: "flex", alignItems: "center", padding: "0 18px 0 22px", gap: 10 }}>
            <HaloMark size={17} />
            <span style={{ fontSize: 18, fontWeight: 650 }}>Halo</span>
            <div style={{ flex: 1 }} />
            {[History, Compose, Close].map((I, i) => <span key={i} style={{ width: 32, height: 32, display: "grid", placeItems: "center", color: C.muted }}><I size={18} /></span>)}
          </div>
          <div style={{ height: 1, background: "rgba(255,255,255,0.07)" }} />
          <div style={{ position: "absolute", left: 28, top: 80, fontSize: 24, fontWeight: 650 }}>Settings</div>

          <Label top={136}>MODEL</Label>
          <div style={{ position: "absolute", left: 28, right: 28, top: 162, height: 40, borderRadius: 10, background: C.surface, display: "flex", padding: 3 }}>
            {["Opus", "Sonnet", "Haiku"].map((m, i) => (
              <div key={m} style={{ flex: 1, display: "grid", placeItems: "center", borderRadius: 8, fontSize: 15, fontWeight: 550,
                background: i === 0 ? C.surfaceStrong : "transparent", color: i === 0 ? C.gold : C.muted }}>{m}</div>
            ))}
          </div>

          <Label top={236}>CLAUDE ACCOUNT</Label>
          <div style={{
            position: "absolute", left: 20, right: 20, top: 262, height: 236, borderRadius: 16,
            background: connected ? "rgba(91,211,138,0.06)" : C.surface,
            border: `1px solid ${connected ? `rgba(91,211,138,${0.35 * c})` : "rgba(255,255,255,0.07)"}`,
          }}>
            {/* status row */}
            <div style={{ position: "absolute", left: 20, top: 22, display: "flex", alignItems: "center", gap: 12 }}>
              <span style={{ position: "relative", width: 14, height: 14 }}>
                <span style={{ position: "absolute", inset: 0, borderRadius: 7, background: dotColor, boxShadow: connected ? "0 0 14px #5BD38A" : "none" }} />
                {connected && <span style={{ position: "absolute", inset: -14, borderRadius: "50%", border: "2px solid #5BD38A",
                  opacity: Math.max(0, 1 - ((f - CONNECTED) % 40) / 30), transform: `scale(${0.3 + ((f - CONNECTED) % 40) / 30})` }} />}
              </span>
              <span style={{ fontSize: 19, fontWeight: 600 }}>{connected ? "Signed in" : pending ? "Waiting for sign-in" : "Not signed in"}</span>
              {pending && <Dots f={f} />}
            </div>

            {/* details */}
            {!connected && (
              <div style={{ position: "absolute", left: 20, right: 20, top: 62, fontSize: 15.5, lineHeight: 1.5, color: C.muted, opacity: 1 - ramp(f, CONNECTED - 6, CONNECTED) }}>
                Halo runs on your own Claude plan.<br />No API key, no extra AI bill.
              </div>
            )}
            {connected && (
              <div style={{ position: "absolute", left: 20, right: 20, top: 60, opacity: c, transform: `translateY(${(1 - c) * 14}px)` }}>
                <div style={{ fontSize: 17, color: C.cream }}>alex@example.com</div>
                <div style={{ display: "flex", gap: 8, marginTop: 10 }}>
                  {["Pro plan", "Claude Code"].map((t, i) => (
                    <span key={t} style={{
                      padding: "4px 11px", borderRadius: 20, fontSize: 13.5, fontWeight: 600,
                      background: i === 0 ? "rgba(250,204,115,0.14)" : "rgba(255,255,255,0.07)", color: i === 0 ? C.gold : C.muted,
                      transform: `scale(${sp(f, CONNECTED + 6 + i * 5, { damping: 9, stiffness: 200 })})`, display: "inline-block",
                    }}>{t}</span>
                  ))}
                </div>
              </div>
            )}

            {/* sparkle burst */}
            {f >= CONNECTED && f < CONNECTED + 40 && Array.from({ length: 14 }, (_, i) => {
              const a = (i / 14) * Math.PI * 2;
              const t = ramp(f, CONNECTED, CONNECTED + 34);
              const d = 20 + t * (90 + (i % 3) * 30);
              return <span key={i} style={{ position: "absolute", left: 27 + Math.cos(a) * d, top: 29 + Math.sin(a) * d, opacity: 1 - t,
                transform: `scale(${1 - t * 0.5})`, color: i % 2 ? C.gold : "#5BD38A" }}><Sparkle size={12} color="currentColor" /></span>;
            })}
          </div>

          {/* login button (absolute inside panel) */}
          <div style={{
            position: "absolute", left: 40, top: 420, width: 230, height: 44, borderRadius: 12, display: "grid", placeItems: "center",
            fontSize: 16, fontWeight: 650, transform: `scale(${1 - 0.08 * btnPress})`,
            background: connected || pending ? "rgba(255,255,255,0.07)" : `linear-gradient(180deg, ${C.goldLight}, ${C.goldDeep})`,
            color: connected || pending ? C.muted : C.bg,
            boxShadow: connected || pending ? "none" : `0 8px 24px rgba(250,204,115,${0.25 + 0.2 * Math.sin(f * 0.15)})`,
          }}>
            {connected ? "Switch account…" : pending ? "Opened in browser…" : "Log in with Claude…"}
          </div>

          <Label top={524}>PLAN USAGE</Label>
          {connected ? (
            <>
              <Bar label="5-hour limit" value={0.06} top={552} f={f} start={CONNECTED + 12} />
              <Bar label="Weekly limit" value={0.02} top={612} f={f} start={CONNECTED + 20} />
            </>
          ) : (
            <div style={{ position: "absolute", left: 28, top: 556, fontSize: 15, color: C.faint }}>Sign in to see your usage</div>
          )}
        </div>

        {/* Browser sign-in window */}
        {authIn > 0 && (
          <div style={{
            position: "absolute", left: AUTH.x, top: AUTH.y, width: AUTH.w, height: AUTH.h, borderRadius: 14, overflow: "hidden",
            background: C.paper, boxShadow: "0 40px 90px rgba(0,0,0,0.6), 0 0 0 1px rgba(255,255,255,0.1)",
            opacity: authIn * (1 - authOut), transform: `translateY(${(1 - authIn) * 60 - authOut * 40}px) scale(${0.85 + 0.15 * authIn - authOut * 0.08})`,
          }}>
            <div style={{ height: 38, background: "#2A2421", display: "flex", alignItems: "center", gap: 7, padding: "0 14px" }}>
              {["#FF5F57", "#FEBC2E", "#28C840"].map((col) => <div key={col} style={{ width: 10, height: 10, borderRadius: 5, background: col }} />)}
              <div style={{ flex: 1, marginLeft: 10, height: 22, borderRadius: 6, background: "rgba(255,255,255,0.07)", color: C.muted, fontSize: 12,
                display: "flex", alignItems: "center", justifyContent: "center", gap: 6 }}><Lock size={11} /> Secure sign-in</div>
            </div>
            <div style={{ padding: "24px 32px", color: C.ink }}>
              <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
                <HaloMark size={20} glow={0.4} />
                <span style={{ fontSize: 13, color: C.inkMuted }}>⟷</span>
                <span style={{ fontSize: 15, fontWeight: 650 }}>Your Claude account</span>
              </div>
              <div style={{ fontSize: 19, fontWeight: 650, marginTop: 16 }}>
                {authDone ? "You're connected." : "Allow Halo to use your plan?"}
              </div>
              <div style={{ fontSize: 14, color: C.inkMuted, marginTop: 6 }}>
                {authDone ? "You can close this window." : "alex@example.com · Pro plan"}
              </div>
            </div>
            <div style={{
              position: "absolute", left: 32, top: 200, width: 336, height: 48, borderRadius: 12, display: "grid", placeItems: "center",
              fontSize: 16, fontWeight: 650, color: "#fff", transform: `scale(${1 - 0.06 * authPress})`,
              background: authDone ? "#3BAA66" : C.ink,
            }}>
              {authDone ? "✓  Connected" : "Authorize"}
            </div>
          </div>
        )}

        <Cursor x={cursorX} y={cursorY} opacity={cursorOpacity} clickAt={[CLICK_LOGIN, CLICK_AUTH]} frame={f} />
      </div>
    </AbsoluteFill>
  );
};
