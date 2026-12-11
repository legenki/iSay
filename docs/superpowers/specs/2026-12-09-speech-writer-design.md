# Спичрайтер на Foundation Models — дизайн

Дата: 2026-12-09
Статус: на проверке у пользователя

## Контекст

iSay — нативная macOS-оболочка для системных голосов (`AVSpeechSynthesizer`) с режимами Voices (чтение вслух с подсветкой слов, экспорт аудио) и Teleprompter (черновики, суфлёр, пульт с телефона). Языки голосов в интерфейсе: английский (США), испанский (Испания), итальянский.

Apple Foundation Models (FM) — встроенная в систему языковая модель: работает на устройстве, офлайн, бесплатно, поддерживает EN/ES/IT. Доступна с macOS 26 при включённом Apple Intelligence; контекст небольшой.

Использование FM в iSay разбито на четыре отдельных проекта, каждый со своим spec → plan → реализацией:

1. **Спичрайтер** — этот документ. Закладывает общий слой работы с FM.
2. Режиссёр (радиоспектакль): роли, языки, эмоции → разные голоса, паузы, высота; персонажи говорят по очереди. Потребует конвейера чтения по сегментам.
3. Говорящие персонажи: чат с пиксельными аватарами их голосами.
4. Тренер репетиций в суфлёре: тезисы-карточки, вопросы из зала.

## Цель

Помочь подготовить текст к чтению вслух — голосом приложения или самим пользователем в суфлёре. Четыре действия:

| Действие | Что делает | Чем |
|---|---|---|
| **Rewrite for Listening** | Короткие фразы, без скобок, ссылок и сносок, разговорные обороты; смысл и язык не меняются | FM |
| **Fit to Time…** | Сократить или расширить до заданной длительности при текущей скорости (wpm) | FM + подсчёт приложением |
| **Spell Out for Voice** | Числа, даты, время, проценты, валюты, единицы — словами на языке голоса; затем сокращения и символы | Правила + FM (если доступна) |
| **Translate To ▸** English / Spanish / Italian | Перевести и переключить голос на носителя языка | Apple Translation |

Не входит: стилистика тона («формальнее/дружелюбнее»), генерация текста с нуля, облачные модели.

## Интерфейс

### Точки входа
- Кнопка **Writer** (значок `sparkles`) с выпадающим меню из четырёх действий:
  - Voices — в нижней строке редактора рядом с Paste / Open File… / Clear;
  - Teleprompter — в шапке черновика рядом со счётчиками.
- Подменю **Edit ▸ Speech Writer** с теми же пунктами (там, где в macOS живут Writing Tools). Подменю работает через существующий `AppActions` (focused scene value).
- Область действия: выделенный фрагмент, если он есть, иначе весь текст. Редактор отдаёт выделение через `TextSelection` (SwiftUI, macOS 15+); на macOS 14 (где доступен только Spell Out) действие всегда применяется ко всему тексту.

### Fit to Time…
Поповер: поле длительности `м:сс` со степпером (шаг 5 с), строка «Now ≈ 0:58 at 190 wpm → 0:45». Значение по умолчанию — текущая длительность, округлённая вниз до 15 с (минимум 0:15). Кнопка **Fit** запускает действие.

### Окно предпросмотра (sheet)
- Две колонки **Before / After**. В After добавленные слова подсвечены цветом режима (`ModeTheme.accent`, фон 18%), в Before удалённые — зачёркнуты и приглушены.
- After заполняется потоком по мере генерации; пока идёт работа — `PixelProgressBar` (по кускам текста) и подпись «Writing… 2 of 5».
- Строка итогов: `142 → 109 words · 0:45 → 0:34 at 190 wpm`; для Fit to Time — ещё «target 0:35».
- Кнопки: **Listen** (прочитать After выбранным голосом, повторное нажатие — стоп), **Cancel** (Esc), **Try Again**, **As New Draft** (только Teleprompter), **Replace** (основная, ↩). Пока идёт генерация, активны только Cancel и Listen-стоп.
- Replace отменяется ⌘Z одним шагом с именем действия («Undo Rewrite for Listening»).

### Перевод и голос
После Replace у перевода голос переключается: тот же персонаж на целевом языке, если он есть (Eddy, Flo, Grandma и др. есть в EN/ES/IT); иначе лучший голос языка по существующему правилу (`quality`, затем имя). Если целевой язык выключен в Settings ▸ Languages, он включается автоматически. В Teleprompter голос меняется так же (`speech.selectedVoiceID`).

### Когда FM недоступна
Проверяется `SystemLanguageModel.default.availability` (и `#available(macOS 26, *)`).
- Rewrite и Fit to Time — неактивны, в подсказке причина: «Requires Apple Intelligence (macOS 26 or later)» / «Turn on Apple Intelligence in System Settings» / «Apple Intelligence is still getting ready».
- Spell Out — работает только правилами (числа, даты, единицы); в итогах пометка «Abbreviations need Apple Intelligence».
- Translate — работает на macOS 15+ независимо от FM; на macOS 14 неактивен.

## Архитектура

Новая папка `iSay/Writer/`. Каждый компонент — одна задача, тестируется отдельно.

### `WriterAction`
```swift
enum WriterAction: Equatable {
    case rewriteForListening
    case fitToTime(seconds: Int)
    case spellOut
    case translate(to: Locale.Language)
}
```

### `TextModel` (протокол над моделью)
```swift
protocol TextModel: Sendable {
    var availability: TextModelAvailability { get }   // .available / .unavailable(reason)
    var contextTokens: Int { get }                    // размер контекста модели
    func prewarm()
    func stream(instructions: String, prompt: String) -> AsyncThrowingStream<String, Error> // накопленный текст
}
```
- `FoundationModelsTextModel` — реализация на `LanguageModelSession` (`@available(macOS 26, *)`), новая сессия на каждый кусок (куски независимы, контекст не копится). `contextTokens` = `contextSize` на macOS 27+, иначе 4096.
- `FakeTextModel` — в тестах: заданные ответы, ошибки, задержки.
- Ошибки FM приводятся к `WriterError` (см. ниже).

### `Chunker`
Делит текст по абзацам (пустая строка), а слишком длинный абзац — по предложениям (`NLTokenizer(.sentence)`). Бюджет куска: `contextTokens / 3` токенов (оценка: символы / 4), чтобы поместились инструкции, вход и выход. Разделители между кусками сохраняются как были.

### `SpokenFormatter` (без модели)
`func spellOut(_ text: String, language: Locale.Language) -> String`
- Целые и дробные числа, порядковые (1st/1º/1°), проценты, валюты ($, €), время (14:30), даты (ISO и местный формат), единицы (km, m, cm, kg, g, l, ml, °C, °F, km/h, mph) — словами через `NumberFormatter(.spellOut / .spellOutOrdinal)` и таблицы слов единиц для en/es/it с родом и числом где нужно.
- Не трогает: числа внутри слов и идентификаторов (`A4`, `iOS 26`, номера версий `2.1.3`), URL, адреса e-mail.
- Если FM доступна, затем проход моделью с инструкцией «раскрой только сокращения и символы (`e.g.`, `Dr.`, `&`, `/`), ничего больше не меняй».

### `Translator`
Обёртка над `Translation` (macOS 15+): проверка `LanguageAvailability` для пары (исходный язык определяется `NLLanguageRecognizer`), перевод по кускам `Chunker`. Если пара не скачана — системный диалог загрузки (через `.translationTask` в окне предпросмотра). Если исходный язык = целевому — действие сразу сообщает «Already in Italian».

### `VoiceMatcher`
`func voice(for current: VoiceInfo?, language: Locale.Language, in voices: [VoiceInfo]) -> VoiceInfo?` — тот же `name` на целевом языке, иначе лучший голос языка.

### `TextDiff`
Сравнение по словам (токены с пробелами) через `CollectionDifference`; выдаёт диапазоны вставок для After и удалений для Before.

### `SpeechWriter` (`@Observable @MainActor`)
Дирижёр одной задачи:
```swift
func start(_ action: WriterAction, text: String, range: Range<String.Index>?, voice: VoiceInfo?, wpm: Double)
func cancel()
var job: WriterJob?   // phase (.working(chunk, of) / .done / .failed(WriterError)), original, result, stats
```
- Отмена задачи — при Cancel, закрытии окна, повторном старте.
- Результат подставляется обратно только в выделенный диапазон (если он был).

### Fit to Time — алгоритм
1. Целевое число слов `target = seconds / 60 × wpm` (подсчёт слов — существующий `TextStats`).
2. Каждый кусок получает цель пропорционально своей доле слов.
3. После генерации приложение считает фактические слова. Если отклонение > 10% — повтор с поправкой («Your version has 140 words, it must have about 110»). Не больше 2 повторов на кусок; затем принимается лучший вариант.
4. В итогах — фактическая длительность.

### Инструкции модели
- Общие: отвечай только итоговым текстом, без пояснений и кавычек; сохраняй язык входа, имена, числа и факты; не добавляй новых утверждений.
- Rewrite for Listening: предложения до ~20 слов, без скобок, URL, сносок, маркеров списков (превращать в фразы), без аббревиатур, которые трудно произнести.
- Fit to Time: «перепиши примерно в N слов», сокращая второстепенное или раскрывая уже сказанное (без новых фактов).

### Замена и отмена
- Voices: существующий `replaceText(_:action:)` (уже отменяемый) — расширяется до замены диапазона.
- Teleprompter: новый `DraftStore.replaceText(id:range:with:undoManager:actionName:)` с регистрацией отмены (сейчас программная правка черновика в ⌘Z не попадает).
- As New Draft: `DraftStore.add(text:)`, новый черновик выделяется.

## Ошибки

`WriterError` с понятным текстом в окне предпросмотра (Try Again остаётся):

| Причина | Сообщение |
|---|---|
| guardrail / refusal | The model declined to rewrite this text. |
| неподдерживаемый язык | Speech Writer supports English, Spanish and Italian. |
| превышен контекст | автоматически: кусок делится пополам и повторяется (до 2 раз), затем ошибка «This passage is too long to process.» |
| rate limited / timeout | Apple Intelligence is busy. Try again in a moment. |
| FM стала недоступна | причина из `availability` |
| перевод: пара не скачана и загрузка отменена | The language pack for Italian isn't installed. |

## Тестирование

Модульные (без Apple Intelligence):
- `Chunker`: границы абзацев, длинный абзац по предложениям, сохранение разделителей, бюджет.
- `SpokenFormatter`: таблица примеров для en/es/it (числа, дроби, %, валюты, время, даты, единицы, род/число), и что не трогается (`iOS 26`, `2.1.3`, URL).
- `TextDiff`: вставки, удаления, замены, пустые тексты.
- Fit to Time с `FakeTextModel`: попадание с первой попытки, промах → повтор с поправкой, сдача после 2 повторов с лучшим вариантом, распределение цели по кускам.
- `SpeechWriter`: замена только выделенного диапазона, отмена, ошибка → `.failed`.
- `VoiceMatcher`: тот же персонаж, запасной голос, отсутствие голосов языка.
- `DraftStore.replaceText`: отмена восстанавливает текст.

Интеграционный (пропускается, если FM недоступна): Rewrite короткого английского текста возвращает непустой текст на английском.

Вживую: кнопка и меню в обоих режимах, поповер Fit to Time, поток в окне предпросмотра, Listen, Replace + ⌘Z, As New Draft, перевод со сменой голоса, неактивное состояние без Apple Intelligence.

## Требования к платформе
- Минимальная версия приложения остаётся macOS 14.
- FM-действия: `#available(macOS 26, *)` + доступность модели.
- Translate и выделение в редакторе: macOS 15+.
