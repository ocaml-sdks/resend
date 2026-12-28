(** Send Resend's API operations with Lwt.

    This is the runner of [Openapi_lwt], made for Resend's API
    ({!Resend_api.Api}): its functions return Lwt promises, and
    [Openapi_lwt.S] documents them. The API's settings come with it: the
    base URL [https://api.resend.com], its API key as a bearer token, Resend's pages, and retries after a
    rate limit, after the delay that its [Retry-After] header gives.
    {!Client.from_env} reads the key in [RESEND_API_KEY], and a base URL
    in [RESEND_BASE_URL], a test server's for example; [RESEND_LOG=debug]
    logs every request on stderr, without the key.

    Natively, the requests go through httpc, openapi-lwt's default
    backend; a program may link another one instead, such as
    [openapi-lwt-curl]. Compiled with js_of_ocaml or wasm_of_ocaml, it
    links [openapi-lwt-js], which uses [fetch]. *)

include Openapi_lwt.S
