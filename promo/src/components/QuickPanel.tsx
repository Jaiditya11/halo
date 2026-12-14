import React from "react";
import { C, FONT, MONO } from "../theme";
import { sp } from "../anim";
import { ArrowUp, Chevron, Close, Compose, Gear, Globe, History, Plus, Sparkle } from "./Icons";

// ---------- small shared pieces ----------

export const HaloMark: React.FC<{ size: number; glow?: number }> = ({ size, glow = 1 }) => (
  <div style={{
    width: size, height: size, borderRadius: "50%", border: `${Math.max(2, size * 0.15)}px solid ${C.gold}`,
    boxShadow: `0 0 ${size * 0.6 * glow}px rgba(250,204,115,${0.55 * glow})`, boxSizing: "border-box", flexShrink: 0,
  }} />
);

export const Ring: React.FC<{ size: number; frac: number; color: string; width?: number }> = ({ size, frac, color, width = 2 }) => {
  const r = (size - width) / 2;
  const c = 2 * Math.PI * r;
  return (
    <svg width={size} height={size} style={{ transform: "rotate(-90deg)" }}>
      <circle cx={size / 2} cy={size / 2} r={r} stroke="rgba(255,255,255,0.12)" strokeWidth={width} fill="none" />
      <circle cx={size / 2} cy={size / 2} r={r} stroke={color} strokeWidth={width} fill="none" strokeDasharray={c} strokeDashoffset={c * (1 - frac)} strokeLinecap="round" />
    </svg>
  );
};

export const Dots: React.FC<{ f: number; color?: string }> = ({ f, color = C.gold }) => (
  <span style={{ display: "inline-flex", gap: 4, marginLeft: 6 }}>
    {[0, 1, 2].map((i) => (
      <span key={i} style={{ width: 5, height: 5, borderRadius: 3, background: color, opacity: 0.25 + 0.75 * Math.abs(Math.sin(f * 0.18 - i * 0.6)) }} />
    ))}
  </span>
);

export const LinkChip: React.FC<{ url: string; scale?: number }> = ({ url, scale = 1 }) => (
  <span style={{
    display: "inline-flex", alignItems: "center", gap: 6, padding: "3px 9px", borderRadius: 7,
    background: "rgba(250,204,115,0.12)", border: "1px solid rgba(250,204,115,0.35)", color: C.goldLight,
    fontSize: 14, transform: `scale(${scale})`, transformOrigin: "left center", whiteSpace: "nowrap",
  }}>
    <Globe size={13} color={C.gold} /> {url}
  </span>
);

export const MiniChart: React.FC<{ w: number; h: number; stroke?: number }> = ({ w, h, stroke = 2 }) => {
  const pts = [0.62, 0.6, 0.66, 0.63, 0.68, 0.7, 0.67, 0.72, 0.7, 0.4, 0.36, 0.38, 0.42, 0.4, 0.45, 0.44];
  const d = pts.map((p, i) => `${i ? "L" : "M"}${(i / (pts.length - 1)) * w},${h - p * h}`).join(" ");
  return (
    <svg width={w} height={h}>
      <line x1={(9 / 15) * w - 2} x2={(9 / 15) * w - 2} y1={0} y2={h} stroke="#E8A64A" strokeDasharray="3 3" strokeWidth={1} />
      <path d={d} fill="none" stroke="#3B82F6" strokeWidth={stroke} strokeLinejoin="round" />
    </svg>
  );
};

export const ImageChip: React.FC<{ scale?: number; name?: string }> = ({ scale = 1, name = "screenshot.png" }) => (
  <span style={{
    display: "inline-flex", alignItems: "center", gap: 8, padding: "4px 10px 4px 4px", borderRadius: 9,
    background: "rgba(255,255,255,0.08)", border: "1px solid rgba(255,255,255,0.12)", color: C.cream, fontSize: 14,
    transform: `scale(${scale})`, transformOrigin: "left center", whiteSpace: "nowrap",
  }}>
    <span style={{ width: 46, height: 32, borderRadius: 6, background: "#fff", display: "grid", placeItems: "center", overflow: "hidden" }}>
      <MiniChart w={40} h={24} stroke={1.6} />
    </span>
    {name}
  </span>
);

// ---------- answer text ----------

export type Seg = { t: string; b?: boolean };
export type Block = { kind: "p" | "li"; segs: Seg[] };
export const countChars = (bs: Block[]) => bs.reduce((n, b) => n + b.segs.reduce((m, s) => m + s.t.length, 0), 0);
export const typed = (text: string, f: number, start: number, rate = 1) =>
  text.slice(0, Math.max(0, Math.floor((f - start) / rate)));

export const AnswerText: React.FC<{ blocks: Block[]; chars: number; f: number; size?: number }> = ({ blocks, chars, f, size = 16 }) => {
  const total = countChars(blocks);
  const streaming = chars > 0 && chars < total;
  let left = chars;
  const out: React.ReactNode[] = [];
  blocks.forEach((block, bi) => {
    if (left <= 0) return;
    const spans: React.ReactNode[] = [];
    block.segs.forEach((seg, si) => {
      if (left <= 0) return;
      spans.push(<span key={si} style={{ fontWeight: seg.b ? 650 : 400, color: seg.b ? C.cream : "rgba(239,232,222,0.88)" }}>{seg.t.slice(0, left)}</span>);
      left -= seg.t.length;
    });
    if (left <= 0 && streaming) {
      spans.push(<span key="c" style={{ display: "inline-block", width: 8, height: 16, marginLeft: 2, verticalAlign: -2, background: C.gold, opacity: f % 16 < 10 ? 0.9 : 0.2, borderRadius: 2 }} />);
    }
    out.push(
      <div key={bi} style={{ display: "flex", gap: 10, marginBottom: 9, paddingLeft: block.kind === "li" ? 4 : 0 }}>
        {block.kind === "li" && <span style={{ color: C.gold, fontWeight: 700 }}>•</span>}
        <div style={{ fontSize: size, lineHeight: 1.5 }}>{spans}</div>
      </div>
    );
  });
  return <div>{out}</div>;
};

export const Activity: React.FC<{ label: string; f: number; icon?: React.ReactNode }> = ({ label, f, icon }) => (
  <div style={{ display: "flex", alignItems: "center", gap: 8, color: C.muted, fontSize: 14.5, marginBottom: 12 }}>
    {icon ?? <Sparkle size={13} color={C.gold} />}
    <span style={{
      background: `linear-gradient(90deg, ${C.muted} 0%, ${C.cream} ${(f * 4) % 140 - 20}%, ${C.muted} ${(f * 4) % 140 + 10}%)`,
      WebkitBackgroundClip: "text", color: "transparent",
    }}>{label}</span>
    <Dots f={f} />
  </div>
);

// ---------- code card ----------

export type CodeLine = [string, string][]; // [text, color]
export const CodeCard: React.FC<{ title: string; lines: CodeLine[]; shown: number; t: number }> = ({ title, lines, shown, t }) => {
  const vis = lines.slice(0, Math.max(0, Math.min(lines.length, shown)));
  const tail = vis.slice(-7);
  return (
    <div style={{
      borderRadius: 12, overflow: "hidden", background: "rgba(0,0,0,0.35)", border: "1px solid rgba(255,255,255,0.08)",
      marginBottom: 12, opacity: t, transform: `translateY(${(1 - t) * 16}px)`,
    }}>
      <div style={{ height: 34, display: "flex", alignItems: "center", gap: 8, padding: "0 12px", fontSize: 13, color: C.muted, borderBottom: "1px solid rgba(255,255,255,0.06)" }}>
        <span style={{ fontFamily: MONO, color: C.gold }}>{"</>"}</span>
        <span style={{ color: C.cream }}>{title}</span>
        <span style={{ flex: 1 }} />
        <span>{shown < lines.length ? `${vis.length} lines…` : `${lines.length} lines`}</span>
      </div>
      <div style={{ height: 7 * 21 + 16, padding: "8px 14px", fontFamily: MONO, fontSize: 13, lineHeight: "21px", position: "relative" }}>
        {tail.map((ln, i) => (
          <div key={i} style={{ whiteSpace: "pre" }}>{ln.map(([s, c], j) => <span key={j} style={{ color: c }}>{s}</span>)}</div>
        ))}
        <div style={{ position: "absolute", left: 0, right: 0, top: 0, height: 36, background: "linear-gradient(180deg, rgba(26,21,17,0.95), rgba(26,21,17,0))" }} />
      </div>
    </div>
  );
};

// ---------- permission card ----------

export const PermissionCard: React.FC<{ t: number; press: number; title: string; detail: string }> = ({ t, press, title, detail }) => (
  <div style={{
    margin: "0 16px 8px", padding: "14px 16px", borderRadius: 14, background: "#2A221C",
    border: "1px solid rgba(250,204,115,0.35)", boxShadow: "0 10px 30px rgba(0,0,0,0.4)",
    opacity: t, transform: `translateY(${(1 - t) * 30}px) scale(${0.96 + 0.04 * t})`,
  }}>
    <div style={{ display: "flex", alignItems: "center", gap: 10, fontSize: 15.5, fontWeight: 650 }}>
      <span style={{ width: 26, height: 26, borderRadius: 7, background: "rgba(250,204,115,0.15)", display: "grid", placeItems: "center", color: C.gold }}>
        <Compose size={15} color={C.gold} />
      </span>
      {title}
    </div>
    <div style={{ fontFamily: MONO, fontSize: 13, color: C.muted, margin: "8px 0 12px 36px" }}>{detail}</div>
    <div style={{ display: "flex", justifyContent: "flex-end", gap: 8 }}>
      {["Deny", "Always allow", "Allow"].map((b) => (
        <span key={b} style={{
          padding: "7px 14px", borderRadius: 9, fontSize: 14, fontWeight: 600,
          background: b === "Allow" ? C.gold : "rgba(255,255,255,0.08)", color: b === "Allow" ? C.bg : C.muted,
          transform: b === "Allow" ? `scale(${1 - 0.12 * press})` : undefined,
          boxShadow: b === "Allow" ? `0 0 ${10 + 30 * press}px rgba(250,204,115,${0.3 + 0.4 * press})` : undefined,
        }}>{b}</span>
      ))}
    </div>
  </div>
);

// ---------- panel ----------

export type QuickState = {
  composerChip?: React.ReactNode;
  composerText?: string;
  caret?: boolean;
  sendHot?: boolean;
  sendPress?: number;
  userAttach?: React.ReactNode;
  userText?: string;
  userT?: number;
  body?: React.ReactNode;
  footer?: React.ReactNode;
  scroll?: number;
};

export const QuickPanel: React.FC<{ s: QuickState; f: number; width?: number; height?: number }> = ({ s, f, width = 540, height = 680 }) => (
  <div style={{
    width, height, borderRadius: 22, overflow: "hidden", fontFamily: FONT, color: C.cream,
    background: "linear-gradient(180deg, #241D18 0%, #1B1612 100%)", display: "flex", flexDirection: "column",
    boxShadow: "0 50px 120px rgba(0,0,0,0.65), 0 0 0 1px rgba(255,255,255,0.09), 0 0 80px rgba(250,204,115,0.08)",
  }}>
    <div style={{ height: 56, display: "flex", alignItems: "center", padding: "0 16px 0 20px", gap: 10, flexShrink: 0 }}>
      <HaloMark size={17} />
      <span style={{ fontSize: 18, fontWeight: 650 }}>Halo</span>
      <div style={{ flex: 1 }} />
      <span style={{ display: "inline-flex", alignItems: "center", gap: 6, color: C.muted, fontSize: 14 }}><Ring size={15} frac={0.06} color={C.gold} /> 6%</span>
      <span style={{ display: "inline-flex", alignItems: "center", gap: 5, color: C.gold, fontSize: 15, fontWeight: 600, margin: "0 4px" }}><Chevron size={13} color={C.gold} /> Opus</span>
      {[History, Compose, Close].map((I, i) => <span key={i} style={{ width: 30, height: 30, display: "grid", placeItems: "center", color: C.muted }}><I size={17} /></span>)}
    </div>
    <div style={{ height: 1, background: "rgba(255,255,255,0.07)", flexShrink: 0 }} />

    <div style={{ flex: 1, overflow: "hidden", position: "relative" }}>
      <div style={{ padding: "20px 22px", transform: `translateY(${-(s.scroll ?? 0)}px)` }}>
        {(s.userT ?? 0) > 0 && (
          <div style={{
            display: "flex", justifyContent: "flex-end", marginBottom: 18, opacity: Math.min(1, (s.userT ?? 0) * 1.6),
            transform: `translateY(${(1 - (s.userT ?? 0)) * 380}px) scale(${0.92 + 0.08 * (s.userT ?? 0)})`, transformOrigin: "right bottom",
          }}>
            <div style={{ background: C.surfaceStrong, borderRadius: 16, padding: "10px 14px", maxWidth: 400, display: "flex", flexDirection: "column", gap: 8, alignItems: "flex-end" }}>
              {s.userAttach}
              {s.userText && <span style={{ fontSize: 16, lineHeight: 1.4, textAlign: "right" }}>{s.userText}</span>}
            </div>
          </div>
        )}
        {s.body}
      </div>
    </div>

    {s.footer}

    <div style={{ padding: "6px 14px 14px", flexShrink: 0 }}>
      <div style={{
        minHeight: 54, borderRadius: 16, background: C.surface, border: "1px solid rgba(255,255,255,0.08)",
        display: "flex", alignItems: "center", gap: 6, padding: "8px 10px 8px 10px",
      }}>
        <span style={{ width: 30, height: 30, display: "grid", placeItems: "center", color: C.muted }}><Gear size={17} /></span>
        <span style={{ width: 30, height: 30, display: "grid", placeItems: "center", color: C.muted }}><Plus size={18} /></span>
        <div style={{ flex: 1, display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap", fontSize: 16, minHeight: 30 }}>
          {s.composerChip}
          {s.composerText ? <span>{s.composerText}</span> : !s.composerChip && <span style={{ color: C.faint }}>Ask anything…</span>}
          {s.caret && <span style={{ width: 2, height: 20, background: C.gold, opacity: f % 20 < 12 ? 1 : 0, marginLeft: -6 }} />}
        </div>
        <span style={{
          width: 34, height: 34, borderRadius: 17, display: "grid", placeItems: "center",
          background: s.sendHot ? C.gold : C.surfaceStrong, color: s.sendHot ? "#1a1410" : C.muted,
          transform: `scale(${1 - 0.15 * (s.sendPress ?? 0)})`,
          boxShadow: s.sendHot ? `0 0 ${18 + 30 * (s.sendPress ?? 0)}px rgba(250,204,115,0.5)` : "none",
        }}><ArrowUp size={17} stroke={2.4} /></span>
      </div>
    </div>
  </div>
);

/** Spring that pops a chip in at `start` (0 before). */
export const pop = (f: number, start: number) => (f >= start ? sp(f, start, { damping: 9, stiffness: 190 }) : 0);

/** Pasted text, shown as a quoted chip. */
export const TextChip: React.FC<{ text: string; scale?: number }> = ({ text, scale = 1 }) => (
  <span style={{
    display: "inline-flex", alignItems: "center", gap: 8, maxWidth: 300, padding: "5px 10px", borderRadius: 8,
    background: "rgba(255,255,255,0.08)", border: "1px solid rgba(255,255,255,0.12)", fontSize: 13.5, color: C.muted,
    transform: `scale(${scale})`, transformOrigin: "left center",
  }}>
    <span style={{ color: C.gold, fontSize: 22, lineHeight: "14px", fontFamily: "Georgia, serif" }}>“</span>
    <span style={{ overflow: "hidden", whiteSpace: "nowrap", textOverflow: "ellipsis" }}>{text}</span>
  </span>
);
