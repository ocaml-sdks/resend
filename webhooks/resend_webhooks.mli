(** Resend's webhooks: their signatures, and their events.

    Resend sends the events that a webhook subscribes to, such as an email
    delivered or bounced, to its URL, as [POST] requests whose body is the
    event, in JSON. It signs each with the webhook's signing secret, as
    Svix does, the service that delivers them: the headers [svix-id],
    [svix-timestamp] and [svix-signature] (or [webhook-id],
    [webhook-timestamp] and [webhook-signature], as the Standard Webhooks
    specification names them). {!receive} checks the signature against the
    body as received, before anything reads it, refuses a delivery sent
    too long ago, and decodes the event. *)

module Event = Event

type delivery = {
  id : string;
      (** The delivery's ID, [svix-id]: the same when Resend sends it
          again, by which a server can tell that it has seen it. *)
  timestamp : float;  (** When it was sent, in seconds since the epoch. *)
  event : Event.t;
}

type error =
  [ `Missing_header of string
  | `Bad_secret  (** Not a signing secret, [whsec_] and base64. *)
  | `Bad_signature
  | `Stale of float
    (** It was sent this many seconds before [now], or after if negative. *)
  | `Bad_payload of string ]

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
  ?tolerance:float ->
  now:float ->
  secret:string ->
  headers:(string * string) list ->
  string ->
  (string * float, error) result
(** [verify ~now ~secret ~headers body] is {!receive}'s check alone, for a
    body to decode otherwise: the delivery's ID and time. *)

val sign : secret:string -> id:string -> timestamp:float -> string -> string
(** [sign ~secret ~id ~timestamp body] is the value of [svix-signature]
    for [body], [v1,] and the signature in base64: to test a server.
    Raises [Invalid_argument] if [secret] is not a signing secret. *)

val pp_error : Format.formatter -> error -> unit
