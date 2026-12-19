// node test/board_paging.cjs <playwright-module> <html-file> <output-directory>
const {chromium} = require(process.argv[2]);
const path = require('path');
const fs = require('fs');
const assert = require('assert/strict');

(async () => {
  const browser = await chromium.launch(process.env.BB_CHROME ? {executablePath:process.env.BB_CHROME} : {});
  const page = await browser.newPage({viewport:{width:1440,height:1000}});
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  page.on('dialog', async dialog => {errors.push('Unexpected dialog'); await dialog.dismiss();});
  const started = Date.now();
  await page.goto('file://' + path.resolve(process.argv[3]));
  const metrics = {load_ms:Date.now()-started, initial_nodes:await page.locator('*').count(), tabs:{}};
  assert(metrics.initial_nodes < 5000);
  assert.equal(await page.locator('.card:visible').count(), 30);
  assert.equal(await page.locator('details.completed').getAttribute('open'), null);
  const panel = () => page.locator('[role=tabpanel]:visible');
  const collection = label => panel().locator(`.paged[data-label="${label}"]`).first();
  const direct = (pager, selector) => pager.locator(':scope > .paging-controls ' + selector);
  async function search(label, value) {
    const pager = collection(label);
    await direct(pager, 'input').fill(value);
    await page.waitForTimeout(160);
    return pager;
  }
  async function tab(name) {
    const started = Date.now();
    await page.getByRole('tab',{name,exact:true}).click();
    assert.equal(await page.locator('[role=tabpanel]:visible').count(),1);
    const nodes = await page.locator('*').count();
    assert(nodes < 14000, `${name}: ${nodes} nodes`);
    const previous = metrics.tabs[name] || {max_nodes:0,max_switch_ms:0};
    metrics.tabs[name] = {max_nodes:Math.max(previous.max_nodes,nodes),
      max_switch_ms:Math.max(previous.max_switch_ms,Date.now()-started)};
  }
  let ready = collection('Ready');
  await direct(ready, '[data-go=last]').click();
  assert.match(await direct(ready, '.page-range').innerText(), /Page 50 of 50/);
  await direct(ready, 'select').selectOption('100');
  assert.equal(await ready.locator('.card').count(),100);
  await page.locator('details.completed > summary').click();
  await search('Completed', 'card-004999');
  assert.equal(await collection('Completed').locator('.card').count(),1);
  await search('Completed', 'no-such-card');
  assert.equal(await collection('Completed').locator('.card').count(),0);
  assert(await collection('Completed').locator(':scope > .page-empty').isVisible());
  await search('Completed', 'card-004999');

  await tab('Surfaces');
  assert.equal(await panel().locator('.dag-node').count(),40);
  await panel().getByLabel('Focus module').selectOption('module-0199');
  assert(await panel().locator('.graph-inspector').innerText().then(text=>text.includes('module-0198')));
  await search('Modules','src/file-049999.ml');
  assert.equal(await collection('Modules').locator('.surface').count(),1);
  await collection('Modules').getByText('Owned files',{exact:true}).click();
  await search('Files · module-0199','src/file-049999.ml');
  assert.equal(await collection('Files · module-0199').locator('[data-items] > p').count(),1);
  // Audit every owned path in the offline pagination data, not only sampled first pages.
  const paths = await page.evaluate(() => {
    const template = document.querySelector('#project-scale-surfaces > template');
    const modules = template.content.querySelector('.paged[data-label="Modules"]');
    const records = JSON.parse(modules.querySelector(':scope > script[data-records]').textContent);
    return records.flatMap(row => {
      const item = document.createElement('template'); item.innerHTML = row[1];
      const files = item.content.querySelector('.paged');
      return JSON.parse(files.querySelector(':scope > script[data-records]').textContent).map(record => record[0]);
    });
  });
  const uniquePaths = new Set(paths);
  assert.equal(paths.length,50000); assert.equal(uniquePaths.size,50000);
  for(let i=0;i<50000;i++) assert(uniquePaths.has(`src/file-${String(i).padStart(6,'0')}.ml`));
  metrics.owned_paths_audited = paths.length;
  await page.getByLabel('Project',{exact:true}).selectOption('project-other');
  assert(!await panel().innerText().then(text=>text.includes('file-049999')));
  await page.getByLabel('Project',{exact:true}).selectOption('project-scale');
  assert.equal(await direct(collection('Modules'),'input').inputValue(),'src/file-049999.ml');

  await tab('Agents'); await search('Agents','agent-00999');
  assert.equal(await collection('Agents').locator('tbody > tr').count(),1);
  await tab('Working protocol'); await search('Instruction files','guide-00299.md');
  assert.equal(await collection('Instruction files').locator('[data-items] > details').count(),1);
  await search('Instruction files','large.md');
  await collection('Instruction files').locator('summary').click();
  assert.match(await collection('Instruction files').innerText(),/16 KiB/);
  assert(!await collection('Instruction files').innerText().then(text=>text.includes('FULL_FILE_TAIL') || text.includes('\ufffd')));
  await search('Instruction files','x&<tag>.md');
  assert.equal(await collection('Instruction files').locator('[data-items] > details').count(),1);
  await tab('Checks'); await search('Checks','check-009999');
  assert.equal(await collection('Checks').locator('tbody > tr').count(),1);
  await tab('Recovery'); await search('Recovery','card-004990');
  assert.equal(await collection('Recovery').locator('tbody > tr').count(),1);
  await tab('Activity'); await search('Messages','Durable message 0 ');
  assert.equal(await collection('Messages').locator('[data-items] > article').count(),1);
  await search('Accepted operations','message-9999');
  await collection('Accepted operations').locator('summary').click();
  assert(await collection('Accepted operations').getByText('Recorded result',{exact:true}).isVisible());
  // Pending search debounce must not operate on a detached panel.
  await direct(collection('Messages'),'input').fill('rapid switch');
  await tab('Work'); await page.waitForTimeout(180);
  assert.equal(await direct(collection('Ready'),'select').inputValue(),'100');
  assert(await page.locator('details.completed').evaluate(node=>node.open));
  await page.screenshot({path:path.join(process.argv[4],'large-desktop.png'),fullPage:false});
  await page.setViewportSize({width:390,height:900});
  for(const name of ['Work','Surfaces','Agents','Working protocol','Checks','Recovery','Activity']) {
    await tab(name);
    assert(!await page.evaluate(()=>document.documentElement.scrollWidth>innerWidth),name+' overflow');
  }
  await page.screenshot({path:path.join(process.argv[4],'large-mobile.png'),fullPage:false});
  await page.evaluate(()=>window.dispatchEvent(new Event('beforeprint')));
  await page.emulateMedia({media:'print'});
  assert.equal(await page.locator('.project:visible').count(),1);
  assert.equal(await page.locator('[role=tabpanel]:visible').count(),7);
  await page.emulateMedia({media:'screen'});
  await page.evaluate(()=>window.dispatchEvent(new Event('afterprint')));
  assert.equal(await page.locator('.panel-content').evaluateAll(nodes=>nodes.filter(node=>node.childNodes.length).length),1);
  const plain = await browser.newPage({javaScriptEnabled:false});
  await plain.goto('file://' + path.resolve(process.argv[3]));
  assert(await plain.locator('noscript .page-fallback:visible').first().isVisible());
  assert.equal(await plain.locator('details.completed[open]').count(),0);
  assert.deepEqual(errors,[]);
  fs.writeFileSync(path.join(process.argv[4],'browser-metrics.json'),JSON.stringify(metrics,null,2)+'\n');
  console.log(JSON.stringify(metrics));
  await browser.close();
})().catch(error=>{console.error(error);process.exit(1)});
