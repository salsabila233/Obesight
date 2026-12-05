const assert = require('assert');
const http = require('http');
const {
  SatuSehatClient,
  buildFhirPatientPayload,
  extractIhsNumber,
  handleSatuSehatHttp,
  normalizeBirthDate,
  normalizeFhirGender,
} = require('./satusehat_client');

async function run() {
  // 1. Date & gender normalization
  assert.strictEqual(normalizeBirthDate('12 Juni 2000'), '2000-06-12');
  assert.strictEqual(normalizeBirthDate('1995-08-17'), '1995-08-17');
  assert.strictEqual(normalizeBirthDate('01/02/1998'), '1998-02-01');
  assert.strictEqual(normalizeFhirGender('Perempuan'), 'female');
  assert.strictEqual(normalizeFhirGender('Laki-laki'), 'male');

  // 2. FHIR Patient payload construction
  const payload = buildFhirPatientPayload({
    nik: '3515123456789012',
    name: 'Siti Aminah',
    gender: 'Perempuan',
    dob: '15 Agustus 2001',
    phone: '081234567890',
    email: 'siti@mail.com',
    address: 'Jl. Merdeka No. 1',
    city: 'Kota Bandung',
  });
  assert.strictEqual(payload.resourceType, 'Patient');
  assert.strictEqual(payload.identifier[0].system, 'https://fhir.kemkes.go.id/id/nik');
  assert.strictEqual(payload.identifier[0].value, '3515123456789012');
  assert.strictEqual(payload.gender, 'female');
  assert.strictEqual(payload.birthDate, '2001-08-15');
  assert.strictEqual(payload.active, true);

  // 3. Flow: GET returns empty Bundle -> automatically calls POST /Patient and extracts IHS
  const calls = [];
  const mockFetch = async (url, init = {}) => {
    calls.push({ url, method: init.method || 'GET', body: init.body });
    if (url.includes('/oauth2/v1/accesstoken')) {
      return {
        ok: true,
        status: 200,
        json: async () => ({ access_token: 'mock_token_123', expires_in: '3600' }),
      };
    }
    if (url.includes('/fhir-r4/v1/Patient?identifier=') && init.method === 'GET') {
      return {
        ok: true,
        status: 200,
        json: async () => ({ resourceType: 'Bundle', type: 'searchset', total: 0, entry: [] }),
      };
    }
    if (url.endsWith('/fhir-r4/v1/Patient') && init.method === 'POST') {
      return {
        ok: true,
        status: 201,
        json: async () => ({
          resourceType: 'Patient',
          id: 'P10000009999',
          identifier: [
            { system: 'https://fhir.kemkes.go.id/id/nik', value: '3515123456789012' },
          ],
        }),
      };
    }
    throw new Error(`Unexpected fetch: ${init.method} ${url}`);
  };

  const client = new SatuSehatClient({
    fetchImpl: mockFetch,
    env: {
      SATUSEHAT_CLIENT_ID: 'test_client_id',
      SATUSEHAT_CLIENT_SECRET: 'test_client_secret',
    },
  });

  const createdRes = await client.registerOrLookupPatient({
    nik: '3515123456789012',
    name: 'Siti Aminah',
    gender: 'Perempuan',
    dob: '15 Agustus 2001',
  });
  assert.strictEqual(createdRes.success, true);
  assert.strictEqual(createdRes.action, 'created');
  assert.strictEqual(createdRes.ihsNumber, 'P10000009999');
  assert.strictEqual(calls.length, 3); // token + GET + POST

  // 4. Flow: GET finds existing patient -> skips POST /Patient and reuses cached token
  const mockFetchFound = async (url, init = {}) => {
    calls.push({ url, method: init.method || 'GET' });
    if (url.includes('/fhir-r4/v1/Patient?identifier=') && init.method === 'GET') {
      return {
        ok: true,
        status: 200,
        json: async () => ({
          resourceType: 'Bundle',
          total: 1,
          entry: [{ resource: { resourceType: 'Patient', id: 'P20000001234' } }],
        }),
      };
    }
    throw new Error(`Unexpected fetch when found: ${init.method} ${url}`);
  };
  client.fetchImpl = mockFetchFound;
  const foundRes = await client.registerOrLookupPatient({
    nik: '3273246309870001',
    name: 'Budi Santoso',
    gender: 'Laki-laki',
    dob: '1990-01-01',
  });
  assert.strictEqual(foundRes.success, true);
  assert.strictEqual(foundRes.action, 'found');
  assert.strictEqual(foundRes.ihsNumber, 'P20000001234');
  assert.strictEqual(calls.length, 4); // token cached! only 1 extra GET call

  // 5. Extract helper supports Apigee patient_id wrapper too
  assert.strictEqual(
    extractIhsNumber({ success: true, data: { patient_id: '100000030009' } }),
    '100000030009'
  );

  // 6. Real HTTP server handler check (/api/satusehat/health and /api/satusehat/patient)
  const server = http.createServer(async (req, res) => {
    const handled = await handleSatuSehatHttp(req, res, { client });
    if (handled || res.headersSent) return;
    res.writeHead(404);
    res.end();
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const addr = server.address();
  try {
    const healthResp = await fetch(`http://127.0.0.1:${addr.port}/api/satusehat/health`);
    const healthJson = await healthResp.json();
    assert.strictEqual(healthResp.status, 200);
    assert.strictEqual(healthJson.success, true);

    const httpResp = await fetch(`http://127.0.0.1:${addr.port}/api/satusehat/patient`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        nik: '3273246309870001',
        name: 'Budi Santoso',
        gender: 'Laki-laki',
        dob: '1 Januari 1990',
      }),
    });
    const httpJson = await httpResp.json();
    assert.strictEqual(httpResp.status, 200);
    assert.strictEqual(httpJson.success, true);
    assert.strictEqual(httpJson.ihsNumber, 'P20000001234');
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }

  // 7. Auto POST /Encounter when SATUSEHAT_ORG_ID is configured
  const encClient = new SatuSehatClient({
    env: {
      SATUSEHAT_CLIENT_ID: 'cid',
      SATUSEHAT_CLIENT_SECRET: 'csec',
      SATUSEHAT_ORG_ID: 'org-123',
    },
    fetchImpl: async (url, init = {}) => {
      if (url.includes('/oauth2/v1/accesstoken')) {
        return { ok: true, status: 200, json: async () => ({ access_token: 'tok', expires_in: '3600' }) };
      }
      if (url.includes('/Patient?identifier=')) {
        return {
          ok: true,
          status: 200,
          json: async () => ({
            resourceType: 'Bundle',
            total: 1,
            entry: [{ resource: { resourceType: 'Patient', id: 'P20395586579' } }],
          }),
        };
      }
      if (url.includes('/Location?organization=org-123')) {
        return {
          ok: true,
          status: 200,
          json: async () => ({ entry: [{ resource: { resourceType: 'Location', id: 'loc-999' } }] }),
        };
      }
      if (url.endsWith('/Encounter') && init.method === 'POST') {
        const body = JSON.parse(init.body);
        assert.strictEqual(body.subject.reference, 'Patient/P20395586579');
        assert.strictEqual(body.location[0].location.reference, 'Location/loc-999');
        assert.strictEqual(body.serviceProvider.reference, 'Organization/org-123');
        return { ok: true, status: 201, json: async () => ({ resourceType: 'Encounter', id: 'enc-001' }) };
      }
      throw new Error(`Unexpected url in enc test: ${url}`);
    },
  });
  const encRes = await encClient.registerOrLookupPatient({
    nik: '3273246309870001',
    name: 'Pasien Encounter',
    gender: 'Perempuan',
    dob: '1990-01-01',
  });
  assert.strictEqual(encRes.success, true);
  assert.strictEqual(encRes.ihsNumber, 'P20395586579');
  assert.strictEqual(encRes.encounterId, 'enc-001');

  console.log('All SATUSEHAT backend tests passed!');
}

run().catch((err) => {
  console.error(err);
  process.exit(1);
});
