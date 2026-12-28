(* checks/local with Resend_async and httpc. *)

open Async
open Common
module C = Resend_async

let step name f =
  Monitor.try_with ~extract_exn:true f >>| function
  | Ok s -> line name s
  | Error e -> ( match failure e with Some s -> line name s | None -> raise e)

let main () =
  let client = C.Client.with_ ~on_retry (C.Client.from_env ()) in
  step "send" (fun () -> C.run client (send "ada@example.com") >>| sent)
  >>= fun () ->
  step "send, with a key" (fun () ->
      C.run client (send ~idempotency_key:"welcome/ada" "ada@example.com")
      >>| sent)
  >>= fun () ->
  step "the same key again" (fun () ->
      C.run client (send ~idempotency_key:"welcome/ada" "ada@example.com")
      >>| sent)
  >>= fun () ->
  step "a 500, not sent again" (fun () ->
      C.run client (send ~idempotency_key:"flaky/1" "bob@example.com") >>| sent)
  >>= fun () ->
  step "a 500, retried with its key" (fun () ->
      C.run client (retried_send ~idempotency_key:"flaky/2" "bob@example.com")
      >>| sent)
  >>= fun () ->
  step "an invalid from" (fun () ->
      C.run client (send ~from:"acme" "carol@example.com") >>| sent)
  >>= fun () ->
  step "every email" (fun () -> C.all client every_email >>| ids) >>= fun () ->
  step "domains" (fun () -> C.all client domains >>| names) >>= fun () ->
  step "a wrong key" (fun () ->
      C.all
        (C.Client.with_ ~credentials:false
           ~headers:[ ("Authorization", "Bearer re_wrong") ]
           client)
        every_email
      >>| ids)
  >>= fun () -> step "sent" (fun () -> C.run client count)

let () = Async_unix.Thread_safe.block_on_async_exn main
