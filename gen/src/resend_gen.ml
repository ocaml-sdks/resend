(* resend-gen SPEC OUTDIR WEBHOOKS_DIR: the library resend_api, Resend's
   API, from its OpenAPI specification (gen/spec, in YAML), and the
   variant of its webhooks' events, event.ml and event.mli, in
   WEBHOOKS_DIR. *)

open Openapi_gen

let member k = function `Assoc l -> List.assoc_opt k l | _ -> None
let str k j = match member k j with Some (`String s) -> Some s | _ -> None

(* Resend's operationIds are the resource, then what the operation does:
   emails/send, api-keys/create, emails/list-receiving. The group (the
   operation's tag: Emails, Api_keys, Receiving_emails) already names the
   resource, so the function's name is what follows: send, create,
   list_receiving. *)
let method_name ~group:_ ~path:_ ~methods:_ o =
  match str "operationId" o with
  | None -> None
  | Some id ->
      let rest =
        match String.index_opt id '/' with
        | Some i -> String.sub id (i + 1) (String.length id - i - 1)
        | None -> id
      in
      Some (String.map (function '-' -> '_' | c -> c) rest)

let profile =
  {
    Profile.default with
    api = "Resend's API";
    spec = "Resend's OpenAPI specification";
    generator = "resend-gen";
    method_name;
    env = Some "RESEND";
    credentials = Some [ ("RESEND_API_KEY", Bearer) ];
    pages =
      [
        (* {object: "list", has_more, data}, and the next page after the
           last item's id. *)
        {
          items = "data";
          next = "id";
          more = Some "has_more";
          param = "after";
          backward = None;
          in_last_item = true;
          next_url = false;
          any_items = false;
          next_in = [];
        };
      ];
  }

(* The webhooks' events: [email.sent] and the schema of its payload, the
   whole event ({type, created_at, data}), in the order of the
   specification. *)
let rec mkdir_p d =
  if not (Sys.file_exists d) then (
    mkdir_p (Filename.dirname d);
    Sys.mkdir d 0o755)

let write dir f s =
  Out_channel.with_open_bin (Filename.concat dir f) (fun oc ->
      output_string oc s)

let () =
  match Sys.argv with
  | [| _; spec; outdir; webhooks_dir |] ->
      let spec = Library.prepare (Library.read_spec spec) in
      let events = Webhook_events.of_spec spec in
      let r =
        Library.generate ~public_name:"resend-api"
          ~extra:[ ("webhook_events", Webhook_events.schemas events) ]
          ~profile ~spec ~library:"resend_api" ()
      in
      mkdir_p outdir;
      List.iter (fun (f, s) -> write outdir f s) r.files;
      List.iter
        (fun (f, (s : Normalise.skipped)) ->
          Printf.printf "  skipped %s.%s (%s %s): %s\n" f s.sk_fn s.sk_meth
            s.sk_path s.reason)
        r.skipped;
      Printf.printf
        "%d groups, %d operations (%d skipped), %d schemas in %d units\n"
        r.groups r.operations (List.length r.skipped) r.schemas r.units;
      mkdir_p webhooks_dir;
      let mli, ml =
        Webhook_events.files ~generator:"resend-gen" ~api:"Resend"
          ~check:"Resend_webhooks.receive" ~library:"Resend_api"
          ~module_of:r.schema_module events
      in
      write webhooks_dir "event.mli" mli;
      write webhooks_dir "event.ml" ml;
      Printf.printf "%d events\n" (List.length events);
      if r.skipped <> [] then exit 1
  | _ ->
      prerr_endline "usage: resend-gen SPEC OUTDIR WEBHOOKS_DIR";
      exit 2
