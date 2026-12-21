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
