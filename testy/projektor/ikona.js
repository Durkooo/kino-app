// Ikona appky do ponuky televízora: 512 × 423, znak Kina na celej ploche.
const { chromium } = require('playwright'), fs = require('fs'), path = require('path');
(async () => {
  const web = path.join(__dirname, '../web'), svg = fs.readFileSync(web + '/ikona.svg', 'utf8').replace(' rx="224"', '').replace('viewBox="0 0 1024 1024"', 'viewBox="0 89 1024 846" width="512" height="423"').replace('<rect width="1024" height="1024"', '<rect y="89" width="1024" height="846"');
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: 512, height: 423 } });
  await p.setContent(`<style>body{margin:0}svg{display:block}</style>${svg}`); await p.screenshot({ path: web + '/appka/ikona.png' }); await b.close();
})();
