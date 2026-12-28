# Changes

## Unreleased

- The first version: Resend's API, generated from its OpenAPI
  specification, with runners for Lwt, Eio and Async that follow its
  pages and wait out its rate limits. `resend-api.webhooks` checks the
  signatures of its webhooks, as Svix signs them, with a previous secret
  too while one replaces it, and decodes their events into a variant
  generated from the specification's webhooks.
- A send with an idempotency key is retried after a failure, as a read
  is, since Resend sends it once: openapi-gen marks the operations that
  take a key. A client can space its requests, to stay under a plan's
  rate (`Client.from_env ~pacing`).
