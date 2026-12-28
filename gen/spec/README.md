# The specification

`resend.yaml` is the OpenAPI specification of Resend's API, as
`resend.yaml` in the repository
[resend/resend-openapi](https://github.com/resend/resend-openapi) has it
at the commit that `VERSION` names, unmodified. `VERSION` also has its
SHA-256 and the day it was fetched. `../update-spec.sh` fetches it again.

The specification and its descriptions, which the bindings in `api/` and
`webhooks/event.mli` copy as their documentation, are Resend's, under the
MIT licence in `LICENSE`.
