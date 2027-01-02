import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const locationsData = JSON.parse(
  readFileSync(join(root, 'dhankund_official_site/src/lib/locations-data.json'), 'utf8')
);
const locationsPageSrc = readFileSync(
  join(root, 'dhankund_official_site/src/app/locations/page.tsx'),
  'utf8'
);
const cityPageSrc = readFileSync(
  join(root, 'dhankund_official_site/src/app/locations/[slug]/page.tsx'),
  'utf8'
);
const leadFormSrc = readFileSync(
  join(root, 'dhankund_official_site/src/components/LocationLeadForm.tsx'),
  'utf8'
);
const navbarSrc = readFileSync(
  join(root, 'dhankund_official_site/src/components/Navbar.tsx'),
  'utf8'
);
const footerSrc = readFileSync(
  join(root, 'dhankund_official_site/src/components/Footer.tsx'),
  'utf8'
);
const homeSrc = readFileSync(
  join(root, 'dhankund_official_site/src/app/page.tsx'),
  'utf8'
);
const siteWorkerSrc = readFileSync(
  join(root, 'dhankund_official_site/worker.js'),
  'utf8'
);
const rootWorkerSrc = readFileSync(join(root, 'worker.js'), 'utf8');

test('Pan-India locations dataset includes all 21 states/UTs, all 55 MP districts, and unique SEO slugs', () => {
  assert.equal(locationsData.length, 21, 'Expected exactly 21 states/UTs');

  const expectedStates = [
    'Madhya Pradesh',
    'Rajasthan',
    'Uttar Pradesh',
    'Chhattisgarh',
    'Maharashtra',
    'Gujarat',
    'New Delhi',
    'Haryana',
    'Punjab',
    'Uttarakhand',
    'Himachal Pradesh',
    'Jammu and Kashmir',
    'Andhra Pradesh',
    'Telangana',
    'Karnataka',
    'Tamil Nadu',
    'Kerala',
    'Goa',
    'Odisha',
    'Jharkhand',
    'West Bengal',
  ];
  const actualStates = locationsData.map((s) => s.state);
  for (const st of expectedStates) {
    assert.ok(actualStates.includes(st), `Missing state: ${st}`);
  }

  const mp = locationsData.find((s) => s.state === 'Madhya Pradesh');
  assert.ok(mp, 'Madhya Pradesh entry must exist');
  assert.equal(mp.cities.length, 55, 'Madhya Pradesh must include all 55 districts');

  const allCities = locationsData.flatMap((s) => s.cities);
  assert.ok(allCities.length >= 189, `Expected >= 189 cities, got ${allCities.length}`);

  const slugs = new Set();
  for (const city of allCities) {
    assert.match(city.slug, /^[a-z0-9-]+$/, `Invalid slug: ${city.slug}`);
    assert.ok(!slugs.has(city.slug), `Duplicate city slug: ${city.slug}`);
    slugs.add(city.slug);
  }

  // Spot-check key cities across every region requested
  for (const reqSlug of [
    'agar-malwa', 'indore', 'bhopal', 'maihar', 'mauganj', 'pandhurna', 'vidisha',
    'jaipur', 'bhiwadi', 'alwar', 'sikar',
    'kanpur', 'lucknow', 'prayagraj', 'noida',
    'raipur', 'bhilai-durg',
    'mumbai', 'chhatrapati-sambhajinagar', 'navi-mumbai',
    'ahmedabad', 'surat', 'gandhinagar',
    'visakhapatnam', 'vijayawada',
    'bhubaneswar', 'berhampur',
    'hyderabad', 'warangal',
    'vasco-da-gama', 'panaji',
    'bengaluru', 'hubballi-dharwad',
    'chennai', 'tiruchirappalli', 'thoothukudi',
    'thiruvananthapuram', 'kochi',
    'jamshedpur', 'ranchi',
    'kolkata', 'siliguri', 'kharagpur',
    'new-delhi',
    'faridabad', 'gurugram', 'ambala',
    'ludhiana', 'mohali',
    'dehradun', 'haldwani', 'rishikesh',
    'shimla', 'dharamshala', 'paonta-sahib', 'manali',
    'srinagar', 'jammu', 'kathua',
  ]) {
    assert.ok(slugs.has(reqSlug), `Missing expected city slug: ${reqSlug}`);
  }
});

test('Official website wires /locations directory, /locations/[slug] SEO pages, navigation, sitemap, and CRM lead sync', () => {
  assert.ok(existsSync(join(root, 'dhankund_official_site/src/components/LocationsDirectory.tsx')));
  assert.ok(existsSync(join(root, 'dhankund_official_site/src/components/LocationLeadForm.tsx')));

  assert.ok(locationsPageSrc.includes('LocationsDirectory'));
  assert.ok(locationsPageSrc.includes('LocationLeadForm'));
  assert.ok(locationsPageSrc.includes('"@type": "FinancialService"'));

  assert.ok(cityPageSrc.includes('generateStaticParams'));
  assert.ok(cityPageSrc.includes('generateMetadata'));
  assert.ok(cityPageSrc.includes('"@type": "FAQPage"'));
  assert.ok(cityPageSrc.includes('"@type": "BreadcrumbList"'));
  assert.ok(cityPageSrc.includes('LocationLeadForm'));

  assert.ok(leadFormSrc.includes('/api/contact'));
  assert.ok(navbarSrc.includes('href: "/locations"'));
  assert.ok(footerSrc.includes('href="/locations"'));
  assert.ok(homeSrc.includes('href="/locations"'));

  assert.ok(siteWorkerSrc.includes('locations-data.json'));
  assert.ok(siteWorkerSrc.includes('loc: `${siteUrl}/locations`'));
  assert.ok(siteWorkerSrc.includes('/locations/${encodeURIComponent(city.slug)}'));
  assert.ok(rootWorkerSrc.includes('Website Location Lead'));
});
