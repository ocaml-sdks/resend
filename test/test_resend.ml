(* Resend's own settings: what an operation sends, how pages follow one
   another, how errors are retried, and webhooks' signatures and events. *)

module A = Resend_api
module R = Openapi_runner
module W = Resend_webhooks

let json codec v =
  match Jsont_bytesrw.encode_string codec v with
  | Ok s -> s
  | Error e -> failwith e

let decode codec s =
  match Jsont_bytesrw.decode_string codec s with
  | Ok v -> v
  | Error e -> failwith e

let request name (op : _ Openapi_runtime.op) =
  Printf.printf "%s: %s %s%s\n" name
    (match op.meth with
    | `GET -> "GET"
    | `POST -> "POST"
    | `PATCH -> "PATCH"
    | `DELETE -> "DELETE"
    | _ -> "other")
    op.path
    (match op.query with
    | [] -> ""
    | q -> "?" ^ String.concat "&" (List.map (fun (k, v) -> k ^ "=" ^ v) q));
  List.iter (fun (k, v) -> Printf.printf "  %s: %s\n" k v) op.headers;
  (* Whether a runner may send it again after a failure: a send with an
     idempotency key may be. *)
  (match op.idempotent with
  | Some true -> print_endline "  safe to retry"
  | _ -> ());
  match op.body with
  | Some (Openapi_runtime.Json_body (c, v)) -> Printf.printf "  %s\n" (json c v)
  | _ -> ()

let page name (op : _ Openapi_runtime.page Openapi_runtime.op) body =
  match op.response with
  | Json codec ->
      let p = decode codec body in
      Printf.printf "%s: %d items, next after %s\n" name (List.length p.items)
        (match Option.bind p.info (fun i -> i.cursor) with
        | Some c -> c
        | None -> "none")
  | _ -> Printf.printf "%s: not a JSON page\n" name

let verdict name ~status ?(headers = []) body =
  Printf.printf "%s: %s\n" name
    (match A.Api.retry_rules.classify ~now:0. ~status ~headers body with
    | R.Retry.Fail -> "fail"
    | Retry { delay; safe } ->
        Printf.sprintf "retry, delay %s, safe %b"
          (match delay with
          | Some d -> Printf.sprintf "%g" d
          | None -> "backoff")
          safe
    | Rate_limit { delay; _ } ->
        Printf.sprintf "rate limit, delay %s"
          (match delay with
          | Some d -> Printf.sprintf "%g" d
          | None -> "backoff"))

let () =
  print_endline "== Requests";
  Printf.printf "base URL: %s\n" (Option.value A.Api.base_url ~default:"none");
  request "Emails.send"
    (A.Emails.send ~idempotency_key:"welcome/42"
       ~body:
         (A.Send_email_request.make ~from:"Acme <hello@acme.example>"
            ~to_:(List [ "ada@example.com" ]) ~subject:"Welcome"
            ~html:"<p>Hello</p>"
            ~tags:[ A.Tag.make ~name:"category" ~value:"welcome" () ]
            ())
       ());
  request "Emails.send, without a key"
    (A.Emails.send
       ~body:
         (A.Send_email_request.make ~from:"Acme <hello@acme.example>"
            ~to_:(String "ada@example.com") ~subject:"Hi" ~text:"Hi" ())
       ());
  request "Emails.list" (A.Emails.list ~limit:2 ());
  request "Domains.remove" (A.Domains.remove ~domain_id:"d 1/2" ());
  print_endline "== Pages";
  page "a page" (A.Emails.list ())
    {|{"object":"list","has_more":true,"data":[{"id":"e1","to":["a@x"],"from":"f","created_at":"2026-12-01T10:00:00.000Z","subject":"s"},{"id":"e2","to":["b@x"],"from":"f","created_at":"2026-12-01T10:00:00.000Z","subject":"s"}]}|};
  page "the last page" (A.Emails.list ())
    {|{"object":"list","has_more":false,"data":[{"id":"e3","to":["c@x"],"from":"f","created_at":"2026-12-01T10:00:00.000Z","subject":"s"}]}|};
  print_endline "== Retries";
  let limited =
    {|{"statusCode":429,"message":"Too many requests. You can only make 2 requests per second.","name":"rate_limit_exceeded"}|}
  in
  verdict "429 with Retry-After" ~status:429
    ~headers:
      [
        ("ratelimit-limit", "2");
        ("ratelimit-remaining", "0");
        ("ratelimit-reset", "1");
        ("retry-after", "1");
      ]
    limited;
  verdict "429, daily quota" ~status:429
    ~headers:[ ("retry-after", "3600") ]
    {|{"statusCode":429,"message":"You have reached your daily email sending quota.","name":"daily_quota_exceeded"}|};
  verdict "422" ~status:422
    {|{"statusCode":422,"message":"Invalid `from` field.","name":"validation_error"}|};
  verdict "500" ~status:500
    {|{"statusCode":500,"message":"Internal server error","name":"internal_server_error"}|}

let () =
  print_endline "== Webhooks";
  (* Svix's test vector. *)
  Printf.printf "Svix's vector: %s\n"
    (W.sign ~secret:"whsec_MfKQ9r8GKYqrTwjUPD8ILPZIo2LaLaSw"
       ~id:"msg_p5jXN8AQM9LWM0D4loKWxJek" ~timestamp:1614265330.
       {|{"test": 2432232314}|});
  let secret = "whsec_C2FVsBQIhrscChlQIMV+b5sSYspob7oD" in
  let now = 1798452000. in
  let body =
    {|{"type":"email.delivered","created_at":"2026-12-28T10:00:00.126Z","data":{"created_at":"2026-12-28T09:59:58.894719+00:00","email_id":"56761188-7520-42d8-8898-ff6fc54ce618","from":"Acme <onboarding@resend.dev>","to":["delivered@resend.dev"],"subject":"Sending this example","tags":{"category":"confirm_email"}}}|}
  in
  let headers ?(id = "msg_1") ?(ts = now) ?(secret = secret) ?names body =
    let sign = W.sign ~secret ~id ~timestamp:ts body in
    let i, t, s =
      Option.value names ~default:("svix-id", "svix-timestamp", "svix-signature")
    in
    [ (i, id); (t, Printf.sprintf "%.0f" ts); (s, "v1,bm90IHRoaXM= " ^ sign) ]
  in
  let show ?previous_secret ?(now = now) ?(secret = secret) headers body =
    match W.receive ?previous_secret ~now ~secret ~headers body with
    | Ok d ->
        Printf.sprintf "%s, %s%s" d.id (W.Event.type_ d.event)
          (match d.event with
          | `Email_delivered e ->
              Printf.sprintf ", %s to %s" e.data.email_id
                (String.concat " " e.data.to_)
          | `Other (_, j) -> ", other: " ^ json Jsont.json j
          | _ -> "")
    | Error e -> Format.asprintf "error: %a" W.pp_error e
  in
  Printf.printf "  signed: %s\n" (show (headers body) body);
  Printf.printf "  Standard Webhooks' names: %s\n"
    (show
       (headers
          ~names:("Webhook-Id", "Webhook-Timestamp", "Webhook-Signature")
          body)
       body);
  Printf.printf "  previous secret: %s\n"
    (show ~secret:"whsec_bmV3IHNlY3JldA==" ~previous_secret:secret
       (headers body) body);
  Printf.printf "  tampered: %s\n" (show (headers body) (body ^ " "));
  Printf.printf "  another id: %s\n"
    (show
       (List.map
          (function "svix-id", _ -> ("svix-id", "msg_2") | h -> h)
          (headers body))
       body);
  Printf.printf "  wrong secret: %s\n"
    (show (headers ~secret:"whsec_d3Jvbmc=" body) body);
  Printf.printf "  ten minutes late: %s\n"
    (show ~now:(now +. 600.) (headers body) body);
  Printf.printf "  no signature: %s\n"
    (show
       (List.filter (fun (k, _) -> k <> "svix-signature") (headers body))
       body);
  Printf.printf "  not a secret: %s\n"
    (show ~secret:"whsec_!" (headers body) body);
  let unknown =
    {|{"type":"email.teleported","created_at":"2026-12-28T10:00:00Z","data":{"x":1}}|}
  in
  Printf.printf "  unknown type: %s\n" (show (headers unknown) unknown);
  let bad = {|{"type":3,"data":{}}|} in
  Printf.printf "  bad payload: %s\n" (show (headers bad) bad);
  Printf.printf "  not JSON: %s\n" (show (headers "<html>") "<html>");
  Printf.printf "  known types: %d, the first %s\n"
    (List.length W.Event.types)
    (List.hd W.Event.types)
