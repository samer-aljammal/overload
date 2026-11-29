// Compiled to web/drift_worker.js:
//   dart compile js -O4 web/drift_worker.dart -o web/drift_worker.js
// Runs the SQLite database in a web worker, so the browser build keeps the
// UI thread free exactly like the phone build does.
import 'package:drift/wasm.dart';

void main() => WasmDatabase.workerMainForOpen();
