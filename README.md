# Pandora's Box

Aplicación local de privacidad para Windows 11 x64. Permite crear copias cifradas de documentos y carpetas, verificarlas, consultar su contenido, restaurarlas y cambiar la visibilidad de archivos.

**Estado: beta experimental (primera versión pública propuesta).** No utilizar como protección única de información crítica ni como sustituto de un respaldo. No existe una auditoría de seguridad independiente.

## Funciones

- Creación de contenedores .pbox mediante el formato 7z y cifrado AES-256.
- Verificación con contraseña, listado de contenido y recuperación en una carpeta nueva.
- Ocultamiento y visualización mediante el atributo Hidden de Windows.
- Catálogo local de bóvedas, visibilidad y operaciones con SQLite.
- Interfaz sencilla con tema claro y oscuro; no se almacenan contraseñas en el frontend ni se pasan como argumentos de procesos.

## Qué no hace

No cifra una carpeta original directamente ni bloquea Windows Explorer. Crear una bóveda conserva el original sin cifrar. Restaurar genera archivos en texto claro, sin sobrescribir destinos existentes. Ocultar no es cifrar. El nombre externo del contenedor y el catálogo (rutas, nombres y resultados) no están cifrados. No hay recuperación de contraseña integrada, eliminación segura, protección contra malware local ni garantía de seguridad empresarial.

Utiliza exclusivamente archivos propios o autorizados.

## Instalación desde código fuente (Windows 11 x64)

Revisa primero Setup.ps1. Se requiere acceso a Internet para instalar herramientas y componentes desde sus fuentes oficiales. Puede solicitar permisos de instalación mediante WinGet, pero la aplicación se ejecuta como usuario normal. No desactives el antivirus ni agregues exclusiones si alguna dependencia es bloqueada.

1. Extrae el ZIP del código fuente o clona el repositorio.
2. Abre PowerShell de 64 bits en la raíz.
3. Ejecuta:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Setup.ps1
```

El cambio de política es solo para ese proceso. El script comprueba Blood 0.0.22, LLVM, MSVC/Windows SDK, 7-Zip 26.06 o posterior y WebView2; descarga SQLite y el SDK WebView2 fijados a versiones y hashes verificados, valida las firmas Microsoft de los DLL y compila el motor y el host. No usa Neutralino, npm ni WSL. La instalación de Build Tools podría requerir varios GB. Si alguna herramienta ya está instalada se reutiliza. Si hay detecciones, errores de firma o de integridad, detén el procedimiento.

Opciones:

```powershell
# Compilar sin abrir la aplicación
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Setup.ps1 -NoLaunch

# Ejecutar luego
& ".\desktop-webview\PandoraBox.exe"
```

Usa la carpeta temporal que imprime el instalador para las primeras pruebas. La contraseña se introduce manualmente en su consola y no debe compartirse. Se recomienda instalar 7-Zip en su ubicación estándar de Program Files. Para instalaciones personalizadas, PANDORA_7Z puede indicar la ruta del 7z.exe oficial antes de iniciar la aplicación.

Si el instalador detecta 7-Zip desactualizado, utiliza su versión oficial actualizada. La base de datos de ejecución se crea en LocalApplicationData\PandoraBoxDesktop\catalog, no en el repositorio.

## Código y arquitectura

- engine/: backend Blood, reglas y pruebas.
- desktop/Host.cs: adaptador mínimo WinForms/WebView2 para Windows; comunicación de operaciones permitidas y consola de contraseña independiente.
- frontend/: HTML, CSS y JavaScript de interfaz y puente local.
- databases/schema.sql: esquema declarativo de SQLite, sin datos de usuarios.
- Setup.ps1: bootstrap reproducible de dependencias y compilación local.
- SECURITY.md y docs/QA.md: modelo de riesgos y protocolo de pruebas.

El ejecutable y su UI compilada se generan en desktop-webview/. No se publican ejecutables, archivos cifrados o bases de datos de usuarios en el código fuente.

## Seguridad y contribuciones

Lee SECURITY.md y docs/QA.md. Reporta fallos de seguridad privadamente al mantenedor. Antes de distribuir binarios a terceros, completa la auditoría y la prueba limpia descritas en el protocolo de QA.

## Licencias

Consulta THIRD_PARTY_NOTICES.md. El mantenedor debe escoger y publicar la licencia del código propio antes de invitar a terceros a utilizarlo; este paquete no concede por sí solo una licencia open source. No redistribuye binarios de 7-Zip, Blood, SQLite ni del SDK WebView2.
