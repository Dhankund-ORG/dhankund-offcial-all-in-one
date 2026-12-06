import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const navbarSrc = readFileSync(join(root, 'dhankund_official_site/src/components/Navbar.tsx'), 'utf8');
const footerSrc = readFileSync(join(root, 'dhankund_official_site/src/components/Footer.tsx'), 'utf8');
const homeSrc = readFileSync(join(root, 'dhankund_official_site/src/app/page.tsx'), 'utf8');
const aboutSrc = readFileSync(join(root, 'dhankund_official_site/src/app/about/page.tsx'), 'utf8');
const siteWorkerSrc = readFileSync(join(root, 'dhankund_official_site/worker.js'), 'utf8');
const checkupSrc = readFileSync(
  join(root, 'DSA-Banker-flutter app/lib/presentation/customer_app/financial_checkup_screen.dart'),
  'utf8'
);

test('official site branding shows full corporate name in header and both group companies in footer', () => {
  assert.ok(existsSync(join(root, 'dhankund_official_site/public/images/dhankund-logo.png')));
  assert.ok(existsSync(join(root, 'dhankund_official_site/public/images/dhankund-logo-96.png')));
  assert.ok(navbarSrc.includes('DHANKUND GLOBAL PRIVATE LIMITED'));
  assert.ok(footerSrc.includes('Dhankund Global Private Limited'));
  assert.ok(footerSrc.includes('Dhankund Loan Service'));
  assert.ok(siteWorkerSrc.includes('Dhankund Global Private Limited'));
  assert.ok(siteWorkerSrc.includes('Dhankund Loan Service'));
});

test('home and about pages cover corporate DSA scale, banks/NBFCs, builder loans, and 5 Cr to 500 Cr project loans', () => {
  for (const snippet of [
    'Corporate DSA',
    'Government Banks',
    'Private Banks',
    'NBFCs',
    '5 Crore',
    '500 Crore',
    'new builder',
  ]) {
    assert.ok(
      homeSrc.toLowerCase().includes(snippet.toLowerCase()),
      'Home page missing required positioning: ' + snippet
    );
    assert.ok(
      aboutSrc.toLowerCase().includes(snippet.toLowerCase()),
      'About page missing required positioning: ' + snippet
    );
  }
});

test('about page has Google SEO structured data and high sitemap priority', () => {
  assert.ok(aboutSrc.includes('"@type": "AboutPage"'));
  assert.ok(aboutSrc.includes('"@type": "BreadcrumbList"'));
  assert.ok(aboutSrc.includes('"@type": "OfferCatalog"'));
  assert.ok(siteWorkerSrc.includes('loc: `${siteUrl}/about`'));
  assert.ok(siteWorkerSrc.includes('priority: "0.9"'));
});

test('DSA mobile app integrates official free CRIF credit score portal honestly', () => {
  assert.ok(checkupSrc.includes('https://www.crifscore.com/'));
  assert.ok(checkupSrc.includes('launchUrl'));
  assert.ok(checkupSrc.includes('Free CRIF Credit Score'));
});
