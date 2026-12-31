// Optimización agresiva de RAM (ideal para 1 GB)
user_pref("browser.cache.disk.enable", false);
user_pref("browser.cache.memory.enable", true);
user_pref("browser.cache.memory.capacity", 32768);
user_pref("browser.sessionhistory.max_total_viewers", 0);
user_pref("dom.ipc.processCount", 1);
user_pref("browser.tabs.unloadOnLowMemory", true);

// Desactivar telemetría y tareas en segundo plano pesadas
user_pref("toolkit.telemetry.enabled", false);
user_pref("datareporting.healthreport.uploadEnabled", false);
user_pref("browser.newtabpage.activity-stream.feeds.telemetry", false);
