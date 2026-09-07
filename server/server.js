'use strict';

require('dotenv').config();

const express = require('express');
const crypto = require('crypto');
const path = require('path');

const {
  CYBS_MERCHANT_ID,
  CYBS_API_KEY_ID,
  CYBS_SHARED_SECRET,
  CYBS_HOST = 'apitest.cybersource.com',
  PUBLIC_ORIGIN,
  PORT = 5000,
} = process.env;

for (const [name, val] of Object.entries({
  CYBS_MERCHANT_ID,
  CYBS_API_KEY_ID,
  CYBS_SHARED_SECRET,
  PUBLIC_ORIGIN,
})) {
  if (!val) {
    console.warn(`[config] Missing env var ${name} — copy server/.env.example to server/.env and fill it in.`);
  }
}

const app = express();
app.use(express.json());

// Apple Pay domain verification file. Must be served with no extension and a
// plain-text content type; express.static ignores dotfiles/dot-directories by
// default, so this needs an explicit route rather than relying on the static
// middleware below.
app.get('/.well-known/apple-developer-merchantid-domain-association', (req, res) => {
  res.type('text/plain');
  res.sendFile(path.join(__dirname, 'public', '.well-known', 'apple-developer-merchantid-domain-association'));
});

app.use(express.static(path.join(__dirname, 'public')));

/**
 * Cybersource HTTP Signature auth (HMAC-SHA256 over host/date/request-target/digest/merchant-id).
 * Matches the "HTTP Signature" auth profile described in the Getting Started with REST guide.
 */
function buildSignatureHeaders(method, requestPath, body) {
  const date = new Date().toUTCString();
  const digest = 'SHA-256=' + crypto.createHash('sha256').update(body).digest('base64');

  const signingString = [
    `host: ${CYBS_HOST}`,
    `date: ${date}`,
    `request-target: ${method.toLowerCase()} ${requestPath}`,
    `digest: ${digest}`,
    `v-c-merchant-id: ${CYBS_MERCHANT_ID}`,
  ].join('\n');

  const signature = crypto
    .createHmac('sha256', Buffer.from(CYBS_SHARED_SECRET, 'base64'))
    .update(signingString)
    .digest('base64');

  const signatureHeader =
    `keyid="${CYBS_API_KEY_ID}",algorithm="HmacSHA256",` +
    `headers="host date request-target digest v-c-merchant-id",` +
    `signature="${signature}"`;

  return {
    Host: CYBS_HOST,
    Date: date,
    Digest: digest,
    'v-c-merchant-id': CYBS_MERCHANT_ID,
    Signature: signatureHeader,
    'Content-Type': 'application/json;charset=utf-8',
    'v-c-correlation-id': crypto.randomUUID(),
  };
}

/**
 * POST /api/session
 * Body: { amount?: string, currency?: string }
 * Calls Cybersource's Sessions API to create a capture context and returns it
 * (as a signed JWT string) to the client. This is the ONLY call that needs your
 * merchant credentials, which is why it must stay server-side.
 */
app.post('/api/session', async (req, res) => {
  if (!CYBS_MERCHANT_ID || !CYBS_API_KEY_ID || !CYBS_SHARED_SECRET || !PUBLIC_ORIGIN) {
    return res.status(500).json({ error: 'Server is missing Cybersource config. Check server/.env.' });
  }

  const { amount = '21.00', currency = 'USD' } = req.body || {};
  const requestPath = '/uc/v1/sessions';

  const requestBody = JSON.stringify({
    targetOrigins: [PUBLIC_ORIGIN],
    locale: 'en_US',
    country: 'US',

    allowedPaymentTypes: ['PANENTRY', 'GOOGLEPAY', 'CLICKTOPAY', 'APPLEPAY'],
    allowedCardNetworks: ['VISA', 'MASTERCARD', 'AMEX'],

    captureMandate: {
      billingType: 'PARTIAL',
      requestEmail: true,
      requestPhone: false,
      requestShipping: false,
      showConfirmationStep: true,
    },

    // completeMandate lets Unified Checkout orchestrate authorization for you
    // (no separate server-side payments call needed for this POC).
    completeMandate: {
      type: 'CAPTURE',
      decisionManager: false,
      consumerAuthentication: 'NONE',
    },

    data: {
      orderInformation: {
        amountDetails: {
          totalAmount: String(amount),
          currency: String(currency),
        },
      },
    },
  });

  try {
    const headers = buildSignatureHeaders('POST', requestPath, requestBody);
    const cybsResponse = await fetch(`https://${CYBS_HOST}${requestPath}`, {
      method: 'POST',
      headers,
      body: requestBody,
    });

    const text = await cybsResponse.text();

    if (!cybsResponse.ok) {
      console.error('Cybersource /uc/v1/sessions error', cybsResponse.status, text);
      return res.status(cybsResponse.status).json({ error: text });
    }

    // The Sessions API returns the capture context as a raw JWT (application/jwt).
    res.json({ captureContext: text.trim() });
  } catch (err) {
    console.error(err);
    res.status(500).json({ error: err.message });
  }
});

app.listen(PORT, () => {
  console.log(`Unified Checkout POC backend listening on http://localhost:${PORT}`);
  console.log(`Checkout page will be served at ${PUBLIC_ORIGIN || '(set PUBLIC_ORIGIN)'}/checkout.html`);
});
