
import fs from 'node:fs';
import path from 'node:path';

const rootDir = process.cwd();
const sourceFile = path.join(rootDir, 'index.html');
const distDir = path.join(rootDir, 'dist');

if (!fs.existsSync(sourceFile)) {
  throw new Error('Nightfall index.html not found in repository root.');
}

fs.mkdirSync(distDir, { recursive: true });

fs.copyFileSync(
  sourceFile,
  path.join(distDir, 'index.html')
);

console.log('Nightfall: The Descent build completed successfully.');
