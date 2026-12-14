import fs from 'node:fs';
import path from 'node:path';

const distDir = path.resolve('dist');
fs.mkdirSync(distDir, { recursive: true });
fs.copyFileSync(path.resolve('index.html'), path.join(distDir, 'index.html'));
console.log('Build successful.');