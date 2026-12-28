(** Send Resend's API operations with Eio.

    This is the runner of [Openapi_eio], made for Resend's API
    ({!Resend_api.Api}): its functions return when the answer has come,
    and [Openapi_eio.S] documents them. The API's settings come with it:
    the base URL [https://api.resend.com], its API key as a bearer token, Resend's pages, and retries after a
    rate limit, after the delay that its [Retry-After] header gives.
    {!Client.from_env} reads the key in [RESEND_API_KEY], and a base URL
    in [RESEND_BASE_URL], a test server's for example; [RESEND_LOG=debug]
    logs every request on stderr, without the key.

    [openapi-eio] sends the requests with httpc. *)

include Openapi_eio.S
