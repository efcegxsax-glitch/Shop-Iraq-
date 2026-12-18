{{flutter_js}}
{{flutter_build_config}}

// Safari gets the JavaScript build by default. Adding ?fast=1 to the link
// lets it try the faster WebAssembly build (it falls back to JavaScript by
// itself if the phone can't run it). The choice is remembered.
(function () {
  var q = new URLSearchParams(location.search).get('fast');
  try {
    if (q === '1') localStorage.setItem('akFast', '1');
    if (q === '0') localStorage.removeItem('akFast');
  } catch (e) {}
  var fast = false;
  try { fast = localStorage.getItem('akFast') === '1'; } catch (e) {}
  _flutter.loader.load({
    config: fast ? { wasmAllowList: { webkit: true } } : {}
  });
})();
