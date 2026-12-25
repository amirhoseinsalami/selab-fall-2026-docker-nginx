import { test, expect } from '@playwright/test';

const base = process.env.E2E_BASE_URL;
if (!base) throw new Error('E2E_BASE_URL is required');

test('create, read, publish, and delete an isolated test course via browser UI', async ({ page }) => {
  const code = `CIE2E${Date.now().toString(36).toUpperCase()}`;
  const title = `CI course ${code}`;
  const courseCard = () => page.locator('article.card').filter({ hasText: title });
  const apiResponse = (method, path) => (response) =>
    response.request().method() === method && new URL(response.url()).pathname === path;

  await page.goto(`${base}/#/courses`);
  await expect(page.getByRole('heading', { name: 'ایجاد درس جدید' })).toBeVisible();
  await page.locator('input[name="code"]').fill(code);
  await page.locator('input[name="title"]').fill(title);
  const created = page.waitForResponse(apiResponse('POST', '/api/courses'));
  await page.getByRole('button', { name: 'ایجاد درس', exact: true }).click();
  const createResponse = await created;
  expect(createResponse.ok()).toBeTruthy();
  const { id } = await createResponse.json();
  await expect(courseCard()).toContainText('پیش‌نویس');

  const loaded = page.waitForResponse(apiResponse('GET', `/api/courses/${id}`));
  await courseCard().getByRole('link', { name: 'مشاهده درس' }).click();
  expect((await loaded).ok()).toBeTruthy();
  await expect(page.getByRole('heading', { name: title, exact: true })).toBeVisible();

  const published = page.waitForResponse(apiResponse('POST', `/api/courses/${id}/publish`));
  await page.getByRole('button', { name: 'انتشار درس' }).click();
  const publishResponse = await published;
  expect(publishResponse.ok()).toBeTruthy();
  expect((await publishResponse.json()).status).toBe('PUBLISHED');
  await expect(page.locator('.page-head .badge')).toHaveText('منتشرشده');

  // The original application has no delete action; only the test context serves this page.
  await page.goto(`${base}/ci-e2e/delete/${id}`);
  const deleted = page.waitForResponse(apiResponse('DELETE', `/ci-e2e/courses/${id}`));
  await page.getByRole('button', { name: 'Delete test course' }).click();
  expect((await deleted).status()).toBe(204);
  await expect(page.locator('#result')).toHaveText('Deleted');

  const refreshed = page.waitForResponse(apiResponse('GET', '/api/courses'));
  await page.goto(`${base}/#/courses`);
  const listResponse = await refreshed;
  expect(listResponse.ok()).toBeTruthy();
  expect((await listResponse.json()).some((course) => course.id === id)).toBeFalsy();
  await expect(page.getByRole('heading', { name: 'ایجاد درس جدید' })).toBeVisible();
  await expect(courseCard()).toHaveCount(0);
});
