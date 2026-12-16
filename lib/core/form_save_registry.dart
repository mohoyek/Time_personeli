/// Lets the global Ctrl+S shortcut save the currently open form.
///
/// A sheet registers its save callback when it opens and clears it when it
/// closes. With no open form, Ctrl+S is a silent no-op.
class FormSaveRegistry {
  FormSaveRegistry._();

  static Object? _owner;
  static Future<void> Function()? _save;

  static void register(Object owner, Future<void> Function() save) {
    _owner = owner;
    _save = save;
  }

  static void unregister(Object owner) {
    if (identical(_owner, owner)) {
      _owner = null;
      _save = null;
    }
  }

  static bool get hasActiveForm => _save != null;

  static Future<void> saveCurrent() async {
    final Future<void> Function()? callback = _save;
    if (callback != null) await callback();
  }
}
