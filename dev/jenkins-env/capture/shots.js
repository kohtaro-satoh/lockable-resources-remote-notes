/*
 * Screenshots of the lockable resources UI, for the PR.
 *
 * Runs inside a container on the harness network, so it reaches the controllers by their compose
 * aliases rather than the host ports. Everything here needs a logged-in session: the harness
 * disables anonymous read, and the pages worth showing (global configuration above all) need
 * ADMINISTER anyway.
 *
 * The tab bar on the lockable resources page is client-side - the tabs carry data-lr-tab and no
 * URL selects them - so a tab shot has to click. That is also why this is a scripted browser and
 * not `chrome --screenshot`.
 *
 * Which shots run is decided by the caller, because the "before" plugin has neither the Remote tab
 * nor the remote configuration sections, and asking for them there would only produce timeouts.
 */
const puppeteer = require('/usr/src/app/node_modules/puppeteer');

const OUT = '/out';
const USER = process.env.CAP_USER || 'admin';
const PASS = process.env.CAP_PASS || 'admin';
const LABEL = process.env.CAP_LABEL || 'after';
const SHOTS = (process.env.CAP_SHOTS || '').split(',').filter(Boolean);
const url = (key, path) => `http://jenkins-${key}:8080/jenkins${path}`;

const log = (...a) => console.log('[shots]', ...a);

async function login(page, key) {
  await page.goto(url(key, '/login'), { waitUntil: 'networkidle2' });
  await page.type("input[name='j_username']", USER);
  await page.type("input[name='j_password']", PASS);
  await Promise.all([
    page.waitForNavigation({ waitUntil: 'networkidle2' }),
    page.click("button[type='submit'], input[name='Submit'], #ok-button"),
  ]);
}

/** Screenshot an element by selector, falling back to the viewport when it is not there. */
async function shoot(page, name, selector, opts = {}) {
  const file = `${OUT}/${LABEL}-${name}.png`;
  let target = page;
  if (selector) {
    const el = await page.$(selector);
    if (!el) {
      log(`SKIP ${name}: no element for ${selector}`);
      return false;
    }
    target = el;
  }
  await target.screenshot({ path: file, ...opts });
  log(`OK   ${name} -> ${file.replace(OUT + '/', '')}`);
  return true;
}

/** Click a lockable-resources tab and wait for its panel to be the visible one. */
async function openTab(page, tab) {
  const sel = `[data-lr-tab='${tab}']`;
  if (!(await page.$(sel))) return false;
  await page.click(sel);
  await new Promise((r) => setTimeout(r, 600));
  return true;
}

const wants = (name) => SHOTS.length === 0 || SHOTS.includes(name);

(async () => {
  const browser = await puppeteer.launch({
    executablePath: '/usr/bin/chromium-browser',
    args: ['--no-sandbox', '--disable-dev-shm-usage'],
  });
  const page = await browser.newPage();
  await page.setViewport({ width: 1440, height: 900, deviceScaleFactor: 2 });

  // --- client side (controller a) ------------------------------------------
  await login(page, 'a');

  if (wants('tabbar') || wants('remote-own-locks') || wants('lr-page')) {
    await page.goto(url('a', '/lockable-resources/'), { waitUntil: 'networkidle2' });
    // The whole page while a remote lock is held. This is the one shot that works on both
    // versions, and the comparison it makes is the point of the feature: before, a controller
    // could be holding another controller's hardware and this page said nothing at all.
    if (wants('lr-page')) await shoot(page, 'lr-page', null, { fullPage: true });
    if (wants('tabbar')) await shoot(page, 'tabbar', '.lr-tab-bar');
    if (wants('remote-own-locks') && (await openTab(page, 'remote'))) {
      await shoot(page, 'remote-own-locks', '#lr-tab-remote');
    }
  }

  if (wants('delegated-badge')) {
    await page.goto(url('a', '/lockable-resources/'), { waitUntil: 'networkidle2' });
    await shoot(page, 'delegated-badge', '.lr-delegated-badge');
  }

  if (wants('remote-catalog')) {
    await page.goto(url('a', '/lockable-resources/'), { waitUntil: 'networkidle2' });
    if (await openTab(page, 'remote')) {
      await shoot(page, 'remote-catalog', '#lr-tab-remote');
    }
  }

  if (wants('config')) {
    await page.goto(url('a', '/manage/configure'), { waitUntil: 'networkidle2' });
    // The lockable-resources block is one section of a long page; capture the whole page and let
    // the caller crop, rather than guessing at a selector that upstream may rename.
    await shoot(page, 'config', null, { fullPage: true });
  }

  if (wants('updatelock-snippet')) {
    // #689 adds one field to updateLock, Server ID. The snippet generator renders the step's
    // config.jelly, and generating the script shows what the field turns into. The same values go
    // into both versions; the before plugin simply has no Server ID field to put one in.
    await page.goto(url('a', '/pipeline-syntax/'), { waitUntil: 'networkidle2' });
    await page.select('select.dropdownList', 'updateLock: Update lockable resource');
    await new Promise((r) => setTimeout(r, 1500));
    // Set the values rather than type them, and send only `change`: typing, or an `input` event, opens
    // the Resource field's autocompletion ("No items"), and whether it is still open at the shot
    // depends on timing. `change` is what runs the field's validation.
    // Other steps' forms may carry a field of the same name; only the visible one is updateLock's.
    for (const [name, value] of [['resource', 'hw-rig-02'], ['disabledCause', 'rig did not power on'], ['serverId', 'hw-lab']]) {
      const found = await page.evaluate((n, v) => {
        const el = [...document.querySelectorAll(`input[name='_.${n}']`)].find((e) => e.offsetParent !== null);
        if (!el) return false;
        el.value = v;
        el.dispatchEvent(new Event('change', { bubbles: true }));
        return true;
      }, name, value);
      if (!found) log(`no ${name} field on this version`);
    }
    await page.evaluate(() =>
      [...document.querySelectorAll('button')].find((b) => b.textContent.trim() === 'Generate Pipeline Script').click());
    await page.waitForFunction(() => (document.getElementById('prototypeText') || {}).value, { timeout: 15000 });
    await page.evaluate(() => document.activeElement && document.activeElement.blur());
    await page.keyboard.press('Escape'); // closes any popup that opened all the same
    await new Promise((r) => setTimeout(r, 800)); // let the validation messages settle
    // From the step selector down to the generated script, in one frame: a viewport tall enough to
    // hold it all, so that clip coordinates and page coordinates are the same.
    await page.setViewport({ width: 1440, height: 2000, deviceScaleFactor: 2 });
    await page.evaluate(() => window.scrollTo(0, 0));
    const clip = await page.evaluate(() => {
      const top = document.querySelector('select.dropdownList').getBoundingClientRect();
      const bottom = document.getElementById('prototypeText').getBoundingClientRect();
      const x = Math.min(top.left, bottom.left) - 16;
      return { x, y: top.top - 56, width: Math.max(top.right, bottom.right) + 16 - x, height: bottom.bottom + 16 - (top.top - 56) };
    });
    await shoot(page, 'updatelock-snippet', null, { clip });
    await page.setViewport({ width: 1440, height: 900, deviceScaleFactor: 2 });
  }

  // --- server side (controller b) ------------------------------------------
  if (wants('paused-banner')) {
    await login(page, 'b');
    await page.goto(url('b', '/lockable-resources/'), { waitUntil: 'networkidle2' });
    await shoot(page, 'paused-banner', '.lr-paused-banner');
  }

  if (wants('remote-disabled')) {
    // The server's own table after a pipeline on a disabled, through updateLock(serverId:), a
    // resource it held on b. The cause carries the client it came from.
    await login(page, 'b');
    // Wide enough for the whole table: at 1440 its scroll container cuts the last column off.
    await page.setViewport({ width: 1800, height: 900, deviceScaleFactor: 2 });
    await page.goto(url('b', '/lockable-resources/'), { waitUntil: 'networkidle2' });
    // The table lives on the Resources tab, which is not the one the page opens on.
    if (await openTab(page, 'resources')) {
      await shoot(page, 'remote-disabled', '#lockable-resources');
    }
    await page.setViewport({ width: 1440, height: 900, deviceScaleFactor: 2 });
  }

  await browser.close();
  log('done');
})().catch((e) => {
  console.error('[shots] FAIL', e.message);
  process.exit(1);
});
