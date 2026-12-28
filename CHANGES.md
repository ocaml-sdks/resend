# Changes

## Unreleased

- The first version: Resend's API, generated from its OpenAPI
  specification, with runners for Lwt, Eio and Async that follow its
  pages and wait out its rate limits. `resend-api.webhooks` checks the
  signatures of its webhooks, as Svix signs them, with a previous secret
  too while one replaces it, and decodes their events into a variant
  generated from the specification's webhooks.
