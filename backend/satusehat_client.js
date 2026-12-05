const fs = require('fs');
const path = require('path');

const DEFAULT_AUTH_URL = 'https://api-satusehat-stg.dto.kemkes.go.id/oauth2/v1';
const DEFAULT_FHIR_URL = 'https://api-satusehat-stg.dto.kemkes.go.id/fhir-r4/v1';

const INDO_MONTHS = {
  januari: 1,
  jan: 1,
  februari: 2,
  feb: 2,
  maret: 3,
  mar: 3,
  april: 4,
  apr: 4,
  mei: 5,
  may: 5,
  juni: 6,
  jun: 6,
  juli: 7,
  jul: 7,
  agustus: 8,
  ags: 8,
  agu: 8,
  aug: 8,
  september: 9,
  sep: 9,
  oktober: 10,
  okt: 10,
  oct: 10,
  november: 11,
  nov: 11,
  desember: 12,
  des: 12,
  dec: 12,
};

function loadEnvFile(envFilePath = path.resolve(process.cwd(), '.env')) {
  if (!fs.existsSync(envFilePath)) return;
  const content = fs.readFileSync(envFilePath, 'utf8');
  for (const rawLine of content.split('\n')) {
    const trimmed = rawLine.trim();
    if (!trimmed || trimmed.startsWith('#')) continue;
    const eqIndex = trimmed.indexOf('=');
    if (eqIndex === -1) continue;
    const key = trimmed.slice(0, eqIndex).trim();
    let val = trimmed.slice(eqIndex + 1).trim();
    if (
      (val.startsWith('"') && val.endsWith('"')) ||
      (val.startsWith("'") && val.endsWith("'"))
    ) {
      val = val.slice(1, -1);
    }
    if (process.env[key] === undefined || process.env[key] === '') {
      process.env[key] = val;
    }
  }
}

function getConfig(env = process.env) {
  return {
    authUrl: (env.SATUSEHAT_AUTH_URL || DEFAULT_AUTH_URL).replace(/\/+$/, ''),
    fhirUrl: (env.SATUSEHAT_FHIR_URL || DEFAULT_FHIR_URL).replace(/\/+$/, ''),
    clientId: (env.SATUSEHAT_CLIENT_ID || '').trim(),
    clientSecret: (env.SATUSEHAT_CLIENT_SECRET || '').trim(),
    organizationId: (env.SATUSEHAT_ORG_ID || '').trim(),
    locationId: (env.SATUSEHAT_LOCATION_ID || '').trim(),
    practitionerId: (env.SATUSEHAT_PRACTITIONER_ID || '10009880728').trim(),
  };
}

function isValidNik(nik) {
  return /^\d{16}$/.test(String(nik || '').trim());
}

/**
 * Mengonversi tanggal lahir dari format Indonesia ("12 Juni 2000", "12-06-2000",
 * "12/06/2000") atau ISO ("2000-06-12") menjadi "YYYY-MM-DD" untuk FHIR.
 */
function normalizeBirthDate(rawDob) {
  const clean = String(rawDob || '').trim();
  if (!clean) return null;

  const isoMatch = clean.match(/^(\d{4})-(\d{1,2})-(\d{1,2})/);
  if (isoMatch) {
    const [, y, m, d] = isoMatch;
    return `${y.padStart(4, '0')}-${m.padStart(2, '0')}-${d.padStart(2, '0')}`;
  }

  const slashMatch = clean.match(/^(\d{1,2})[-/](\d{1,2})[-/](\d{4})$/);
  if (slashMatch) {
    const [, d, m, y] = slashMatch;
    return `${y}-${m.padStart(2, '0')}-${d.padStart(2, '0')}`;
  }

  const parts = clean.split(/\s+/);
  if (parts.length >= 3) {
    const day = parseInt(parts[0], 10);
    const month = INDO_MONTHS[parts[1].toLowerCase()];
    const year = parseInt(parts[2], 10);
    if (!Number.isNaN(day) && month && !Number.isNaN(year) && year > 1900) {
      return `${String(year).padStart(4, '0')}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
    }
  }

  const parsed = new Date(clean);
  if (!Number.isNaN(parsed.getTime())) {
    const y = parsed.getFullYear();
    const m = String(parsed.getMonth() + 1).padStart(2, '0');
    const d = String(parsed.getDate()).padStart(2, '0');
    return `${y}-${m}-${d}`;
  }

  return null;
}

function normalizeFhirGender(rawGender) {
  const g = String(rawGender || '').trim().toLowerCase();
  if (!g) return null;
  if (g === 'male' || g === 'laki-laki' || g === 'laki laki' || g === 'pria' || g === 'l') {
    return 'male';
  }
  if (g === 'female' || g === 'perempuan' || g === 'wanita' || g === 'p') {
    return 'female';
  }
  return null;
}

function extractIhsNumber(resourceOrResponse) {
  if (!resourceOrResponse || typeof resourceOrResponse !== 'object') return null;

  if (resourceOrResponse.resourceType === 'Bundle') {
    const entries = Array.isArray(resourceOrResponse.entry) ? resourceOrResponse.entry : [];
    for (const entry of entries) {
      const id = extractIhsNumber(entry?.resource || entry);
      if (id) return id;
    }
    return null;
  }

  if (typeof resourceOrResponse.id === 'string' && resourceOrResponse.id.trim()) {
    return resourceOrResponse.id.trim();
  }
  if (typeof resourceOrResponse.patient_id === 'string' && resourceOrResponse.patient_id.trim()) {
    return resourceOrResponse.patient_id.trim();
  }
  if (typeof resourceOrResponse.data?.patient_id === 'string' && resourceOrResponse.data.patient_id.trim()) {
    return resourceOrResponse.data.patient_id.trim();
  }
  if (typeof resourceOrResponse.data?.id === 'string' && resourceOrResponse.data.id.trim()) {
    return resourceOrResponse.data.id.trim();
  }

  const identifiers = Array.isArray(resourceOrResponse.identifier) ? resourceOrResponse.identifier : [];
  for (const ident of identifiers) {
    if (
      ident &&
      typeof ident.system === 'string' &&
      ident.system.includes('ihs-number') &&
      typeof ident.value === 'string' &&
      ident.value.trim()
    ) {
      return ident.value.trim();
    }
  }
  return null;
}

function extractOperationOutcomeMessage(payload, fallback) {
  if (!payload || typeof payload !== 'object') return fallback;
  if (Array.isArray(payload.issue) && payload.issue.length > 0) {
    const first = payload.issue[0];
    return first.diagnostics || first.details?.text || first.code || fallback;
  }
  return payload.message || payload.error_description || payload.error || fallback;
}

function buildFhirPatientPayload(input) {
  const nik = String(input.nik || '').trim();
  const name = String(input.name || '').trim();
  const gender = normalizeFhirGender(input.gender);
  const birthDate = normalizeBirthDate(input.birthDate || input.dob);
  const phone = String(input.phone || '').trim();
  const email = String(input.email || '').trim();
  const addressLine = String(input.address || input.alamatDetail || '').trim();
  const city = String(input.city || input.kabupatenKota || '').trim();

  const telecom = [];
  if (phone) {
    telecom.push({ system: 'phone', value: phone, use: 'mobile' });
  }
  if (email) {
    telecom.push({ system: 'email', value: email, use: 'home' });
  }

  const address = [];
  if (addressLine || city) {
    address.push({
      use: 'home',
      ...(addressLine ? { line: [addressLine] } : {}),
      ...(city ? { city } : {}),
      country: 'ID',
    });
  }

  return {
    resourceType: 'Patient',
    meta: {
      profile: ['https://fhir.kemkes.go.id/r4/StructureDefinition/Patient'],
    },
    identifier: [
      {
        use: 'official',
        system: 'https://fhir.kemkes.go.id/id/nik',
        value: nik,
      },
    ],
    active: true,
    name: [
      {
        use: 'official',
        text: name,
      },
    ],
    gender,
    birthDate,
    multipleBirthInteger:
      typeof input.multipleBirthInteger === 'number'
        ? input.multipleBirthInteger
        : 0,
    ...(telecom.length > 0 ? { telecom } : {}),
    ...(address.length > 0 ? { address } : {}),
  };
}

class SatuSehatClient {
  constructor(options = {}) {
    this.fetchImpl = options.fetchImpl || globalThis.fetch;
    this.env = options.env || process.env;
    this._cachedToken = null;
    this._tokenExpiresAt = 0;
    this._cachedLocationId = null;
  }

  get config() {
    return getConfig(this.env);
  }

  isConfigured() {
    const cfg = this.config;
    return Boolean(cfg.clientId && cfg.clientSecret);
  }

  async getAccessToken() {
    const cfg = this.config;
    if (!cfg.clientId || !cfg.clientSecret) {
      throw new Error(
        'Kredensial SATUSEHAT Sandbox belum diatur di file .env (SATUSEHAT_CLIENT_ID & SATUSEHAT_CLIENT_SECRET).'
      );
    }

    if (this._cachedToken && Date.now() < this._tokenExpiresAt - 60 * 1000) {
      return this._cachedToken;
    }

    const tokenUrl = `${cfg.authUrl}/accesstoken?grant_type=client_credentials`;
    const body = new URLSearchParams({
      grant_type: 'client_credentials',
      client_id: cfg.clientId,
      client_secret: cfg.clientSecret,
    });

    const resp = await this.fetchImpl(tokenUrl, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: body.toString(),
    });

    const json = await resp.json().catch(() => ({}));
    if (!resp.ok || !json.access_token) {
      const reason = extractOperationOutcomeMessage(
        json,
        `Gagal autentikasi SATUSEHAT (HTTP ${resp.status})`
      );
      throw new Error(reason);
    }

    const expiresInSec = parseInt(json.expires_in || '3599', 10);
    this._cachedToken = json.access_token;
    this._tokenExpiresAt =
      Date.now() + (Number.isNaN(expiresInSec) ? 3599 : expiresInSec) * 1000;
    return this._cachedToken;
  }

  async findPatientByNik(nik, token) {
    const cfg = this.config;
    const identifier = encodeURIComponent(`https://fhir.kemkes.go.id/id/nik|${nik}`);
    const url = `${cfg.fhirUrl}/Patient?identifier=${identifier}`;

    const resp = await this.fetchImpl(url, {
      method: 'GET',
      headers: {
        Authorization: `Bearer ${token}`,
        Accept: 'application/json',
      },
    });

    const json = await resp.json().catch(() => ({}));
    if (!resp.ok) {
      throw new Error(
        extractOperationOutcomeMessage(
          json,
          `Gagal mencari pasien di SATUSEHAT (HTTP ${resp.status})`
        )
      );
    }

    const ihsNumber = extractIhsNumber(json);
    const patientResource = Array.isArray(json.entry) && json.entry.length > 0
      ? json.entry[0].resource || null
      : null;

    return {
      found: Boolean(ihsNumber),
      ihsNumber,
      patient: patientResource,
      raw: json,
    };
  }

  async createPatient(input, token) {
    const cfg = this.config;
    const payload = buildFhirPatientPayload(input);
    const url = `${cfg.fhirUrl}/Patient`;

    const resp = await this.fetchImpl(url, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
        Accept: 'application/json',
      },
      body: JSON.stringify(payload),
    });

    const json = await resp.json().catch(() => ({}));
    if (!resp.ok) {
      throw new Error(
        extractOperationOutcomeMessage(
          json,
          `Gagal mendaftarkan Patient di SATUSEHAT (HTTP ${resp.status})`
        )
      );
    }

    const ihsNumber = extractIhsNumber(json);
    if (!ihsNumber) {
      throw new Error('Respons POST /Patient SATUSEHAT tidak menyertakan IHS Number / ID.');
    }

    return {
      ihsNumber,
      patient: json,
    };
  }

  async resolveLocationId(token) {
    const cfg = this.config;
    if (cfg.locationId) return cfg.locationId;
    if (this._cachedLocationId) return this._cachedLocationId;
    if (!cfg.organizationId) return null;

    const url = `${cfg.fhirUrl}/Location?organization=${encodeURIComponent(cfg.organizationId)}`;
    const resp = await this.fetchImpl(url, {
      method: 'GET',
      headers: {
        Authorization: `Bearer ${token}`,
        Accept: 'application/json',
      },
    });
    const json = await resp.json().catch(() => ({}));
    if (resp.ok && Array.isArray(json.entry) && json.entry.length > 0) {
      const id = json.entry[0]?.resource?.id;
      if (typeof id === 'string' && id.trim()) {
        this._cachedLocationId = id.trim();
        return this._cachedLocationId;
      }
    }
    return null;
  }

  async createEncounter({ ihsNumber, patientName, nik }, token) {
    const cfg = this.config;
    if (!cfg.organizationId || !ihsNumber) return null;

    const locationId = await this.resolveLocationId(token);
    if (!locationId) return null;

    const nowIso = new Date().toISOString();
    const payload = {
      resourceType: 'Encounter',
      identifier: [
        {
          use: 'official',
          system: `http://sys-ids.kemkes.go.id/encounter/${cfg.organizationId}`,
          value: `OBS-${nik}-${Date.now()}`,
        },
      ],
      status: 'arrived',
      class: {
        system: 'http://terminology.hl7.org/CodeSystem/v3-ActCode',
        code: 'AMB',
        display: 'ambulatory',
      },
      subject: {
        reference: `Patient/${ihsNumber}`,
        display: patientName || 'Pasien ObeSight',
      },
      participant: [
        {
          type: [
            {
              coding: [
                {
                  system: 'http://terminology.hl7.org/CodeSystem/v3-ParticipationType',
                  code: 'ATND',
                  display: 'attender',
                },
              ],
            },
          ],
          individual: {
            reference: `Practitioner/${cfg.practitionerId}`,
            display: 'Praktisi ObeSight Sandbox',
          },
        },
      ],
      period: {
        start: nowIso,
      },
      location: [
        {
          location: {
            reference: `Location/${locationId}`,
            display: 'Layanan Skrining ObeSight',
          },
        },
      ],
      statusHistory: [
        {
          status: 'arrived',
          period: {
            start: nowIso,
          },
        },
      ],
      serviceProvider: {
        reference: `Organization/${cfg.organizationId}`,
      },
    };

    const resp = await this.fetchImpl(`${cfg.fhirUrl}/Encounter`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
        Accept: 'application/json',
      },
      body: JSON.stringify(payload),
    });
    const json = await resp.json().catch(() => ({}));
    if (!resp.ok || !json.id) {
      throw new Error(
        extractOperationOutcomeMessage(
          json,
          `Gagal mencatat Encounter di SATUSEHAT (HTTP ${resp.status})`
        )
      );
    }
    return String(json.id).trim();
  }

  /**
   * Alur integrasi NIK -> Resource Patient (+ Encounter log) SATUSEHAT Sandbox:
   * 1. Cek GET /Patient?identifier=https://fhir.kemkes.go.id/id/nik|<nik>
   * 2. Jika belum terdaftar di Sandbox, coba daftarkan via POST /Patient
   * 3. Jika SATUSEHAT_ORG_ID tersedia dan IHS Number berhasil didapat,
   *    kirim POST /Encounter agar tercatat Sukses di Log Transaksi FHIR Portal SATUSEHAT.
   */
  async registerOrLookupPatient(input) {
    const nik = String(input?.nik || '').trim();
    if (!isValidNik(nik)) {
      return {
        success: false,
        statusCode: 400,
        status: 'invalid_input',
        message: 'NIK harus terdiri dari tepat 16 digit angka.',
      };
    }

    const name = String(input?.name || '').trim();
    const gender = normalizeFhirGender(input?.gender);
    const birthDate = normalizeBirthDate(input?.birthDate || input?.dob);

    if (!name || !gender || !birthDate) {
      return {
        success: false,
        statusCode: 400,
        status: 'invalid_input',
        message:
          'Untuk mendaftarkan resource Patient, nama lengkap, jenis kelamin, dan tanggal lahir wajib diisi.',
      };
    }

    if (!this.isConfigured()) {
      return {
        success: false,
        statusCode: 503,
        status: 'not_configured',
        message:
          'SATUSEHAT_CLIENT_ID dan SATUSEHAT_CLIENT_SECRET Sandbox belum diisi di file .env backend.',
      };
    }

    try {
      const token = await this.getAccessToken();
      const lookup = await this.findPatientByNik(nik, token);
      if (lookup.found) {
        let encounterId = null;
        try {
          encounterId = await this.createEncounter(
            { ihsNumber: lookup.ihsNumber, patientName: name, nik },
            token
          );
        } catch (_) {
          // Encounter opsional; verifikasi IHS tetap berhasil
        }
        return {
          success: true,
          statusCode: 200,
          action: 'found',
          status: 'verified',
          ihsNumber: lookup.ihsNumber,
          ...(encounterId ? { encounterId } : {}),
          nik,
          patient: lookup.patient,
          message: encounterId
            ? `NIK terverifikasi & tercatat di Log SATUSEHAT (IHS: ${lookup.ihsNumber}, Encounter: ${encounterId}).`
            : `NIK sudah terdaftar di SATUSEHAT Sandbox (IHS: ${lookup.ihsNumber}).`,
        };
      }

      const created = await this.createPatient(
        { ...input, nik, name, gender, birthDate },
        token
      );
      let encounterId = null;
      try {
        encounterId = await this.createEncounter(
          { ihsNumber: created.ihsNumber, patientName: name, nik },
          token
        );
      } catch (_) {}
      return {
        success: true,
        statusCode: 201,
        action: 'created',
        status: 'created',
        ihsNumber: created.ihsNumber,
        ...(encounterId ? { encounterId } : {}),
        nik,
        patient: created.patient,
        message: encounterId
          ? `Pasien didaftarkan & tercatat di Log SATUSEHAT (IHS: ${created.ihsNumber}, Encounter: ${encounterId}).`
          : `Pasien berhasil didaftarkan ke SATUSEHAT Sandbox (IHS: ${created.ihsNumber}).`,
      };
    } catch (err) {
      return {
        success: false,
        statusCode: 502,
        status: 'error',
        message: err?.message || 'Terjadi kesalahan saat menghubungi SATUSEHAT Sandbox.',
      };
    }
  }
}

async function handleSatuSehatHttp(req, res, { client = new SatuSehatClient() } = {}) {
  const sendJson = (statusCode, payload) => {
    res.writeHead(statusCode, {
      'Content-Type': 'application/json',
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type, Authorization',
    });
    res.end(JSON.stringify(payload));
  };

  if (req.method === 'OPTIONS') {
    res.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type, Authorization',
    });
    res.end();
    return true;
  }

  const reqPath = (req.url || '').split('?')[0];

  if (req.method === 'GET' && reqPath === '/api/satusehat/health') {
    loadEnvFile();
    sendJson(200, {
      success: true,
      configured: client.isConfigured(),
      environment: 'sandbox',
      authUrl: client.config.authUrl,
      fhirUrl: client.config.fhirUrl,
    });
    return true;
  }

  if (req.method === 'POST' && reqPath === '/api/satusehat/patient') {
    loadEnvFile();
    const rawBody = await new Promise((resolve) => {
      let data = '';
      req.on('data', (chunk) => {
        data += chunk;
      });
      req.on('end', () => {
        try {
          resolve(data ? JSON.parse(data) : {});
        } catch (_) {
          resolve({});
        }
      });
    });

    const result = await client.registerOrLookupPatient(rawBody);
    sendJson(result.statusCode || (result.success ? 200 : 400), result);
    return true;
  }

  return false;
}

module.exports = {
  SatuSehatClient,
  buildFhirPatientPayload,
  extractIhsNumber,
  handleSatuSehatHttp,
  isValidNik,
  loadEnvFile,
  normalizeBirthDate,
  normalizeFhirGender,
};
