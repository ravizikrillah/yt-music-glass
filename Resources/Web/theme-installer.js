(function () {
  const STYLE_ID = 'ytmg-apple-glass-style';
  const VALID_PRESETS = ['obsidian-glass', 'oled-black', 'liquid-aurora', 'midnight-slate', 'original'];
  let desiredPreset = 'obsidian-glass';
  let desiredFontStyle = 'roboto';
  let desiredZenMode = false;

  function normalizePreset(raw) {
    if (raw === 'apple-glass' || raw === true) return 'obsidian-glass';
    if (raw === false) return 'original';
    return VALID_PRESETS.indexOf(raw) >= 0 ? raw : 'obsidian-glass';
  }

  function applyRootDataset(root) {
    if (!root) return;
    const site = location.hostname.startsWith('music.') ? 'ytm' : 'youtube';
    if (root.dataset.ytmgSite !== site) {
      root.dataset.ytmgSite = site;
    }
    if (root.dataset.ytmgTheme !== desiredPreset) {
      root.dataset.ytmgTheme = desiredPreset;
    }
    const isGlass = desiredPreset !== 'original' ? 'true' : 'false';
    if (root.dataset.ytmgGlass !== isGlass) {
      root.dataset.ytmgGlass = isGlass;
    }
    if (root.dataset.ytmgFont !== desiredFontStyle) {
      root.dataset.ytmgFont = desiredFontStyle;
    }
    const zenVal = desiredZenMode ? 'true' : 'false';
    if (root.dataset.ytmgZen !== zenVal) {
      root.dataset.ytmgZen = zenVal;
    }
  }

  function ensureThemeInstalled() {
    const root = document.documentElement;
    if (!root) return false;

    applyRootDataset(root);

    const cssText = window.__YTMG_GLASS_CSS__ || '';
    const parent = document.head || root;
    if (cssText && parent) {
      let style = document.getElementById(STYLE_ID);
      if (!style) {
        style = document.createElement('style');
        style.id = STYLE_ID;
        style.textContent = cssText;
        parent.appendChild(style);
      } else if (document.head && style.parentNode !== document.head) {
        document.head.appendChild(style);
      }
    }
    return Boolean(document.head && document.getElementById(STYLE_ID));
  }

  if (!ensureThemeInstalled()) {
    const retryTimer = setInterval(function () {
      if (ensureThemeInstalled()) {
        clearInterval(retryTimer);
      }
    }, 50);
    setTimeout(function () { clearInterval(retryTimer); }, 5000);
  }

  document.addEventListener('DOMContentLoaded', ensureThemeInstalled);
  window.addEventListener('yt-navigate-finish', ensureThemeInstalled);

  window.__ytmgSetThemePreset = function (preset) {
    desiredPreset = normalizePreset(preset);
    applyRootDataset(document.documentElement);
  };

  window.__ytmgSetTheme = function (enabled) {
    desiredPreset = enabled ? 'obsidian-glass' : 'original';
    applyRootDataset(document.documentElement);
  };

  window.__ytmgSetZenMode = function (enabled) {
    desiredZenMode = Boolean(enabled);
    applyRootDataset(document.documentElement);
  };

  window.__ytmgSetFontStyle = function (style) {
    desiredFontStyle = style === 'sfpro' ? 'sfpro' : 'roboto';
    applyRootDataset(document.documentElement);
  };

  window.__ytmgSetPalette = function (accentRgb, bgTop, bgBottom, artworkUrl) {
    if (!document.documentElement) return;
    const root = document.documentElement.style;
    root.setProperty('--ytmg-accent-rgb', accentRgb);
    root.setProperty('--ytmg-bg-top', bgTop);
    root.setProperty('--ytmg-bg-bottom', bgBottom);
    if (artworkUrl) {
      const safeUrl = String(artworkUrl).replace(/["'\\()\n\r]/g, '');
      root.setProperty('--ytmg-artwork-url', 'url("' + safeUrl + '")');
    } else {
      root.setProperty('--ytmg-artwork-url', 'none');
    }
  };

  // Early Network & Player Payload Ad-Blocker (runs at document-start on macOS WKWebView)
  if (!window.__ytmgAdBlockEarlyInstalled) {
    window.__ytmgAdBlockEarlyInstalled = true;

    const AD_KEYS = [
      'adPlacements',
      'playerAds',
      'adSlots',
      'adBreakHeartbeatParams',
      'adBreakParams',
    ];

    function stripAdFields(obj) {
      if (!obj || typeof obj !== 'object') return obj;
      for (let i = 0; i < AD_KEYS.length; i++) {
        if (AD_KEYS[i] in obj) {
          delete obj[AD_KEYS[i]];
        }
      }
      if (obj.playerResponse && typeof obj.playerResponse === 'object') {
        stripAdFields(obj.playerResponse);
      }
      if (obj.auxiliaryUi && obj.auxiliaryUi.messageRenderers) {
        delete obj.auxiliaryUi.messageRenderers.bkaEnforcementMessageViewModel;
        delete obj.auxiliaryUi.messageRenderers.enforcementMessageViewModel;
      }
      return obj;
    }

    function isAdRequestUrl(url) {
      if (!url) return false;
      const u = String(url);
      return (
        u.includes('doubleclick.net') ||
        u.includes('googlesyndication.com') ||
        u.includes('googleadservices.com') ||
        u.includes('/pagead/') ||
        u.includes('/api/stats/ads') ||
        u.includes('/get_midroll_info') ||
        u.includes('/pcs/activeview')
      );
    }

    function isPlayerApiUrl(url) {
      if (!url) return false;
      const u = String(url);
      return (
        u.includes('/youtubei/v1/player') ||
        u.includes('/youtubei/v1/next') ||
        u.includes('/youtubei/v1/browse')
      );
    }

    try {
      const origFetch = window.fetch;
      if (typeof origFetch === 'function') {
        window.fetch = function (input, init) {
          const url = typeof input === 'string' ? input : (input && input.url) || '';
          if (isAdRequestUrl(url)) {
            return Promise.resolve(new Response('', { status: 200, statusText: 'OK' }));
          }
          const promise = origFetch.apply(this, arguments);
          if (!isPlayerApiUrl(url)) return promise;
          return promise.then(function (res) {
            if (!res || !res.ok) return res;
            return res
              .clone()
              .json()
              .then(function (data) {
                stripAdFields(data);
                return new Response(JSON.stringify(data), {
                  status: res.status,
                  statusText: res.statusText,
                  headers: res.headers,
                });
              })
              .catch(function () {
                return res;
              });
          });
        };
      }
    } catch (_) {}

    try {
      const origOpen = XMLHttpRequest.prototype.open;
      const origSend = XMLHttpRequest.prototype.send;
      XMLHttpRequest.prototype.open = function (method, url) {
        this.__ytmgUrl = String(url || '');
        return origOpen.apply(this, arguments);
      };
      XMLHttpRequest.prototype.send = function () {
        if (isAdRequestUrl(this.__ytmgUrl)) {
          const xhr = this;
          try {
            Object.defineProperty(xhr, 'readyState', { value: 4, configurable: true });
            Object.defineProperty(xhr, 'status', { value: 200, configurable: true });
            Object.defineProperty(xhr, 'responseText', { value: '', configurable: true });
            Object.defineProperty(xhr, 'response', { value: '', configurable: true });
          } catch (_) {}
          setTimeout(function () {
            try {
              xhr.dispatchEvent(new Event('readystatechange'));
              xhr.dispatchEvent(new Event('load'));
              xhr.dispatchEvent(new Event('loadend'));
            } catch (_) {}
          }, 0);
          return;
        }
        return origSend.apply(this, arguments);
      };
    } catch (_) {}

    try {
      const origJsonParse = JSON.parse;
      JSON.parse = function () {
        const parsed = origJsonParse.apply(this, arguments);
        if (
          parsed &&
          typeof parsed === 'object' &&
          ('adPlacements' in parsed ||
            'playerAds' in parsed ||
            'adSlots' in parsed ||
            'adBreakParams' in parsed ||
            'playerResponse' in parsed)
        ) {
          stripAdFields(parsed);
        }
        return parsed;
      };
    } catch (_) {}

    try {
      let initialPlayerResp = window.ytInitialPlayerResponse;
      if (initialPlayerResp && typeof initialPlayerResp === 'object') {
        stripAdFields(initialPlayerResp);
      }
      const desc = Object.getOwnPropertyDescriptor(window, 'ytInitialPlayerResponse');
      if (!desc || desc.configurable) {
        Object.defineProperty(window, 'ytInitialPlayerResponse', {
          configurable: true,
          get: function () {
            return initialPlayerResp;
          },
          set: function (val) {
            initialPlayerResp = val && typeof val === 'object' ? stripAdFields(val) : val;
          },
        });
      }
    } catch (_) {}
  }
})();
