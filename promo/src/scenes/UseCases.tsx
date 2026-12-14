import React from "react";
import { AbsoluteFill, Easing, interpolate } from "remotion";
import { C } from "../theme";
import { life, ramp, sp, useFrame } from "../anim";
import { Headline, Word } from "../components/Headline";
import { Cap, Captions, ComboBadge, Cursor } from "../components/Bits";
import { Globe } from "../components/Icons";
import { Article, ARTICLE_URL, BLUNT, CLAUSE, LeaseDoc, TeamChat } from "../components/Contexts";
import { Activity, AnswerText, Block, countChars, LinkChip, pop, QuickPanel, QuickState, TextChip, typed } from "../components/QuickPanel";

const CTX = { x: 690, y: 150 };
const PNL = { x: 1340, y: 180, w: 530, h: 660 };
const COMPOSER = { x: PNL.x + 120, y: PNL.y + PNL.h - 110 };
const CAPTION = { x: 1280, y: 935 };
const smooth = Easing.bezier(0.45, 0, 0.2, 1);
const kf = (f: number, frames: number[], values: number[]) =>
  interpolate(f, frames, values, { extrapolateLeft: "clamp", extrapolateRight: "clamp", easing: smooth });

/** Shared layout: headline left, the app you're in, Halo blooming over it, a caption underneath. */
const Shell: React.FC<{
  len: number; kicker: string; lines: Word[][]; ctx: React.ReactNode; panel: React.ReactNode; overlay?: React.ReactNode; panelAt: number; caps: Cap[];
}> = ({ len, kicker, lines, ctx, panel, overlay, panelAt, caps }) => {
  const f = useFrame();
  const inn = sp(f, 0, { damping: 16, stiffness: 100 });
  const out = ramp(f, len - 18, len);
  const pIn = f >= panelAt ? sp(f, panelAt, { damping: 14, stiffness: 110 }) : 0;
  const flash = life(f, panelAt - 2, panelAt + 5, panelAt + 8, panelAt + 32);
  return (
    <AbsoluteFill style={{ opacity: 1 - out }}>
      <Headline kicker={kicker} lines={lines} start={4} end={len - 24} size={84} />
      <div style={{ position: "absolute", inset: 0, transform: `translateX(${-out * 100}px)`, filter: `blur(${out * 6}px)` }}>
        <div style={{ position: "absolute", left: CTX.x, top: CTX.y, opacity: inn, transform: `translateX(${(1 - inn) * 220}px) scale(${0.95 + 0.05 * inn})`, transformOrigin: "left center" }}>
          {ctx}
        </div>
        <div style={{
          position: "absolute", left: PNL.x + PNL.w / 2 - 480, top: PNL.y + PNL.h / 2 - 480, width: 960, height: 960, borderRadius: "50%", opacity: flash,
          background: "radial-gradient(circle, rgba(252,218,143,0.5) 0%, rgba(250,204,115,0.15) 35%, rgba(250,204,115,0) 65%)", transform: `scale(${0.5 + flash})`,
        }} />
        {f >= panelAt && (
          <div style={{
            position: "absolute", left: PNL.x, top: PNL.y, opacity: pIn, transformOrigin: "center top",
            transform: `translateY(${(1 - pIn) * 40}px) scale(${0.88 + 0.12 * pIn})`, filter: `blur(${(1 - pIn) * 10}px)`,
          }}>{panel}</div>
        )}
        <ComboBadge text="⌘⇧Space" frame={f} at={panelAt - 4} x={PNL.x + 170} y={PNL.y - 34} />
        {overlay}
        <Captions frame={f} caps={caps} x={CAPTION.x} y={CAPTION.y} />
      </div>
    </AbsoluteFill>
  );
};

const sendState = (f: number, sendAt: number) => ({
  sent: f >= sendAt,
  sendPress: life(f, sendAt - 6, sendAt - 3, sendAt - 2, sendAt + 4),
  userT: f >= sendAt ? sp(f, sendAt, { damping: 16, stiffness: 110 }) : 0,
});
const stream = (f: number, start: number, rate: number) => (f >= start ? Math.floor((f - start) * rate) : 0);

// ---------------- 01 Explain fine print ----------------

const A_ANS: Block[] = [
  { kind: "p", segs: [{ t: "In short: ", b: true }, { t: "you can't rent out your place without your landlord's written OK." }] },
  { kind: "li", segs: [{ t: "If you do: ", b: true }, { t: "they can end your lease with 30 days' notice." }] },
];
export const EXPLAIN_LEN = 330;

export const SceneExplain: React.FC = () => {
  const f = useFrame();
  const q = "what does this mean for me?";
  const { sent, sendPress, userT } = sendState(f, 168);
  const ansStart = 196;
  const chip = pop(f, 108);
  const s: QuickState = {
    composerChip: !sent && chip > 0 ? <TextChip text={CLAUSE} scale={chip} /> : undefined,
    composerText: sent ? "" : typed(q, f, 118, 1.6),
    caret: f >= 88 && !sent, sendHot: f >= 110 && !sent, sendPress,
    userAttach: <TextChip text={CLAUSE} />, userText: q, userT,
    body: (
      <>
        {f >= 172 && f < ansStart && <Activity f={f} label="Reading" />}
        <AnswerText blocks={A_ANS} chars={stream(f, ansStart, 2.2)} f={f} />
      </>
    ),
  };
  return (
    <Shell len={EXPLAIN_LEN} panelAt={84} kicker="01 · Explain"
      lines={[[{ t: "Fine" }, { t: "print," }], [{ t: "made" }, { t: "plain.", accent: true }]]}
      ctx={<LeaseDoc sel={ramp(f, 22, 58)} />}
      panel={<QuickPanel s={s} f={f} width={PNL.w} height={PNL.h} />}
      overlay={<>
        <ComboBadge text="⌘C" frame={f} at={64} x={CTX.x + 470} y={CTX.y + 250} />
        <ComboBadge text="⌘V" frame={f} at={104} x={COMPOSER.x} y={COMPOSER.y} />
      </>}
      caps={[
        { from: 14, to: 74, text: "Select the confusing part" },
        { from: 74, to: 104, text: "Press ⌘⇧Space" },
        { from: 104, to: 172, text: "Paste it and ask" },
        { from: 186, to: 314, text: "A plain answer, right there" },
      ]}
    />
  );
};

// ---------------- 02 Fix my message tone ----------------

const B_ANS: Block[] = [
  { kind: "p", segs: [{ t: "Hey! Looks like this slipped through again. Could you take a look before the demo? Happy to help if needed 🙏" }] },
];
export const TONE_LEN = 340;

export const SceneTone: React.FC = () => {
  const f = useFrame();
  const q = "make this polite";
  const { sent, sendPress, userT } = sendState(f, 144);
  const ansStart = 156;
  const chars = stream(f, ansStart, 2.2);
  const done = chars >= countChars(B_ANS);
  const copyT = pop(f, 214);
  const copied = f >= 232;
  const s: QuickState = {
    composerChip: !sent && pop(f, 96) > 0 ? <TextChip text={BLUNT} scale={pop(f, 96)} /> : undefined,
    composerText: sent ? "" : typed(q, f, 106, 1.8),
    caret: f >= 76 && !sent, sendHot: f >= 98 && !sent, sendPress,
    userAttach: <TextChip text={BLUNT} />, userText: q, userT,
    body: (
      <>
        {chars > 0 && (
          <div style={{ borderLeft: "2px solid rgba(250,204,115,0.5)", paddingLeft: 14 }}>
            <AnswerText blocks={B_ANS} chars={chars} f={f} />
          </div>
        )}
        {done && copyT > 0 && (
          <span style={{
            display: "inline-block", marginTop: 6, padding: "7px 14px", borderRadius: 9, fontSize: 14, fontWeight: 600,
            background: copied ? "rgba(91,211,138,0.15)" : "rgba(255,255,255,0.08)", color: copied ? "#5BD38A" : C.cream,
            transform: `scale(${copyT * (1 - 0.12 * life(f, 228, 231, 232, 238))})`, transformOrigin: "left center",
          }}>{copied ? "✓ Copied" : "Copy"}</span>
        )}
      </>
    ),
  };
  return (
    <Shell len={TONE_LEN} panelAt={72} kicker="02 · Rewrite"
      lines={[[{ t: "Say" }, { t: "it" }], [{ t: "nicely.", accent: true }]]}
      ctx={<TeamChat sel={ramp(f, 26, 50)} swap={ramp(f, 252, 262)} glow={life(f, 250, 258, 284, 300)} sent={f >= 290 ? sp(f, 290) : 0} />}
      panel={<QuickPanel s={s} f={f} width={PNL.w} height={PNL.h} />}
      overlay={<>
        <ComboBadge text="⌘C" frame={f} at={54} x={CTX.x + 420} y={CTX.y + 520} />
        <ComboBadge text="⌘V" frame={f} at={92} x={COMPOSER.x} y={COMPOSER.y} />
        <Cursor x={kf(f, [206, 226], [1700, PNL.x + 58])} y={kf(f, [206, 226], [1000, PNL.y + 318])} opacity={life(f, 206, 212, 236, 242)} clickAt={[229]} frame={f} />
        <ComboBadge text="⌘V" frame={f} at={248} x={CTX.x + 520} y={CTX.y + 520} />
        <ComboBadge text="↩" frame={f} at={284} x={CTX.x + 560} y={CTX.y + 520} />
      </>}
      caps={[
        { from: 14, to: 66, text: "Message sounds too harsh?" },
        { from: 66, to: 92, text: "Press ⌘⇧Space" },
        { from: 92, to: 148, text: "Paste it and ask" },
        { from: 156, to: 244, text: "A friendlier version" },
        { from: 244, to: 324, text: "Paste it back and send" },
      ]}
    />
  );
};

// ---------------- 03 Summarize a link ----------------

const C_ANS: Block[] = [
  { kind: "li", segs: [{ t: "Output held steady ", b: true }, { t: "or improved at most companies." }] },
  { kind: "li", segs: [{ t: "Burnout dropped ", b: true }, { t: "and sick days fell sharply." }] },
  { kind: "li", segs: [{ t: "Fewer meetings ", b: true }, { t: "mattered more than the extra day off." }] },
];
export const SUMMARY_LEN = 330;

export const SceneSummary: React.FC = () => {
  const f = useFrame();
  const q = "3 key points";
  const { sent, sendPress, userT } = sendState(f, 130);
  const ansStart = 168;
  const chip = pop(f, 92);
  const s: QuickState = {
    composerChip: !sent && chip > 0 ? <LinkChip url={ARTICLE_URL} scale={chip} /> : undefined,
    composerText: sent ? "" : typed(q, f, 102, 1.8),
    caret: f >= 72 && !sent, sendHot: f >= 94 && !sent, sendPress,
    userAttach: <LinkChip url={ARTICLE_URL} />, userText: q, userT,
    body: (
      <>
        {f >= 134 && f < ansStart && <Activity f={f} label="Reading the article" icon={<Globe size={14} color={C.gold} />} />}
        <AnswerText blocks={C_ANS} chars={stream(f, ansStart, 2)} f={f} size={17} />
      </>
    ),
  };
  return (
    <Shell len={SUMMARY_LEN} panelAt={68} kicker="03 · Summarize"
      lines={[[{ t: "18" }, { t: "minutes" }], [{ t: "in" }, { t: "10" }], [{ t: "seconds.", accent: true }]]}
      ctx={<Article scroll={kf(f, [0, 50], [0, 520])} urlSel={life(f, 46, 52, 66, 72)} />}
      panel={<QuickPanel s={s} f={f} width={PNL.w} height={PNL.h} />}
      overlay={<>
        <ComboBadge text="⌘C" frame={f} at={50} x={CTX.x + 470} y={CTX.y + 40} />
        <ComboBadge text="⌘V" frame={f} at={88} x={COMPOSER.x} y={COMPOSER.y} />
      </>}
      caps={[
        { from: 10, to: 62, text: "A long read, no time?" },
        { from: 62, to: 88, text: "Press ⌘⇧Space" },
        { from: 88, to: 134, text: "Paste the link" },
        { from: 160, to: 314, text: "The gist, in seconds" },
      ]}
    />
  );
};
