// Lint rules: JavaScript and Vue recommended sets, JSDoc on every exported function,
// test-framework rules for test files, and Prettier owning all formatting.
import { defineConfig, globalIgnores } from 'eslint/config'
import globals from 'globals'
import js from '@eslint/js'
import pluginVue from 'eslint-plugin-vue'
import pluginJsdoc from 'eslint-plugin-jsdoc'
import pluginPlaywright from 'eslint-plugin-playwright'
import pluginVitest from '@vitest/eslint-plugin'
import skipFormatting from 'eslint-config-prettier/flat'

export default defineConfig([
  { name: 'app/files-to-lint', files: ['**/*.{js,vue}'] },

  globalIgnores(['**/dist/**', '**/coverage/**', 'playwright-report/**', 'test-results/**']),

  {
    languageOptions: {
      ecmaVersion: 2022,
      globals: { ...globals.browser },
    },
  },

  js.configs.recommended,
  ...pluginVue.configs['flat/recommended'],

  {
    name: 'app/jsdoc',
    files: ['src/**/*.js'],
    ignores: ['src/**/__tests__/**'],
    plugins: { jsdoc: pluginJsdoc },
    settings: { jsdoc: { mode: 'typescript' } },
    rules: {
      'jsdoc/require-jsdoc': [
        'error',
        { publicOnly: true, require: { FunctionDeclaration: true } },
      ],
      'jsdoc/require-param': 'error',
      'jsdoc/require-param-type': 'error',
      'jsdoc/require-returns': ['error', { publicOnly: true }],
      'jsdoc/require-returns-type': 'error',
      'jsdoc/check-param-names': 'error',
      'jsdoc/check-types': 'error',
      'jsdoc/no-undefined-types': 'off',
      'jsdoc/valid-types': 'error',
    },
  },

  {
    name: 'app/node-config',
    files: ['*.config.js'],
    languageOptions: { globals: { ...globals.node } },
  },

  {
    ...pluginVitest.configs.recommended,
    files: ['src/**/__tests__/**'],
  },

  {
    ...pluginPlaywright.configs['flat/recommended'],
    files: ['e2e/**/*.spec.js'],
  },

  {
    name: 'app/conventions',
    rules: {
      'no-var': 'error',
      'prefer-const': 'error',
      'no-console': ['error', { allow: ['warn', 'error'] }],
      'vue/multi-word-component-names': 'off',
    },
  },

  skipFormatting,
])
