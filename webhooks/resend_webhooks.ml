module Event = Event

type delivery = { id : string; timestamp : float; event : Event.t }

type error =
  [ `Missing_header of string
  | `Bad_secret
  | `Bad_signature
  | `Stale of float
  | `Bad_payload of string ]

(* The key: the bytes of a secret's base64, after its whsec_ prefix. *)
let key secret =
  let b64 =
    match String.index_opt secret '_' with
    | Some i when String.sub secret 0 i = "whsec" ->
        String.sub secret (i + 1) (String.length secret - i - 1)
    | _ -> secret
  in
  match Jsont.Json.decode Openapi_runtime.base64 (Jsont.Json.string b64) with
  | Ok k when k <> "" -> Some k
  | _ -> None

let signature ~key ~id ~timestamp body =
  Openapi_runtime.Sha256.hmac ~key (String.concat "." [ id; timestamp; body ])

let header headers names =
  List.find_map
    (fun name ->
      List.find_map
        (fun (n, v) ->
          if String.lowercase_ascii n = name then Some (String.trim v) else None)
        headers)
    names

let sign ~secret ~id ~timestamp body =
  match key secret with
  | None -> invalid_arg "Resend_webhooks.sign: not a signing secret"
  | Some key ->
      "v1,"
      ^ Openapi_runtime.base64_encode
          (signature ~key ~id ~timestamp:(Printf.sprintf "%.0f" timestamp) body)

(* The signatures of [svix-signature], [v1,BASE64] separated by spaces,
   decoded; those of other versions are left out. *)
let signatures value =
  List.filter_map
    (fun s ->
      match String.index_opt s ',' with
      | Some i when String.sub s 0 i = "v1" -> (
          match
            Jsont.Json.decode Openapi_runtime.base64
              (Jsont.Json.string
                 (String.sub s (i + 1) (String.length s - i - 1)))
          with
          | Ok b -> Some b
          | Error _ -> None)
      | _ -> None)
    (String.split_on_char ' ' value)

let check ?previous_secret ?(tolerance = 300.) ~now ~secret ~headers body =
  let ( let* ) = Result.bind in
  let get names =
    match header headers names with
    | Some v -> Ok v
    | None -> Error (`Missing_header (List.hd names))
  in
  let* id = get [ "svix-id"; "webhook-id" ] in
  let* ts = get [ "svix-timestamp"; "webhook-timestamp" ] in
  let* sigs = get [ "svix-signature"; "webhook-signature" ] in
  let* keys =
    match
      List.map key (secret :: Option.to_list previous_secret)
      |> List.filter_map Fun.id
    with
    | [] -> Error `Bad_secret
    | l -> Ok l
  in
  let sigs = signatures sigs in
  let* () =
    if
      List.exists
        (fun key ->
          let expected = signature ~key ~id ~timestamp:ts body in
          List.exists (Openapi_runtime.Sha256.equal expected) sigs)
        keys
    then Ok ()
    else Error `Bad_signature
  in
  let* timestamp =
    match float_of_string_opt ts with
    | Some t -> Ok t
    | None -> Error `Bad_signature
  in
  let age = now -. timestamp in
  if Float.abs age > tolerance then Error (`Stale age) else Ok (id, timestamp)

let verify ?tolerance ~now ~secret ~headers body =
  check ?tolerance ~now ~secret ~headers body

let receive ?previous_secret ?tolerance ~now ~secret ~headers body =
  match check ?previous_secret ?tolerance ~now ~secret ~headers body with
  | Error e -> Error e
  | Ok (id, timestamp) -> (
      match Event.decode body with
      | Ok event -> Ok { id; timestamp; event }
      | Error m -> Error (`Bad_payload m))

let pp_error ppf : error -> unit = function
  | `Missing_header h -> Format.fprintf ppf "no %s header" h
  | `Bad_secret -> Format.pp_print_string ppf "not a signing secret (whsec_...)"
  | `Bad_signature -> Format.pp_print_string ppf "the signature is wrong"
  | `Stale age when age >= 0. ->
      Format.fprintf ppf "sent %.0f seconds before now" age
  | `Stale age -> Format.fprintf ppf "sent %.0f seconds after now" (-.age)
  | `Bad_payload m -> Format.fprintf ppf "not an event: %s" m
