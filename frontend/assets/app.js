"use strict";
(() => {
  const $ = id => document.getElementById(id);
  const bridge = window.PandoraBridge;
  const icons = window.PandoraIcons;
  const demo = !bridge.isNative;
  let catalog = {vaults:[],visibility:[],activity:[]};
  let tab = "vaults", operation = "create", busy = false, ready = demo, toastTimer;
  const actions = {
    create:{title:"Nueva bóveda",label:"Cifrar",icon:"lock",description:"Elige un archivo o una carpeta.",note:"Se creará una copia cifrada .pbox junto al original. La contraseña se introduce en la consola de 7-Zip; el archivo original seguirá intacto.",interactive:true},
    verify:{title:"Abrir bóveda existente",label:"Verificar",icon:"shield-check",description:"Selecciona una carpeta .pbox que ya tengas.",note:"Introduce la contraseña en la consola de 7-Zip. Si es correcta, la bóveda se registrará en esta lista.",vault:true,interactive:true},
    list:{title:"Ver contenido",label:"Ver contenido",icon:"list",description:"Consulta los archivos dentro de la bóveda.",note:"Los nombres se mostrarán en la consola tras introducir la contraseña. No se extraerán los archivos.",vault:true,interactive:true},
    extract:{title:"Restaurar archivos",label:"Restaurar",icon:"download",description:"Recupera el contenido de esta bóveda.",note:"Se guardará en una carpeta .pbox.restored nueva, sin sobrescribir archivos. Los archivos restaurados no estarán cifrados.",vault:true,interactive:true},
    hide:{title:"Ocultar elemento",label:"Ocultar",icon:"eye-off",description:"Selecciona el archivo o la carpeta que quieres ocultar.",note:"Solo se cambia el atributo oculto de Windows. No se cifra ni se protege con contraseña."},
    show:{title:"Mostrar elemento",label:"Mostrar",icon:"eye",description:"Selecciona el elemento que quieres volver a mostrar.",note:"Se elimina el atributo oculto. Los archivos no se modifican."},
    forget_vault:{title:"Quitar del catálogo",label:"Quitar registro",icon:"forget",description:"Retira esta bóveda de la lista.",note:"La carpeta .pbox y su contenido permanecen en el equipo. No se elimina ningún archivo.",vault:true,forget:true},
    forget_visibility:{title:"Quitar del catálogo",label:"Quitar registro",icon:"forget",description:"Retira este elemento de la lista.",note:"No se cambia su visibilidad ni se elimina el archivo.",forget:true}
  };
  const labels = {create:"Creación de bóveda",verify:"Verificación",list:"Consulta de contenido",extract:"Restauración",hide:"Ocultar elemento",show:"Mostrar elemento",forget_vault:"Retiro de bóveda",forget_visibility:"Retiro de elemento"};
  const states = {success:"Completado",failed:"Fallido",processing:"En curso",unknown:"Sin confirmar"};
  const sample = () => {
    const a = "C:\\Users\\Demo\\Documents\\Documentos personales.pbox";
    const b = "C:\\Users\\Demo\\Documents\\Notas privadas.pbox";
    const c = "C:\\Users\\Demo\\Documents\\Borradores";
    const date = new Date().toISOString();
    return {vaults:[{path:a,name:"Documentos personales.pbox",verified_at:date,created_at:date},{path:b,name:"Notas privadas.pbox",verified_at:date,created_at:date}],visibility:[{path:c,name:"Borradores",hidden:1,updated_at:date}],activity:[{operation:"create",target:a,state:"success",created_at:date},{operation:"hide",target:c,state:"success",created_at:date}]};
  };
  function node(tag, cls, value) {
    const element = document.createElement(tag);
    if (cls) element.className = cls;
    if (value !== undefined) element.textContent = String(value);
    return element;
  }
  function glyph(name) {
    const span = node("span");
    span.dataset.icon = name;
    span.innerHTML = icons.svg(name);
    return span;
  }
  function setIcon(element,name) { element.dataset.icon=name; element.innerHTML=icons.svg(name); }
  function button(label,iconName,handler,cls="button secondary compact") {
    const b=node("button",cls); b.type="button";
    if(iconName)b.append(glyph(iconName));
    b.append(document.createTextNode(label)); b.addEventListener("click",handler); return b;
  }
  function nameOf(path) { return String(path||"").split(/[\\/]/).pop() || "Elemento"; }
  function displayName(item) {
    const base = String(item.name||nameOf(item.path));
    return tab === "vaults" ? base.replace(/\.pbox$/i,"") : base;
  }
  function labelDate(value) {
    if(!value)return "Sin fecha";
    const date=new Date(value);
    if(Number.isNaN(date.getTime()))return "Sin fecha";
    return new Intl.DateTimeFormat("es-CR",{day:"numeric",month:"short",year:"numeric"}).format(date);
  }
  function connection(text,mode="") {
    $("connection").className="connection "+mode;
    $("connection-label").textContent=text;
  }
  function showNotice(text) { $("notice-text").textContent=text; $("notice").hidden=false; }
  function toast(text,error=false) {
    $("toast-message").textContent=text;
    $("toast").classList.toggle("error",error);
    setIcon($("toast-icon"),error?"alert":"check");
    $("toast").hidden=false;
    clearTimeout(toastTimer); toastTimer=setTimeout(()=>$("toast").hidden=true,5000);
  }
  function empty(title,description,iconName,action) {
    const wrap=node("div","empty");
    const mark=node("div","empty-symbol"); mark.append(glyph(iconName));
    wrap.append(mark,node("h2","",title),node("p","",description));
    if(action)wrap.append(button(action==="create"?"Crear mi primera bóveda":"Ocultar un elemento",action==="create"?"plus":"eye-off",()=>openOperation(action),"button primary"));
    return wrap;
  }
  function selectTab(next) {
    if(busy)return;
    tab=next;
    $("search").value="";
    for(const b of document.querySelectorAll("[data-tab]")) {
      const active=b.dataset.tab===tab;
      b.classList.toggle("active",active); b.setAttribute("aria-selected",String(active));
      b.tabIndex=active?0:-1;
    }
    $("collection-content").setAttribute("aria-labelledby",tab==="vaults"?"vault-tab":"hidden-tab");
    $("secondary-action").dataset.action=tab==="vaults"?"verify":"show";
    $("secondary-action").replaceChildren(glyph(tab==="vaults"?"folder-open":"eye"),document.createTextNode(tab==="vaults"?"Abrir bóveda existente":"Mostrar un elemento"));
    render();
  }
  function render() {
    $("vault-count").textContent=catalog.vaults.length;
    $("hidden-count").textContent=catalog.visibility.filter(v=>v.hidden===1||v.hidden===true).length;
    const q=$("search").value.toLocaleLowerCase().trim();
    const records=catalog[tab];
    const entries=records.filter(x=>(String(x.name||"")+" "+String(x.path||"")).toLocaleLowerCase().includes(q));
    const content=$("collection-content"); content.replaceChildren();
    if(!ready) {
      content.append(empty("Catálogo no disponible","Comprueba el motor en Ajustes y vuelve a intentar.","alert"));
      $("collection-caption").textContent="Sin conexión con el catálogo";
      return;
    }
    if(!entries.length) {
      if(q)content.append(empty("No hay coincidencias","Intenta con otro nombre o ruta.","search"));
      else if(tab==="vaults")content.append(empty("Aún no tienes bóvedas","Crea una copia cifrada de un archivo o una carpeta.","vault","create"));
      else content.append(empty("No hay elementos registrados","Oculta un archivo o carpeta para encontrarlo aquí.","eye-off","hide"));
    }
    for(const item of entries) {
      if(typeof item.path!=="string")continue;
      const row=node("div","file-row");
      const mark=node("div","file-icon");mark.append(glyph(tab==="vaults"?"vault":item.hidden?"eye-off":"eye"));
      const main=node("div","file-main");
      const title=node("strong","file-name",displayName(item));title.title=displayName(item);
      const detail=node("span","file-path",item.path);detail.title=item.path;
      main.append(title,detail);
      const meta=node("div","row-meta");
      const status=node("strong",tab==="vaults"?!item.verified_at?"neutral":"":!item.hidden?"neutral":"",tab==="vaults"?item.verified_at?"Verificada":"Sin verificar":item.hidden?"Oculto":"Visible");
      meta.append(status,node("span","",labelDate(tab==="vaults"?item.verified_at||item.created_at:item.updated_at)));
      const options=button("Opciones","chevron-right",()=>openItem(item),"button secondary compact row-button");
      options.setAttribute("aria-label","Opciones: "+displayName(item));
      row.append(mark,main,meta,options);content.append(row);
    }
    $("collection-caption").textContent=tab==="vaults"?`${records.length} ${records.length===1?"bóveda":"bóvedas"}`:`${records.length} ${records.length===1?"elemento registrado":"elementos registrados"}`;
  }
  function renderActivity() {
    const target=$("activity-list");target.replaceChildren();
    if(!catalog.activity.length) {target.append(node("p","activity-empty","Todavía no hay actividad."));return;}
    for(const a of catalog.activity.slice(0,100)) {
      const row=node("div","activity-row"),mark=glyph(a.state==="success"?"check":a.state==="failed"?"alert":"clock");
      if(a.state==="failed")mark.classList.add("failure");
      const copy=node("div","activity-copy");copy.append(node("strong","",labels[a.operation]||"Operación"),node("small","",nameOf(a.target)));
      const state=node("div","activity-state",states[a.state]||"Sin confirmar");
      state.append(node("span","",labelDate(a.created_at)));
      row.append(mark,copy,state);target.append(row);
    }
  }
  async function loadCatalog(showToast=false) {
    if(demo) {render();renderActivity();if(showToast)toast("Vista previa actualizada.");return true;}
    try {
      const result=await bridge.snapshot();
      catalog={vaults:result.vaults,visibility:result.visibility,activity:result.activity};
      ready=true;connection("Local","online");$("notice").hidden=true;render();renderActivity();
      $("db-location").textContent=bridge.dbPath()||"No disponible";
      if(showToast)toast("Archivos actualizados.");
      return true;
    } catch {
      ready=false;connection("Sin conexión","offline");render();
      showNotice("No se pudo abrir el catálogo. Revisa el motor en Ajustes.");
      if(showToast)toast("No se pudo actualizar el catálogo.",true);
      return false;
    }
  }
  function openOperation(action,target="") {
    if(busy||!actions[action])return;
    if(!ready){toast("El catálogo no está disponible. Comprueba el motor en Ajustes.",true);return;}
    operation=action;
    const a=actions[action];
    $("operation-title").textContent=a.title;$("operation-description").textContent=a.description;
    $("operation-context").textContent=a.note;setIcon($("operation-icon"),a.icon);
    $("target").value=target;$("target").readOnly=!!a.forget;
    $("picker-row").hidden=!!a.forget;$("pick-file").hidden=!!a.vault;
    $("confirm-operation").textContent=a.label;$("form-error").hidden=true;
    $("operation-dialog").showModal();
    if(!a.forget) (target?$("confirm-operation"):$("pick-folder")).focus();
  }
  function openItem(item) {
    if(busy)return;
    $("item-name").textContent=displayName(item);$("item-path").textContent=item.path;
    setIcon($("item-icon"),tab==="vaults"?"vault":item.hidden?"eye-off":"eye");
    const opts=tab==="vaults"?[
      ["list","Ver contenido","Consultar sin extraer"],
      ["extract","Restaurar archivos","Recuperar una copia sin cifrar"],
      ["verify","Verificar contraseña","Comprobar integridad del contenedor"],
      ["forget_vault","Quitar de la lista","No elimina tus archivos"]
    ]:[[item.hidden?"show":"hide",item.hidden?"Mostrar elemento":"Ocultar elemento","Cambiar la visibilidad de Windows"],["forget_visibility","Quitar de la lista","No modifica el archivo"]];
    const list=$("item-options");list.replaceChildren();
    for(const [action,title,desc] of opts) {
      const b=node("button","option");b.type="button";
      const copy=node("span","option-copy",title);copy.append(node("small","",desc));
      b.append(glyph(actions[action].icon),copy,glyph("chevron-right"));
      b.addEventListener("click",()=>{$("item-dialog").close();openOperation(action,item.path);});
      list.append(b);
    }
    $("item-dialog").showModal();
  }
  function validatePath(path,action) {
    const a=actions[action];
    if(!/^[a-zA-Z]:[\\/]/.test(path)||path.length<4||path.length>4000||/[<>:"|?*\x00-\x1f\x7f]/.test(path.slice(2))||/[\\/]$/.test(path)||path.split(/[\\/]/).some(p=>p==="."||p===".."))return "Introduce una ruta local absoluta válida de Windows.";
    if(a.vault&&!path.endsWith(".pbox"))return "Selecciona una carpeta que termine en .pbox.";
    if(action==="create"&&path.endsWith(".pbox"))return "Selecciona el archivo original, no una bóveda.";
    return "";
  }
  function busyState(value,title="Procesando",text="") {
    busy=value;$("busy-overlay").hidden=!value;
    $("busy-title").textContent=title;$("busy-message").textContent=text;
    $("main").setAttribute("aria-busy",String(value));
    for(const element of document.querySelectorAll("button[data-action], button[data-tab], #refresh, #activity-button, #settings-button, #check-engine"))element.disabled=value;
  }
  function simulate(action,target) {
    const date=new Date().toISOString(),eq=(a,b)=>a.toLocaleLowerCase()===b.toLocaleLowerCase();
    let ok=true;
    if(action==="create") {
      const path=target+".pbox";
      if(catalog.vaults.some(x=>eq(x.path,path)))ok=false;
      else catalog.vaults.unshift({path,name:nameOf(path),created_at:date,verified_at:date});
    }else if(action==="verify"||action==="extract") {
      let v=catalog.vaults.find(x=>eq(x.path,target));
      if(!v){v={path:target,name:nameOf(target),created_at:date};catalog.vaults.unshift(v);}
      v[action==="verify"?"verified_at":"restored_at"]=date;
    }else if(action==="hide"||action==="show") {
      let v=catalog.visibility.find(x=>eq(x.path,target));
      if(!v){v={path:target,name:nameOf(target)};catalog.visibility.unshift(v);}
      v.hidden=action==="hide"?1:0;v.updated_at=date;
    }else if(action==="forget_vault")catalog.vaults=catalog.vaults.filter(x=>!eq(x.path,target));
    else if(action==="forget_visibility")catalog.visibility=catalog.visibility.filter(x=>!eq(x.path,target));
    catalog.activity.unshift({operation:action,target,state:ok?"success":"failed",created_at:date,finished_at:date});
    return ok;
  }
  async function perform(action,target) {
    if(busy)return;
    if(demo) {
      const ok=simulate(action,target);render();renderActivity();
      toast(ok?"Simulación completada; no se modificó ningún archivo.":"El destino ya existe en la simulación.",!ok);return;
    }
    busyState(true,actions[action].interactive?"Confirma en la consola":"Procesando",actions[action].interactive?"Introduce la contraseña en la ventana de 7-Zip. Cierra la consola al terminar.":"El motor está registrando la operación.");
    let ok=false;
    try{await bridge.run(action,target);ok=true;}catch{}
    const synced=await loadCatalog();
    busyState(false);
    toast(ok&&synced?"Operación completada.":ok?"Operación terminada; no se actualizó el catálogo.":"Operación no confirmada. Revisa Actividad y la consola.",!ok||!synced);
  }
  async function pick(kind) {
    try {
      if(demo){$("target").value=actions[operation].vault?"C:\\Users\\Demo\\Documents\\Ejemplo.pbox":kind==="folder"?"C:\\Users\\Demo\\Documents\\Carpeta":"C:\\Users\\Demo\\Documents\\Archivo.txt";return;}
      const path=await bridge.choose(kind);
      if(path){$("target").value=path;$("form-error").hidden=true;}
    }catch{toast("No se pudo abrir el selector de archivos.",true);}
  }
  async function checkEngine() {
    if(demo){$("engine-result").textContent="Vista previa: el motor no se ha ejecutado.";return;}
    if(busy)return;
    $("settings-dialog").close();
    busyState(true,"Comprobando el motor","Verificando 7-Zip y la base de datos local.");
    let ok=false;try{await bridge.run("doctor","");ok=await loadCatalog();}catch{}
    busyState(false);
    $("engine-result").textContent=ok?"7-Zip y SQLite responden correctamente. No es una auditoría de seguridad.":"No se pudo comprobar el motor. Revisa la instalación.";
    if(!ok)connection("Revisar motor","offline");
    $("settings-dialog").showModal();toast(ok?"Motor disponible.":"No se pudo comprobar el motor.",!ok);
  }
  function applyTheme(theme) {
    if(theme!=="dark"&&theme!=="light")theme="light";
    document.documentElement.dataset.theme=theme;
    for(const button of document.querySelectorAll("[data-theme-choice]"))button.setAttribute("aria-pressed",String(button.dataset.themeChoice===theme));
    try{localStorage.setItem("pandora-utility-theme",theme);}catch{}
  }
  document.addEventListener("click",e=>{
    const a=e.target.closest("[data-action]");if(a){openOperation(a.dataset.action);return;}
    const t=e.target.closest("[data-tab]");if(t){selectTab(t.dataset.tab);return;}
    const c=e.target.closest("[data-close]");if(c){$(c.dataset.close).close();return;}
    const theme=e.target.closest("[data-theme-choice]");if(theme)applyTheme(theme.dataset.themeChoice);
  });
  document.querySelector(".tabs").addEventListener("keydown",e=>{
    if(e.key==="ArrowLeft"||e.key==="ArrowRight"){e.preventDefault();selectTab(tab==="vaults"?"visibility":"vaults");$(tab==="vaults"?"vault-tab":"hidden-tab").focus();}
  });
  $("operation-form").addEventListener("submit",e=>{
    e.preventDefault();
    const path=$("target").value.trim(),error=validatePath(path,operation);
    if(error){$("form-error").textContent=error;$("form-error").hidden=false;return;}
    $("operation-dialog").close();void perform(operation,path);
  });
  $("target").addEventListener("input",()=>$("form-error").hidden=true);
  $("search").addEventListener("input",render);
  $("refresh").addEventListener("click",()=>{if(!busy)void loadCatalog(true);});
  $("pick-file").addEventListener("click",()=>pick("file"));
  $("pick-folder").addEventListener("click",()=>pick("folder"));
  $("activity-button").addEventListener("click",()=>{if(!busy){renderActivity();$("activity-dialog").showModal();}});
  $("settings-button").addEventListener("click",()=>{if(!busy)$("settings-dialog").showModal();});
  $("check-engine").addEventListener("click",checkEngine);
  $("copy-db").addEventListener("click",async()=>{
    if(demo||!bridge.dbPath()){toast("No hay catálogo local en la vista previa.",true);return;}
    try{await bridge.copy(bridge.dbPath());toast("Ruta copiada.");}catch{toast("No se pudo copiar la ruta.",true);}
  });
  $("toast-close").addEventListener("click",()=>$("toast").hidden=true);
  $("dismiss-notice").addEventListener("click",()=>$("notice").hidden=true);
  icons.paint();
  try{applyTheme(localStorage.getItem("pandora-utility-theme")||"light");}catch{applyTheme("light");}
  if(demo){catalog=sample();connection("Vista previa");showNotice("Vista previa: datos de ejemplo. Para operar sobre archivos reales, abre la aplicación de escritorio.");render();renderActivity();}
  else {
    connection("Conectando…");
    bridge.init().then(()=>loadCatalog()).catch(()=>{ready=false;connection("Sin conexión","offline");render();showNotice("No se pudo conectar con el motor de escritorio.");});
  }
})();
