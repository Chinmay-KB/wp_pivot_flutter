{{flutter_js}}
{{flutter_build_config}}

// The research site's live demo (example/demo/index.html, #117) hosts the app
// in a phone frame (#phone). Every other page runs it full-window as usual.
const phone = document.getElementById('phone');
_flutter.loader.load(phone ? { config: { hostElement: phone } } : {});
