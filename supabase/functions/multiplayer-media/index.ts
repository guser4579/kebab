import { createMultiplayerMediaHandler } from "./handler.mjs";

Deno.serve(createMultiplayerMediaHandler({
  origin: Deno.env.get("SUPABASE_URL")!,
  publicOrigin: "https://bjhyaqjimicxtgulvnrl.supabase.co",
  publishableKey: Deno.env.get("SUPABASE_ANON_KEY")!,
  serviceKey: Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
}));
