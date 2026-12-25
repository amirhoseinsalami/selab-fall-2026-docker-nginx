import { test } from 'node:test';
import assert from 'node:assert/strict';
import { formatDateTime, courseStatusLabel, gradeLabel } from '../frontend/src/format.js';

test('formatDateTime formats a local date and handles empty/invalid input', () => {
  assert.equal(formatDateTime(new Date(2026, 0, 2, 3, 4)), '2026-01-02 03:04');
  assert.equal(formatDateTime(null), '—');
  assert.equal(formatDateTime('invalid'), '—');
});

test('gradeLabel handles zero, a letter grade, and an ungraded submission', () => {
  assert.equal(gradeLabel(0, null), '0');
  assert.equal(gradeLabel(18, 'A'), '18 (A)');
  assert.equal(gradeLabel(null, null), 'نمره‌داده‌نشده');
});

test('courseStatusLabel distinguishes drafts from published courses', () => {
  assert.equal(courseStatusLabel('DRAFT'), 'پیش‌نویس');
  assert.equal(courseStatusLabel('PUBLISHED'), 'منتشرشده');
});
