(** Resend's webhooks: their signatures, and their events.

    Resend sends the events that a webhook subscribes to, such as an email
    delivered or bounced, to its URL, as [POST] requests whose body is the
    event, in JSON. It signs each with the webhook's signing secret, as
    Svix does, the service that delivers them: the headers [svix-id],
    [svix-timestamp] and [svix-signature] (or [webhook-id],
    [webhook-timestamp] and [webhook-signature], as the Standard Webhooks
    specification names them). {!receive} checks the signature against the
    body as received, before anything reads it, refuses a delivery sent
    too long ago, and decodes the event. The check is
    [Openapi_runtime.Standard_webhooks]'s, which other APIs that Svix
    delivers share. *)

module Event = Event

type delivery = {
  id : string;
      (** The delivery's ID, [svix-id]: the same when Resend sends it
          again, by which a server can tell that it has seen it. *)
  timestamp : float;  (** When it was sent, in seconds since the epoch. *)
  event : Event.t;
}

type error = [ Openapi_runtime.Standard_webhooks.error | `Bad_payload of string ]
(** A missing header, a bad secret, a wrong signature, or a delivery sent
    too long before or after [now] (see
    [Openapi_runtime.Standard_webhooks.error]), or a body that is not an
    event. *)

val receive :
  ?previous_secret:string ->
  ?tolerance:float ->
  now:float ->
  secret:string ->
  headers:(string * string) list ->
  string ->
  (delivery, error) result
(** [receive ~now ~secret ~headers body] checks a delivery and reads it.
    [secret] is the webhook's signing secret, [whsec_...]; while a new one
    replaces it, [previous_secret] is accepted too. The delivery must have
    been sent within [tolerance] seconds of [now] (300 by default), the
    time in seconds since the epoch, such as [Unix.gettimeofday ()].
    Header names are matched in any case. *)

val verify :
  ?previous_secret:string ->
  ?tolerance:float ->
  now:float ->
  secret:string ->
  headers:(string * string) list ->
  string ->
  (string * float, error) result
(** [verify ~now ~secret ~headers body] is {!receive}'s check alone, for a
    body to decode otherwise: the delivery's ID and time. It is
    [Openapi_runtime.Standard_webhooks.verify]. *)

val sign : secret:string -> id:string -> timestamp:float -> string -> string
(** [sign ~secret ~id ~timestamp body] is the value of [svix-signature]
    for [body], [v1,] and the signature in base64: to test a server.
    Raises [Invalid_argument] if [secret] is not a signing secret. *)

val pp_error : Format.formatter -> error -> unit
