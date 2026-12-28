(* checks/live: Resend's real API, with the key in RESEND_API_KEY.

     dune exec ./checks/live/check.exe [-- --send]

   By default it only reads: the domains, the API keys, and the emails
   sent, two at a time, over two pages. With --send, it also sends an
   email from Resend's test sender, onboarding@resend.dev, to its test
   address delivered@resend.dev, which accepts it without delivering it
   anywhere; sends it again with the same idempotency key, which must give
   the same email; and reads it back. It counts in the account's quota.
   Each step prints what came back, or why it failed. A key that can only
   send emails cannot read: the reading steps then fail with a 401. *)

module A = Resend_api
module C = Resend_lwt

let ( let* ) = Lwt.bind

let send_too =
  match Array.to_list Sys.argv with
  | [ _ ] -> false
  | [ _; "--send" ] -> true
  | _ ->
      prerr_endline "usage: check.exe [--send]";
      exit 2

(* Runs [f], prints its result with [show], and gives it. *)
let step name show f =
  let* r =
    Lwt.catch
      (fun () -> Lwt.map Result.ok (f ()))
      (function
        | Openapi_runner.Error e -> Lwt.return (Error e) | e -> Lwt.fail e)
  in
  (match r with
  | Ok v -> Printf.printf "%-24s %s\n%!" name (show v)
  | Error e -> Format.printf "%-24s FAILED: %a@." name Openapi_runner.pp_error e);
  Lwt.return r

let opt = Option.value ~default:"?"

let main () =
  let client = C.Client.from_env () in
  let* _ =
    step "domains"
      (fun (l : A.List_domains_item.t list) ->
        match l with
        | [] -> "none"
        | l ->
            String.concat ", "
              (List.map
                 (fun (d : A.List_domains_item.t) ->
                   opt d.name ^ " ("
                   ^ opt (Option.map A.Domain_status.to_string d.status)
                   ^ ")")
                 l))
      (fun () -> C.all client (A.Domains.list ()))
  in
  let* _ =
    step "API keys"
      (fun (l : A.Api_key.t list) ->
        String.concat ", " (List.map (fun (k : A.Api_key.t) -> opt k.name) l))
      (fun () -> C.all client (A.Api_keys.list ()))
  in
  let emails (p : A.List_emails_item.t Openapi_runtime.page) =
    String.concat ", "
      (List.map
         (fun (e : A.List_emails_item.t) -> opt e.id ^ " " ^ opt e.subject)
         p.items)
  in
  let* _ =
    step "emails, two pages"
      (fun pages -> String.concat " | " (List.rev_map emails pages))
      (fun () ->
        C.fold_pages_until client
          (fun acc p ->
            let acc = p :: acc in
            Lwt.return
              (if List.length acc >= 2 then `Stop acc else `Continue acc))
          []
          (A.Emails.list ~limit:2 ()))
  in
  if not send_too then Lwt.return ()
  else
    let key = Printf.sprintf "resend-api-check/%.0f" (Unix.gettimeofday ()) in
    let send () =
      C.run client
        (Openapi_runtime.with_idempotent true
           (A.Emails.send ~idempotency_key:key
              ~body:
                (A.Send_email_request.make ~from:"Acme <onboarding@resend.dev>"
                   ~to_:(String "delivered@resend.dev")
                   ~subject:"resend-api's live check"
                   ~text:"Sent by the live check of the OCaml bindings." ())
              ()))
    in
    let id (r : A.Send_email_response.t) = opt r.id in
    let* first = step "send" id send in
    let* again = step "send, the same key" id send in
    (match (first, again) with
    | Ok a, Ok b ->
        print_endline
          (if a.id = b.id then "                         the same email"
           else "                         TWO EMAILS: the key was not kept")
    | _ -> ());
    match first with
    | Ok { id = Some email_id } ->
        let* _ =
          step "read back"
            (fun (e : A.Email.t) ->
              Printf.sprintf "%s, to %s, %s" (opt e.subject)
                (String.concat " " (Option.value e.to_ ~default:[]))
                (opt (Option.map A.Email_last_event.to_string e.last_event)))
            (fun () -> C.run client (A.Emails.get ~email_id ()))
        in
        Lwt.return ()
    | _ -> Lwt.return ()

let () = Lwt_main.run (main ())
