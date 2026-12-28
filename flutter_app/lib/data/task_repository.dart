import '../models/json.dart';
import '../models/task.dart';
import '../core/local_store.dart';
import '../core/organizer.dart';
import 'local_first_repository.dart';

/// Задачи на выбранный день.
///
/// Кэш ведётся отдельно на каждую дату: открывая вчерашний день, ты видишь
/// его сразу, без ожидания сети.
class TaskRepository extends LocalFirstRepository {
  TaskRepository({required super.api, required super.session});

  DateTime _day = DateTime.now();
  DateTime get day => _day;

  List<TaskItem> _tasks = [];
  List<TaskItem> get tasks => List.unmodifiable(_tasks);

  List<TaskItem> get pending => _tasks.where((t) => !t.isDone && !t.isCancelled).toList();
  List<TaskItem> get done => _tasks.where((t) => t.isDone).toList();

  String get _dateStr => ymd(_day);
  String get _key => cacheKey('tasks::$_dateStr');

  Future<void> load({bool forceRefresh = false}) async {
    _tasks = readCache(_key).map(TaskItem.fromJson).toList();
    notifyListeners();
    if (forceRefresh || isStale(_key)) await refresh();
  }

  Future<void> refresh() => syncPeriod(() => _key, (key) async {
    final data = await api.get('/tasks', query: {'date': _dateStr});
    if (_key != key) return;
    await writeCache(key, (data as List?) ?? const [], fromServer: true);
    if (_key == key) _tasks = readCache(key).map(TaskItem.fromJson).toList();
  });

  Future<void> setDay(DateTime value) async {
    final normalized = DateTime(value.year, value.month, value.day);
    if (ymd(normalized) == _dateStr) return;
    _day = normalized;
    await load();
  }

  Future<void> _save() => writeCache(_key, _tasks.map((t) => t.toJson()).toList());

  Future<void> add(String title, {String? timeStr, String? tag, String priority = 'normal', String? recurrence}) async {
    final title0 = title.trim();
    if (title0.isEmpty) return;

    // Настоящий id придёт от сервера, но задача должна появиться сразу.
    final temp = TaskItem(
      id: LocalFirstRepository.nextTempId(),
      title: title0,
      date: _dateStr,
      timeStr: timeStr,
      tag: tag,
      priority: priority,
      recurrence: recurrence,
      doneToday: recurrence != null ? false : null,
    );
    _tasks = [..._tasks, temp];
    notifyListeners();
    await _save();

    final created = await push(
      () => api.post(
        '/tasks',
        body: {
          'title': title0,
          'date': temp.date,
          'time_str': ?timeStr,
          'tag': ?tag,
          'priority': priority,
          'recurrence': ?recurrence,
        },
      ),
    );

    if (created is Map) {
      final real = TaskItem.fromJson(Map<String, dynamic>.from(created));
      _tasks = _tasks.map((t) => t.id == temp.id ? real : t).toList();
      notifyListeners();
      await _save();
    }
  }

  Future<int?> addLinked(String title, DateTime day) async {
    if (title.trim().isEmpty || session.userId == null) return null;
    final owner = session.userId, date = ymd(day);
    final result = await push(
      () => api.post('/tasks', body: {'title': title.trim(), 'date': date}, queueOnFailure: false),
    );
    if (owner != session.userId || result is! Map || result['id'] is! int) return null;
    await LocalStore.invalidate(owner!, {'tasks'});
    if (_dateStr == date) await refresh();
    return result['id'] as int;
  }

  Future<bool> move(TaskItem task, DateTime target) async {
    final owner = session.userId, source = _dateStr, to = ymd(target);
    if (owner == null || source == to || LocalFirstRepository.isTemp(task.id) || !_tasks.any((t) => t.id == task.id)) {
      return false;
    }
    final result = await push(
      () => api.post('/tasks/${task.id}/move', query: {'original_day': source, 'new_day': to}, queueOnFailure: false),
      ignoreConflict: false,
    );
    if (session.userId != owner || result is! Map || result['id'] is! int) return false;
    await LocalStore.invalidate(owner, {'tasks'});
    if (session.userId != owner) return false;
    if (Organizer.data.containsKey('task-link-${task.id}')) {
      await Organizer.set('task-link-${task.id}', {'title': task.title, 'date': to});
    }
    if (source == _dateStr) {
      _tasks = _tasks.where((t) => t.id != task.id).toList();
      notifyListeners();
      await _save();
    }
    await refresh();
    return true;
  }

  Future<void> toggleDone(TaskItem task) async {
    final nowDone = !task.isDone;
    final date = _dateStr;

    _tasks = _tasks
        .map(
          (t) => t.id != task.id
              ? t
              : (t.isRecurring ? t.copyWith(doneToday: nowDone) : t.copyWith(status: nowDone ? 'done' : 'todo')),
        )
        .toList();
    notifyListeners();
    await _save();

    // Задача, ещё не доехавшая до сервера, своего id не имеет — отметку
    // отправим после того, как она создастся и обновится список.
    if (LocalFirstRepository.isTemp(task.id)) return;

    if (task.isRecurring) {
      // У повторяющейся задачи отметка привязана к конкретному дню.
      await push(
        () => nowDone
            ? api.post('/tasks/${task.id}/complete', query: {'date': date})
            : api.delete('/tasks/${task.id}/complete', query: {'date': date}),
      );
    } else {
      await push(() => api.patch('/tasks/${task.id}', body: {'status': nowDone ? 'done' : 'todo'}));
    }
  }

  Future<void> rename(TaskItem task, String title) async {
    final title0 = title.trim();
    if (title0.isEmpty || title0 == task.title) return;
    _tasks = _tasks.map((t) => t.id == task.id ? t.copyWith(title: title0) : t).toList();
    notifyListeners();
    await _save();

    if (LocalFirstRepository.isTemp(task.id)) return;
    await push(() => api.patch('/tasks/${task.id}', body: {'title': title0}));
  }

  /// Перенести задачу в рабочие или обратно в личные.
  /// Пустой тег, а не null: сервер пропускает null-поля при обновлении.
  Future<void> setWork(TaskItem task, bool work) async {
    if (task.isWork == work) return;
    final tag = work ? kWorkTag : '';
    _tasks = _tasks.map((t) => t.id == task.id ? t.copyWith(tag: tag) : t).toList();
    notifyListeners();
    await _save();

    if (LocalFirstRepository.isTemp(task.id)) return;
    await push(() => api.patch('/tasks/${task.id}', body: {'tag': tag}));
  }

  Future<void> remove(TaskItem task) async {
    final key = _key;
    final backup = _tasks;
    _tasks = _tasks.where((t) => t.id != task.id).toList();
    notifyListeners();
    await _save();

    if (LocalFirstRepository.isTemp(task.id)) return;
    var rejected = false;
    await push(
      () => api.delete('/tasks/${task.id}'),
      rollback: () {
        rejected = true;
        if (_key == key) _tasks = backup;
      },
    );
    if (!rejected && _key == key && Organizer.data.containsKey('task-link-${task.id}')) {
      await Organizer.update({
        'task-link-${task.id}': null,
        for (final e in Organizer.data.entries)
          if ((e.key.startsWith('goal-') || e.key.startsWith('note-')) &&
              e.value is List &&
              (e.value as List).contains(task.id))
            e.key: (e.value as List).where((n) => n != task.id).toList(),
      });
    }
  }
}
