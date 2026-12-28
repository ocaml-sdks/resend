(lang dune 3.18)
(name resend-api)
(generate_opam_files true)
(license ISC)
(authors "Jérôme Vouillon")
(maintainers "Jérôme Vouillon <jerome.vouillon@gmail.com>")
(source (github ocaml-sdks/resend))
(documentation https://ocaml-sdks.github.io/resend/)
(maintenance_intent "(latest)")

(package
 (name resend-api)
 (synopsis "Bindings for Resend's email API, generated from Resend's OpenAPI specification")
 (description "All of the operations of Resend's API (emails sent and received, domains, API keys, templates, contacts, audiences and segments, broadcasts, webhooks, inboxes, ...), one module per group (Resend_api.Emails, Resend_api.Domains, Resend_api.Contacts, ...), with a type and a jsont codec for each schema. An operation describes a request and decodes its response, without I/O: run it with resend-api-lwt, resend-api-eio or resend-api-async. resend-api.webhooks checks the signatures of Resend's webhooks and decodes their events.")
 (tags (resend email openapi webhooks))
 (depends (ocaml (>= 4.14)) dune (openapi-runtime (>= 0.1.0)) (jsont (>= 0.4.0)) (bytesrw (>= 0.1.0)) (ptime (>= 1.2.0))))

(package
 (name resend-api-lwt)
 (synopsis "Run Resend's API operations with Lwt, natively and in JavaScript")
 (description "openapi-lwt with Resend's base URL, API key and pages. Natively, openapi-lwt sends the requests with httpc; a program compiled with js_of_ocaml or wasm_of_ocaml links openapi-lwt-js.")
 (tags (resend email lwt))
 (depends (ocaml (>= 4.14)) dune (resend-api (= :version)) (openapi-runtime (>= 0.1.0)) (openapi-lwt (>= 0.1.0)) (lwt (>= 5.7.0))))

(package
 (name resend-api-eio)
 (synopsis "Run Resend's API operations with Eio")
 (description "openapi-eio with Resend's base URL, API key and pages. openapi-eio sends the requests with httpc.")
 (tags (resend email eio))
 (depends (ocaml (>= 5.1)) dune (resend-api (= :version)) (openapi-runtime (>= 0.1.0)) (openapi-eio (>= 0.1.0)) (eio (>= 1.0))))

(package
 (name resend-api-async)
 (synopsis "Run Resend's API operations with Async")
 (description "openapi-async with Resend's base URL, API key and pages. openapi-async sends the requests with httpc.")
 (tags (resend email async))
 (depends (ocaml (>= 5.1)) dune (resend-api (= :version)) (openapi-runtime (>= 0.1.0)) (openapi-async (>= 0.1.0)) (async_kernel (>= v0.16))))
