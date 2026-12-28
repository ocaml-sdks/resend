(* What checks/local's runners share: the operations, and how their
   answers are printed. *)

open Resend_api

(* Only against the stand-in: these programs send emails, which run.sh
   points at a server on this machine. *)
let () =
  match Sys.getenv_opt "RESEND_BASE_URL" with
  | Some u when String.starts_with ~prefix:"http://127.0.0.1:" u -> ()
  | _ ->
      prerr_endline
        "checks/local: run it with checks/local/run.sh, against the stand-in";
      exit 2

let send ?idempotency_key ?(from = "Acme <hello@acme.example>") to_ =
  Emails.send ?idempotency_key
    ~body:
      (Send_email_request.make ~from ~to_:(String to_) ~subject:"Hello"
         ~text:"Hello from OCaml" ())
    ()

(* A send that may be sent again: with its key, Resend sends it once. *)
let retried_send ~idempotency_key to_ =
  Openapi_runtime.with_idempotent true (send ~idempotency_key to_)

let sent (r : Send_email_response.t) = Option.value r.id ~default:"no id"
let every_email = Emails.list ~limit:2 ()

let ids (l : List_emails_item.t list) =
  String.concat " "
    (List.map
       (fun (e : List_emails_item.t) -> Option.value e.id ~default:"?")
       l)

let domains = Domains.list ()

let names (l : List_domains_item.t list) =
  String.concat " "
    (List.map
       (fun (d : List_domains_item.t) -> Option.value d.name ~default:"?")
       l)

let count =
  Openapi_runtime.make ~meth:`GET ~path:"/sent" ~response:Openapi_runtime.Text
    ()

let wrong_key = Openapi_runner.Token "re_wrong"
let line name s = print_endline (name ^ ": " ^ s)

let on_retry ~attempt ~delay:_ e =
  let e, limited =
    match e with
    | Openapi_runner.Rate_limited { error; _ } -> (error, " (rate limited)")
    | e -> (e, "")
  in
  Format.printf "  retry %d after %a%s@." attempt Openapi_runner.pp_error e
    limited

let failure = function
  | Openapi_runner.Error e ->
      Some (Format.asprintf "error: %a" Openapi_runner.pp_error e)
  | _ -> None
