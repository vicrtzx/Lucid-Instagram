# Lucid Instagram v3.0 • Liquid Glass Edition

Mod ultraleve, rápido e focado em economia máxima de bateria OLED com estética **iOS 26 Liquid Glass** real (`Assets.car` `.iconstack`), preto puro (`#000000`) e motor **RyukGram v1.6.0** para iOS 15–26.

## ✨ Novidades da v3.0
- 🫧 **Ícone Nativo iOS 26 Liquid Glass + Pack Alternativo:** `LucidIcon.icon` (e alternativos `LucidPrism`, `LucidGlass`, `LucidViolet`, `LucidMono`) compilados via `actool` e mesclados direto no `Assets.car` com `car-tool.m` + `assetutil` (suporte nativo a Liquid Glass, Clear, Dark e Tinted no iOS 18–26, além de fallback full-bleed sem borda dupla para iOS 15–17).
- 🔋 **Motor de Bateria & OLED Real (`objc/runtime.h` puro, <0,1 ms no boot):**
  - **Bloqueio de HDR/EDR (1600–2000 nits):** impede que Reels/fotos HDR disparem a potência do painel OLED em iPhones Pro (reversível via `lucid_insta_allow_hdr`).
  - **ProMotion 120 Hz Adaptativo:** 120 Hz livres no uso normal, reduzindo automaticamente para 60 Hz sob Modo Pouca Energia / calor (`Serious`) e 30 Hz em `Critical`.
  - **Zero Meta Papaya ML & Background Bloat:** remove todos os 5 trainers de ML `com.facebook.papaya.*`, reduz `UIBackgroundModes` de 9 para apenas `audio` + `remote-notification`, remove `SKAdNetworkItems` e neutraliza `BGTaskScheduler` em runtime.
  - **Cache inteligente sem apagar o disco:** alertas de memória e calor expurgam **somente a RAM** do `NSURLCache` (preservando o `Cache.db` no disco para evitar re-downloads no 4G/5G), `diskCapacity` volta ao normal ao sair do LPM, e a limpeza de temporários agora é recursiva com `NSFileManager` isolado.
- 🚀 **Motor RyukGram v1.6.0:** OLED também nas Configurações do Instagram, Spotify continua tocando ao abrir o Instagram, filtro de conteúdo rotulado como IA (`hide_ai_content_*`), preservação de mensagens temporárias (`keep_disappearing_messages`), PiP em Reels, `disable_home_refresh`, downloads HD diretos via CDN (`default_photo_quality = original`, `default_video_quality = high`, sem quebrar sem FFmpegKit) e cache de API (`api_cache_ttl = 60`).
- 🛡️ **Sideload Blindado & Mais Leve:** ordem Mach-O garantida (`NoPluginsPatch.dylib` → `LucidInsta.dylib` → `RyukGram.dylib`), branding exato por chave em todos os idiomas, remoção segura do pack árabe (`4,3 MB`) e `.lproj` sobrando (~12–14 MB extras economizados) com verificação automatizada de cabeçalho Mach-O no CI.
