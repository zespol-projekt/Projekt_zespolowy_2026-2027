import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { Script } from 'node:vm';
import ts from 'typescript';

// Execute the actual native service with device adapters replaced, without loading RN in Node.
const source = ts.transpileModule(readFileSync(new URL('../src/features/catalog/exportFile.ts', import.meta.url), 'utf8'), {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
}).outputText;

function device(os, { granted = true, corrupt = false, writeError = false, available = true } = {}) {
  const calls = [];
  let contents = '';
  let exists = false;
  class File {
    uri = 'file:///cache/zakupy.txt';
    get exists() { return exists; }
    create() { calls.push('create'); exists = true; }
    async write(text, options) { calls.push(['write', options.encoding]); if (writeError) throw new Error('Dysk pełny'); contents = text; }
    async text() { return corrupt ? 'uszkodzony tekst' : contents; }
    delete() { calls.push('delete'); exists = false; }
  }
  const modules = {
    'react-native': { Platform: { OS: os } },
    'expo-file-system': { File, Paths: { cache: 'file:///cache/' } },
    'expo-file-system/legacy': {
      EncodingType: { UTF8: 'utf8' },
      StorageAccessFramework: {
        requestDirectoryPermissionsAsync: async () => ({ granted, directoryUri: 'content://chosen' }),
        createFileAsync: async (...args) => { calls.push(['createSAF', ...args]); return 'content://chosen/file'; },
      },
      writeAsStringAsync: async (uri, text, options) => { calls.push(['writeSAF', uri, options.encoding]); if (writeError) throw new Error('Dysk pełny'); contents = text; },
      readAsStringAsync: async () => corrupt ? 'uszkodzony tekst' : contents,
    },
    'expo-sharing': {
      isAvailableAsync: async () => available,
      shareAsync: async (uri, options) => { assert.equal(exists, true); calls.push(['share', uri, options.mimeType, options.UTI]); },
    },
  };
  const exports = {};
  new Script(source).runInNewContext({ exports, require: name => {
    assert.ok(modules[name], `Unexpected native import: ${name}`);
    return modules[name];
  } });
  return { save: exports.saveShoppingFile, calls, contents: () => contents };
}

test('Android writes UTF-8 to the chosen folder with text/plain MIME', async () => {
  const android = device('android');
  assert.match(await android.save('Żółty ser — 500 g', 'Zakupy-1.txt'), /Zapisano Zakupy-1.txt/);
  assert.deepEqual(android.calls, [
    ['createSAF', 'content://chosen', 'Zakupy-1', 'text/plain'],
    ['writeSAF', 'content://chosen/file', 'utf8'],
  ]);
  assert.equal(android.contents(), 'Żółty ser — 500 g');
});

test('Android cancelling folder selection creates no file and reports no success', async () => {
  const android = device('android', { granted: false });
  assert.match(await android.save('Lista', 'Zakupy.txt'), /Anulowano/);
  assert.deepEqual(android.calls, []);
});

test('a failed or corrupted Android write never produces a success result', async () => {
  await assert.rejects(device('android', { writeError: true }).save('Lista', 'Zakupy.txt'), /Dysk pełny/);
  await assert.rejects(device('android', { corrupt: true }).save('Lista', 'Zakupy.txt'), /potwierdzić/);
});

test('iOS shares a readable UTF-8 txt, cleans up afterwards and does not claim the user saved', async () => {
  const ios = device('ios');
  const result = await ios.save('Jabłka — 2 szt', 'Zakupy.txt');
  assert.match(result, /Jeśli wybrano/);
  assert.deepEqual(ios.calls, ['create', ['write', 'utf8'], ['share', 'file:///cache/zakupy.txt', 'text/plain', 'public.plain-text'], 'delete']);
  assert.equal(ios.contents(), 'Jabłka — 2 szt');
});

test('iOS cleans up failed writes and creates no file when sharing is unavailable', async () => {
  const broken = device('ios', { writeError: true });
  await assert.rejects(broken.save('Lista', 'Zakupy.txt'), /Dysk pełny/);
  assert.deepEqual(broken.calls, ['create', ['write', 'utf8'], 'delete']);
  const unavailable = device('ios', { available: false });
  await assert.rejects(unavailable.save('Lista', 'Zakupy.txt'), /niedostępne/);
  assert.deepEqual(unavailable.calls, []);
});
