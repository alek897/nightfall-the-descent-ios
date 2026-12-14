import fs from 'node:fs';
import path from 'node:path';

const distDir = path.resolve('dist');
fs.mkdirSync(distDir, { recursive: true });
fs.copyFileSync(path.resolve('index.html'), path.join(distDir, 'index.html'));
for (const file of fs.readdirSync('.')) {
  if (file.startsWith('asset_') && file.endsWith('.js')) {
    fs.copyFileSync(path.resolve(file), path.join(distDir, file));
  }
}
console.log('Built dist/ with index.html and asset_*.js successfully.');
