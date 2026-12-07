# REPORT — Swing Music: сервер + веб + iOS

Дата: 2026-12-07. Песочница `/opt/musicapp`. `/opt/stack/**`, живой сервер и порт 1970 не трогались.
Ничего не отправлялось в `git push`: все коммиты локальные.

## Итог по TASK.md: что подтверждено, а что нет

| Репозиторий | Ветка / HEAD | Проверка | Результат |
|---|---|---|---|
| Сервер `/opt/musicapp/repo` | `own-server` @ `21c60da` (поверх — `0c7530a`, только REPORT.md) | `.venv312/bin/python -m pytest tests -q -o addopts=""` | **188 passed** (было 153, +35 новых) |
| | | `ruff check src tests` | `All checks passed!` |
| | | живая проверка на порту 1971 + локальный SMTP-приёмник | register 201 → повтор 409 → неверный пароль 401 → Bearer-токен 200 → `/api/notify` без токена 401 → `/api/notify` 200, оба письма (приветствие и уведомление) дошли до SMTP-приёмника |
| Веб `/opt/musicapp/webclient` | `master` @ `a08f062` | `./node_modules/.bin/vitest run` | **8 файлов / 30 тестов passed** (было 26) |
| | | `eslint --ext .ts,.vue src` | 0 errors, 10 warnings (все были и раньше, в изменённых файлах — 0) |
| | | `vite build` | exit 0 |
| iOS `/opt/musicapp/ios-clean` | `main` @ `3942fc4` (поверх `c945f86`) | `xcodebuild test` | **НЕ ЗАПУСКАЛОСЬ** — см. ниже |

**iOS-тесты не запускались, ни на `c945f86`, ни на `3942fc4`.** На этой машине Linux: нет Xcode, iOS SDK,
`swift` и `xcodegen`. Поэтому TASK.md в части «REPORT подтверждает, что ВСЕ тесты прошли» для iOS **не выполнен**,
и я не пишу, что тесты прошли. Что сделано вместо этого:
- изменённые `.swift`-файлы разобраны tree-sitter-swift: новых ошибок разбора нет (единственное срабатывание в
  `AppState.swift` — старое ложное, на `c945f86` оно на 22 строки выше, ровно на размер вставки);
- `Localizable.strings` сгенерированы `scripts/gen_strings.py` (его же проверка плейсхолдеров en/ru прошла);
  вывод генератора побайтно совпал с файлами в коммите;
- поведение `/api/auth/*`, на которое опирается клиент (коды `error`, ответ 401 без кода у старого сервера),
  проверено на сервере тестами и вручную.

Тесты iOS прогонит CI (`.github/workflows/ios.yml`, джоба `build-test`) после push, либо локально:
`xcodegen generate && xcodebuild test -project SwingMusicApp.xcodeproj -scheme SwingMusicApp -destination 'platform=iOS Simulator,name=iPhone 16' CODE_SIGNING_ALLOWED=NO`.
Пока этого прогона нет, iOS-часть считается непроверенной компилятором.

## Новые фичи

### 1. Регистрация и вход по e-mail — сервер (сделано, протестировано)

`src/swingmusic/api/account.py`, коммит `21c60da`.

- `POST /api/auth/register` `{"email","password","username"?}` → **201** с `accesstoken`, `refreshtoken`,
  `maxage`, `user` и cookie (как у `/auth/login`). Первый аккаунт на сервере — админ (как у `/auth/profile/create`),
  остальные — без ролей. `SWINGMUSIC_REGISTRATION=closed` запрещает саморегистрацию (первый аккаунт создать можно всегда).
- `POST /api/auth/login` `{"email","password"}` (в `email` можно передать имя пользователя) → 200 с токенами.
  Ошибка всегда одна: 401 `invalid_credentials` — нельзя узнать, есть ли такой e-mail. После 10 неудач за 5 минут
  с одного IP — 429 с `Retry-After`.
- Пароль: 8–256 символов, хэш — тот же PBKDF2, что у существующих аккаунтов. E-mail нормализуется
  (обрезка пробелов, нижний регистр) и уникален.
- E-mail хранится в `user.extra.email`. Миграции в форке выключены, а `create_all` не добавляет столбцы в
  существующие БД; поэтому схема не менялась, и старые базы работают без шагов обновления. Старые аккаунты
  (только имя) входят и через `/auth/login`, и через `/api/auth/login`.
- Регистрация защищена блокировкой: два одновременных «первых» запроса не создадут двух админов.

### 2. SMTP — сервер (сделано, протестировано)

`src/swingmusic/lib/mailer.py`, `api/account.py`.

- Настройка только через ENV: `SMTP_HOST` (не задан — почта выключена), `SMTP_PORT` (587, при `ssl` — 465),
  `SMTP_SECURITY` (`starttls` | `ssl` | `none`), `SMTP_USER`, `SMTP_PASSWORD`, `SMTP_FROM` (по умолчанию `SMTP_USER`),
  `SMTP_TIMEOUT` (15 с). Описано в `repo/README_FORK.md`.
- `GET /api/notify/status` → `{"configured": bool}`.
- `POST /api/notify` `{"subject","message","to"?}`. Без `to` письмо уходит на свой e-mail. На чужие адреса может
  отправлять только админ (иначе 403), не больше 50 адресов. Без SMTP — 503 `smtp_not_configured`, при ошибке
  SMTP-сервера — 502 `smtp_error`. Перевод строки в теме схлопывается (защита от подстановки заголовков).
- Если SMTP настроен, после регистрации в фоне уходит приветственное письмо (ошибка отправки только пишется в лог).
- Тесты ходят в настоящий SMTP-сервер по сокету (`tests/helpers/smtp_server.py`: EHLO/AUTH/MAIL/RCPT/DATA), а не
  в мок: успешная отправка с AUTH, неверный пароль, отклонённый получатель, отказ соединения, защита заголовков.
  Ветки STARTTLS/SSL проверены подменой `smtplib`.

### 3. Клиенты

- **Веб** (`a08f062`): в окне входа появились ссылки «Войти по e-mail» и «Создать аккаунт» (`src/ym/EmailAuthForm.vue`).
  Проверка формы повторяет правила сервера, коды `error` сервера превращаются в понятные сообщения
  (`src/ym/emailAuth.ts`, 4 новых vitest-теста). Выбор пользователя по имени работает как раньше.
- **iOS** (`3942fc4`, не скомпилировано — см. выше): переключатель «Войти / Создать аккаунт» на экране входа;
  ввод с «@» идёт через `/api/auth/login`. Против сервера без `/api/auth/*` показывается «сервер не поддерживает
  вход по e-mail», вход по имени не ломается. Тесты — в `AuthFlowTests`. Строки en/ru добавлены через генератор.
- Отдельного экрана для `/api/notify` в клиентах нет: это серверная ручка для админа и автоматизации.

### 4. Дизайн

Оболочка в стиле Яндекс Музыки в вебе уже была и проверена: тёмная тема, крупные постеры, боковая навигация
(Главная / Мои треки / Альбомы / Артисты / Плейлисты / Загрузки), нижний плеер-бар, «Сейчас играет» с текстом,
адаптив (`@media (max-width: 900px)`, выдвижное меню). Я её **не переделывал**: в последнем коммите веба (`f5e0a6a`,
«nloverx purple theme») жёлтый акцент Яндекса намеренно заменён фиолетовым брендом, и возвращать жёлтый без
вашего решения я не стал. Новая форма входа использует те же переменные темы (`--nx-*`).

### 5. Старые фичи

Сканирование, обложки, лирика с сервера и дропбокс не менялись. Их тесты входят в 188 серверных и 30 веб-тестов
выше, и все прошли.

## Что осталось / замечания

1. **iOS не собран и не протестирован**, нужен прогон CI или Mac. Это главный открытый пункт.
2. В коммите веба `f5e0a6a` закоммичен каталог `.e2e-tmp/` (временные vitest-конфиги). Коммит ваш, я его не трогал.
   Если это мусор, стоит удалить отдельным коммитом.
3. Ограничение частоты входа хранится в памяти процесса. При нескольких воркерах лимит считается на каждый
   отдельно, а за обратным прокси все клиенты видны с одного IP (`request.remote_addr`), пока не настроен
   `ProxyFix`/`X-Forwarded-For`.
4. Подтверждения e-mail и сброса пароля по почте нет: в задании их не было. SMTP-основа для них готова.
5. Саморегистрация по умолчанию **открыта** (`SWINGMUSIC_REGISTRATION=open`), чтобы фича работала из коробки.
   Для сервера, доступного из интернета, рекомендую `closed`.

---

# Предыдущий отчёт — доработка iOS-клиента Swing Music

Дата: 2026-12-07. Ветка: `main`, коммиты `d15379b..HEAD` (атомарные, в push не отправлялись).
Сервер для сверки: `/opt/musicapp/repo/src/swingmusic/api` (+ `library/drop`, `library/scanner.py`,
`library/lyrics.py`, `app_builder.py`).

## Главное: что не проверено и почему

- **Сборка и тесты не запускались.** На этой машине Linux, нет Xcode/iOS SDK, `swift` и `xcodegen`.
  Результатов сборки и тестов у меня нет, они будут только в CI.
- Что проверено локально:
  - синтаксис всех `.swift` разобран tree-sitter-swift. Новых ошибок разбора нет, а 5 срабатываний
    на старом коде (`BlurHash`, `ElasticSlider`, `LyricGlowTextRenderer` и т. п.) — ложные, они
    были и до изменений;
  - YAML `project.yml` и `.github/workflows/ios.yml` разобран PyYAML;
  - `Info.plist` разобран `plistlib`;
  - синтаксис `Localizable.strings` проверен скриптом, плейсхолдеры en/ru совпадают.
- Проверку типов выполнял только я сам, вручную. Места, где риск ошибки компиляции выше
  среднего (API iOS 17+/26, вывод типов в замыканиях), перечислены ниже в «Рисках».
- Поведение во время выполнения (реальный сервер, звонки, экран блокировки, VoiceOver) не проверялось:
  нужен симулятор или устройство. Живой сервер на порту 1970 я не трогал, как требует TASK.md.
- В CI джоба `build-test` раньше ничего не собирала: она заканчивалась подготовкой иконки. Теперь в ней
  `xcodebuild test`, лог и `.xcresult` выкладываются артефактом (коммит `ci: …`).

## Что сделано

| Коммит | Суть |
|---|---|
| `сеть: …` | Единый `send()`: ошибки через `APIError` (понятный текст, `msg`/`error` сервера), никаких `!` в URL. На 401, а также на 422 от flask-jwt-extended — один `POST /auth/refresh`, затем сброс сессии. Refresh-токен хранится в Keychain. Проверка сервера через `GET /onboarding-data`. Исправлены URL потока. |
| `api: …` | Пути, параметры и разбор ответов приведены к серверу (таблица ниже). |
| `скан: …` | «Сканировать библиотеку» и «Полное сканирование» в Настройках: `POST /api/scan` + опрос `GET /api/scan/status`. |
| `лирика: …` | Основной источник — `GET /api/lyrics/<trackhash>` (`format/synced/lines[{time,text}]`, время в мс). lrclib удалён. Musixmatch, LDDC и внешний AMLL-сервер включаются только переключателем (по умолчанию выключен). |
| `загрузки: …` | Экран «Скачать по ссылке»: `POST /api/drop`, список задач, экран задачи с опросом `GET /api/drop/<id>`, статусы треков `wait/done/skip/error` с причиной. |
| `авторизация: …` | Экран сервера: нет захардкоженного адреса, есть «Проверить соединение» и понятные ошибки. При потере сессии — возврат на логин с объяснением. |
| `плеер: …` | Прерывания (возобновление только при `shouldResume`), пауза при отключении наушников. Раздельные remote-команды play/pause/toggle/stop. Позиция восстанавливается после перезапуска. Accessibility labels на кнопках управления. |
| `обложки: …` | `X-Cover-Fallback: 1` → своя заглушка вместо серверной картинки, такая обложка не кэшируется, URL 10 минут не перезапрашивается. Дисковый кэш ограничен 300 МБ. |
| `сеть: без try! …` | Статические regex провайдеров лирики создаются без `try!`. |
| `локализация: …` | `en.lproj`/`ru.lproj` `Localizable.strings`, `CFBundleLocalizations`, `developmentLanguage`. |
| `ci: …` | Прогон unit-тестов в CI. |
| `fix: …` | Правки совместимости с компилятором, найденные при самопроверке. |

Тёмная тема по умолчанию уже была (`AppState.appearanceMode = .dark`). Восстановление очереди и Now
Playing тоже были; я дополнил их, а не переписывал.

## Сверка с API сервера

Легенда: ✅ совпадало; 🔧 было неверно, исправлено; ➕ добавлено; ⛔ на сервере нет.

| Клиент | Сервер (`src/swingmusic/api`) | Статус |
|---|---|---|
| `GET /getall/albums?start&limit&sortby&reverse` → `{items,total}` | `getall/__init__.py` | ✅ |
| `GET /getall/artists?start&limit` | то же | ✅ |
| `POST /album {albumhash, limit}` → `{info, tracks, listening…}` | `album.py` | 🔧 статистика: сервер шлёт `listening`, не `stats`; теперь из `listening` строятся карточки (старый `stats` тоже читается) |
| `GET /album/<h>/tracks` → массив | `album.py` | ✅ |
| `GET /artist/<h>?tracklimit=5&all=true` | `artist.py` (`GetArtistQuery`: `limit`, `albumlimit`, `all`) | 🔧 `tracklimit` не существует → `limit=5`; `listening` → карточки |
| `GET /artist/<h>/tracks`, `/artist/<h>/similar?limit` | `artist.py` | ✅ |
| `GET /playlists` → `{data, saved_mixes}` | `playlist.py` | ✅ (через общий `getData`) |
| `GET /playlists/<id>?limit=500` → `{info, tracks}` | `playlist.py` | ✅ |
| `POST /playlists/<id>/add {itemhash, itemtype}` | `playlist.py` | ✅ (409 «уже в плейлисте» → текст сервера) |
| `POST /playlists/new` → ждали `Playlist` | отвечает `{"playlist": {...}}`, 201 / 409 | 🔧 |
| `POST /lyrics {trackhash, filepath}` | роут называется `POST /api/lyrics` | 🔧 (старый путь давал 404) |
| `GET /api/lyrics/<trackhash>` | `lyrics.py` `get_lyrics_by_track_id` | ✅ → теперь основной источник |
| `POST /plugins/lyrics/search` | `plugins/lyrics.py` | ✅ (только «Искать снова») |
| `GET https://lrclib.net/api/get` | — (интернет) | 🔧 удалено |
| `GET <server>/<hash>.wbw.lrc` | ⛔ такого файла/роута нет | 🔧 удалено |
| `GET <server>/api/lyrics/for?title&artist` (AMLL) | ⛔ (попадал в `/api/lyrics/<path>` как track_id `for`) | 🔧 не запрашивается; внешний AMLL-сервер — только при включённых онлайн-источниках |
| `GET /search/top?q&limit` → `{top_result, tracks, albums, artists}` | `search.py` | ✅ |
| `GET /colors/album/<h>` | `colors.py` (404 `{"color": ""}` без цвета) | 🔧 404 → `nil`, не ошибка |
| `POST /favorites/add|remove {hash,type}`, `GET /favorites/check?hash&type` | `favorites.py` | ✅ |
| `GET /favorites?track_limit…` → `count`; `/favorites/{tracks,albums,artists}?start&limit` | `favorites.py` | ✅ |
| `GET /logger/top-tracks?duration&limit` → `{tracks}` | `scrobble/__init__.py` | ✅ |
| `POST /logger/track/log {trackhash,timestamp,duration,source}` | то же | ✅ |
| `POST /folder {folder,limit,start,tracks_only}`, `GET /folder/tracks/all?path` | `folder.py` | ✅ |
| `GET /nothome/?limit` | `home/__init__.py` | ✅ (через `getData`: токен/401) |
| `GET /plugins/mixes/?mixid&sourcehash&og_sourcehash` | регистрируется, только если есть `premium.api_routes`; в этом дереве его нет | ⛔ TODO, см. ниже |
| `GET /automix/<h>`, `POST /automix/prepare` | ⛔ | 🔧 запросы выключены (`AutoMixStore.serverSupportsAutoMix = false`) |
| `POST /auth/login` → `{accesstoken, refreshtoken, maxage}`; 404/401 | `auth.py` | 🔧 сохраняется refresh-токен, понятные ошибки |
| `GET /auth/pair?code` (400 при неверном коде) | `auth.py` | 🔧 понятная ошибка |
| `POST /auth/refresh` (Bearer refresh-токен) | `auth.py` | ➕ |
| `GET /onboarding-data` (без авторизации) | `app_builder.py` | ➕ проверка сервера (`/api/ping` нет) |
| `GET /file/<h>/legacy?filepath&container&quality` (первым), `/file/<h>`, `/stream/<h>`, `/track/<h>` | `stream.py`: `/file/<h>?filepath&quality` (Range, транскод), `/file/<h>/legacy?filepath` (без Range); `filepath` обязателен; `/track/<h>` — JSON метаданных | 🔧 первым — Range-роут (перемотка), `/legacy` последним, несуществующие и не-аудио кандидаты убраны |
| `/img/thumbnail/<size>/…`, `/img/artist/[small\|medium/]…`, `/img/mix/{small,medium}/…`, `/img/playlist/…` | `imgserver.py` | 🔧 `artist`/`mix` больше не запрашивают размеры, которых нет |
| заголовок `X-Cover-Fallback: 1` | `imgserver.py`, `covers.py` | ➕ |
| `POST /api/scan {full_scan}` (409 — уже идёт), `GET /api/scan/status` | `scan.py`, `library/scanner.py` | ➕ |
| `GET /api/drop` → ждали массив | отвечает `{"jobs": [...]}` без `tracks` | 🔧 (раньше список не разбирался совсем) |
| `POST /api/drop {url}` → `{job_id,id,state}` 202 / 400 | `drop.py` | 🔧 модель |
| `GET /api/drop/<id>` → job с `tracks` | `drop.py`, `library/drop/queue.py` | 🔧 состояния `queued/resolving/downloading/finished/error` (клиент ждал `running`), `total/done/counters`, трек `n/status/reason/detail` |

## TODO / не сделано

1. **Миксы** (`/plugins/mixes/`). В этом дереве сервера роут не зарегистрирован: `swingmusic.premium.api_routes`
   отсутствует, `mixes_api = None`. Клиентский код миксов я оставил как есть. Экран микса на таком
   сервере покажет ошибку загрузки. Нужен либо премиум-модуль на сервере, либо скрытие раздела.
2. **AutoMix** (`/automix/*`). На сервере роутов нет. Код клиента оставлен за флагом.
   Кроссфейды работают по времени, без анализа битов.
3. **Сторонние запросы, кроме лирики.** `ArtistAbout` по-прежнему берёт биографию артиста из Wikipedia
   напрямую (`URLSession.shared`, а в построении URL есть `!`). Это не сетевой слой сервера, и задачи
   про это не было, но для политики «без интернета» стоит перевести на сервер или убрать.
4. **Локализация частичная.** Переведены новые и затронутые экраны (сервер/логин, скан, загрузки,
   настройки), ошибки и подписи кнопок плеера. Остальной UI, как и раньше, содержит литералы на двух
   языках (часть сразу по-русски: вкладки, «Загрузки», «Папки»). SwiftUI-литералы переводятся
   автоматически, если добавить английский ключ в `ru.lproj` — это механическая работа. Файлы `.strings`
   генерируются из словаря в `scripts/gen_strings.py`.
5. **`.xcodeproj` в репозитории** не перегенерирован (здесь нет `xcodegen`). CI делает `xcodegen generate`,
   и новые файлы подхватываются из `project.yml` автоматически. Для локальной сборки из Xcode
   нужно сначала выполнить `xcodegen generate`.
6. **`/api/covers/<albumhash>`** (квадратные карточки с серверной заглушкой) клиент не использует, он берёт
   `/img/thumbnail/…`. Заголовок `X-Cover-Fallback` обрабатывается для обоих.
7. Промежуточные коммиты разнесены так, чтобы каждый по ссылкам между файлами собирался сам по себе
   (например, удаление lrclib попало в один коммит с переделкой `AppState`). Это не проверено компилятором.

## Допущения

- **Проверка доступности.** `GET /onboarding-data` — единственный JSON-роут без JWT (`check_auth_need` в
  `app_builder.py`). Сервером считается ответ 200 с полями `onboardingComplete`/`adminExists`. 404 или
  не-JSON → «это не сервер Swing Music».
- **422 как ошибка авторизации.** Такой ответ считается проблемой токена, только если тело — объект с `msg`
  про token/signature/jwt/header (формат flask-jwt-extended). Ошибки валидации flask-openapi3 — массив,
  они остаются обычной ошибкой запроса.
- **Refresh.** `POST /auth/refresh` вызывается с `Authorization: Bearer <refreshtoken>` (так описано в
  docstring сервера). Параллельные 401 используют один refresh. Если refresh не удался, токены стираются
  и приложение возвращается на экран входа.
- **Лирика.** Если `GET /api/lyrics/<trackhash>` ответил `synced: true`, но у строк нет `time`, текст
  показывается как несинхронный. Несинхронные строки распределяются по длительности трека, как это уже
  делал `parseLyrics`.
- **Скан.** Конец скана определяется так: был замечен `running`, или изменился `finished_at`, или прошло
  5 «тихих» опросов (скан быстрее интервала опроса). Ответ 409 на старте означает «скан уже идёт» и
  считается успешным стартом.
- **Восстановление позиции.** Позицию меньше 5 с и в последние 5 с трека не восстанавливаю: трек
  начинается сначала.
- **Self-signed TLS.** Поведение прежнее: доверие только для настроенного сервера и только по
  переключателю.

## Риски компиляции (проверить первыми при красном CI)

- `API` — `@unchecked Sendable` с `NSLock.withLock` и `Task`, созданной под замком (`refreshAccessToken`).
- `catch APIError.server(let code, _) where …` — у case есть метка `message:` и значение по умолчанию.
- SwiftUI iOS 17+: `navigationDestination(item:)`, `PasteButton`, `onChange(of:) { _, _ in }`,
  `TextField(text:prompt:label:)`.
- `switch` по `DropJob.State?` с кейсами `.queued…` и `nil` (`DropText.state`).
- `CoverFallback` — статический `var` под `NSLock` (Swift 5 mode, без `nonisolated(unsafe)`).

## Тесты (новые/изменённые, `SwingMusicTests`)

- `NetworkLayerTests`: тексты ошибок, 401/422, нормализация адреса, кандидаты http/https, `ServerProbe`,
  `refreshtoken`, стабильные query, URL потока (кодирование `/ & +`, порядок, без `/stream`/`/track`),
  размеры `/img/artist` и `/img/mix`.
- `ServerParityTests`: `POST /playlists/new`, параметры артиста, `listening` → карточки, `POST /album`
  с `listening: null`, `ScanStatus`/`ScanStart`.
- `ScanControllerTests`: полный цикл скана, ошибка на сервере, отказ старта, слишком быстрый скан.
- `ServerLyricsTests` (+ `ServerLyricsParsingTests`): мс → с, сортировка, plain-распределение,
  synced без времён, `not_found`, онлайн-источники выключены по умолчанию.
- `DropboxTests`: реальные формы job/track, `{"jobs": [...]}`, ответ POST, пересчёт counters, проверка ссылки.
- `AuthFlowTests`: QR сопряжения (формат веб-клиента, JSON, URL), потеря сессии → экран входа.
- `PlayerSystemTests`: правило `shouldResume`, позиция восстановления.
- `CoverFallbackTests`: заголовок, TTL «нет обложки».
- `LocalizationTests`: полнота ru и совпадение плейсхолдеров.
