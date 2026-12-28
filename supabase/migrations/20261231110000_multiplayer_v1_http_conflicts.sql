begin;

-- Hosted requests for an outdated revision timed out when the RPC raised the
-- transaction-retry SQLSTATE 40001. A stale application revision cannot succeed
-- after a retry. Return a direct HTTP 409 through PostgREST instead.
do $$
declare
  v_target record;
  v_source text;
  v_definition text;
  v_previous constant text := 'raise exception ''Stale revision'' using errcode = ''40001'';';
  v_conflict constant text := 'raise exception ''Stale revision'' using errcode = ''PT409'';';
begin
  for v_target in
    select * from (values
      ('public.multiplayer_update_entry(uuid,bigint,text,uuid)'::regprocedure,
        'cb767815277645647beeddbce5342fb4', 'db2c30270c1b5b8a4f9c3fd370a7befc'),
      ('public.multiplayer_delete_entry(uuid,bigint,uuid)'::regprocedure,
        '0c7252a01db4982dd4bc9db2d7fe2621', '72350b8b47ee46827dcb482e9bf134e8')
    ) as changes(signature, previous_digest, conflict_digest)
  loop
    select prosrc, pg_get_functiondef(oid) into strict v_source, v_definition
    from pg_proc where oid = v_target.signature;
    if md5(v_source) = v_target.conflict_digest then
      continue;
    end if;
    if md5(v_source) <> v_target.previous_digest or position(v_previous in v_definition) = 0 then
      raise exception 'Unexpected multiplayer revision RPC definition: %', v_target.signature;
    end if;
    execute replace(v_definition, v_previous, v_conflict);
  end loop;
end;
$$;

commit;
