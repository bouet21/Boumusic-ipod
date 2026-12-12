# 🎵 Boumusic Lite — iPod touch 2G (iOS 4.2.1 ARMv6 Jailbreak) + Tailscale Funnel

[![Release](https://img.shields.io/github/v/release/bouet21/Boumusic-ipod?color=00F5D4&label=Versi%C3%B3n%20v1.0.0)](https://github.com/bouet21/Boumusic-ipod/releases/latest)
[![iOS](https://img.shields.io/badge/iOS-4.2.1%20(ARMv6%20iPod%202G)-7B2CBF)](#)
[![TLS](https://img.shields.io/badge/TLS-1.2%20%2B%20SNI%20(mbedTLS%202.28)-00F5D4)](#)
[![Server](https://img.shields.io/badge/Servidor-Python%203%20%2B%20Tailscale%20Funnel-blue)](#)

**Boumusic Lite para iPod touch 2ª Generación** es una versión ultraligera (< 10 MB de RAM) creada específicamente para resucitar un **iPod touch 2G con jailbreak (iOS 4.2.1, ARMv6, 128 MB RAM)** y conectarlo a tu biblioteca de música de casa desde cualquier parte del mundo usando **Tailscale Funnel** — sin EQ pesados, sin florituras y con reproducción 100% offline por hardware.

> 🖥️ **Ecosistema Boumusic:** [Boumusic Desktop (Windows/Linux)](https://github.com/bouet21/Boumusic) • [Boumusic Mobile (Android 7–17)](https://github.com/bouet21/Boumusic-mobile)

---

## ✨ ¿Cómo consigue TLS 1.2 + Tailscale Funnel en iOS 4.2.1?

iOS 4.2.1 (2010) solo incluye TLS 1.0 y no puede ejecutar Tailscale nativo (que requiere Go + iOS 9+). Por eso **Boumusic Lite** incluye **mbedTLS 2.28 LTS** compilado estáticamente para **ARMv6**, añadiendo soporte real de **HTTPS TLS 1.2 + SNI** dentro de la propia app:

```mermaid
flowchart LR
    A["🎵 Tu carpeta de música (PC / NAS)"] --> B["🐍 boumusic_server.py (:8765)"]
    B --> C["🌐 tailscale funnel 8765<br/>(https://tu-pc.tailnet.ts.net)"]
    C -->|"HTTPS TLS 1.2 + SNI<br/>(mbedTLS 2.28 ARMv6)"| D["📱 iPod touch 2G (iOS 4.2.1)<br/>Boumusic Lite"]
    D --> E["💾 Documents/Music/<br/>Reproducción Offline (AVAudioPlayer)"]
```

---

## 🚀 Paso 1: Levantar el servidor en casa con Tailscale Funnel

No requiere instalar ninguna librería externa (solo **Python 3** y **Tailscale**):

### En Windows
1. Descarga `boumusic-funnel-server-v1.0.0.zip` desde [Releases](https://github.com/bouet21/Boumusic-ipod/releases/latest) (o clona este repo).
2. Ejecuta `server/start-windows.bat` (o en PowerShell):
   ```powershell
   python server/boumusic_server.py --dir "D:\Musica" --port 8765 --token "tu-clave-secreta"
   ```
3. En otra terminal, expón el puerto con **Tailscale Funnel**:
   ```powershell
   tailscale funnel 8765
   ```
   Tailscale te mostrará tu URL pública HTTPS, por ejemplo: `https://mi-pc.tail1234.ts.net`.

*(Si solo estás en el Wi-Fi de casa, también puedes conectar directamente por HTTP local: `http://192.168.1.X:8765`.)*

---

## 📲 Paso 2: Instalar Boumusic Lite en tu iPod touch 2G (Jailbroken)

Descarga el instalador que prefieras desde [Releases de GitHub](https://github.com/bouet21/Boumusic-ipod/releases/latest):

* **Opción A — `.deb` (Cydia / SSH / iFile):**
  ```bash
  scp com.boumusic.ipod_1.0.0_iphoneos-arm.deb root@<IP-DEL-IPOD>:/tmp/
  ssh root@<IP-DEL-IPOD> "dpkg -i /tmp/com.boumusic.ipod_1.0.0_iphoneos-arm.deb && uicache"
  ```
* **Opción B — `.ipa` (con AppSync para iOS 4 instalado):**
  Instala `Boumusic-iPod-v1.0.0.ipa` con iFunBox, 3uTools, Legacy-iOS-Kit o Sideloadly.

### Paso 3: Conectar y bajar música al iPod
1. Abre **Boumusic** en el iPod touch 2G → pestaña **Servidor** → **Ajustes**.
2. Introduce tu URL de Tailscale Funnel (`https://mi-pc.tail1234.ts.net`) y tu **Token secreto**.
3. Pulsa **Probar Ping** → **Guardar**.
4. Navega por tus carpetas o usa el buscador, toca cualquier canción (o pulsa **Bajar todo**) para guardarla directamente en el almacenamiento del iPod en bloques de 16 KB.
5. Ve a **Biblioteca** y disfruta de tu música **100% offline** (incluso con pantalla bloqueada gracias a `AVAudioPlayer` + `UIBackgroundModes: audio`).

---

## 📦 Descargas directas (`v1.0.0`)

Todos los binarios se compilan automáticamente en GitHub Actions (`Mach-O armv6`, `-no_pie`, firmados ad-hoc con `ldid -S`):

| Archivo | Uso | Tamaño | SHA-256 |
| :--- | :--- | :---: | :--- |
| [**`com.boumusic.ipod_1.0.0_iphoneos-arm.deb`**](https://github.com/bouet21/Boumusic-ipod/releases/download/v1.0.0/com.boumusic.ipod_1.0.0_iphoneos-arm.deb) | Instalación en iPod 2G vía Cydia / SSH / iFile | 133 KB | `ff228e1327439662260b16de149b074ea743cd217c8f956c4ff40932ea009648` |
| [**`Boumusic-iPod-v1.0.0.ipa`**](https://github.com/bouet21/Boumusic-ipod/releases/download/v1.0.0/Boumusic-iPod-v1.0.0.ipa) | Instalación en iPod 2G con AppSync (iFunBox / 3uTools / Legacy-iOS-Kit) | 134 KB | `99ef557835f4c3123e55606b13d33160c9430703945310aed1cc0ef0a998bbe8` |
| [**`boumusic-funnel-server-v1.0.0.zip`**](https://github.com/bouet21/Boumusic-ipod/releases/download/v1.0.0/boumusic-funnel-server-v1.0.0.zip) | Servidor Python 3 (sin dependencias) para tu PC / NAS | 5.6 KB | `902cc6985686840876d5e8c157baa5cb1cef9e5befdd57d987a3b44041abdd45` |

Verificación completa de hashes en [`SHA256SUMS.txt`](https://github.com/bouet21/Boumusic-ipod/releases/download/v1.0.0/SHA256SUMS.txt).

---

## 📄 Licencia

MIT License.
