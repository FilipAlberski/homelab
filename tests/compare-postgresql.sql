-- Describe one database as text, to compare a restored copy with its source.
-- Each table: row count and a checksum that does not depend on the row order.
\set ON_ERROR_STOP on
SET timezone = 'UTC';
SELECT format('SELECT %L, count(*), sum(hashtextextended(_row::text, 0)) FROM ONLY %I.%I AS _row',
              'data ' || schemaname || '.' || tablename, schemaname, tablename)
FROM pg_tables
WHERE schemaname NOT IN ('pg_catalog', 'information_schema')
ORDER BY schemaname, tablename
\gexec
SELECT 'sequence ' || schemaname || '.' || sequencename, last_value
FROM pg_sequences ORDER BY 1;
-- Owner and grants of tables, views and sequences.
SELECT 'access ' || c.oid::regclass, relkind, pg_get_userbyid(relowner),
       (SELECT string_agg(a::text, ' ' ORDER BY a::text)
        FROM unnest(coalesce(relacl, acldefault(
          CASE relkind WHEN 'S' THEN 's' ELSE 'r' END::"char", relowner))) AS a)
FROM pg_class AS c JOIN pg_namespace AS n ON n.oid = relnamespace
WHERE relkind IN ('r', 'p', 'v', 'm', 'S')
  AND nspname NOT IN ('pg_catalog', 'information_schema', 'pg_toast')
ORDER BY nspname, relname;
SELECT 'constraints and indexes', (SELECT count(*) FROM pg_constraint WHERE convalidated),
       (SELECT count(*) FROM pg_index WHERE indisvalid);
