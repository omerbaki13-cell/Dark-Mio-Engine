# Hesaplar (çok hesaplı giriş)

Oyun cihazda **en fazla 4 hesap** saklar. Hesaplar arasında şifre girmeden geçiş
yapılır ve **her hesabın puanı ayrıdır**.

## Ekran akışı

1. Ana menüde sağ üstteki kullanıcı adına tıkla → **HESABIM** ekranı açılır:

```
              HESABIM
      Older_Bujo  (aktif hesap)

              PUAN: 50

        [ HESAPLAR (1/4) ]
       [ + YENI HESAP EKLE ]

           PUANI YENILE
             Cikis Yap
             Geri Don
```

2. **`HESAPLAR`** düğmesine basınca **HESAPLAR** bölümü açılır; kayıtlı hesapların
   tamamı burada listelenir, hesap ekleme ve hesaplar arası geçiş buradan yapılır:

```
              HESAPLAR
   Hesap sec, degistir veya yeni hesap ekle
              PUAN: 50

  ┌─ KAYITLI HESAPLAR (2/4) ──────────────┐
  │ > Older_Bujo   50 P  (aktif)          │
  │   mio          25 P  [gec]            │
  │   + Yeni hesap ekle                   │
  │   + Yeni hesap ekle                   │
  └───────────────────────────────────────┘

           PUANI YENILE
      Aktif Hesaptan Cikis Yap
           Hesabima Don
```

- **Dolu satır** = cihazda kayıtlı hesap. Dokununca o hesaba geçilir; puan o
  hesabın kendi puanıdır.
- **`+ Yeni hesap ekle`** = boş slot. Dokununca giriş/kayıt formu açılır; giriş
  başarılı olunca hesap **Hesaplar bölümüne** eklenir ve aktif olur.
- **PUANI YENİLE** = aktif hesabın puanını sunucuyla eşitler (aşağıya bak).
- **Çıkış Yap** = aktif hesabı listeden çıkarır. Puanı silinmez: sunucuya
  yazılır, tekrar giriş yapınca geri gelir.
- **Hesabıma Dön / Geri Dön** = aktif hesap özeti ve ana menü.

## Puan yenileme

Ekran açılınca bir kez otomatik, ayrıca düğmeye basınca:

1. `GET /profile?username=...` → sunucudaki puan okunur.
2. Sunucu yüksekse cihazdaki puan yükseltilir → `+N puan guncellendi`.
3. Cihazdaki yüksekse fark `POST /sync` ile sunucuya yazılır →
   `N puan sunucuya gonderildi`.
4. **Puan asla azalmaz.**

Hesap değiştirirken ve çıkarken de eski hesabın puanı arka planda sunucuya
gönderilir, böylece puanlar hiçbir hesapta kaybolmaz.

## Teknik

`source/backend/UserSession.hx`

| Alan / metot | Açıklama |
| --- | --- |
| `accounts` (kayıt içinde) | `[{username, userId, points}]`, en fazla 4 |
| `MAX_ACCOUNTS` | 4 |
| `getAccounts()` | listedeki hesapların kopyası |
| `loginAccount(name, id, serverPoints)` | giriş/kayıt sonrası: ekle veya güncelle, aktif yap |
| `switchAccount(name)` | kayıtlı hesaba geç |
| `removeAccount(name)` | hesabı listeden çıkar (puanı sunucuda kalır) |
| `points` / `addPoints()` | **sadece aktif hesaba** yazar |

`source/states/LoginState.hx`

- `LoginViewMode`: `PROFILE` (aktif hesap özeti + `HESAPLAR` düğmesi), `ACCOUNTS`
  (kayıtlı hesaplar kutusu + geçiş / ekleme), `FORM` (giriş / kayıt).

`source/backend/MatchRecords.hx`

- `awardedTotal()` **hesap başına** (`awardedByUser`).
- Varsayılan Supabase adresi aktif projeye (`wqpzmngnzeeqhbgojqpm.supabase.co`)
  bağlıdır; cihazın `mods/supabase.json` dosyasında eski/silinmiş proje adresi
  kalmışsa açılışta otomatik güncellenir.

## Sunucu uçları ve Admin Bildirimleri

| Metot | Yol | Açıklama |
| --- | --- | --- |
| `GET` | `/profile/:id` | kullanıcı + puan + istatistik + son bildirimler |
| `GET` | `/profile?username=` | aynı; eski `user_id` taşıyan istemciler için |
| `GET` | `/notifications` | `?username=...&since_id=...` oyuncuya gelen admin bildirimleri |
| `POST` | `/sync` | `{user_id, points}` — sadece yukarı yazar |
| `POST` | `/points` | `{user_id, amount, reason}` — puan ekle/düşür (`amount: 0` + `reason` ile sadece mesaj bildirimi) |
| `POST` | `/admin/message` | `{user_id, message}` — puan değiştirmeden oyuncuya mesaj bildirimi gönderir |

### Oyun içi bildirim kutusu (`AdminNotifications.hx` + `AdminNotificationPopup.hx`)

- Admin panelinden (`server/web/admin.html`) oyuncuya:
  - **Puan gönderildiğinde**: oyun içinde ekranın üst kısmında **`ADMIN GONDERDI`**, gelen puan miktarı (`+N PUAN EKLENDI!`) ve admin mesaj yazdıysa **`Mesaj: ...`** satırı görünür; oyuncunun puanı otomatik güncellenir.
  - **Puan eklemeden sadece mesaj gönderildiğinde** (`Mesaj Bildirimi Gönder` düğmesi veya `0` puan + mesaj): **`ADMIN BILDIRIMI`** başlığıyla mesaj doğrudan oyuncunun ekranında görünür.
- Bildirimler hem Supabase `public.player_notifications` görünümünden hem de sunucu `/profile` yanıtından okunur; görülen bildirim ID'leri hesap başına `mio_notifications` kaydında tutulur.
