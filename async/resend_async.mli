(** Send Resend's API operations with Async.

    This is the runner of [Openapi_async], made for Resend's API
    ({!Resend_api.Api}): its functions return Async deferreds, and
    [Openapi_async.S] documents them. The API's settings come with it: the
    base URL [https://api.resend.com], its API key as a bearer token, Resend's pages, and retries after a
    rate limit, after the delay that its [Retry-After] header gives.
    {!Client.from_env} reads the key in [RESEND_API_KEY], and a base URL
    in [RESEND_BASE_URL], a test server's for example; [RESEND_LOG=debug]
    logs every request on stderr, without the key.

    [openapi-async] sends the requests with httpc, unless the program
    links [openapi-async-curl], for libcurl. *)

include Openapi_async.S
