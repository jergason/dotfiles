ObjC.import('AppKit');

function run() {
  const workData = ObjC.unwrap($.NSHomeDirectory()) + '/Library/Application Support/Codex';
  // Chromium records the owning process as hostname-PID. The link can outlive it.
  const lock = $.NSFileManager.defaultManager.destinationOfSymbolicLinkAtPathError(workData + '/SingletonLock', null);
  const owner = /-(\d+)$/.exec(ObjC.unwrap(lock) || '');
  const instances = $.NSRunningApplication.runningApplicationsWithBundleIdentifier('com.openai.codex');
  for (let i = 0; owner && i < instances.count; i++) {
    const instance = instances.objectAtIndex(i);
    if (instance.processIdentifier === Number(owner[1])) {
      instance.unhide;
      if (instance.activateWithOptions($.NSApplicationActivateAllWindows | $.NSApplicationActivateIgnoringOtherApps)) return;
    }
  }

  const app = Application.currentApplication();
  app.includeStandardAdditions = true;
  app.doShellScript([
    '/usr/bin/open -n',
    '--env "CODEX_HOME=$HOME/.codex-work"',
    '--env "CODEX_ELECTRON_USER_DATA_PATH=$HOME/Library/Application Support/Codex"',
    '/Applications/ChatGPT.app --args "--user-data-dir=$HOME/Library/Application Support/Codex"',
  ].join(' '));
}
