import React from "react";

type P = { size?: number; color?: string; stroke?: number };
const svg = (children: React.ReactNode, { size = 16, color = "currentColor", stroke = 1.8 }: P) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke={color} strokeWidth={stroke}
       strokeLinecap="round" strokeLinejoin="round">{children}</svg>
);

export const History = (p: P) => svg(<><path d="M3 12a9 9 0 1 0 3-6.7" /><path d="M3 4v5h5" /><path d="M12 7v5l3 2" /></>, p);
export const Compose = (p: P) => svg(<><path d="M12 4H6a2 2 0 0 0-2 2v12a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-6" /><path d="M17.5 3.5a2.1 2.1 0 0 1 3 3L12 15l-4 1 1-4z" /></>, p);
export const Close = (p: P) => svg(<><path d="M6 6l12 12" /><path d="M18 6L6 18" /></>, p);
export const Gear = (p: P) => svg(<><circle cx="12" cy="12" r="3" /><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z" /></>, p);
export const Plus = (p: P) => svg(<><path d="M12 5v14" /><path d="M5 12h14" /></>, p);
export const ArrowUp = (p: P) => svg(<><path d="M12 19V5" /><path d="M5 12l7-7 7 7" /></>, p);
export const Chevron = (p: P) => svg(<path d="M6 9l6 6 6-6" />, p);
export const ChevronRight = (p: P) => svg(<path d="M9 6l6 6-6 6" />, p);
export const Globe = (p: P) => svg(<><circle cx="12" cy="12" r="9" /><path d="M3 12h18" /><path d="M12 3a14 14 0 0 1 0 18a14 14 0 0 1 0-18z" /></>, p);
export const Lock = (p: P) => svg(<><rect x="5" y="11" width="14" height="9" rx="2" /><path d="M8 11V8a4 4 0 0 1 8 0v3" /></>, p);
export const Sparkle = ({ size = 14, color = "currentColor" }: P) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill={color}><path d="M12 2l2.2 6.6L21 11l-6.8 2.4L12 20l-2.2-6.6L3 11l6.8-2.4z" /></svg>
);
export const Arrow = ({ size = 28 }: { size?: number }) => (
  <svg width={size} height={size * 1.35} viewBox="0 0 20 27">
    <path d="M2 2 L2 21 L7 16.5 L10.5 24.5 L13.6 23.2 L10.2 15.3 L17 15.3 Z" fill="#fff" stroke="#111" strokeWidth="1.4" strokeLinejoin="round" />
  </svg>
);
