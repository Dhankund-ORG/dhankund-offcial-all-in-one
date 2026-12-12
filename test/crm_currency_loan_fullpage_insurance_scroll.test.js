import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const workerSrc = readFileSync(join(root, 'worker.js'), 'utf8');
const schemaSrc = readFileSync(join(root, 'schema.sql'), 'utf8');
const openApiSrc = readFileSync(join(root, 'worker/openapi.js'), 'utf8');
const deployApiSrc = readFileSync(join(root, '.github/workflows/deploy_api.yml'), 'utf8');
const loansPageSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/loans_page.dart'), 'utf8');
const loanFormSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/loan_lead_form_page.dart'), 'utf8');
const loanFetchSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/loan_financial_fetch_page.dart'), 'utf8');
const insuranceSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/insurance_applications_page.dart'), 'utf8');
const dailyLeadsSrc = readFileSync(join(root, 'dhankund_crm/lib/screens/pages/daily_leads_page.dart'), 'utf8');
const currencySrc = readFileSync(join(root, 'dhankund_crm/lib/utils/indian_currency.dart'), 'utf8');
const loanHelpersSrc = readFileSync(join(root, 'dhankund_crm/lib/utils/loan_form_helpers.dart'), 'utf8');

test('Schema, Worker API, OpenAPI, and Deploy Workflow wire conditional loan fields & financial fetch routes', () => {
  for (const col of [
    'salary_slip_3m_available',
    'itr_3y_available',
    'mode_of_salary',
    'mode_of_income',
    'financial_verifications',
  ]) {
    assert.ok(schemaSrc.includes(col), `schema.sql missing column ${col}`);
    assert.ok(workerSrc.includes(col), `worker.js missing column ${col}`);
  }

  assert.ok(workerSrc.includes("app.put('/api/v1/loans/:id/financial-verifications', requireAdmin"));
  assert.ok(workerSrc.includes("app.post('/api/v1/loans/:id/financial-fetch', requireAdmin"));
  assert.ok(openApiSrc.includes("'/api/v1/loans/{id}/financial-verifications'"));
  assert.ok(openApiSrc.includes("'/api/v1/loans/{id}/financial-fetch'"));
  assert.ok(deployApiSrc.includes('CIBIL_API_URL'));
  assert.ok(deployApiSrc.includes('BANK_STATEMENT_API_URL'));
  assert.ok(deployApiSrc.includes('ITR_API_URL'));
});

test('Loan Pipelines opens full-page editor + Page 2 Financial Fetch for Applicant & Co-Applicants', () => {
  assert.ok(loansPageSrc.includes('LoanLeadFormPage'));
  assert.ok(loansPageSrc.includes('LoanFinancialFetchPage'));
  assert.ok(!loansPageSrc.includes('void _showAddLeadDialog'));

  // Conditional options for non-PL / non-BL
  assert.ok(loanHelpersSrc.includes("normalized == 'personal loan' || normalized == 'business loan'"));
  assert.ok(loanFormSrc.includes('Is Last 3 Month Salary Slip Available'));
  assert.ok(loanFormSrc.includes('Is Last 3 Years ITR Available'));
  assert.ok(loanFormSrc.includes('Mode of Salary'));
  assert.ok(loanFormSrc.includes('Mode of Income'));

  // Property papers excluded for PL, BL, Credit Card
  assert.ok(loanHelpersSrc.includes("normalized == 'credit card'"));
  assert.ok(loanFormSrc.includes('if (requiresPropertyPapers(_loanType))'));

  // Page 2 Financial Fetch options for both Applicant & Co-Applicants
  assert.ok(loanFetchSrc.includes('Fetch CIBIL Score'));
  assert.ok(loanFetchSrc.includes('Fetch Bank Statement'));
  assert.ok(loanFetchSrc.includes('Fetch ITR'));
  assert.ok(loanFetchSrc.includes('Co-Applicant'));
});

test('CRM wires Indian comma currency formatter, Insurance Add New Lead, and Daily Leads auto-scrolling filters', () => {
  assert.ok(currencySrc.includes('IndianNumberInputFormatter'));
  assert.ok(currencySrc.includes('formatIndianAmount'));

  assert.ok(insuranceSrc.includes('Add New Lead'));
  assert.ok(insuranceSrc.includes('_showAddInsuranceLeadDialog'));
  assert.ok(insuranceSrc.includes('createInsuranceApplication'));
  assert.ok(insuranceSrc.includes('IndianNumberInputFormatter'));

  assert.ok(dailyLeadsSrc.includes('CustomScrollView'));
  assert.ok(dailyLeadsSrc.includes('SliverToBoxAdapter'));
  assert.ok(dailyLeadsSrc.includes('SliverList'));
  assert.ok(dailyLeadsSrc.includes('IndianNumberInputFormatter'));
});
