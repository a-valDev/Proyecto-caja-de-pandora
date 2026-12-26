"use strict";
window.PandoraBridge = (() => {
  const transport = window.chrome && window.chrome.webview;
  const isNative = !!transport && location.origin === "https://pandora.local";
  const operations = new Set(["snapshot","doctor","create","verify","list","extract","hide","show","forget_vault","forget_visibility"]);
  const pending = new Map();
  let catalogPath = "";
  function token() {
    return Array.from(crypto.getRandomValues(new Uint8Array(16)), n => n.toString(16).padStart(2,"0")).join("");
  }
  if (isNative) transport.addEventListener("message", event => {
    const msg = event.data;
    if (!msg || !pending.has(msg.id)) return;
    const item = pending.get(msg.id);
    pending.delete(msg.id);
    clearTimeout(item.timer);
    if (msg.ok === true) item.resolve(msg.value);
    else item.reject(new Error(msg.error || "Operación no confirmada."));
  });
  function request(method, fields = {}, interactive = false) {
    if (!isNative) return Promise.reject(new Error("Motor de escritorio no disponible."));
    return new Promise((resolve, reject) => {
      const id = token();
      const timer = interactive ? null : setTimeout(() => {
        pending.delete(id); reject(new Error("El motor no respondió."));
      }, 120000);
      pending.set(id,{resolve,reject,timer});
      try { transport.postMessage({id,method,...fields}); }
      catch (e) { pending.delete(id); clearTimeout(timer); reject(e); }
    });
  }
  async function init() {
    catalogPath = await request("hello");
    if (typeof catalogPath !== "string" || !catalogPath) throw new Error("Catálogo no disponible.");
  }
  async function run(action, target = "") {
    if (!operations.has(action) || typeof target !== "string") throw new Error("Operación no permitida.");
    return request("rpc",{action,target},["create","verify","list","extract"].includes(action));
  }
  async function snapshot() {
    const data = JSON.parse((await run("snapshot")).trim());
    if (!Array.isArray(data.vaults) || !Array.isArray(data.visibility) || !Array.isArray(data.activity))
      throw new Error("Catálogo inválido.");
    return data;
  }
  async function choose(kind) {
    if (kind !== "file" && kind !== "folder") throw new Error("Selector no permitido.");
    return request("choose",{kind},true);
  }
  async function copy(text) {
    if (!isNative || text !== catalogPath) throw new Error("Ruta no disponible.");
    return request("copyCatalog");
  }
  return {isNative,init,run,snapshot,choose,copy,dbPath:()=>catalogPath};
})();
