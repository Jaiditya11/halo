import React from "react";
import { C, FONT } from "../theme";
import { Lock, Plus } from "./Icons";

/** Generic macOS-style window chrome. */
export const Win: React.FC<{ w: number; h: number; title?: string; light?: boolean; children: React.ReactNode; bar?: React.ReactNode }> = ({ w, h, title, light = true, children, bar }) => (
  <div style={{
    width: w, height: h, borderRadius: 14, overflow: "hidden", fontFamily: FONT, display: "flex", flexDirection: "column",
    background: light ? "#FBFAF7" : "#202124", boxShadow: "0 40px 90px rgba(0,0,0,0.55), 0 0 0 1px rgba(255,255,255,0.08)",
  }}>
    <div style={{ height: 44, flexShrink: 0, display: "flex", alignItems: "center", padding: "0 16px", gap: 8, background: light ? "#EFECE6" : "#2B2C30", borderBottom: "1px solid rgba(0,0,0,0.06)" }}>
      {["#FF5F57", "#FEBC2E", "#28C840"].map((c) => <div key={c} style={{ width: 12, height: 12, borderRadius: 6, background: c }} />)}
      {bar ?? <div style={{ flex: 1, textAlign: "center", fontSize: 14, fontWeight: 600, color: light ? "#5D5850" : "#A9ABB2", marginRight: 52 }}>{title}</div>}
    </div>
    <div style={{ flex: 1, position: "relative", overflow: "hidden" }}>{children}</div>
  </div>
);

/** Inline text with a selection highlight that sweeps across lines (0..1). */
export const Sel: React.FC<{ p: number; color?: string; children: React.ReactNode }> = ({ p, color = "rgba(59,130,246,0.32)", children }) => (
  <span style={{
    backgroundImage: `linear-gradient(${color}, ${color})`, backgroundRepeat: "no-repeat",
    backgroundSize: `${Math.max(0, Math.min(1, p)) * 100}% 100%`,
  }}>{children}</span>
);

// ---------- Lease (fine print) ----------

export const CLAUSE =
  "Tenant shall not assign this Agreement nor sublet the Premises or any part thereof without the prior written consent of Landlord, and any such purported assignment or subletting shall constitute a material breach entitling Landlord to terminate this tenancy upon thirty (30) days' written notice.";

const Legal: React.FC<{ n: string; h: string; children: React.ReactNode }> = ({ n, h, children }) => (
  <div style={{ marginBottom: 20 }}>
    <div style={{ fontSize: 14, fontWeight: 700, letterSpacing: 0.5, marginBottom: 6 }}>{n}. {h}</div>
    <div style={{ fontSize: 15.5, lineHeight: 1.7, color: "#3A3631", textAlign: "justify" }}>{children}</div>
  </div>
);

export const LeaseDoc: React.FC<{ sel: number; selColor?: string }> = ({ sel, selColor }) => (
  <Win w={980} h={700} title="Lease_Agreement.pdf">
    <div style={{ background: "#E9E6E0", height: "100%", display: "flex", justifyContent: "center", paddingTop: 26 }}>
      <div style={{ width: 760, background: "#fff", padding: "40px 56px", color: C.ink, fontFamily: "Georgia, 'Times New Roman', serif", boxShadow: "0 4px 18px rgba(0,0,0,0.12)" }}>
        <div style={{ textAlign: "center", fontSize: 22, fontWeight: 700, letterSpacing: 1, marginBottom: 26 }}>RESIDENTIAL LEASE AGREEMENT</div>
        <Legal n="10" h="USE OF PREMISES">
          The Premises shall be used and occupied by Tenant exclusively as a private single-family residence, and no part of the
          Premises shall be used at any time during the term of this Agreement for any business, profession or trade.
        </Legal>
        <Legal n="11" h="ASSIGNMENT AND SUBLETTING">
          <Sel p={sel} color={selColor}>{CLAUSE}</Sel>
        </Legal>
        <Legal n="12" h="HOLD HARMLESS">
          Tenant shall indemnify and hold Landlord harmless from any and all claims arising from Tenant's use of the Premises,
          save where caused by the gross negligence of Landlord or its agents.
        </Legal>
      </div>
    </div>
  </Win>
);

// ---------- Team chat (tone) ----------

export const BLUNT = "this is wrong again. fix it before the demo.";
export const POLITE = "Hey! Looks like this slipped through again. Could you take a look before the demo? Happy to help if needed 🙏";

const Avatar: React.FC<{ c: string; l: string }> = ({ c, l }) => (
  <div style={{ width: 38, height: 38, borderRadius: 9, background: c, color: "#fff", display: "grid", placeItems: "center", fontWeight: 700, fontSize: 16, flexShrink: 0 }}>{l}</div>
);
const Msg: React.FC<{ c: string; l: string; name: string; time: string; children: React.ReactNode; style?: React.CSSProperties }> = ({ c, l, name, time, children, style }) => (
  <div style={{ display: "flex", gap: 12, marginBottom: 20, ...style }}>
    <Avatar c={c} l={l} />
    <div>
      <div style={{ fontSize: 15, fontWeight: 700, color: C.ink }}>{name} <span style={{ fontWeight: 400, fontSize: 12.5, color: "#8A857C", marginLeft: 6 }}>{time}</span></div>
      <div style={{ fontSize: 15.5, color: "#33302B", lineHeight: 1.5, marginTop: 2 }}>{children}</div>
    </div>
  </div>
);

export const TeamChat: React.FC<{ sel: number; swap: number; glow: number; sent: number }> = ({ sel, swap, glow, sent }) => (
  <Win w={980} h={700} title="Team chat">
    <div style={{ display: "flex", height: "100%" }}>
      <div style={{ width: 220, background: "#3B2A3F", color: "rgba(255,255,255,0.75)", padding: "18px 0", fontSize: 15 }}>
        <div style={{ padding: "0 20px 16px", color: "#fff", fontWeight: 700, fontSize: 17 }}>Acme Studio</div>
        {["general", "launch", "design", "random"].map((ch) => (
          <div key={ch} style={{ padding: "7px 20px", background: ch === "launch" ? "rgba(255,255,255,0.14)" : "transparent", color: ch === "launch" ? "#fff" : undefined, fontWeight: ch === "launch" ? 650 : 400 }}># {ch}</div>
        ))}
      </div>
      <div style={{ flex: 1, display: "flex", flexDirection: "column" }}>
        <div style={{ padding: "14px 26px", borderBottom: "1px solid #E7E3DC", fontWeight: 700, fontSize: 17, color: C.ink }}># launch</div>
        <div style={{ flex: 1, padding: "22px 26px", overflow: "hidden" }}>
          <Msg c="#2E7D6B" l="D" name="Dev" time="10:02 AM">Pushed the new checkout flow to staging 🚀</Msg>
          <Msg c="#C2410C" l="M" name="Maya" time="10:05 AM">Totals are off by one cent again on the order summary 😬</Msg>
          {sent > 0 && (
            <Msg c="#C98A2E" l="A" name="Alex" time="10:06 AM" style={{ opacity: sent, transform: `translateY(${(1 - sent) * 30}px)` }}>{POLITE}</Msg>
          )}
        </div>
        <div style={{ padding: "0 26px 24px" }}>
          <div style={{
            minHeight: 96, borderRadius: 12, border: `1.5px solid ${glow > 0 ? `rgba(201,138,46,${0.4 + 0.6 * glow})` : "#D9D4CB"}`,
            padding: "14px 16px", fontSize: 16, lineHeight: 1.5, color: "#33302B", position: "relative", background: "#fff",
            boxShadow: glow > 0 ? `0 0 ${30 * glow}px rgba(201,138,46,0.35)` : "none",
          }}>
            {sent > 0 ? <span style={{ color: "#AAA49A" }}>Message #launch</span> : (
              <>
                <span style={{ opacity: 1 - swap, position: swap > 0.5 ? "absolute" : "relative" }}><Sel p={sel}>{BLUNT}</Sel></span>
                {swap > 0 && <span style={{ opacity: swap }}>{POLITE}</span>}
              </>
            )}
          </div>
        </div>
      </div>
    </div>
  </Win>
);

// ---------- Article (summarize a link) ----------

export const ARTICLE_URL = "readmore.news/four-day-week-data";

export const Article: React.FC<{ scroll: number; urlSel: number }> = ({ scroll, urlSel }) => (
  <Win w={980} h={700} bar={
    <div style={{ flex: 1, height: 30, marginLeft: 14, marginRight: 40, borderRadius: 8, background: "rgba(0,0,0,0.06)", display: "flex", alignItems: "center", justifyContent: "center", gap: 8, color: "#5D5850", fontSize: 14 }}>
      <Lock size={13} /><span style={{ padding: "1px 4px", borderRadius: 4, background: urlSel > 0 ? `rgba(59,130,246,${0.35 * urlSel})` : "transparent" }}>{ARTICLE_URL}</span>
    </div>
  }>
    <div style={{ padding: "0 120px", transform: `translateY(${-scroll}px)`, color: C.ink }}>
      <div style={{ padding: "18px 0", display: "flex", justifyContent: "space-between", borderBottom: "1px solid #E7E3DC", fontSize: 14, fontWeight: 700, letterSpacing: 2 }}>
        <span>READMORE</span><span style={{ fontWeight: 400, letterSpacing: 0, color: C.inkMuted }}>Work · 18 min read</span>
      </div>
      <div style={{ fontFamily: "Georgia, serif", fontSize: 40, lineHeight: 1.12, fontWeight: 700, margin: "26px 0 12px" }}>
        The four-day week, two years in: what the data actually says
      </div>
      <div style={{ fontSize: 14, color: C.inkMuted, marginBottom: 20 }}>By R. Mendes · Updated Dec 2026</div>
      <div style={{ height: 220, borderRadius: 10, background: "linear-gradient(135deg,#D9C7A7,#A9876A)", marginBottom: 22 }} />
      {Array.from({ length: 6 }, (_, i) => (
        <p key={i} style={{ fontFamily: "Georgia, serif", fontSize: 17, lineHeight: 1.75, color: "#3A3631", margin: "0 0 18px" }}>
          {[
            "When dozens of companies moved to a 32-hour week, skeptics predicted missed deadlines and frustrated customers. Two years and thousands of employees later, the numbers tell a more complicated story.",
            "Across the firms we tracked, output held steady or improved in most teams, though the gains were uneven between departments and depended heavily on how the change was introduced.",
            "Sick days and self-reported burnout fell sharply in the first six months, and the effect largely persisted. Managers credited fewer, shorter meetings more than the extra day itself.",
            "Not every company stayed the course. Several customer-facing teams reverted, citing coverage gaps on Fridays that rotations never fully solved.",
            "Researchers caution that companies volunteering for trials may differ from the wider economy, and that long-run productivity effects remain hard to isolate.",
            "Still, for most participants the question has shifted from whether a shorter week can work to which teams it works for, and under what conditions.",
          ][i]}
        </p>
      ))}
    </div>
  </Win>
);

// ---------- A generic AI chat app (the old way) ----------

export const AIApp: React.FC<{ newChat: boolean; pasted: number; typed: string; waiting: boolean; answered: number; f: number }> = ({ newChat, pasted, typed, waiting, answered, f }) => (
  <Win w={900} h={600} light={false} title="AI Chat">
    <div style={{ display: "flex", height: "100%", color: "#E6E7EA" }}>
      <div style={{ width: 210, background: "#18191C", padding: 14, fontSize: 14 }}>
        <div style={{ display: "flex", alignItems: "center", gap: 8, padding: "9px 12px", borderRadius: 9, border: "1px solid #3A3B40", color: "#fff", fontWeight: 600 }}>
          <Plus size={15} /> New chat
        </div>
        <div style={{ marginTop: 18, color: "#7D7F86", fontSize: 12, padding: "0 6px" }}>Recent</div>
        {["Trip budget ideas", "Fix my CSS grid", "Gift for mom", "Explain inflation"].map((t) => (
          <div key={t} style={{ padding: "8px 6px", color: "#A9ABB2" }}>{t}</div>
        ))}
      </div>
      <div style={{ flex: 1, display: "flex", flexDirection: "column", padding: "22px 34px" }}>
        <div style={{ flex: 1 }}>
          {!newChat && (
            <div style={{ color: "#7D7F86", fontSize: 15 }}>
              <div style={{ color: "#A9ABB2", marginBottom: 10 }}>Trip budget ideas</div>
              <div style={{ height: 10, width: 420, background: "#2B2C30", borderRadius: 5, marginBottom: 10 }} />
              <div style={{ height: 10, width: 380, background: "#2B2C30", borderRadius: 5, marginBottom: 10 }} />
              <div style={{ height: 10, width: 300, background: "#2B2C30", borderRadius: 5 }} />
            </div>
          )}
          {newChat && !waiting && answered === 0 && (
            <div style={{ height: "100%", display: "grid", placeItems: "center", fontSize: 26, color: "#A9ABB2", fontWeight: 600 }}>How can I help?</div>
          )}
          {waiting && (
            <div style={{ display: "flex", gap: 8, alignItems: "center", color: "#A9ABB2", fontSize: 15 }}>
              Thinking
              {[0, 1, 2].map((i) => <span key={i} style={{ width: 6, height: 6, borderRadius: 3, background: "#A9ABB2", opacity: 0.25 + 0.75 * Math.abs(Math.sin(f * 0.15 - i * 0.6)) }} />)}
            </div>
          )}
          {answered > 0 && (
            <div style={{ opacity: answered }}>
              {[400, 460, 340].map((w, i) => <div key={i} style={{ height: 10, width: w, background: "#3A3B40", borderRadius: 5, marginBottom: 12 }} />)}
            </div>
          )}
        </div>
        <div style={{ minHeight: 56, borderRadius: 14, background: "#2B2C30", padding: "10px 14px", display: "flex", alignItems: "center", gap: 10, fontSize: 15 }}>
          {pasted > 0 && (
            <span style={{ width: 64, height: 40, borderRadius: 6, background: "#fff", transform: `scale(${pasted})`, padding: 5, display: "flex", flexDirection: "column", gap: 3 }}>
              {[50, 54, 40, 52].map((w, i) => <span key={i} style={{ height: 3, width: w, background: "#BBB", borderRadius: 2 }} />)}
            </span>
          )}
          <span style={{ color: typed ? "#E6E7EA" : "#7D7F86" }}>{typed || "Message AI Chat…"}</span>
        </div>
      </div>
    </div>
  </Win>
);

/** A generic dock with app icons; `aiBounce` lifts the AI app icon. */
export const Dock: React.FC<{ aiBounce: number; aiOpen: boolean }> = ({ aiBounce, aiOpen }) => {
  const icons = [
    { bg: "linear-gradient(180deg,#6FB6FF,#2E7CF6)", g: "☺" },
    { bg: "linear-gradient(180deg,#FFFFFF,#DADADA)", g: "◷", c: "#333" },
    { bg: "linear-gradient(180deg,#FFCF4A,#F59E0B)", g: "✎" },
    { bg: "linear-gradient(180deg,#5A5C63,#2B2C30)", g: "✦", ai: true },
    { bg: "linear-gradient(180deg,#5EE08F,#22A35A)", g: "✉" },
    { bg: "linear-gradient(180deg,#B793FF,#7C4DFF)", g: "♫" },
  ];
  return (
    <div style={{ display: "flex", gap: 12, padding: "10px 14px", borderRadius: 22, background: "rgba(255,255,255,0.14)", border: "1px solid rgba(255,255,255,0.18)", backdropFilter: "blur(12px)" }}>
      {icons.map((ic, i) => (
        <div key={i} style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 4 }}>
          <div style={{
            width: 62, height: 62, borderRadius: 15, background: ic.bg, display: "grid", placeItems: "center", fontSize: 28, color: ic.c ?? "#fff",
            transform: ic.ai ? `translateY(${-aiBounce * 26}px)` : undefined, boxShadow: "0 6px 14px rgba(0,0,0,0.3)",
          }}>{ic.g}</div>
          <div style={{ width: 5, height: 5, borderRadius: 3, background: ic.ai && aiOpen ? "#fff" : "transparent" }} />
        </div>
      ))}
    </div>
  );
};
