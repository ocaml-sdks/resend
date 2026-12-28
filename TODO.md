# To do

- The live check: `checks/live/check.exe` has not run against Resend
  yet, with or without `--send`. The local stand-in's answers follow
  Resend's documentation; that of a repeated idempotency key is assumed
  to be the first email's id.
- Webhooks: not checked against a real delivery, which needs a public
  endpoint. The signature is checked against Svix's test vector, and the
  events against a payload shaped like Resend's examples.
- Sending an email with an idempotency key, and only then, could be
  marked as safe to retry by the generated `Emails.send`, rather than by
  the caller with `Openapi_runtime.with_idempotent`.
- Release 0.1.0, after openapi-gen's.
