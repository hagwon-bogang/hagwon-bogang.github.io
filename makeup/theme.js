// © ACCELSSAM (accelssam.com). 학원에서 무료로 쓸 수 있습니다.
// 다시 나누기(재배포)·판매·이름을 바꿔 내놓기, ACCELSSAM 표시를 지우거나 가리는 것은 허락하지 않습니다. 자세한 조건은 LICENSE.txt
// 학원 종류별 테마. 원장 화면과 학부모 화면이 같이 쓴다 (종류는 원장 화면 설정에서 고른다)
// accent: 대표색(흰 글씨가 읽히는 진하기) · r/rc: 카드·단추 모서리 · num: 숫자 글씨 · tile: 배경 무늬 한 칸 [너비, 높이, 그림]
const KO = ',"Apple SD Gothic Neo","Malgun Gothic","Noto Sans KR",sans-serif';   // 숫자·영문만 바뀌고 한글은 고딕 그대로
const THEMES = {
  music:  { accent: "#1d6b52", r: 14, rc: 10, num: 'Cambria,Baskerville,"Iowan Old Style"' + KO,   // 오선
            tile: [64, 56, '<path d="M0 12h64M0 20h64M0 28h64M0 36h64M0 44h64" stroke="C" stroke-width="1"/>'] },
  study:  { accent: "#1f4f8f", r: 8, rc: 6, num: "inherit",                             // 모눈종이
            tile: [24, 24, '<path d="M24 0H0v24" stroke="C" stroke-width="1"/>'] },
  lang:   { accent: "#0f6a78", r: 20, rc: 12, num: "inherit",                           // 말풍선 점
            tile: [22, 22, '<circle cx="11" cy="11" r="1.6" fill="C"/>'] },
  sports: { accent: "#b4441a", r: 12, rc: 10, num: 'Bahnschrift,"DIN Alternate"' + KO,   // 트랙 줄
            tile: [36, 36, '<path d="M-9 9 9-9M0 36 36 0M27 45 45 27" stroke="C" stroke-width="7"/>'] },
  art:    { accent: "#9a3a5e", r: 18, rc: 10, num: 'Cambria,Baskerville,"Iowan Old Style"' + KO,   // 물감 방울
            tile: [84, 84, '<circle cx="18" cy="22" r="10" fill="C"/><circle cx="58" cy="14" r="4" fill="C"/><circle cx="62" cy="58" r="13" fill="C"/><circle cx="26" cy="66" r="5" fill="C"/>'] },
  code:   { accent: "#374151", r: 4, rc: 4, num: 'Consolas,"SF Mono",Menlo' + KO,  // 십자 눈금
            tile: [28, 28, '<path d="M14 10v8M10 14h8" stroke="C" stroke-width="1.2"/>'] },
  lesson: { accent: "#7a5c00", r: 14, rc: 10, num: 'Cambria,Baskerville,"Iowan Old Style"' + KO,   // 물결
            tile: [48, 24, '<path d="M0 12q12-12 24 0t24 0" stroke="C" stroke-width="1.2"/>'] },
  etc:    { accent: "#3f4a8a", r: 14, rc: 10, num: "inherit",                           // 빗금
            tile: [20, 20, '<path d="M0 20 20 0" stroke="C" stroke-width="1"/>'] },
};
function applyTheme(kind) {
  const t = THEMES[kind] || THEMES.etc, s = document.documentElement.style, [w, h, art] = t.tile;
  const tile = (color) => 'url("data:image/svg+xml,' + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="' + w + '" height="' + h + '" fill="none">' + art.replace(/C/g, color) + "</svg>") + '")';
  s.setProperty("--accent", t.accent);
  s.setProperty("--r", t.r + "px"); s.setProperty("--rc", t.rc + "px");
  s.setProperty("--numfont", t.num);
  s.setProperty("--pattern", tile(t.accent));       // 밝은 바탕용
  s.setProperty("--pattern-w", tile("#fff"));       // 진한 바탕용
  document.documentElement.dataset.kind = THEMES[kind] ? kind : "etc";
  return t.accent;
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
