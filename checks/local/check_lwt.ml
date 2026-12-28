(* checks/local with Resend_lwt and httpc. *)

open Common
module C = Resend_lwt

let step name f =
  Lwt.catch
    (fun () -> Lwt.map (line name) (f ()))
    (fun e ->
      match failure e with
      | Some s -> Lwt.return (line name s)
      | None -> Lwt.fail e)

let () =
  let client = C.Client.with_ ~on_retry (C.Client.from_env ()) in
  Lwt_main.run
    (let open Lwt.Syntax in
     let* () =
       step "send" (fun () ->
           Lwt.map sent (C.run client (send "ada@example.com")))
     in
     let* () =
       step "send, with a key" (fun () ->
           Lwt.map sent
             (C.run client
                (send ~idempotency_key:"welcome/ada" "ada@example.com")))
     in
     let* () =
       step "the same key again" (fun () ->
           Lwt.map sent
             (C.run client
                (send ~idempotency_key:"welcome/ada" "ada@example.com")))
     in
     let* () =
       step "a 500, not sent again" (fun () ->
           Lwt.map sent
             (C.run client (send ~idempotency_key:"flaky/1" "bob@example.com")))
     in
     let* () =
       step "a 500, retried with its key" (fun () ->
           Lwt.map sent
             (C.run client
                (retried_send ~idempotency_key:"flaky/2" "bob@example.com")))
     in
     let* () =
       step "an invalid from" (fun () ->
           Lwt.map sent (C.run client (send ~from:"acme" "carol@example.com")))
     in
     let* () =
       step "every email" (fun () -> Lwt.map ids (C.all client every_email))
     in
     let* () =
       step "domains" (fun () -> Lwt.map names (C.all client domains))
     in
     let* () =
       step "a wrong key" (fun () ->
           Lwt.map ids
             (C.all
                (C.Client.with_ ~credentials:false
                   ~headers:[ ("Authorization", "Bearer re_wrong") ]
                   client)
                every_email))
     in
     step "sent" (fun () -> C.run client count))
