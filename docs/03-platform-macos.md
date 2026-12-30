# 03. План реализации: macOS

## 1. Итог

| Параметр | Значение |
|---|---|
| Минимальная ОС | macOS 26 (решение D-04) |
| Дистрибуция | Образ DMG с подписью Developer ID и нотаризацией в GitHub Releases и на сайте (решения D-48, D-49, ADR-16); обновление — новой версией из релизов |
| Приложение | `macOSApp`: окно + `MenuBarExtra` + `Settings` (решение D-12). В App Sandbox со времени SP-10: вне своих контейнеров читает системные папки приложений и файлы, которые выбрал человек. Hardened Runtime включён |
| Расширение | `NetworkSystemExtension` — одно системное расширение с двумя провайдерами: `PacketTunnelProvider` и `TransparentProxyProvider` |
| Режим «Основной VPN» | `NETunnelProviderManager` → `PacketTunnelProvider` → движок профиля с интерфейсом `utun` |
| Режим «Выбранные приложения» | `NETransparentProxyManager` → `TransparentProxyProvider` → `TransparentProxyGroup` → сессия выбранного профиля |
| DNS выбранных приложений | `TransparentProxyProvider` перенаправляет запросы к порту 53 на DNS выбранного туннеля (решения D-09 и D-34) |

Почему системное расширение, а не app extension: по [TN3134](https://developer.apple.com/documentation/technotes/tn3134-network-extension-provider-deployment) app extension для packet tunnel и transparent proxy на macOS — «App Store only», а Developer ID допускает только system extension. Splitway выходит с подписью Developer ID (решение D-48, ADR-16), поэтому системное расширение — единственный вариант. Оно и так подходит лучше: работает в глобальном контексте, не завершается, когда пользователь выходит из системы, а доставка секретов (D-33), мастер одобрения и замена при обновлении под него проверены.

## 2. Состав бандла и entitlements

```
Splitway.app/
└── Contents/
    ├── MacOS/Splitway
    └── Library/SystemExtensions/
        └── com.facelessdiplomat.splitway.network-extension.systemextension
```

`Info.plist` системного расширения:

```
NetworkExtension
├── NEProviderClasses
│   ├── com.apple.networkextension.packet-tunnel → $(PRODUCT_MODULE_NAME).PacketTunnelProvider
│   └── com.apple.networkextension.app-proxy     → $(PRODUCT_MODULE_NAME).TransparentProxyProvider
└── NEMachServiceName → 8625S77CSU.com.facelessdiplomat.splitway.network-extension.$(CURRENT_PROJECT_VERSION)
NSSystemExtensionUsageDescription → описание для одобрения (без него sysextd не пропускает сетевое расширение)
SplitwayTeamIdentifier, SplitwayClientBundleIdentifier → требование к клиенту XPC доставки секретов
SplitwayAppGroupIdentifier → App Group для журнала
```

Приложение находит Mach-сервис расширения по ключу `SplitwayExtensionMachServiceName` своего `Info.plist`. В обоих именах — номер сборки, чтобы задание `launchd` обновлённого расширения не делило имя со старым ([SecretDelivery](features/SecretDelivery.md)).

| Entitlement | Приложение | Расширение |
|---|---|---|
| `com.apple.developer.system-extension.install` | да | — |
| `com.apple.developer.networking.networkextension` | `packet-tunnel-provider`, `app-proxy-provider` — так их ждут профили разработки. Подписи Developer ID нужны значения с суффиксом `-systemextension`: их подставляет сам Xcode, когда экспортирует архив способом `developer-id` (проверено 2026-11-03 на приложении и расширении) | то же |
| `com.apple.security.application-groups` | `8625S77CSU.com.facelessdiplomat.splitway` | то же |
| `keychain-access-groups` | `8625S77CSU.com.facelessdiplomat.splitway.shared` | то же |
| `com.apple.security.app-sandbox` | да, со времени SP-10 | да, сетевые расширения обязаны быть в песочнице |
| `com.apple.security.files.user-selected.read-write` | да: импорт, экспорт туннелей и журнала, «Добавить утилиту…» работают с файлами, которые выбрал человек | — |
| `com.apple.security.network.client`, `com.apple.security.network.server` | — | да: `network.client` — исходящие пакеты к серверу, `network.server` — `bind()` и приём пакетов на UDP-сокете wireguard-go, без него песочница отвечает `operation not permitted`. Те же права у сетевого расширения официального WireGuard. Зачем каждое право — в [SystemExtension](features/SystemExtension.md) |

У приложения и системного расширения есть `PrivacyInfo.xcprivacy` (в `Contents/Resources`): без отслеживания и сбора данных, с причинами для API, которые использует бинарник. На macOS Apple эти причины не проверяет, манифесты — для отчёта о приватности и на будущее ([security.md](security.md), раздел 6).

Архив выпуска подписывается автоматически профилем разработки, а экспорт способом `developer-id` переподписывает приложение и расширение сертификатом Developer ID с профилями Developer ID, которые Xcode создаёт сам (`-allowProvisioningUpdates`). Профиль разработки разрешает значения Network Extension только без суффикса `-systemextension`, поэтому в entitlements суффикса нет. Системное расширение активируется, только когда приложение лежит в `/Applications`.

## 3. Установка и обновление системного расширения (фича `SystemExtension`)

Состояния (доменная модель `SystemExtensionState`):

```
notInstalled → activationRequested → awaitingUserApproval → activated
                                     ↘ failed(reason)        ↘ requiresReboot
```

1. При первом включении туннеля приложение отправляет `OSSystemExtensionRequest.activationRequest`.
2. `requestNeedsUserApproval` → мастер показывает пошаговую инструкцию: «Системные настройки → Основные → Объекты входа и расширения → Сетевые расширения» и кнопку открытия нужного раздела.
3. `didFinishWithResult` (`.completed`) → сохраняется системная VPN-конфигурация, и система показывает запросы на добавление конфигураций VPN и прокси.
4. Обновление приложения: `actionForReplacingExtension` сравнивает `CFBundleVersion` и возвращает `.replace`. При повторном запуске прокси с тем же `activationID` расширение восстанавливает сохранённую группу.
5. Удаление: пункт «Удалить Splitway» в настройках останавливает оба слота, удаляет системные конфигурации, стирает секреты в Keychain приложения и в System Keychain расширения, выключает открытие при входе, удаляет данные и последним выполняет `deactivationRequest` (macOS спрашивает пароль администратора). Затем приложение предлагает переместить себя в корзину ([Settings](features/Settings.md)).

## 4. Режим «Основной VPN»

На Mac можно одновременно подключить один основной пакетный туннель и несколько профилей для выбранных приложений ([D-57, M10-03](features/ConcurrentProfiles.md)). При включении другого основного туннеля меняется только пакетный слот. Подключение и отключение профилей в прокси не меняют этот слот.

- `PacketTunnelProvider.startTunnel` читает id из `providerConfiguration`, загружает профиль (раздел 5), строит `TunnelNetworkPlan` и применяет `NEPacketTunnelNetworkSettings`. Для WireGuard используются маршруты из `AllowedIPs`. OpenVPN и Outline получают параметры сети при подготовке подключения ([TunnelProfiles](features/TunnelProfiles.md)).
- Дескриптор `utun` находится перебором открытых дескрипторов с проверкой `UTUN_OPT_IFNAME`. Для WireGuard используется `tc_fd_tunnel_start`, для подготовленного профиля — `tc_profile_attach`.
- Адреса пиров WireGuard разрешаются в Swift через `getaddrinfo` до передачи в Go. При смене сети (`NWPathMonitor`) выполняются повторное разрешение и `tc_tunnel_bump_sockets`.
- Сон и пробуждение (`sleep`/`wake` у `NEProvider`) — пересоздание сокетов после пробуждения.
- В WireGuard «Исключить локальные сети» — пересчёт `AllowedIPs` в домене (`PrivateNetworkExclusion`).
- Kill switch (`includeAllNetworks`) — в бэклоге: у этой опции много системных побочных эффектов.

## 5. Секреты в системном расширении

Системное расширение работает от root в глобальном контексте и **не видит** пользовательский Keychain приложения. Варианты:

| Вариант | Как | Плюсы | Минусы |
|---|---|---|---|
| A. `passwordReference` | Приложение кладёт конфиг в свой Keychain и передаёт persistent reference в протокол | Как в официальном клиенте | Не подтверждено, что ссылка доступна root-процессу системного расширения |
| **B. XPC + System Keychain (рекомендуется)** | Приложение по XPC (`NEMachServiceName`) передаёт конфиг расширению, расширение хранит его в System Keychain под своим ACL | Секреты никогда не лежат в открытом plist; работает без запущенного туннеля | Нужен XPC-протокол и проверка подписи клиента XPC (только наш Team ID) |
| C. `providerConfiguration` | Конфиг целиком в словаре протокола | Проще всего | Приватный ключ хранится в системных настройках NE в открытом виде |

По итогам спайка **SP-5** (тестовая ВМ, 2026-10-30) выбран вариант B (решение D-33): вариант A не работает (`-25291`, у root-расширения нет Keychain пользователя), вариант C хранит ключ открытым текстом в `/Library/Preferences/com.apple.networkextension.plist`, доступном всем пользователям. Подробности — в [SP-5](features/spikes/SP-5.md). Порт `TunnelSecretStore` в `TunnelLibrary` скрывает выбор. Ядро варианта B уже есть в фиче [SecretDelivery](features/SecretDelivery.md):

- в macOS-сборке приложения порт реализует `MirroredTunnelSecretStore` — своя копия в Keychain пользователя и зеркало в расширении через XPC-канал `ExtensionSecretChannel`;
- в расширении запросы разбирает `SecretDeliveryRequestHandler` поверх `SystemKeychainSecretStore`;
- перед установкой любого из двух слотов и перед `addProfile` контроллер доставляет секрет по id. В системные настройки и сообщения управления группой попадают только метаданные, без ключей и паролей.
- клиента XPC проверяет требование `ClientCodeRequirement`: только приложение нашей команды.

## 6. Режим «Выбранные приложения»

Для первого профиля приложение запускает прокси через `NETransparentProxyManager` с новым `activationID`. Остальные добавляются через `addProfile`. В `TransparentProxyGroup` у каждого профиля своя сессия, сеть, DNS и статистика. Удаление по id останавливает одну сессию. После удаления последнего профиля приложение останавливает слот прокси.

`FileProxyProfileStore` сохраняет в Application Support расширения список id и политик для текущей активации. При повторном запуске с тем же UUID расширение читает последний состав, даже если первый профиль уже удалён. Пустой сохранённый список предотвращает повторный запуск удалённого профиля. Подробнее в [TransparentProxy](features/TransparentProxy.md).

### 6.1. Поток обработки

```mermaid
sequenceDiagram
  participant App as Приложение пользователя
  participant OS as macOS (NE)
  participant TP as TransparentProxyProvider
  participant P as TransparentProxyGroup
  participant D as FlowRoutingDecider
  participant G as Сеть профиля
  App->>OS: TCP/UDP-поток
  OS->>TP: handleNewFlow / handleNewUDPFlow
  TP->>P: Определить приложение и выбрать профиль
  P->>D: Политика выбранного профиля и адрес назначения
  alt Нет профиля или решение direct
    TP-->>OS: false — действует системная маршрутизация
  else направление: туннель
    TP->>G: DialTCP / UDP (host из remoteHostname или IP)
    TP-->>OS: true + open(), далее двусторонняя ретрансляция
  else направление: блокировать
    TP-->>OS: true + закрытие потока с ошибкой
  end
```

Возврат `false` из `handleNewFlow` и `handleNewUDPFlow(_:initialRemoteFlowEndpoint:)` оставляет поток системе ([документация](https://developer.apple.com/documentation/networkextension/netransparentproxyprovider)). Если активен основной туннель, к потоку применяются его маршруты. Без него невыбранные приложения используют обычное системное подключение.

### 6.2. Сетевые настройки провайдера

- `TransparentProxyNetworkPlan.forApplicationProfiles` задаёт одно правило на все исходящие потоки. Из перехвата исключены loopback, link-local и multicast. Эти правила общие для всей группы и не меняются при добавлении профилей.
- Внутри прокси действуют сетевые правила конкретной сессии, включая исключения адресов её сервера. У WireGuard учитываются `AllowedIPs` и защита IPv6. Если туннель забирает весь публичный IPv4, но не весь глобальный IPv6, дополнительно учитывается `2000::/3` (D-30).
- DNS-настройки у transparent proxy игнорируются системой (раздел 6.5).

### 6.3. Определение приложения-источника (`SourceApplicationResolver`)

1. Источником служит процесс, от имени которого система передала поток. `ApplicationMatcher` сопоставляет его с выбором приложений по подписи и пути.
2. По `sourceAppAuditToken` вызов `SecCodeCopyGuestWithAttributes` находит код процесса для проверки Team ID и пути. Результат кэшируется по `(pid, pidversion)`. Если кода нет, используется непроверенный `flow.metaData.sourceAppSigningIdentifier`.
3. `ApplicationIdentity` выбранного приложения содержит: signing identifier главного бандла, Team ID, путь бандла и **signing identifiers всех вложенных бандлов** (`Contents/Frameworks/*.app`, `Contents/XPCServices/*.xpc`, `Contents/Helpers`, `Contents/Library/LoginItems`). Их собирает `ApplicationCatalog` при выборе приложения и пересобирает, если поменялась версия бандла. Так автоматически покрываются Chrome Helper и хелперы Electron-приложений.
4. CLI-утилиты сопоставляются по пути исполняемого файла и (если есть) по signing identifier, например `com.apple.curl`.
5. Защита от подмены: если у выбранного приложения есть Team ID, совпадения одного signing identifier недостаточно, Team ID процесса тоже должен совпасть. Identifier кода без Team ID учитывается, только если код подписан Apple (`anchor apple`); ad-hoc программа узнаётся лишь по пути.
6. Процесс, который запустило выбранное приложение — само или через свои процессы, — идёт вместе с ним (решение D-35). Резолвер поднимается по родителям процесса (`sysctl` `KERN_PROC_PID`) до launchd, не глубже 16 процессов, и проверяет каждого по правилам выше. Так в туннель попадают Claude Code, которого Claude запускает из `~/Library/Application Support` через свой `disclaimer`, и команды в выбранном Терминале. Процесс, который запустила launchd (служба XPC, приложение из Finder), относится к себе самому.
7. Группа выбирает точное совпадение с самим процессом, затем ближайшего выбранного предка. Приложение и расширение отклоняют пересечения списков по одинаковым или вложенным путям либо общим signing identifiers.

Документация Apple пишет, что метаданные потока есть только у per-app VPN-провайдеров, но на форумах их успешно используют и в transparent proxy ([тред](https://developer.apple.com/forums/thread/763912)). Это главный риск, его проверяет спайк **SP-2**, причём на конкретных приложениях: Safari, WebKit-приложения, Chrome, Firefox, Electron, `curl`, `nsurlsessiond`. Итог SP-2 в ВМ (2026-10-30): у всех проверенных приложений поток приходит с audit token и identifier самого приложения, в том числе потоки WebKit, `mDNSResponder` и `nsurlsessiond` ([SP-2](features/spikes/SP-2.md)). Фоновые загрузки — только пока приложение работает: после его выхода `nsurlsessiond` отправляет их от своего имени, и к ним применяется обычная системная маршрутизация (M4-19).

**Safari и WebKit.** Сеть WebKit работает в отдельном процессе `com.apple.WebKit.Networking`. Если система не атрибутирует такие потоки приложению-владельцу, Safari и приложения с `WKWebView` выбрать не получится. Тогда в каталоге они помечаются как «не поддерживается» с объяснением. Mullvad и vpnonly прямо называют это ограничением своих решений. Приватные API для обхода не используются (решение D-10).

### 6.4. Ретрансляция (`TCPFlowRelay`, `UDPFlowRelay`) — горячий путь

- **TCP**: `flow.open` → `tc_usernet_dial_tcp` → два насоса: `flow.readData` → `tc_connection_write`, а callback из Go → `flow.write`. Поддерживаются полузакрытие (half-close), ошибки и таймауты.
- **UDP**: для каждого потока — сокет в netstack. `readDatagrams` → отправка, входящие датаграммы → `writeDatagrams`. Закрытие по таймауту простоя. QUIC и HTTP/3 работают как обычный UDP.
- **Буферы**: пул буферов фиксированного размера, ограниченная очередь на поток, backpressure (не читать из flow, пока Go не принял предыдущий блок).
- **Потоки выполнения**: выделенная `DispatchQueue` на группу потоков, без блокировок на кооперативном пуле Swift Concurrency.
- Цель по скорости — по итогам спайка SP-3 ([итоги](features/spikes/SP-3.md)): не меньше 90 % скорости режима «Весь трафик» одним потоком и не больше 1,25 × его CPU на гигабайт. Она проверяется бенчмарком перед каждым релизом (`Scripts/check.sh --bench`).

### 6.5. DNS (решения D-09 и D-34)

- Запросы, которые `mDNSResponder` отправляет за приложение, приходят в transparent proxy UDP-потоками к порту 53 с audit token и signing identifier этого приложения, а `remoteHostname` у них — запрашиваемое имя (SP-2). Приложения со своим резолвером (Chrome, Electron) отправляют запросы сами, тоже от своего имени.
- У каждого профиля свой DNS. Для OpenVPN и Outline используется резолвер подготовленного подключения. Для WireGuard `DNSQueryRedirection` через `DNSUpstreamSelection` выбирает доступный в туннеле DNS из конфига, затем запасной `1.1.1.1`. Если туннель не обслуживает ни один из этих адресов, запрос сохраняет исходный адрес назначения. Ответ приходит приложению от исходного адреса.
- Общие правила охватывают порт 53 даже за пределами `AllowedIPs` конкретного профиля. Запросы невыбранных приложений прокси оставляет системе.
- При недоступном туннеле и `whenTunnelUnavailable = .block` выбранное приложение получает ответ `REFUSED` (`DNSRefusalResponseBuilder`), а при `.bypass` его запрос уходит к исходному резолверу.
- Если приложение подключается по имени (`URLSession`, Network.framework), у потока заполнен `remoteHostname`. Transparent proxy резолвит имя ещё раз **через туннель** и подключается к полученному адресу.
- Отдельного `NEDNSProxyProvider` нет (решение D-34). По SP-9 он видит те же приложения, а запросы выбранных приложений transparent proxy получает раньше него. Его падение оставляло бы всю систему без DNS примерно на минуту.
- Не покрыто: запросы к link-local резолверу (они входят в исключения правил прокси) и собственные запросы `mDNSResponder`, которые не отнести к приложению.

### 6.6. Поведение при недоступном туннеле и IPv6

- При `whenTunnelUnavailable = .block` прокси закрывает потоки выбранного приложения, если его туннель недоступен. При `.bypass` действует системная маршрутизация, включая активный основной туннель.
- У туннеля нет IPv6-адреса, а адресат — IPv6 внутри сетей туннеля (`AllowedIPs` и `2000::/3` по разделу 6.2) → `.block`. Приложение уйдёт на IPv4 (Happy Eyeballs), и утечки по IPv6 не будет.

### 6.7. Изменение выбора на лету

Команда `updateProfile` указывает id и политику профиля. Прокси проверяет конфликты, заменяет правила сопоставления и сохраняет новый состав группы. Действующие потоки продолжают работу. Для новых потоков применяется обновлённая политика.

### 6.8. Совместимость с другими прокси и VPN

Если в системе есть другой transparent proxy (корпоративный агент, другой VPN), порядок их работы не управляется ([тред](https://developer.apple.com/forums/thread/763912)), и атрибуция может ломаться. При старте приложение показывает предупреждение, если находит чужие активные VPN/прокси-конфигурации. Сессия прокси пишет в журнал предупреждение, если источник потока — системное расширение (исполняемый файл в `/Library/SystemExtensions/`): так выглядит трафик приложений, который пересылает другой прокси.

## 7. Каталог приложений (фича `ApplicationCatalog`)

- Источники: `/Applications`, `/Applications/Utilities`, `/System/Applications`, `/Applications/Setapp`, запущенные приложения (`NSWorkspace.runningApplications`). `~/Applications`, `/opt/homebrew/bin` и `/usr/local/bin` песочница не читает (SP-10): приложения и утилиты оттуда человек добавляет сам.
- Для каждого: отображаемое имя, иконка (`NSWorkspace.icon(forFile:)`), bundle ID, signing identifier и Team ID (`SecStaticCodeCreateWithPath` + `SecCodeCopySigningInformation`), вложенный код.
- Ручное добавление: drag & drop `.app` и выбор приложения или исполняемого файла кнопкой «Добавить утилиту…» (панель открытия); доступ к выбранному файлу открыт, пока собирается его идентичность.
- Сканирование асинхронное, с кэшем по пути и поколению `Info.plist` (`generationIdentifierKey`); иконки грузятся лениво.
- Приложения с пометками: «Apple-приложение — ограниченная поддержка», «Не подписано — сопоставление по пути».

## 8. Интерфейс

- В окне `NavigationSplitView` слева видны все профили и их состояния. Справа отображаются статистика выбранного профиля, режим маршрутизации и приложения.
- [Редактор](features/TunnelEditor.md) поддерживает форму и текст профиля, проверяет конфликты приложений при сохранении активного профиля.
- **Выбор приложений**: лист со списком, поиском, фильтрами («Выбранные», «Все», «CLI») и drag & drop.
- [Строка меню](features/MenuBar.md) показывает активные профили и отдельные переключатели. При выходе можно отключить все подключения или сохранить их.
- **Настройки**: запуск при входе (`SMAppService.mainApp`), удаление расширения, журнал.
- **Dock**: иконка видна, пока открыто окно, и скрывается после его закрытия (`NSApp.setActivationPolicy`, решение D-12).
- **Мастер первого запуска**: объяснение двух системных запросов (расширение и VPN/прокси-конфигурация) до того, как система их покажет.
- Горячие клавиши ([TunnelLibrary](features/TunnelLibrary.md)): ⌘N (новый туннель), ⌘O (импорт), ⇧⌘V (вставить из буфера), ⌘⏎ (подключить/отключить), ⌘E (изменить), ⌘D (дублировать), ⇧⌘E (экспорт), ⌘⌫ (удалить), ⌘F (поиск), ⌥⌘L (журнал), ⌘, (настройки). Esc закрывает листы, ⏎ подтверждает импорт. Окно не меньше 640 × 440 точек.

## 9. Сборка, подпись, выпуск

`Scripts/release.sh <версия> [--publish]` (M8-03):

1. `build-xcframework.sh` собирает `TunnelCore` для `macos-arm64` и `macos-x86_64`, а заодно срезы iOS для личной сборки на iPhone (D-53); в выпуск идут только срезы macOS.
2. Archive в Release с автоматической подписью разработки: App Sandbox у приложения и расширения (SP-10), Hardened Runtime, без get-task-allow. Версия — из аргумента, номер сборки — число коммитов.
3. Экспорт способом `developer-id`: Xcode переподписывает бандлы сертификатом Developer ID и подставляет значения Network Extension с суффиксом `-systemextension`; скрипт проверяет, что они есть у приложения и расширения.
4. Нотаризация приложения (`notarytool` с профилем связки ключей `splitway-notary`) и сшивание тикета, затем образ DMG с приложением и ссылкой на «Программы», подпись образа Developer ID, его нотаризация и сшивание. `spctl` проверяет приложение и образ, рядом пишется `Splitway.dmg.sha256`.
5. Образ подписывается ключом обновлений Sparkle, рядом пишется подписанная лента `appcast.xml` с заметками на английском и русском ([Updates](features/Updates.md)). С `--publish` — релиз `v<версия>` в GitHub Releases с `Splitway.dmg`, `appcast.xml`, контрольной суммой и описанием из `docs/releases/<версия>.md` на английском и русском; без описания скрипт отказывается публиковать ещё до сборки. Под описанием GitHub добавляет ссылку на изменения с прошлого релиза. Имя файла одинаково во всех релизах, поэтому ссылка `releases/latest/download/Splitway.dmg` всегда ведёт на последнюю версию (сайт, D-49).
6. Проверка установки DMG на чистой системе (ВМ): первый запуск без предупреждений Gatekeeper, одобрение расширения, подключение в обоих режимах (M8-03); обновление со старой версии и удаление — в [отложенных проверках](05-tasks/deferred-checks.md).

Подпись Developer ID показывает имя владельца аккаунта Apple Developer: его видно в сведениях о подписи приложения и образа.

## 10. Спайки и риски macOS

| ID | Что проверить | Критерий готовности | Что делаем при провале |
|---|---|---|---|
| SP-9 | `NEDNSProxyProvider`: видно ли в метаданных DNS-потока приложение-источник; работают ли все провайдеры в одном процессе (общий `usernet`); что происходит с DNS системы при сбое прокси | Таблица атрибуции для приложений из SP-2, подтверждён общий процесс | Итог в ВМ: DNS-прокси видит то же, что transparent proxy; выбран вариант без DNS-прокси (решение D-34, [SP-9](features/spikes/SP-9.md)) |
| SP-2 | Атрибуция потоков в transparent proxy: Safari, WKWebView, Chrome, Firefox, Electron, `curl`, `nsurlsessiond`; заполнение `remoteHostname`; поведение возврата `false` | Таблица «приложение → что видим в метаданных» в документе фичи | Итог в ВМ: поток приходит от имени приложения, которое его начало, даже когда сеть ведут WebKit, `mDNSResponder` или `nsurlsessiond`; помечать приложения неподдерживаемыми не нужно ([SP-2](features/spikes/SP-2.md)) |
| SP-3 | Скорость ретрансляции TCP через netstack | Замер скорости и задержки против режима «Весь трафик»; профиль CPU | Итог в ВМ: 70–90 % скорости «Весь трафик» одним потоком при 1,3–1,5 × CPU на гигабайт; буферы и насосы скорость не ограничивают, цель M4-16 — в [SP-3](features/spikes/SP-3.md) |
| SP-5 | Доставка секретов в системное расширение (варианты A/B/C) | Работающий вариант, ADR в документе фичи | Итог: вариант B — XPC и System Keychain (решение D-33), проверен в ВМ и на Mac владельца с включённым SIP ([SP-5](features/spikes/SP-5.md)) |
| SP-6 | UDP/QUIC через `handleNewUDPFlow` | HTTP/3 в Chrome и голосовой звонок в Discord через туннель | Итог: UDP выбранных приложений идёт через перехват — HTTP/3 Safari и URLSession в ВМ, звонок на Mac владельца; QUIC в Chrome при включённом прокси не работает из-за ядра, и Chrome открывает страницы по HTTP/2 ([SP-6](features/spikes/SP-6.md)) |
| SP-10 | Mac-приложение в App Sandbox: каталог приложений и утилит, подписи чужих приложений, импорт и экспорт, вход при запуске, установка расширения, XPC к расширению | Все функции Mac-версии работают в песочнице в ВМ; сборка из TestFlight ставит расширение и подключает туннель | Итог в ВМ: все функции работают в песочнице без временных исключений. Найдено и исправлено: требование к клиенту XPC не принимало подпись App Store, утилиту с Рабочего стола и приложения вне системных папок нельзя было добавить, «Move to Trash» не работает в песочнице (теперь «Show in Finder»), на Mac не было видно «Добавить утилиту…» и действий журнала ([SP-10](features/spikes/SP-10.md)). Ветку подписи App Store в требовании к клиенту XPC с выпуском через Developer ID убрала M8-03 |

Прочие риски: изменения поведения Network Extension в новых macOS (регресс-прогон на бета-версиях каждое лето); пользователь не одобрил расширение (мастер и понятный статус); конфликт с другими VPN (раздел 6.8); на пути с потерями TCP netstack отправляет медленнее TCP macOS; на Mac владельца отправка через прокси в пределах цели (M4-16).

## 11. Тестирование на macOS

- Тестовый туннель: готовый конфиг провайдера вне репозитория, путь в `SPLITWAY_TEST_TUNNEL_CONFIG` (см. `Scripts/test-tunnel/README.md`, решение D-29).
- Тесты утечек режима выбора приложений: `Scripts/leak-test-macos.sh` с утилитой RoutingProbe ([Scripts/RoutingProbe](../Scripts/RoutingProbe/README.md), M4-17), вручную перед каждым релизом.
- Тестовая ВМ macOS 26 (`Scripts/macos-vm.sh`, решение D-32): сборка разработки с одобренным один раз системным расширением и VPN-конфигурацией, чистое состояние диска между проверками. В ней же замеряется скорость и проверяются выводы спайков, а на настоящем Mac — только то, чего ВМ не может: сон, смена Wi-Fi и Ethernet, включённый SIP, macOS 27, звонки и приложения с учётной записью (решение D-36).
- `RoutingProbe` — маленькая подписанная CLI-утилита: печатает свой внешний IP, результат резолвинга и то, какой резолвер ответил на DNS-запрос. Её выбирают в туннеле и сравнивают с невыбранным `curl`. Основа автоматических тестов утечек.
- Ручная матрица: Safari, Chrome, Firefox, Telegram, Slack, Discord, `curl`, `ssh`, `git`; смена Wi-Fi ↔ Ethernet; сон и пробуждение; обновление приложения при активном туннеле.
