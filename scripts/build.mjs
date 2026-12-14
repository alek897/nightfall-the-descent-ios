import fs from 'node:fs';
import path from 'node:path';

const distDir = path.resolve('dist');
fs.mkdirSync(distDir, { recursive: true });
fs.copyFileSync(path.resolve('src/index.html'), path.join(distDir, 'index.html'));
console.log('Built dist/index.html successfully.');
