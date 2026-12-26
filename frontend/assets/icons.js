"use strict";
window.PandoraIcons = (() => {
  const drawings = {
    box:'<path d="M12 3 3.5 7.5 12 12l8.5-4.5L12 3Z"/><path d="M3.5 7.5v9L12 21l8.5-4.5v-9M12 12v9M8 5l8.5 4.5"/>',
    grid:'<rect x="3.5" y="3.5" width="7" height="7" rx="1.4"/><rect x="13.5" y="3.5" width="7" height="7" rx="1.4"/><rect x="3.5" y="13.5" width="7" height="7" rx="1.4"/><rect x="13.5" y="13.5" width="7" height="7" rx="1.4"/>',
    vault:'<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="13" cy="12" r="3.5"/><path d="M13 8.5v-2m0 9v2M9.5 12H7m9.5 0H19M6 20v1m12-1v1"/>',
    'eye-off':'<path d="m3 3 18 18M10.7 10.7a2 2 0 0 0 2.6 2.6M6.6 6.6C4.5 8 3 10 2 12c2 4 5.6 7 10 7 2 0 3.8-.6 5.4-1.6M10 5.2c.6-.1 1.3-.2 2-.2 4.4 0 8 3 10 7-.6 1.2-1.4 2.3-2.3 3.3"/>',
    eye:'<path d="M2 12c2-4 5.7-7 10-7s8 3 10 7c-2 4-5.7 7-10 7s-8-3-10-7Z"/><circle cx="12" cy="12" r="3"/>',
    activity:'<path d="M3 12h4l3-7 4 14 3-7h4"/>',
    settings:'<circle cx="12" cy="12" r="3.2"/><path d="m10 2-.6 3-2 .9-2.8-1.3-2 3.4L5 10v4l-2.4 2 2 3.4 2.8-1.3 2 .9.6 3h4l.6-3 2-.9 2.8 1.3 2-3.4L19 14v-4l2.4-2-2-3.4-2.8 1.3-2-.9L14 2Z"/>',
    shield:'<path d="M12 3 4 6v5c0 5.2 3.7 8.4 8 10 4.3-1.6 8-4.8 8-10V6l-8-3Z"/>',
    'shield-check':'<path d="M12 3 4 6v5c0 5.2 3.7 8.4 8 10 4.3-1.6 8-4.8 8-10V6l-8-3Z"/><path d="m8.7 12 2.2 2.2 4.6-4.8"/>',
    'arrow-right':'<path d="M4 12h15m-6-6 6 6-6 6"/>',
    'chevron-right':'<path d="m9 6 6 6-6 6"/>',
    refresh:'<path d="M20 7v5h-5M4 17v-5h5M4.9 10A7.3 7.3 0 0 1 17.5 5.8L20 8M4 16l2.5 2.2A7.3 7.3 0 0 0 19.1 14"/>',
    plus:'<path d="M12 5v14M5 12h14"/>',
    'folder-open':'<path d="M3 18V7a2 2 0 0 1 2-2h5l2.5 2.5H19a2 2 0 0 1 2 2v1.2M3 18l3-8h15a1 1 0 0 1 1 1.3l-2.4 7.4H4.3A1.3 1.3 0 0 1 3 18Z"/>',
    lock:'<rect x="5" y="10" width="14" height="11" rx="2"/><path d="M8 10V7a4 4 0 1 1 8 0v3M12 14v3"/>',
    info:'<circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/>',
    x:'<path d="m6 6 12 12M18 6 6 18"/>',
    download:'<path d="M12 3v12m-5-5 5 5 5-5M4 16v4h16v-4"/>',
    search:'<circle cx="10.5" cy="10.5" r="6.5"/><path d="m16 16 5 5"/>',
    alert:'<path d="m12 3 10 18H2L12 3Z"/><path d="M12 9v4m0 4h.01"/>',
    check:'<path d="m5 12 4.5 4.5L19 7"/>',
    copy:'<rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 8V4H4v12h4"/>',
    file:'<path d="M6 3h8l4 4v14H6V3Zm8 0v5h4M9 13h6m-6 4h6"/>',
    menu:'<path d="M4 6h16M4 12h16M4 18h16"/>',
    list:'<path d="M8 6h13M8 12h13M8 18h13M3 6h.01M3 12h.01M3 18h.01"/>',
    forget:'<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v5m4-5v5"/>',
    clock:'<circle cx="12" cy="12" r="9"/><path d="M12 7v5l4 2"/>'
  };
  const svg = name => '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'+(drawings[name]||drawings.info)+'</svg>';
  function paint(root=document){root.querySelectorAll("[data-icon]").forEach(x=>{x.innerHTML=svg(x.dataset.icon);});}
  return {svg,paint};
})();
