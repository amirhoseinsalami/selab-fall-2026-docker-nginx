export default [{
  files: ['frontend/src/**/*.js'],
  languageOptions: {
    ecmaVersion: 'latest',
    sourceType: 'module',
    globals: {
      window: 'readonly',
      document: 'readonly',
      Node: 'readonly',
      fetch: 'readonly',
    },
  },
  rules: {
    'no-debugger': 'error',
    'no-undef': 'error',
    'no-var': 'error',
    eqeqeq: 'error',
  },
}];
