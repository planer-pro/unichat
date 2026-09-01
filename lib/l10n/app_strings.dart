/// UI language, chosen in Settings and persisted per install.
enum AppLanguage { english, russian }

/// All user-visible strings of the app for both languages. A single class
/// with `_ru` branches instead of two subclasses keeps every pair on one
/// line; parameterized members (plurals, dates) carry their locale rules
/// here too. Accessed as `ref.watch(configProvider).strings`.
class AppStrings {
  const AppStrings(this._lang);

  final AppLanguage _lang;
  bool get _ru => _lang == AppLanguage.russian;

  // ---- Chat screen ----
  String get settings => _ru ? 'Настройки' : 'Settings';
  String get settingsTooltip => _ru ? 'Настройки' : 'Settings';
  String get newChatTooltip => _ru
      ? 'Новый чат (текущий уйдёт в историю)'
      : 'New chat (archives the current one)';
  String get startConversation => _ru ? 'Начните беседу' : 'Start a conversation';
  String get sendToBegin => _ru
      ? 'Отправьте сообщение, чтобы начать'
      : 'Send a message to begin chatting';
  String get editingMessage =>
      _ru ? 'Редактирование сообщения…' : 'Editing message...';
  String get cancel => _ru ? 'Отмена' : 'Cancel';
  String get error => _ru ? 'Ошибка' : 'Error';
  String get ok => 'OK';
  String get copiedToClipboard =>
      _ru ? 'Скопировано в буфер обмена' : 'Copied to clipboard';

  // ---- Input field ----
  String get typeMessageHint => _ru
      ? 'Введите сообщение... (Enter — отправить, Shift+Enter — новая строка)'
      : 'Type a message... (Enter to send, Shift+Enter for new line)';
  String skippedFiles(String names) =>
      _ru ? 'Пропущено: $names' : 'Skipped: $names';
  String get clipboardImageUnsupported => _ru
      ? 'Вставка картинок из буфера недоступна (установите wl-clipboard или xclip)'
      : 'Clipboard image paste is unavailable (install wl-clipboard or xclip)';

  // ---- History drawer ----
  String get chatHistory => _ru ? 'История чатов' : 'Chat history';
  String get archivedAppearHere => _ru
      ? 'Архивные чаты появятся здесь'
      : 'Archived chats appear here';
  String savedChats(int count) {
    if (!_ru) return '$count saved ${count == 1 ? 'chat' : 'chats'}';
    final mod10 = count % 10;
    final mod100 = count % 100;
    final String word;
    if (mod10 == 1 && mod100 != 11) {
      word = 'сохранённый чат';
    } else if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) {
      word = 'сохранённых чата';
    } else {
      word = 'сохранённых чатов';
    }
    return '$count $word';
  }

  String get noSavedChats => _ru
      ? 'Пока нет сохранённых чатов.\nНажмите «+» на панели,\nчтобы заархивировать текущий чат.'
      : 'No saved chats yet.\nPress "+" in the toolbar to\narchive the current chat.';
  String get deleteTooltip => _ru ? 'Удалить' : 'Delete';
  String get clearHistory => _ru ? 'Очистить историю' : 'Clear history';
  String get clearHistoryTitle =>
      _ru ? 'Очистить всю историю чатов?' : 'Clear all chat history?';
  String get clearHistoryBody => _ru
      ? 'Все архивные чаты будут удалены.\nТекущий чат на экране останется.'
      : 'Every archived chat will be deleted. The chat currently on screen '
          'stays.';
  String get deleteAll => _ru ? 'Удалить все' : 'Delete all';

  List<String> get _months => _ru
      ? const [
          'янв', 'фев', 'мар', 'апр', 'мая', 'июн',
          'июл', 'авг', 'сен', 'окт', 'ноя', 'дек',
        ]
      : const [
          'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
          'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
        ];

  /// Drawer/list date: "Jan 5, 14:30" / "5 янв, 14:30".
  String chatDate(DateTime date) {
    final hh = date.hour.toString().padLeft(2, '0');
    final mm = date.minute.toString().padLeft(2, '0');
    final month = _months[date.month - 1];
    return _ru
        ? '${date.day} $month, $hh:$mm'
        : '$month ${date.day}, $hh:$mm';
  }

  // ---- Message bubble ----
  String get justNow => _ru ? 'Только что' : 'Just now';
  String minutesAgo(int n) => _ru ? '$n мин назад' : '${n}m ago';
  String hoursAgo(int n) => _ru ? '$n ч назад' : '${n}h ago';
  String get copy => _ru ? 'Копировать' : 'Copy';
  String get edit => _ru ? 'Изменить' : 'Edit';
  String get copied => _ru ? 'Скопировано' : 'Copied';

  // ---- Edit dialog ----
  String get editMessageTitle =>
      _ru ? 'Редактирование сообщения' : 'Edit Message';
  String get editMessageHint => _ru ? 'Измените сообщение...' : 'Edit your message...';
  String get save => _ru ? 'Сохранить' : 'Save';

  // ---- Settings ----
  String get provider => _ru ? 'Провайдер' : 'Provider';
  String get language => _ru ? 'Язык' : 'Language';
  String get model => _ru ? 'Модель' : 'Model';
  String get currentModel => _ru ? 'Текущая модель' : 'Current model';
  String get appearance => _ru ? 'Оформление' : 'Appearance';
  String get about => _ru ? 'О программе' : 'About';
  String get version => _ru ? 'Версия' : 'Version';
  String get apiKeyLabel => _ru ? 'API-ключ' : 'API key';
  String keySetFor(String label) =>
      _ru ? 'задан для $label' : 'set for $label';
  String get keyNotSet => _ru ? 'не задан' : 'not set';
  String get messageTextSize =>
      _ru ? 'Размер текста сообщений' : 'Message text size';
  String get codeTextSize => _ru ? 'Размер текста кода' : 'Code text size';

  String providerKeyField(String label) =>
      _ru ? 'API-ключ $label' : '$label API key';
  String get keyFieldHint => _ru
      ? 'Вставьте ключ этого провайдера'
      : 'Paste the key for this provider';
  String get showKey => _ru ? 'Показать ключ' : 'Show key';
  String get hideKey => _ru ? 'Скрыть ключ' : 'Hide key';
  String get checkingKey => _ru ? 'Проверка ключа…' : 'Checking key…';
  String get keyWorks => _ru ? 'Ключ работает' : 'Key works';
  String keyRejected(String label) =>
      _ru ? '$label отклонил этот ключ' : '$label rejected this key';
  String keyBadFormat(String label) => _ru
      ? 'Это не похоже на ключ $label'
      : 'This does not look like a $label key';
  String keyNetworkError(String label) => _ru
      ? 'Не удалось связаться с $label для проверки ключа'
      : 'Could not reach $label to check the key';
  String keyNotSetFor(String label) =>
      _ru ? 'Ключ для $label не задан' : 'Key for $label is not set';
  String get saveKey => _ru ? 'Сохранить ключ' : 'Save key';
  String get deleteKey => _ru ? 'Удалить ключ' : 'Delete key';
  String keySaved(String label) =>
      _ru ? 'Ключ $label сохранён' : '$label key saved';
  String keyDeleted(String label) =>
      _ru ? 'Ключ $label удалён' : '$label key deleted';
  String get refreshModelList =>
      _ru ? 'Обновить список моделей' : 'Refresh model list';
  String get updatedJustNow => _ru ? 'Обновлено только что' : 'Updated just now';
  String get cachedList => _ru ? 'Кэшированный список' : 'Cached list';
  String get cachedJustNow => _ru ? 'Кэш · только что' : 'Cached · just now';
  String cachedHoursAgo(int hours) =>
      _ru ? 'Кэш · $hours ч назад' : 'Cached · $hours h ago';
  String get builtinListOffline => _ru ? 'Встроенный список (офлайн)' : 'Built-in list (offline)';

  // ---- Model picker ----
  String selectModel(String label) =>
      _ru ? 'Выбор модели · $label' : 'Select model · $label';
  String get refreshList => _ru ? 'Обновить список' : 'Refresh list';
  String searchModels(int count) => _ru
      ? 'Поиск среди $count моделей...'
      : 'Search $count models...';
  String noModelsMatch(String query) => _ru
      ? 'Модели по запросу «$query» не найдены'
      : 'No models match "$query"';
  String contextK(int k) => _ru ? '$k тыс. контекста' : '$k context';
  String get liveList => _ru ? 'Актуальный список от провайдера' : 'Live list from the provider';
  String get cachedListOffline => _ru ? 'Кэшированный список (офлайн)' : 'Cached list (offline)';
  String get fallbackListOffline => _ru ? 'Встроенный список (офлайн)' : 'Built-in fallback list (offline)';
}
