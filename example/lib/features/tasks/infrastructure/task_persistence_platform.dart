import 'task_persistence.dart';
import 'task_persistence_stub.dart'
    if (dart.library.io) 'task_persistence_io.dart'
    if (dart.library.js_interop) 'task_persistence_web.dart'
    as platform;

TaskPersistence demoPersistence() =>
    const bool.fromEnvironment('STARTER_EPHEMERAL')
    ? MemoryTaskPersistence()
    : platform.createTaskPersistence();
