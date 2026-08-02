// In Dart, `const` means this value is fixed at compile time — it can never
// change while the app runs. Config values like a base URL are a good fit
// for `const` because they shouldn't vary between app runs.

/// Base URL of your backend (the Node server in ../server).
///
/// This MUST be:
///  1. A real public HTTPS URL (not localhost) — a physical phone can't
///     reach your laptop's "localhost", and Google Pay/Apple Pay do domain
///     checks that reject non-HTTPS or non-public origins.
///  2. Exactly equal (scheme + host + port) to the `PUBLIC_ORIGIN` value you
///     put in server/.env — Unified Checkout refuses to load if the page's
///     origin doesn't match what the server told Cybersource to expect.
///
/// TODO: replace this with your own domain before running the app.
const String kBaseUrl = 'https://014e-86-97-230-211.ngrok-free.app';
