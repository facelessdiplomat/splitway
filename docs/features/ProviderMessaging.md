# ProviderMessaging

| | |
|---|---|
| Статус | реализованы сообщения пакетного туннеля и группы профилей прокси |
| Платформы | macOS; iOS — личная сборка (D-53) |
| Задачи | M2-07, M2-10 (конфигурация слота, причины остановки), M3-03 (ограничение ожидания ответа), M5-07 (обработчик в контексте провайдера), [M10-03](ConcurrentProfiles.md) (D-57) |
| Таргеты | `ProviderMessaging`, `ProviderMessagingInfrastructure` |

## Назначение

Контракт между приложением и расширением:

- сообщения `sendProviderMessage` / `handleAppMessage`;
- содержимое `providerConfiguration` системного слота;
- коды причины, по которой туннель остановился.

После обновления приложения может ещё работать старое расширение, поэтому у всего контракта есть версия.

## Зависимости

| Тип | Что | Зачем |
|---|---|---|
| Фичи проекта | `TunnelEngine`, `AppRouting`, `TunnelLibrary` | статистика, политика, id туннеля |
| Системные фреймворки | Foundation, NetworkExtension (адаптер) | JSON, `NSError`; `NETunnelProviderSession` |
| Сторонние библиотеки | нет | |

## Принцип работы

- **Конверт.** Сообщения и конфигурация слота упаковываются в `{ "protocolVersion": N, "payload": … }` общим `VersionedEnvelopeCoder`. Он сначала читает версию: чужая версия даёт явную ошибку, а не неверно прочитанные данные.
- **Общие сообщения.** `healthCheck` проверяет работу провайдера. Для пакетного туннеля и прокси с одним профилем доступны `runtimeStatistics` и `applyRoutingPolicy(policy:)`. Успешные ответы — `health(isTunnelRunning:)`, `runtimeStatistics(statistics:)` и `routingPolicyApplied`.
- **Группа профилей на Mac.** Прозрачный прокси принимает `activeProfiles`, `addProfile`, `removeProfile` и `updateProfile`. При успехе возвращает `profiles` с текущим составом группы и политиками. Для удаления и `profileStatistics` достаточно id профиля. Пакетный провайдер отклоняет команды группы.
- **Ошибки.** В ответе `failure(reason:)` причина `applicationConflict` означает пересечение выбранных приложений. При отказе загрузить профиль или принять его параметры возможен ответ `configurationRejected`.
- **Сторона расширения.** `ProviderMessageDispatcher` превращает любые байты в ответ. Чужую версию он отвечает `failure(.unsupportedProtocolVersion)`, мусор — `failure(.malformedRequest)`, и обработчик при этом не вызывается. Диспетчер обобщён по обработчику, а `ProviderMessageHandler.handle` — `nonisolated(nonsending)`: оба выполняются в контексте `handleAppMessage` провайдера. Поэтому обработчик может держать зависимости, которые не `Sendable`, например сам провайдер для `setTunnelNetworkSettings` ([PacketTunnel](PacketTunnel.md)). Диспетчер `Sendable`, если `Sendable` его обработчик: прозрачный прокси хранит его в своей композиции.
- **Сторона приложения.** `TunnelProviderSessionMessenger` (actor над `NETunnelProviderSession`) кодирует запрос и декодирует ответ. Чужая версия ответа становится `incompatibleExtension(protocolVersion:)`. Срок ожидания ответа на `addProfile` составляет 30 с, на остальные запросы — 3 с. По истечении срока запрос завершается `noResponse`. `PendingProviderReply` пропускает только первый исход: ответ расширения или истечение срока.
- **Слот.** `TunnelProviderConfigurationCodec` хранит в `providerConfiguration` под ключом `SplitwayTunnel` id туннеля, снимок политики и необязательный `activationID`. В слоте прокси этот UUID связывает новую активацию с сохранённым в расширении составом группы. В списке участников `activationID` отсутствует. Тексты профилей и ключи передаются отдельно через [SecretDelivery](SecretDelivery.md).
- **Причина остановки.** `TunnelStopReason` — код `NSError` в домене `Splitway.TunnelStop`. Расширение передаёт его в `cancelTunnelWithError`, а приложение читает через `fetchLastDisconnectError`.

## Публичный API

`ProviderRequest`, `ProviderResponse`, `ProviderFailure`, `ProviderMessageCodec`, `ProviderMessageCodingError`, `ProviderMessageDispatcher`, `ProviderMessageHandler`, `ProviderMessenger`, `ProviderMessagingError`, `TunnelProviderConfiguration`, `TunnelProviderConfigurationCodec`, `TunnelProviderConfigurationError`, `TunnelStopReason`; адаптер `TunnelProviderSessionMessenger`.

## Решения

- Версия есть в обоих направлениях: старое расширение должно уметь сказать «я старое».
- `RuntimeStatistics` кодируется с ключами пиров в base64.
- Запрос состава возвращает только подтверждённые изменения. При потере ответа на изменение приложение может повторно запросить `activeProfiles`.

## Спорные решения

| Решение | Альтернативы | Почему так | Когда пересмотреть |
|---|---|---|---|
| Синтезированный `Codable` перечислений в JSON | Свои ключи и ручное кодирование | Короче и проверено round-trip тестами; оба конца собираются из одного кода | При первом несовместимом изменении сообщений — тогда растёт `protocolVersion` |
| Конфигурация слота использует тот же конверт с ключом `protocolVersion` | Отдельный формат с `schemaVersion` | Один механизм версий для всего контракта приложения и расширения | Нет |
| Причина остановки передаётся числом в `NSError` | Файл в App Group; сообщение перед остановкой | `cancelTunnelWithError` и `fetchLastDisconnectError` — штатный канал системы, работает и после завершения процесса расширения | Нет |
| `TunnelProviderSessionMessenger` — actor | Структура с `@unchecked Sendable` | `NETunnelProviderSession` не `Sendable`; actor получает её через `sending` | Если Apple пометит сессию как `Sendable` |
| Обработчик сообщений не обязан быть `Sendable` и выполняется в контексте вызывающего | Обработчик `Sendable`, а провайдер — за `@unchecked Sendable` | Пакетному туннелю нужен `setTunnelNetworkSettings` провайдера, а `NEPacketTunnelProvider` не `Sendable`. В контексте `handleAppMessage` провайдер никуда не передаётся | Если Apple пометит провайдер как `Sendable` |
| Для `addProfile` ответ ждём до 30 с | Общий срок в 3 с | Добавление включает подключение к VPN-серверу. Остальные сообщения, в том числе опрос статистики, остаются короткими | При изменении сроков подключения движков |

## Отступления от правил разработки

Нет.

## Ограничения и известные проблемы

- `sendProviderMessage` не поддерживает отмену. После истечения срока ожидания расширение ещё может завершить операцию.
- Поддерживается только точное совпадение версий.

## Тесты

- `ProviderMessagingTests` проверяют кодирование и декодирование запросов и ответов, команд группы, конфигураций с `activationID` и без него, ошибки версий, повреждённые данные, диспетчер и `TunnelStopReason` через `NSError`.
- `ProviderMessagingInfrastructureTests` проверяют выбор срока ожидания и приём только первого результата в `PendingProviderReply`.

## История изменений

| Дата | Изменение | Задача |
|---|---|---|
| 2026-10-29 | Протокол сообщений, диспетчер, адаптер приложения | M2-07 |
| 2026-10-29 | Конфигурация слота, причины остановки, общий конверт | M2-10 |
| 2026-10-29 | Срок ожидания ответа расширения | M3-03 |
| 2026-11-01 | Диспетчер обобщён по обработчику, обработчик выполняется в контексте провайдера | M5-07 |
| 2026-12-30 | Команды группы прокси, статистика профиля и идентификатор активации | M10-03 |
