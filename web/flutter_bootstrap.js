{{flutter_js}}
{{flutter_build_config}}

// Everything (engine, fonts) is served from this site: no third-party CDN.
const algoryConfig = { fontFallbackBaseUrl: 'fonts/' };

_flutter.loader.load({
  config: algoryConfig,
  onEntrypointLoaded: async function (engineInitializer) {
    const appRunner = await engineInitializer.initializeEngine(algoryConfig);
    await appRunner.runApp();
    const s = document.getElementById('splash');
    if (s) { s.style.opacity = '0'; setTimeout(() => s.remove(), 400); }
  },
});
