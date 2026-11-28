import { test, expect } from "@playwright/test";
import { authenticate } from "./fixtures";

test("sticky navigation, scroll reveal and marquee remain usable on desktop and mobile", async ({
  page,
}) => {
  await page.goto("/");
  await expect(page.locator(".aeris-home")).toBeVisible();
  await expect(page.locator(".aeris-home")).toHaveAttribute(
    "data-motion",
    "full",
  );
  const feature = page.locator(".l-feature-card").first();
  await expect(feature).toHaveCSS("opacity", "0");
  await page.getByRole("link", { name: "产品能力", exact: true }).click();
  await expect(page.locator("#capabilities h2")).toHaveCSS("opacity", "1");
  expect((await page.locator(".l-header").boundingBox())!.y).toBe(0);
  expect(
    (await page.locator("#capabilities").boundingBox())!.y,
  ).toBeGreaterThanOrEqual(80);
  await feature.scrollIntoViewIfNeeded();
  await expect(feature).toHaveCSS("opacity", "1");
  for (const selector of ["#scenarios h2", "#workflow h2", ".l-bottom-note"]) {
    await page.locator(selector).scrollIntoViewIfNeeded();
    await expect(page.locator(selector)).toHaveCSS("opacity", "1");
  }
  const track = page.locator(".l-marquee-track");
  await page.getByRole("button", { name: "暂停能力滚动" }).click();
  await page.locator(".l-footer").hover();
  await expect(track).toHaveCSS("animation-play-state", "paused");
  await page.getByRole("button", { name: "播放能力滚动" }).click();
  await page
    .getByRole("button", { name: "暂停能力滚动" })
    .evaluate((el) => (el as HTMLElement).blur());
  await page.locator(".l-footer").hover();
  await expect(track).toHaveCSS("animation-play-state", "running");
  await page.locator(".l-marquee").hover();
  await expect(track).toHaveCSS("animation-play-state", "paused");
  await page.evaluate(() => window.scrollTo(0, 0));
  await page.screenshot({
    path: "test-results/ui-home-desktop.png",
    fullPage: true,
    animations: "disabled",
  });
  await page.getByRole("button", { name: "切换到夜间模式" }).click();
  await page.screenshot({
    path: "test-results/ui-home-dark.png",
    fullPage: true,
    animations: "disabled",
  });
  await page.getByRole("button", { name: "切换到日间模式" }).click();
  for (const width of [390, 320, 768]) {
    await page.setViewportSize({ width, height: 844 });
    expect(
      await page.evaluate(
        () => document.documentElement.scrollWidth <= innerWidth,
      ),
    ).toBeTruthy();
    for (const card of await page.locator(".l-feature-card").all()) {
      const bounds = (await card.boundingBox())!;
      const text = (await card.locator(".l-feature-text").boundingBox())!;
      expect(text.y + text.height).toBeLessThanOrEqual(
        bounds.y + bounds.height + 1,
      );
    }
    if (width === 390)
      await page.screenshot({
        path: "test-results/ui-home-mobile.png",
        fullPage: true,
        animations: "disabled",
      });
  }
});

test("reduced motion reveals all content and stops decorative movement", async ({
  page,
}) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await page.goto("/");
  await expect(page.locator(".aeris-home")).toHaveAttribute(
    "data-motion",
    "reduced",
  );
  await expect(page.locator("#workflow h2")).toHaveCSS("opacity", "1");
  await expect(page.locator(".l-showcase-copy")).toHaveCSS(
    "animation-name",
    "none",
  );
  await expect(page.locator(".l-marquee-track")).toHaveCSS(
    "animation-name",
    "none",
  );
  await page.emulateMedia({ reducedMotion: "no-preference" });
  await expect(page.locator(".aeris-home")).toHaveAttribute(
    "data-motion",
    "full",
  );
  await page.evaluate(() => localStorage.setItem("aeris-motion", "reduced"));
  await page.reload();
  await expect(page.locator(".aeris-home")).toHaveAttribute(
    "data-motion",
    "reduced",
  );
});

test("workspace loading skeleton resolves and a real export produces a dismissible toast", async ({
  page,
  context,
}) => {
  await authenticate(context.request);
  let release!: () => void;
  const gate = new Promise<void>((resolve) => {
    release = resolve;
  });
  await page.route("**/api/auth/me", async (route) => {
    await gate;
    await route.continue();
  });
  await page.goto("/analytics");
  await expect(page.getByRole("status")).toContainText("正在连接工作区");
  await expect(page.locator(".ui-skeleton-shapes")).toBeVisible();
  release();
  await expect(page.locator(".p-loading")).toHaveCount(0);
  const download = page.waitForEvent("download");
  await page.getByRole("button", { name: "导出工作区摘要" }).click();
  expect((await download).suggestedFilename()).toBe(
    "aeris-workspace-summary.json",
  );
  await expect(page.locator(".p-toast")).toContainText("工作区摘要已导出");
  await expect(page.locator(".p-toast")).toHaveCSS(
    "background-color",
    "rgb(17, 27, 42)",
  );
  await page.screenshot({
    path: "test-results/ui-workspace-toast.png",
    animations: "disabled",
  });
  await page.getByRole("button", { name: "关闭提示", exact: true }).click();
  await expect(page.locator(".p-toast")).toHaveCount(0);
});

test("assistant shows a skeleton while waiting and exposes retry after failure", async ({
  page,
  context,
}) => {
  await authenticate(context.request);
  let release!: () => void;
  const gate = new Promise<void>((resolve) => {
    release = resolve;
  });
  await page.route("**/api/assistant/turn", async (route) => {
    await gate;
    await route.fulfill({
      status: 503,
      contentType: "application/json",
      body: JSON.stringify({ detail: "测试服务暂不可用" }),
    });
  });
  await page.goto("/workspace");
  await page.getByRole("button", { name: "打开调度助手", exact: true }).click();
  await page
    .getByRole("textbox", { name: "向调度助手提问" })
    .fill("请说明备降约束");
  await page.getByRole("button", { name: "发送给调度助手" }).click();
  const pending = page.locator(".assistant-panel .ui-skeleton");
  await expect(pending).toBeVisible();
  await expect(pending).toContainText("正在根据工具结果处理");
  await page.screenshot({
    path: "test-results/ui-assistant-loading.png",
    animations: "disabled",
  });
  release();
  await expect(pending).toHaveCount(0);
  await expect(
    page.getByRole("button", { name: "重试本轮问题" }),
  ).toBeVisible();
});
