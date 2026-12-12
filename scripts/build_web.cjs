const fs = require('node:fs');
const path = require('node:path');
const { spawnSync } = require('node:child_process');

const root = path.resolve(__dirname, '..');
const isWindows = process.platform === 'win32';
const command = isWindows ? process.env.ComSpec || 'cmd.exe' : 'flutter';
const args = isWindows
  ? ['/d', '/s', '/c', 'flutter build web --release']
  : ['build', 'web', '--release'];
const build = spawnSync(command, args, {
  cwd: root,
  stdio: 'inherit',
});

if (build.error) {
  console.error(`Could not start Flutter build: ${build.error.message}`);
  process.exit(1);
}
if (build.status !== 0) {
  process.exit(build.status ?? 1);
}

const assets = [
  'account-deletion.html',
  'install.html',
  'privacy-policy.html',
  '.well-known/assetlinks.json',
];

for (const asset of assets) {
  const source = path.join(root, 'public', asset);
  const destination = path.join(root, 'build', 'web', asset);

  if (!fs.existsSync(source)) {
    console.error(`Required Hosting asset is missing: ${source}`);
    process.exit(1);
  }

  fs.mkdirSync(path.dirname(destination), { recursive: true });
  fs.copyFileSync(source, destination);
}

console.log('Flutter Web build is ready in build/web with existing static pages.');
