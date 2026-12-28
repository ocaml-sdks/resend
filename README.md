# OCaml bindings for Resend's API

This repository lets you send email from OCaml with
[Resend](https://resend.com), and use the rest of its API: domains, API
keys, templates, contacts and their segments, broadcasts, received
emails, inboxes, webhooks and more.

- **Every operation of the API**, generated from Resend's OpenAPI
  specification, one module per group (`Resend_api.Emails`,
  `Resend_api.Domains`, `Resend_api.Contacts`...), with a type and a
  JSON codec for each schema, and Resend's documentation.
- **Pages** followed for you.
- **Retries** after a rate limit or a server error, and emails sent once
  only, with an idempotency key.
- **Webhooks** checked and decoded: their signatures, and a variant of
  their events, such as an email delivered or bounced.

One client sends the requests, with Lwt, Eio or Async, natively or, with
Lwt, in JavaScript and WebAssembly.

The generator, the runtime and the runners are a separate project,
[openapi-gen](https://github.com/ocaml-sdks/openapi-gen).

## Getting started

The packages are not released yet. Pin them from this repository, from
openapi-gen, and from navette, whose httpc sends the requests:

<!-- $MDX skip -->
```sh
for p in navette-kit navette-wire navette-httpc navette-httpd navette-lwt navette-eio navette-async; do
  opam pin add -n $p.0.1 git+https://github.com/ocaml-sdks/navette.git
done
opam pin add -n git+https://github.com/ocaml-sdks/openapi-gen.git
opam pin add -n git+https://github.com/ocaml-sdks/resend.git
opam install resend-api-lwt
```

A program needs an API key, which you make in Resend's dashboard, under
*API Keys*. A key has full access, or can only send emails, from any of
your domains or from one. To send from your own addresses, add your
domain under *Domains* and set the DNS records that Resend shows. Until
then, `onboarding@resend.dev` sends to your own address only.

### A first email

This program sends an email. Its `dune` file:

<!-- $MDX skip -->
```dune
(executable
 (name main)
 (libraries resend-api resend-api-lwt lwt.unix))
```

and `main.ml`:

```ocaml
module A = Resend_api

let () =
  let client = Resend_lwt.Client.from_env () in
  let email =
    A.Emails.send
      ~body:
        (A.Send_email_request.make ~from:"Acme <onboarding@resend.dev>"
           ~to_:(String "you@example.com") ~subject:"Hello from OCaml"
           ~html:"<p>It <strong>works</strong>.</p>" ())
      ()
  in
  match Lwt_main.run (Resend_lwt.run client email) with
  | { id = Some id } -> Printf.printf "sent: %s\n" id
  | { id = None } -> print_endline "sent"
  | exception Openapi_runner.Error e -> Format.eprintf "%a@." Openapi_runner.pp_error e
```

An operation, such as `A.Emails.send`, describes a request and how to
decode its answer, without sending anything. `Resend_lwt.run` sends it,
and gives the answer, or raises `Openapi_runner.Error` when the request
fails or Resend refuses it, with Resend's message:
``HTTP 422: Invalid `from` field``.

`from_env` reads the key in `RESEND_API_KEY`. Set `RESEND_LOG=debug` to
see each request on stderr, without the key. `RESEND_LOG=trace` also
prints the bodies of requests and responses, the first 4 KB of each.
They hold whatever the API exchanges, the emails included, so use
`trace` to debug, not in logs that others read.

### What an email can carry

`to_` takes one address (`String`) or several (`List`), and so do `cc`,
`bcc` and `reply_to`. Besides `html`, or `text`, or both, an email can
carry attachments, whose content is in base64, tags, which come back in
its events, and a time to send it at:

```ocaml
let invoice client ~to_ pdf =
  Resend_lwt.run client
    (A.Emails.send
       ~body:
         (A.Send_email_request.make ~from:"Acme Billing <billing@acme.example>" ~to_:(String to_)
            ~subject:"Your invoice" ~text:"Your invoice is attached."
            ~attachments:
              [ A.Attachment.make ~filename:"invoice.pdf" ~content:(Openapi_runtime.base64_encode pdf) () ]
            ~tags:[ A.Tag.make ~name:"category" ~value:"invoice" () ]
            ~scheduled_at:"2027-01-02T09:00:00Z" ())
       ())
```

An email sent from a template names it, with its variables, instead of
`html`. `A.Emails.send_batch` sends up to 100 emails in one request.

### Sending once

A request that fails on the way, or with a 5xx, is sent again when that
is safe: reading, deleting, or anything that Resend did not perform. An
email is not, since Resend may have sent it already, unless it has an
idempotency key: a string of your own that names the email, such as
`welcome/user-42`. Resend sends such an email once, however many times
it gets it in the next 24 hours, and answers each time with the same
email, so the client sends it again after a failure.

```ocaml
let welcome client ~user_id ~to_ =
  Resend_lwt.run client
    (A.Emails.send ~idempotency_key:("welcome/" ^ user_id)
       ~body:
         (A.Send_email_request.make ~from:"Acme <hello@acme.example>" ~to_:(String to_)
            ~subject:"Welcome" ~text:"Welcome to Acme." ())
       ())
```

The key makes the program safe to run again too: after a crash, the
emails it had sent are not sent twice. Batches, events and replies from
an inbox take a key as well.

### Lists and pages

A list gives a page of items at a time, up to 100, with whether more
follow. `Resend_lwt.all` asks for all the pages, one after the other,
and `Resend_lwt.fold_pages` folds over them as they come:

```ocaml
let bounced client =
  let open Lwt.Syntax in
  let+ emails = Resend_lwt.all client (A.Emails.list ~limit:100 ()) in
  List.filter_map
    (fun (e : A.List_emails_item.t) ->
      match e.last_event with Some Bounced -> e.id | _ -> None)
    emails
```

### Rate limits

Resend limits how many requests a team sends each second, and how many
emails it sends each day, by its plan. A request over a limit gets a
`429`, with the delay to wait in its `retry-after` header: the client
waits for it, then sends the request again, a few times at most, after
which it raises `Openapi_runner.Error` with a `Rate_limited` error. A
program that sends many emails at once should send them in batches, with
`A.Emails.send_batch`, rather than one request each, and can keep under
its plan's rate with a client that spaces its requests:

```ocaml
let bulk_client () =
  Resend_lwt.Client.from_env ~pacing:(Openapi_runner.Pacing.per_second 2.) ()
```

### Webhooks

Resend sends the events of your emails, contacts and domains, such as an
email delivered, bounced or opened, to your server, as `POST` requests,
which `resend-api.webhooks` checks and decodes. Each request is signed
with the webhook's signing secret, `whsec_...`, which the dashboard
shows. `Resend_webhooks.receive` checks the signature against the body
as received, refuses a delivery sent more than five minutes away from
now, which may be one replayed by someone else, and decodes the event:

```ocaml
let handle ~secret ~headers body =
  match Resend_webhooks.receive ~now:(Unix.gettimeofday ()) ~secret ~headers body with
  | Error e ->
      Format.eprintf "%a@." Resend_webhooks.pp_error e;
      400
  | Ok { event = `Email_bounced e; _ } ->
      Printf.printf "bounced: %s\n" (String.concat ", " e.data.to_);
      200
  | Ok { event = `Email_delivered e; _ } ->
      Printf.printf "delivered: %s\n" e.data.email_id;
      200
  | Ok { event; _ } ->
      Printf.printf "%s\n" (Resend_webhooks.Event.type_ event);
      200
```

Each case of `Resend_webhooks.Event.t` holds the whole event, with its
`created_at` and its `data`; a type of event added after these bindings
were generated is `` `Other ``, with its JSON. Resend expects a 2xx
promptly, or delivers again later: a server should queue the work and
answer at once, and can tell a delivery it has seen by its `id`, the
same each time.

### With Eio or Async

`resend-api-eio` and `resend-api-async` have the same functions, in
`Resend_eio` and `Resend_async`. With Eio, a client needs a switch,
which holds its connections, the network and a clock:

```ocaml
let eio_domains () =
  Eio_main.run @@ fun env ->
  Eio.Switch.run @@ fun sw ->
  let conn = Openapi_eio.make ~sw ~net:(Eio.Stdenv.net env) ~clock:(Eio.Stdenv.clock env) () in
  let client = Resend_eio.Client.from_env conn in
  List.iter
    (fun (d : A.List_domains_item.t) -> print_endline (Option.value d.name ~default:"?"))
    (Resend_eio.all client (A.Domains.list ()))
```

## The packages

| Package | What it has |
|---|---|
| `resend-api` | `Resend_api`: the operations and types of the API. `Resend_webhooks`, in `resend-api.webhooks`: webhooks' signatures and events |
| `resend-api-lwt` | The runner for Lwt. Natively, it sends the requests with httpc; link `openapi-lwt-js` in JavaScript |
| `resend-api-eio` | The runner for Eio (OCaml 5.1 or later) |
| `resend-api-async` | The runner for Async (OCaml 5.1 or later) |

## Working on the bindings

- `gen/gen-api.sh` regenerates `api/`, and the events of
  `webhooks/event.ml`, from `gen/spec/resend.yaml`.
- `gen/update-spec.sh [COMMIT]` fetches the specification from Resend's
  repository, regenerates the bindings, and lists what changed in their
  interfaces. A workflow runs it each week, and opens a pull request when
  the bindings changed.

Development uses a checkout of openapi-gen, linked as `openapi-gen`:

<!-- $MDX skip -->
```sh
git clone https://github.com/ocaml-sdks/openapi-gen.git ../openapi-gen
ln -s ../openapi-gen openapi-gen
dune build
```

The checks:

- `dune test` runs offline tests: requests, pages, the retry rules, and
  webhooks' signatures, checked against Svix's test vector, and events.
- `checks/local/run.sh` sends emails, with and without an idempotency
  key, follows pages, and retries a server error and a rate limit,
  through the three runners, against a local stand-in for Resend's API,
  with no key and no network.
- `checks/live/check.exe` reads your account with the key in
  `RESEND_API_KEY`: its domains, its API keys, and two pages of the
  emails sent. It changes nothing. With `--send`, it also sends an email
  to Resend's test address `delivered@resend.dev`, twice with the same
  idempotency key, and reads it back: one email, counted in the
  account's quota.

## License

ISC, for the code of this repository. Resend's specification, in
`gen/spec/`, and the documentation that the bindings copy from it are
Resend's, under the MIT licence; see
[gen/spec/README.md](gen/spec/README.md).
