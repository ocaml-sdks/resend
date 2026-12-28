(* checks/local with Resend_eio and httpc. *)

open Common
module C = Resend_eio

let step name f =
  match f () with
  | s -> line name s
  | exception e -> (
      match failure e with Some s -> line name s | None -> raise e)

let () =
  Eio_main.run @@ fun env ->
  Eio.Switch.run @@ fun sw ->
  let conn =
    Openapi_eio.make ~sw ~net:(Eio.Stdenv.net env) ~clock:(Eio.Stdenv.clock env)
      ()
  in
  let client = C.Client.with_ ~on_retry (C.Client.from_env conn) in
  step "send" (fun () -> sent (C.run client (send "ada@example.com")));
  step "send, with a key" (fun () ->
      sent
        (C.run client (send ~idempotency_key:"welcome/ada" "ada@example.com")));
  step "the same key again" (fun () ->
      sent
        (C.run client (send ~idempotency_key:"welcome/ada" "ada@example.com")));
  step "a 500, not sent again" (fun () ->
      sent (C.run client (send ~idempotency_key:"flaky/1" "bob@example.com")));
  step "a 500, retried with its key" (fun () ->
      sent
        (C.run client
           (retried_send ~idempotency_key:"flaky/2" "bob@example.com")));
  step "an invalid from" (fun () ->
      sent (C.run client (send ~from:"acme" "carol@example.com")));
  step "every email" (fun () -> ids (C.all client every_email));
  step "domains" (fun () -> names (C.all client domains));
  step "a wrong key" (fun () ->
      ids
        (C.all
           (C.Client.with_ ~credentials:false
              ~headers:[ ("Authorization", "Bearer re_wrong") ]
              client)
           every_email));
  step "sent" (fun () -> C.run client count)
