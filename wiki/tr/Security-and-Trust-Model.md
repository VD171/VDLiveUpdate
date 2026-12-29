<!--
  ======================================================================
   VDLiveUpdate (VDLU)  ::  flashless, incremental module updates
   A self-update engine for KernelSU/APatch/Magisk modules: fetch only the
   files that changed, apply the live ones with no reboot, verified by ed25519.

   Copyright (C) 2026  VD171
   SPDX-License-Identifier: Apache-2.0

   Licensed under the Apache License, Version 2.0; you may obtain a copy at
   http://www.apache.org/licenses/LICENSE-2.0

   Site           : https://vd171.ru
   Site           : https://vd.priv8.ru
   Site           : https://vd171.github.io/VD-Modules/
   Source         : https://github.com/VD171/VDLiveUpdate
   GitHub         : @VD171 https://github.com/VD171
   XDA-Developers : @VD171 https://xdaforums.com/m/vd171.4699873/
   Telegram       : @VD_Priv8 https://t.me/VD_Priv8
   Channel        : @Priv8_VD https://t.me/Priv8_VD
   Discord        : @VD.Priv8 https://discord.com/users/1296831918989639721
   E-mail         : vd.priv8@pm.me
  ======================================================================
-->

# Güvenlik ve Güven Modeli

VDLU bir modülü yerinde, ağ üzerinden, kök (root) olarak günceller. Bu, bir feed'den gelen bir dosyaya yöneltilmiş çok fazla güçtür, bu yüzden tüm motor tek bir varsayım üzerine kuruludur:

> **Manifestodaki her alan düşmanca girdidir.**

Bir feed kaynakta zehirlenebilir veya bir MITM tarafından aktarım sırasında değiştirilip bozulabilir. Bu olduğunda manifesto yine de bir manifesto gibi görünerek gelir: dosya yolları, `sha256` dizeleri, bir `delete[]` listesi, modlar, sınıflar ve bir kodlama bayrağı taşır. VDLU bunların hiçbirine güvenilir muamelesi yapmaz. Tek bir bayt indirmeden önce tüm planı doğrular ve bir manifesto değerinin asla bir kabuğa ulaşmasına izin vermez.

Bu sayfa tam güven hikayesidir. Doğruladığı manifesto şeması için bkz. [[Feed Format]] ve bu denetimlerin DIFF -> FETCH -> APPLY -> COMMIT işleminde nerede oturduğu için bkz. [[Engine]].

---

## Desteklenen sürümler

Güvenlik düzeltmeleri en son `ENGINE_VERSION`'a iner. İmzalı bir manifest, ihtiyaç duyduğu minimum
engine'i `engine_min` ile bildirir ve cihazdaki engine, uyguladığından fazlasını isteyen bir manifesti
reddeder. Daha eski vendor edilmiş engine'lerin bir düzeltmeyi almak için yerinde back-patch edilmesi
değil, **yeniden-vendor** edilmesi beklenir.

| ENGINE_VERSION | durum |
|---|---|
| 16 (güncel) | destekleniyor: `curl` olmayan bir cihaz busybox `wget` ile indirir ve ağ yoksa bunu bildirir |
| 15 | yerini aldı: yedek kopyalar için yer yoksa hiçbir şey değiştirilmez, geri alma yalnızca güncellemenin kendi oluşturduğunu kaldırır ve hâlâ çıkarılmakta olan bir `.zip` dosyasına dokunulmaz |
| 14 | yerini aldı: daha yeni bir sürümün getirdiği dosya, eski bir `.zip` dosyasına dönüldükten sonra yeniden kurulur, yeniden başlatmayı bekleyen `.zip` dikkate alınır ve zaten canlı olan bir `.zip` güncellemeyi geri alamaz, dolu disk veya elektrik kesintisi ne bekleyen bir güncellemeyi kaybettirir ne de yarım kalmış bir dosya bırakır, `delete[]` asla bir dizini kaldırmaz ve lite kurulum lite kalır (`vdlu/omit`) |
| 13 | yerini aldı: her `run`/`resume` günlüğün bir bitiş durumunda sona erer (nedeniyle birlikte `ERROR`, `DONE` veya `DEFERRED`), iptal isteği kendi işlemiyle birlikte geçerliliğini yitirir, aynı sürüm ve sürüm düşürme korumaları `current.json` olmadan da geçerlidir |
| 12 | yerini aldı: uygulanacak bir şeyi olmayan `run` veya `boot` artık günlüğü `DIFFING` durumunda bırakmaz ve başka bir sürecin o anda aldığı kilit asla eski kilit sanılmaz |
| 11 | yerini aldı: `version`'ı yüklü `versionCode` ile eşit olan bir besleme, canlı ağacın üzerine asla yeniden uygulanmaz (`validate_meta` hem trusted hem hardened profili için "güncel" döndürür), bu yüzden aynı sürümlü bir besleme yeniden hash alıp cihazdaki bir değişikliğin üzerine yazamaz, sürümler değişmezdir ve her zaman `versionCode`'u artırır, bu yüzden aynı sürümlü bir besleme asla meşru bir ileri güncelleme değildir |
| 10 | yerini aldı: `clear_stale_journal` artık yalnızca boot'ta değil run/resume başında da çalışır, böylece daha yüksek bir `versionCode`'a yeniden flashlanan bir modül yeniden başlatmadan önce eski bir downgrade planını sürdürmez (yeniden başlatma öncesi beslemenin önüne geçme penceresini kapatır) |
| 9 | yerini aldı: `check` fiili her zaman ayrıştırılabilir JSON döndürür (`busy`/`offline`/`check_failed`, asla boş bir yanıt değil) ve manifest getirme süresini sınırlar, böylece WebUI eşzamanlı bir check sırasında yanıt verir kalır |
| 8 | yerini aldı: ABI'ye duyarlı plan azaltma (diğer ABI yollarını atar, böylece ABI'ye göre budanmış bir install universal-full ağacını yeniden indirmeyi bırakır, `validate_plan` sonrası saf bir azaltma, cihaz ABI'si saptanamadığında fail-safe) |
| 7 | yerini aldı: beslemenin önündeki bir modülü asla geri almama (canlı kurulu `versionCode`, "from" sürümüne taban oluşturur), eski bir downgrade planının önyüklemede kendini onarması |
| 6 | yerini aldı: önyüklemede eski bir `target <= 0` journal'ının kendini onarması (kaldırılmış bir stub'ın bıraktığı baseline 0 artık hiçbir UI veya önyükleme eylemini tetiklemez) |
| 5 | yerini aldı: engine tarafı güven çıpası hariç tutma (`vdlu/` dizini bir besleme onu taşısa bile yok sayılır), dosya başına 128 MiB / manifest başına 2 MiB tavanları |
| 4 | yerini aldı: `key_id` allowlist'i, dot-segment/trailing-slash path reddi, boyut sınırları, check-time kilidi |
| <= 3 | desteklenmiyor: güncel engine'i yeniden-vendor edin |

Engine doğrulamasında veya apply mantığında herhangi bir değişiklik `ENGINE_VERSION`'ı artırır.

---

## Temel fikir: herhangi bir şey olmadan önce hata durumunda kapalı

`validate_plan()`, herhangi bir fetch'ten **önce** ve herhangi bir apply'dan **önce** `check`/fark aşaması içinde çalışır. Planlanan dosya ağacındaki her girdiyi ve `delete[]`'teki her girdiyi dolaşır ve tek bir girdi bile hatalı biçimlendirilmişse **tüm manifestoyu reddeder** ve işlem asla başlamaz. Kısmi kabul yoktur, "kötü olanı atla ve gerisini uygula" yoktur. Kötü bir alan tüm partiyi zehirler, bilerek.

Bir manifesto yalnızca **her** girdi için şunların **hepsi** geçerliyse kabul edilir:

| Alan | Kural | Neden |
|---|---|---|
| `path` | mutlak değil, `..` bileşeni yok, `.` bileşeni yok, başta `./` yok, gömülü `/./` yok, sonda eğik çizgi yok, kontrol karakteri yok (sekme / yeni satır) | bir yol `MODULE_DIR` içinde kalmalıdır, mutlak veya `..` bir yol herhangi-bir-yere-yazmadır |
| `sha256` | tam olarak `^[0-9a-f]{64}$` ile eşleşir | hex olmayan bir sha aksi halde bir kabuk yoluna enterpole edilir, içerik adresidir, bu yüzden saf bir hex özeti olmalı ve başka hiçbir şey olmamalıdır |
| `mode` | yalnızca sekizlik (octal) (`[0-7]`) | bir mod dizesi bir `chmod` argümanı olur |
| `size` | yalnızca rakamlar ve motorun boyut tavanına `<=` | indirmeyi ve açmayı sınırlar |
| `class` | tam olarak `live`, `soft` veya `reboot` | sınıf, bir dosyanın canlı mı uygulandığına yoksa yeniden başlatma için aşamalandığına mı karar verir |
| `enc` | tam olarak `raw` veya `gz` | kodlama, blob'un gunzip'lenip gunzip'lenmeyeceğine karar verir |
| `delete[]` girdileri | yukarıdakiyle aynı yol kuralları | bir `delete[]` girdisi bir kaldırmayı yönlendirir, denetlenmemiş bir `..`, ağacın dışında bir `rm` olur |

Bu önce çalıştığı için, zehirli bir manifesto asla modülün dışına yazamaz, asla modülün dışında silemez ve asla bir komut satırına hex olmayan bir belirteç enjekte edemez.

### Manifesto değerleri asla bir kabuğa dokunmaz

Kuralın ikinci yarısı: bir değer doğrulamayı geçtikten sonra bile, asla `sh`'ye enterpole edilmez ve asla `awk system()`'e beslenmez. Check komutu kasıtlı olarak hiçbir `system()` çağrısı içermeyecek şekilde yeniden yazıldı. İçerik adresleme işin geri kalanını yapar: bir blob `sha256`'sı ile alınır, aynı `sha256` ile adlandırılan bir önbellek yoluna yazılır ve indirilen baytlar herhangi bir şey uygulanmadan önce yeniden hashlenir ve karşılaştırılır. Temiz bir 64-hex özeti olmayan bir değer o kadar ileri gitmez, çünkü `validate_plan()` onu zaten reddetmiştir.

### Uygulama zamanında ikinci bir savunma hattı

`validate_plan()` `..`'yi **sözcüksel olarak (lexically)** engeller, ancak ağacın içinde önceden var olan bir sembolik bağlantı yine de bir yazmayı yeniden yönlendirebilir. Bu yüzden uygulama zamanında `contained()` gerçek hedef yolunu çözer ve modül tabanı altında oturduğunu doğrular, çözemediğinde hata durumunda kapanır. Yazmalar atomiktir (geçici bir ada yaz, ardından hedefin üzerine `rename` yap) ve her üzerine yazma önce `rollback/`'a yedeklenir. Başarısız bir yedek, güvenlik ağı olmadan üzerine yazmak yerine uygulamayı iptal eder.

---

## İki profil

VDLU, yapılandırmada `profile=` ile ayarlanan iki güven profilinden birinde çalışır.

### `hardened` (herkese açık varsayılan)

- **İmza zorunludur.** Manifesto, cihaz üzerindeki keyring'de bulunan bir anahtardan geçerli bir ed25519 imzası taşımalıdır, yoksa işlem iptal edilir.
- **Alt sürüm engellenir.** `version`'ı kurulu sürümden düşük olan bir manifesto reddedilir. Bir saldırgan sizi bilinen güvenlik açığı olan bir yapıya geri alamaz.
- Bu, `https://` üzerinden herkese dağıtılan herhangi bir modül için profildir.

### `trusted` (özel, SSH ile aşamalanmış kaynak)

- İmza doğrulaması **elden geldiğincedir (best-effort)**: kaynak, kontrol ettiğiniz özel bir `file://` veya SSH ile aşamalanmış bir feed'dir, bu yüzden eksik veya doğrulanamayan bir imza sert bir şekilde iptal etmez.
- **Ancak her blob'un `sha256`'sı yine de her zaman kontrol edilir.** `trusted`, *manifestoyu kimin imzaladığını* gevşetir, asla *baytların plana uyup uymadığını* değil. İçerik bütünlüğü her iki profilde de pazarlık konusu değildir.

---

## Tersine çevirme yoluyla hata durumunda kapalı

Bu, ince kısımdır ve çoğu sistemin yanlış yaptığı kısımdır.

`trusted`, gevşetilmiş doğrulamaya katılan **tek** dizedir. Motor "bu `hardened` mı?" diye test etmez. "Bu `trusted` **değil** mi?" diye test eder:

```sh
prof=$(cfg profile hardened | tr -d '[:space:]')
...
if [ "$prof" != trusted ]; then
    # signature mandatory
fi
```

Yani birebir `trusted` dışında **herhangi bir şey** hardened davranışına çözümlenir:

- satır tamamen eksik -> hardened
- `hardend` gibi bir yazım hatası -> hardened
- sonda boşlukla `trusted `, veya CRLF'den bir `\r` -> hardened
- yanlış harf durumuyla `Trusted` -> hardened
- MITM tarafından bozulmuş bir değer -> hardened

Daha önceki bir sürüm *eksik* bir satırı hardened olarak varsayıyordu, bu da bozuk bir *değerin* açık yola düşmesine izin veriyordu. Bu bir fail-open'dı: bozulmuş bir profil dizesi sessizce imzasız bir manifestoyu kabul edebilirdi ve imzasız bir manifesto, MITM altında değiştirilmiş saldırgan tarafından sağlanan bir `.so` anlamına gelir, bu da kök seviyesinde uzaktan kod yürütmedir. Tersine çevirme bunu kapatır. Gevşetilmiş doğrulama elde etmenin tek yolu `trusted`'ı tam olarak hecelemektir ve o zaman bile blob hash'leri kontrol edilir. Motor asla imzasız kodu kabul etmekten bir yazım hatası uzakta değildir. (`tr -d`, sağlıksız boşluklu meşru bir `trusted`'ın yanlışlıkla reddedilmemesi için başıboş boşlukları, deliği yeniden açmadan sıyırır.)

**Bu test yük taşıyıcıdır (load-bearing). `!= trusted` olarak kalmalı ve asla `== hardened` olmamalıdır.**

---

## Manifesto modüle bağlıdır

Tek bir yayın anahtarı birçok modülü imzalar. Yani *farklı* bir modül için geçerli olarak imzalanmış bir manifesto, prensipte buna sunulabilir (bir feed yanlış yapılandırması, bir kaynak değişimi veya bir MITM yönlendirmesi) ve imzası doğrulanabilir.

VDLU bunu bir bağlama ile kapatır: manifesto içindeki imzalı `module` alanı, bu kurulumun `MODID`'sine eşit olmalıdır, yoksa manifesto çapraz-modül bir feed olarak reddedilir. `module` imzalı kanonik biçimin içinde olduğundan, bir saldırgan onu imzayı bozmadan değiştiremez. B modülü için geçerli olarak imzalanmış bir feed, A modülüne basitçe uygulanamaz.

---

## İnce cihaz üstü doğrulayıcı

Cihazdaki doğrulama **ed25519-mini** kullanır, TweetNaCl (kamu malı) üzerine kurulu küçük, yalnızca-doğrulama bir denetleyici. Cihazda **`openssl` yok**.

- Keyring girdisi, `keyring/<key_id>.pub` olarak depolanan **ham 32 baytlık açık anahtardır**. (PEM açık anahtar yalnızca bir PC tarafı yapıdır. Bir PEM'i cihaz keyring'ine kopyalamak doğrulamayı bozar, çünkü doğrulayıcı tam olarak 32 ham bayt bekler.)
- `vdlu-verify <manifest.json> <keyring_dir>` kanonik biçimi yeniden oluşturur (`sig` alanı kaldırılmış manifesto metni, sıkıştırılmış, sıralı anahtarlar), onu imzanın kapsadığı 64 karakterlik hex mesaja hashler, base64 imzayı çözer, 64 bayt olduğunu kontrol eder ve bir karar için `ed25519-mini <pub32> <msg> <sig64>`'e sorar. rc 0 = geçerli, başka herhangi bir şey = ret.
- Her ABI için yalnızca bionic'e bağlanan tek bir ikili vardır (arm64-v8a, armeabi-v7a, x86, x86_64), tam TweetNaCl kaynaklarını, sarmalayıcı hash'ini ve yapı bayraklarını sabitleyen bir `PROVENANCE.json` ile, böylece kök olarak çalışan şey denetlenebilir (auditable).
- Manifestodan gelen `key_id`, bir keyring dosyası seçmek için kullanılmadan önce kendisi temizlenir (`/` yok, `..` yok, tırnak yok), böylece keyring dizininden kaçamaz.

### Keyring yalnızca-flash, doğrula-kopyalama-değil, kararlı

Keyring, flash zamanında modülün içinde gönderilir ve güncelleme motoru tarafından yeniden yazılmaz. Yeniden gömmede kural **doğrula, kopyalama**'dır: keyring yalnızca kasıtlı bir anahtar döndürmede değişir, asla bir güncellemenin yan etkisi olarak değil.

### Anahtar döndürme eski kurulumları tuğlalaştırmaz

Bir imzalama anahtarı döndürüldüğünde, keyring **hem mevcut hem de önceki ham açık anahtarları** gönderir. Doğrulayıcı anahtar dosyasını manifestonun `key_id`'siyle seçer, böylece hâlâ eski anahtarla imzalanmış bir feed eski pubkey'e karşı doğrulanır ve yeni anahtarla imzalanmış bir feed yenisine karşı doğrulanır. Döndürmenin ötesine güncellenmeyen bir cihaz çalışmaya devam eder. Hiçbir şey öksüz kalmaz.

---

## Modül güncellemesi key_id izin listesi

Anahtar döndürme zaten keyring'in meşru olarak birden fazla anahtar tutabileceği anlamına gelir ve bir modül ikinci bir nedenle birden fazla tutabilir: *farklı* bir feed'i imzalayan daha düşük güvenli bir anahtar gönderebilir. Parmak izi feed'i tam olarak bu durumdur. Bir modül, tek işi bir parmak izi feed'ini imzalamak olan dar bir anahtar taşıyabilir. Bu anahtar, modülün kendisini imzalayan release anahtarının hemen yanında aynı keyring'de oturur.

Bu, yalnızca döndürme hikâyesinin yanıtlamadığı bir soru doğurur: keyring'de iki anahtar yaşamaya başladığında, bunlardan *hangisinin* bir **modül güncellemesi** imzalamasına izin verilir? Bir modül güncellemesi, bir manifestonun isteyebileceği en güçlü şeydir, çünkü cihazın root olarak çalıştırdığı dosyaları yeniden yazar. Doğrulayıcı eskiden manifestonun `key_id`'sinin adlandırdığı pubkey'i seçer ve keyring'de rastgele bulunan herhangi bir anahtarı kabul ederdi. Yani daha düşük güvenli parmak izi feed'i anahtarı, sızdırılırsa, bir modül güncelleme manifestosunu imzalayabilir ve cihaz buna uyardı. Bu bir güven kökü atlatmasıdır: dar tek bir iş için tasarlanmış bir anahtar, tam bir flashless root güncellemesini sürebilir.

Düzeltme, kabul edilen modül güncelleme `key_id`'sini, pubkey seçilmeden **önce** denetlenen fail-closed bir **izin listesine** sabitler. Yapılandırma anahtarı `key_id`'dir ve motor onu şöyle çözer:

- **Tek anahtarlı bir keyring o anahtarı otomatik olarak sabitler.** Yaygın durum hiçbir yapılandırmaya ihtiyaç duymaz: keyring tam olarak bir anahtar tutuyorsa, o anahtar izin listesinin *kendisidir* ve başka hiçbir şey bir modül güncellemesi imzalayamaz.
- **Çok anahtarlı bir keyring `key_id` ayarlamalıdır.** İkinci bir anahtar belirir belirmez, motor tahmin etmeyi reddeder. Yapılandırma, modül güncellemelerini imzalayabilecek anahtarı (veya bir döndürme penceresi sırasında virgülle ayrılmış anahtarları) adlandırana kadar "multiple keys in keyring; config must pin key_id" ile kapalı başarısız olur.

Denetim pubkey seçiminden önce çalıştığı için, keyring'de bulunan ama izin listesinde olmayan bir anahtarı adlandıran bir manifesto, doğrulayıcı o anahtarı hiç yüklemeden reddedilir. Çözülen küme `VDLU_KEYID_ALLOW` aracılığıyla `vdlu-verify`'a yansıtılır, böylece ince cihaz üstü denetleyici aynı sabitlemeyi uygular ve ikisi anlaşmazlığa düşemez. Bu, **her iki** profilde de geçerlidir: `hardened` ve `trusted` her ikisi de izin listesine danışır, çünkü izin listesi bir imzanın gerekli olup *olmadığına* değil, *hangi anahtarın* geçerli bir modül güncelleme kökü olduğuna karar verir.

Parmak izi feed'i kendi ayrı sabitlenmiş güven kökünü, `FEED_KEY_ID`'yi korur. Bu, farklı bir işe sahip farklı bir köktür, yukarıdaki modül güncelleme yolu üzerinden asla erişilemez, bu yüzden modül güncelleme izin listesini sabitlemek ona dokunmaz ve sızdırılmış bir feed anahtarı hâlâ bir modül güncellemesi imzalayamaz. Bu değişiklik `ENGINE_VERSION`'ı 4'e yükseltti.

---

## Engine tarafı güven çıpası hariç tutma

Yukarıdaki izin listesi, bir modül güncellemesini *hangi* anahtarın imzalayabileceğine karar verir. Daha sonraki bir değişiklik (`ENGINE_VERSION` 5), bitişik riski diğer taraftan kapatır: geçerli şekilde imzalanmış bir feed'in dokunmasına bile neyin izin verildiği. Yayınlanan bir feed tüm modül ağacını taşır ve o ağaç modülün kendi `vdlu/` dizinini içerir: motor, `vdlu-verify` shim'i, `verify/` ikilileri, keyring ve config. Bunlar güven çıpasıdır. Bir güncelleme onları yeniden yazabilseydi, sızmış tek bir imzalama anahtarı yeni bir doğrulayıcı veya yeni bir keyring gönderip root'u süresiz olarak kalıcı kılabilirdi.

Bu yüzden motor, getirilen bir plandaki her `vdlu/` yolunu **yok sayar**. Manifesto onları listelese bile onları asla getirmez, uygulamaz veya silmez ve manifestoyu da reddetmez: modülün geri kalanı yine de normal şekilde güncellenir ve yalnızca `vdlu/` yolları sessizce düşürülür. Güven çıpası **yalnızca** modül zip'inin tam imzalı bir yeniden-flaş'ı ile değişebilir, asla ağ üzerinden değil. Bu, `vdlu-pack`'teki üretici tarafı hariç tutmayı (ki o yolları en baştan feed'den uzak tutar) cihaz üzerinde ikinci, bağımsız bir korumayla tamamlar. Aynı değişiklik ayrıca sertleştirme tavanlarını **dosya başına 128 MiB** ve **manifest başına 2 MiB**'ye düşürdü. Solomag tarafından bildirildi (VD-Modules#1).

---

## Araç manifestosunun kapattığı şey

İnce fetch önyükleyicisi, kendi curl'lerini göndermeyen modüller için ilk kullanımda statik bir `curl` indirir. Bu ikili kök olarak çalıştığı için, kendi manifesto imzası (ed25519-mini) ve hash'i, kurulmadan veya çalıştırılmadan önce `trusted` dahil **herhangi bir profilde zorunludur**. Webview yalnızca taşımadır. Güven cihaz üzerindeki imza ve hash kontrolünden gelir, asla bir indirmenin başarılı olması gerçeğinden değil.

---

## Bir saldırganın YAPAMAYACAĞI şeyler

Feed'e sahip olsa veya tam bir MITM olarak hat üzerinde otursa bile, bir saldırgan şunları yapamaz:

- **Modülün dışına yazmak.** Mutlak yollar, `..`, `.`, kontrol karakterleri ve sondaki eğik çizgiler herhangi bir uygulamadan önce reddedilir ve sembolik bağlantı yeniden yönlendirmesi uygulama zamanında tekrar yakalanır.
- **Modülün dışında silmek.** `delete[]` girdileri aynı yol doğrulamasını geçer.
- **Bir komut enjekte etmek.** Hiçbir manifesto değeri bir kabuğa veya `awk system()`'e enterpole edilmez. `sha256` saf 64-hex olmalı yoksa tüm manifesto reddedilir.
- **Herkese açık bir kuruluma imzasız kod göndermek.** `hardened` imzayı zorunlu kılar ve profil tersine çevirme yoluyla hata durumunda kapalıdır, bu yüzden hiçbir yazım hatası veya bozulmuş değer onu düşürmez.
- **Bir modül güncellemesini daha düşük güvenli bir anahtarla imzalamak.** Modül güncelleme `key_id`'si, pubkey seçilmeden önce denetlenen fail-closed bir izin listesine sabitlenmiştir, bu yüzden keyring'i paylaşan sızdırılmış bir parmak izi feed'i anahtarı tam bir root güncellemesi imzalayamaz.
- **Burada başka bir modülün imzalı feed'ini sunmak.** İmzalı `module` alanı bu `MODID`'ye eşit olmalıdır.
- **Sizi geri almak.** Alt sürüme dönüş her profilde engellenir.
- **Bir blob'u fark edilmeden bozmak.** İndirilen her blob her iki profilde de manifesto `sha256`'sına karşı yeniden hashlenir. Üç denemeden sonra bir uyuşmazlık, hiçbir şey uygulanmadan aşamayı iptal eder.
- **Sahte bir kök alıcı yerleştirmek.** Önyüklenen `curl`, her profilde kurulmadan veya çalıştırılmadan önce imza ve hash kontrollüdür.
- **Bozuk bir güncellemeyi yarı uygulamak.** İşlem yalnızca her şeyin yeniden hash'i eşleştiğinde `DONE`'a ulaşır. Başarısız bir uygulama bir yedek olmadan üzerine yazmak yerine geri alınır.

---

Ayrıca bakınız: manifesto şeması için [[Feed Format]], bu denetimlerin yaşadığı işlem için [[Engine]] ve büyük resim için [[Architecture]].
