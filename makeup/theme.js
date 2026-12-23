// © ACCELSSAM (accelssam.com). 학원에서 무료로 쓸 수 있습니다.
// 다시 나누기(재배포)·판매·이름을 바꿔 내놓기, ACCELSSAM 표시를 지우거나 가리는 것은 허락하지 않습니다. 자세한 조건은 LICENSE.txt
// 학원 종류별 테마. 원장 화면과 학부모 화면이 같이 쓴다 (종류는 원장 화면 설정에서 고른다)
// accent: 대표색(흰 글씨가 읽히는 진하기) · deep: 표지 그림의 벽 색(그림 위 글씨가 읽히게 받쳐 준다) · r/rc: 카드·단추 모서리 · num: 제목·숫자 글씨
const PIANO = /[?&]piano\b/.test(location.search);   // 피아노 학원 전용 주소(/piano/)로 들어오면 붙는 표시. 다른 학원 종류의 그림과 말을 숨긴다
const KO = ',"Apple SD Gothic Neo","Malgun Gothic","Noto Sans KR",sans-serif';
const SERIF = '"Name Serif"' + KO;   // 본명조 (font/font.css)
const THEMES = {
  music:  { accent: "#1d6b52", deep: "#1c3627", r: 14, rc: 10, num: SERIF },
  study:  { accent: "#1f4f8f", deep: "#14263f", r: 8, rc: 6, num: SERIF },
  lang:   { accent: "#0f6a78", deep: "#163b3c", r: 20, rc: 12, num: SERIF },
  sports: { accent: "#b4441a", deep: "#45201a", r: 12, rc: 10, num: 'Bahnschrift,"DIN Alternate"' + KO },
  art:    { accent: "#9a3a5e", deep: "#43202c", r: 18, rc: 10, num: SERIF },
  code:   { accent: "#374151", deep: "#22272a", r: 4, rc: 4, num: 'Consolas,"SF Mono",Menlo' + KO },
  lesson: { accent: "#66602f", deep: "#36362a", r: 14, rc: 10, num: SERIF },
  etc:    { accent: "#34508a", deep: "#14283f", r: 14, rc: 10, num: SERIF },
};
// 원장님이 꾸미기에서 고른 것(look)이 있으면 그것을, 없으면 학원 종류의 기본 모양을 쓴다
const shade = (hex, f) => "#" + [1, 3, 5].map((i) => Math.round(parseInt(hex.slice(i, i + 2), 16) * f).toString(16).padStart(2, "0")).join("");
const onWhite = (hex) => {   // 흰색과의 명암비
  const [r, g, b] = [1, 3, 5].map((i) => { const v = parseInt(hex.slice(i, i + 2), 16) / 255; return v <= .04045 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4; });
  return 1.05 / (.2126 * r + .7152 * g + .0722 * b + .05);
};
const readable = (hex) => { while (onWhite(hex) < 4.6) hex = shade(hex, .94); return hex; };   // 너무 밝은 색은 위의 흰 글씨가 읽힐 때까지 진하게
const coverOf = (kind, look = {}) => THEMES[look.cover] || look.cover === "none" || look.cover === "photo" ? look.cover : THEMES[kind] ? kind : "etc";
const CORNERS = { square: [4, 4], soft: [14, 10], round: [22, 14] };
function applyTheme(kind, look = {}) {
  const t = THEMES[kind] || THEMES.etc, base = THEMES[coverOf(kind, look)] || t, own = /^#[0-9a-f]{6}$/.test(look.color || "");
  const accent = own ? readable(look.color) : base.accent, deep = own ? shade(accent, .42) : base.deep, [r, rc] = CORNERS[look.corner] || [t.r, t.rc];
  const s = document.documentElement.style, sans = look.font === "sans";
  s.setProperty("--accent", accent); s.setProperty("--deep", deep);
  s.setProperty("--wall", THEMES[coverOf(kind, look)] ? base.deep : deep);   // 표지 글씨 뒤를 받치는 색은 그림의 벽 색
  s.setProperty("--r", r + "px"); s.setProperty("--rc", rc + "px");
  s.setProperty("--serif", sans ? KO.slice(1) : SERIF); s.setProperty("--numfont", sans ? "inherit" : t.num);
  document.documentElement.dataset.kind = THEMES[kind] ? kind : "etc";
  return accent;
}

// 만든 곳 표시. 화면마다 <p data-credit="full|mark"> 자리에 로고를 넣는다 (ACCELSSAM 의 웹·앱이 같은 로고를 쓴다)
const ACCEL_LOGO = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 158 28" width="158" height="28" fill="none" role="img" aria-label="ACCELSSAM"><rect width="28" height="28" rx="7" fill="#ff7920"/><path d="M7.5 21 14 7l6.500 14" stroke="#fff" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/><path d="M12.200 14.600v4.800l4.200-2.400z" fill="#fff"/><g stroke="currentColor" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"><path transform="translate(38 7)" d="M0 14 5 0l5 14M2.1 9h5.8"/><path transform="translate(52 7)" d="M9.6 3.4C8.5 1.3 6.9 0 5 0 2 0 0 3 0 7s2 7 5 7c1.9 0 3.5-1.300 4.600-3.400"/><path transform="translate(66 7)" d="M9.6 3.4C8.5 1.3 6.9 0 5 0 2 0 0 3 0 7s2 7 5 7c1.9 0 3.5-1.300 4.600-3.400"/><path transform="translate(80 7)" d="M9 0H0v14h9M0 7h7"/><path transform="translate(93 7)" d="M0 0v14h8"/><path transform="translate(105 7)" d="M8.8 2.6C7.900.900 6.500 0 4.700 0 2.400 0 .600 1.400.600 3.600c0 4.600 8.400 2.600 8.400 7C9 12.800 7.200 14 4.800 14c-2 0-3.600-1-4.600-2.800"/><path transform="translate(118.2 7)" d="M8.8 2.6C7.900.900 6.500 0 4.700 0 2.400 0 .600 1.400.600 3.600c0 4.600 8.400 2.600 8.400 7C9 12.800 7.200 14 4.800 14c-2 0-3.600-1-4.600-2.800"/><path transform="translate(131.4 7)" d="M0 14 5 0l5 14M2.1 9h5.8"/><path transform="translate(145.4 7)" d="M0 14V0l6 9 6-9v14"/></g></svg>';
document.addEventListener("DOMContentLoaded", () => {
  const css = document.createElement("style");
  css.textContent = "[data-credit]{display:flex;flex-wrap:wrap;align-items:center;gap:6px 12px;margin:48px 0 0;padding-top:16px;border-top:1px solid rgba(23,23,23,.1);font-size:12px;line-height:1.5;color:#737373}"
    + "[data-credit] a{display:inline-flex;color:#1e2a56}[data-credit] svg{height:18px;width:auto;display:block}[data-credit=mark]{justify-content:center;border-top:0;padding-top:0}";
  document.head.append(css);
  for (const box of document.querySelectorAll("[data-credit]")) {
    const a = document.createElement("a");
    a.href = "https://accelssam.com"; a.target = "_blank"; a.rel = "noopener"; a.innerHTML = ACCEL_LOGO;
    const t = document.createElement("span");
    t.textContent = box.dataset.credit === "full" ? "ACCELSSAM이 만들어 무료로 나누는 프로그램입니다. 다시 나누거나 판매할 수 없습니다" : "제작";
    box.replaceChildren(...(box.dataset.credit === "full" ? [a, t] : [t, a]));
  }
});
