{{flutter_js}}
{{flutter_build_config}}

// No serviceWorkerSettings: Flutter's own (deprecated) service worker
// unregisters itself, which would also remove ours. Offline support comes
// from web/sw.js, registered in index.html.
_flutter.loader.load();
